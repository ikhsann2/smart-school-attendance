import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

class ApiException implements Exception {
  ApiException(this.message, [this.status, this.offline = false]);
  final String message;
  final int? status;
  /// Server tidak terjangkau, jadi bukan penolakan.
  final bool offline;
  @override
  String toString() => message;
}

/// Akun yang diingat di ponsel ini setelah keluar. [token] kosong berarti kata sandi harus diisi lagi.
class SavedAccount {
  const SavedAccount({required this.username, required this.name, this.token});
  final String username, name;
  final String? token;
}

/// Data yang boleh dilihat karyawan tanpa internet. Data admin tidak pernah disimpan di ponsel.
const _offlinePaths = ['/attendance/today', '/attendance/corrections', '/schedules/mine', '/leaves/mine', '/payroll/mine', '/payroll/estimate', '/reports/employees/', '/notifications'];

/// Klien API dengan pembaruan token otomatis. Token akses hanya ada di memori.
///
/// Kata sandi tidak pernah disimpan. Supaya tetap masuk, ponsel menyimpan token sesi di penyimpanan terenkripsi
/// (kuncinya di Android Keystore). Token itu hanya untuk ponsel ini dan bisa dicabut dari server.
class Api {
  Api({FlutterSecureStorage? storage, Dio? dio})
      : _storage = storage ?? const FlutterSecureStorage(),
        _dio = dio ?? Dio(BaseOptions(connectTimeout: const Duration(seconds: 20), receiveTimeout: const Duration(seconds: 90)));

  final FlutterSecureStorage _storage;
  final Dio _dio;
  String server = '';
  String? _access;
  String? _refresh;
  Future<bool>? _refreshing;
  VoidCallback? onSignedOut;
  final offline = ValueNotifier(false);

  /// Identitas terakhir dari server, supaya aplikasi bisa dibuka tanpa internet.
  Map<String, dynamic>? cachedMe;
  SavedAccount? saved;
  Map<String, dynamic> _cache = {};

  String? get accessToken => _access;
  /// Browser bisa dipakai bergantian, jadi hanya aplikasi ponsel yang mengingat.
  bool get _remembers => !kIsWeb;

  Future<Map<String, dynamic>?> _readJson(String key) async {
    try {
      final v = await _storage.read(key: key);
      return v == null ? null : Map<String, dynamic>.from(jsonDecode(v) as Map);
    } catch (_) {
      return null;
    }
  }

  /// Salinan untuk offline hanya pelengkap; gagal menyimpannya tidak boleh mengganggu pemakaian.
  Future<void> _keep(String key, Object value) async {
    try {
      await _storage.write(key: key, value: jsonEncode(value));
    } catch (e) {
      debugPrint('Salinan offline tidak tersimpan: $e');
    }
  }

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    server = prefs.getString('server') ?? AppConfig.defaultServer;
    try {
      _refresh = await _storage.read(key: 'refresh');
    } catch (_) {
      _refresh = null;
    }
    if (!_remembers) return;
    if (_refresh != null) {
      cachedMe = await _readJson('me');
      _cache = await _readJson('cache') ?? {};
    }
    final s = await _readJson('saved');
    if (s != null) saved = SavedAccount(username: s['username'] as String, name: s['name'] as String, token: s['token'] as String?);
  }

  Future<void> _setSaved(SavedAccount? a) async {
    saved = a;
    a == null ? await _storage.delete(key: 'saved') : await _storage.write(key: 'saved', value: jsonEncode({'username': a.username, 'name': a.name, if (a.token != null) 'token': a.token}));
  }

  Future<void> setServer(String value) async {
    server = value;
    await (await SharedPreferences.getInstance()).setString('server', value);
  }

  bool get hasSession => _refresh != null && server.isNotEmpty;

  Future<void> _save(Map<String, dynamic> t) async {
    _access = t['accessToken'] as String;
    _refresh = t['refreshToken'] as String;
    await _storage.write(key: 'refresh', value: _refresh);
  }

  Future<void> clear() async {
    _access = null;
    _refresh = null;
    cachedMe = null;
    _cache = {};
    for (final k in ['refresh', 'me', 'cache']) {
      await _storage.delete(key: k);
    }
  }

  Future<Map<String, dynamic>> loadMe() async {
    final me = Map<String, dynamic>.from(await _send('GET', '/auth/me') as Map);
    if (_remembers) {
      cachedMe = me;
      await _keep('me', me);
    }
    return me;
  }

  /// true bila berhasil masuk, false bila server meminta kode verifikasi dua langkah.
  Future<bool> login(String username, String password, String? code) async {
    final r = await _raw('POST', '/auth/login', data: {'username': username, 'password': password, if (code != null) 'code': code});
    final data = Map<String, dynamic>.from(r.data as Map);
    if (data['mfaRequired'] == true) return false;
    await _save(data);
    await forgetSaved();
    return true;
  }

  /// Masuk lagi dengan akun yang diingat. false bila sesinya sudah dicabut atau kedaluwarsa.
  Future<bool> resume() async {
    final a = saved;
    if (a?.token == null) return hasSession;
    _refresh = a!.token;
    try {
      if (!await refresh()) return false;
    } on ApiException {
      _refresh = null;
      rethrow;
    }
    await _setSaved(null);
    return true;
  }

  /// Menghapus akun yang diingat dan mematikan tokennya di server.
  Future<void> forgetSaved() async {
    final token = saved?.token;
    await _setSaved(null);
    if (token == null) return;
    try {
      await _raw('POST', '/auth/forget', data: {'refreshToken': token});
    } on ApiException {
      // Tidak terjangkau: token tetap sudah hilang dari ponsel dan akan kedaluwarsa sendiri.
    }
  }

  /// Tanpa login: memeriksa kode sekolah dan mengambil pilihan jabatan.
  Future<Map<String, dynamic>> registerInfo(String code) async => Map<String, dynamic>.from((await _raw('GET', '/auth/register?code=${Uri.encodeQueryComponent(code)}')).data as Map);

  /// Membuat akun karyawan dan langsung membuka sesinya, untuk lanjut merekam wajah.
  /// Mengembalikan ID karyawan yang dibuat server.
  Future<String> register(Map<String, dynamic> body) async {
    final r = Map<String, dynamic>.from((await _raw('POST', '/auth/register', data: body)).data as Map);
    await _save(r);
    await forgetSaved();
    return r['employeeNo'] as String;
  }

  /// [remember]: sesi dititipkan di ponsel supaya bisa masuk lagi tanpa mengetik kata sandi. Hanya untuk karyawan;
  /// akun admin selalu ditutup di server, dan hanya ID-nya yang diingat.
  Future<void> logout({bool remember = false}) async {
    final me = cachedMe, employee = me?['employee'] as Map?, token = _refresh;
    final name = employee?['fullName'] as String? ?? me?['username'] as String? ?? '', id = (employee?['employeeNo'] ?? me?['username']) as String?;
    final keep = remember && _remembers && id != null, resumable = keep && employee != null && me?['mustChangePassword'] != true;
    if (!resumable && token != null) {
      try {
        await _raw('POST', '/auth/forget', data: {'refreshToken': token});
      } on ApiException {
        // Tetap keluar di perangkat walau server tidak terjangkau.
      }
    }
    await clear();
    await _setSaved(keep ? SavedAccount(username: id, name: name, token: resumable ? token : null) : null);
  }

  /// Beberapa permintaan bersamaan berbagi satu proses refresh, karena token hanya berlaku sekali.
  Future<bool> refresh() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<bool> _doRefresh([bool again = true]) async {
    if (_refresh == null) return false;
    try {
      final r = await _raw('POST', '/auth/refresh', data: {'refreshToken': _refresh});
      await _save(Map<String, dynamic>.from(r.data as Map));
      return true;
    } on ApiException catch (e) {
      if (e.status == 409 && again) return _doRefresh(false);
      if (e.status == 401) {
        // Dicabut atau kedaluwarsa: ID tetap diingat, kata sandi harus diisi lagi.
        final me = cachedMe, id = (me?['employee'] as Map?)?['employeeNo'] ?? me?['username'] ?? saved?.username;
        await clear();
        if (_remembers && id != null) await _setSaved(SavedAccount(username: id as String, name: ''));
        onSignedOut?.call();
        return false;
      }
      rethrow;
    }
  }

  Future<Response<dynamic>> _raw(String method, String path, {Object? data, ResponseType type = ResponseType.json}) async {
    if (server.isEmpty) throw ApiException('Alamat server belum diisi');
    try {
      final r = await _dio.request<dynamic>(
        '$server/api$path',
        data: data,
        options: Options(method: method, responseType: type, headers: {if (_access != null && !path.startsWith('/auth/login') && !path.startsWith('/auth/refresh') && !path.startsWith('/auth/forget') && !path.startsWith('/auth/register')) 'Authorization': 'Bearer $_access'}),
      );
      offline.value = false;
      return r;
    } on DioException catch (e) {
      final body = e.response?.data;
      final status = e.response?.statusCode;
      final message = body is Map ? body['message'] : null;
      if (status == null || (status >= 502 && status <= 504)) {
        offline.value = true;
        throw ApiException('Tidak tersambung ke server. Periksa internet Anda', status, true);
      }
      offline.value = false;
      if (status == 429 && message is! String) throw ApiException('Terlalu banyak permintaan. Tunggu sebentar', status);
      if (status == 413) throw ApiException('Ukuran file terlalu besar (maksimal 5 MB)', status);
      throw ApiException(message is List ? message.join('\n') : message?.toString() ?? 'Terjadi kesalahan ($status)', status);
    }
  }

  /// [data] berupa fungsi untuk multipart, karena FormData tidak bisa dikirim dua kali.
  Future<dynamic> _send(String method, String path, {Object? Function()? data, ResponseType type = ResponseType.json}) async {
    if (_access == null) await refresh();
    try {
      return (await _raw(method, path, data: data?.call(), type: type)).data;
    } on ApiException catch (e) {
      if (e.status != 401 || !await refresh()) rethrow;
      return (await _raw(method, path, data: data?.call(), type: type)).data;
    }
  }

  Future<dynamic> get(String path) async {
    final keep = _remembers && cachedMe?['employee'] != null && _offlinePaths.any(path.startsWith);
    try {
      final data = await _send('GET', path);
      if (keep) {
        _cache.remove(path);
        _cache[path] = {'t': DateTime.now().toIso8601String(), 'd': data};
        while (_cache.length > 16) {
          _cache.remove(_cache.keys.first);
        }
        await _keep('cache', _cache);
      }
      return data;
    } on ApiException catch (e) {
      final old = keep && e.offline ? _cache[path] as Map? : null;
      if (old == null) rethrow;
      final d = old['d'];
      // Jam di beranda mengikuti ponsel selama offline.
      return d is Map && d['serverTime'] != null ? {...d, 'serverTime': DateTime.now().toIso8601String()} : d;
    }
  }

  /// Kapan data yang tampil saat offline diambil.
  DateTime? get cachedAt => DateTime.tryParse((_cache['/attendance/today'] as Map?)?['t'] as String? ?? '');

  Future<dynamic> post(String path, [Object body = const <String, dynamic>{}]) => _send('POST', path, data: () => body);
  Future<dynamic> put(String path, Object body) => _send('PUT', path, data: () => body);
  Future<dynamic> patch(String path, Object body) => _send('PATCH', path, data: () => body);
  Future<dynamic> delete(String path) => _send('DELETE', path);
  Future<Uint8List> download(String path) async => Uint8List.fromList(List<int>.from(await _send('GET', path, type: ResponseType.bytes) as List));

  Future<dynamic> upload(String path, String field, List<Uint8List> files, [Map<String, String> fields = const {}]) => _send(
        'POST',
        path,
        data: () => FormData()
          ..fields.addAll(fields.entries)
          ..files.addAll([for (var i = 0; i < files.length; i++) MapEntry(field, MultipartFile.fromBytes(files[i], filename: '$field$i.jpg'))]),
      );
}
