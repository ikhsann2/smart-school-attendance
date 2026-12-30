import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config/app_config.dart';

class ApiException implements Exception {
  ApiException(this.message, [this.status]);
  final String message;
  final int? status;
  @override
  String toString() => message;
}

/// Klien API dengan pembaruan token otomatis. Token akses hanya ada di memori.
class Api {
  Api({FlutterSecureStorage? storage}) : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  final Dio _dio = Dio(BaseOptions(connectTimeout: const Duration(seconds: 60), receiveTimeout: const Duration(seconds: 90)));
  String server = '';
  String? _access;
  String? _refresh;
  Future<bool>? _refreshing;
  VoidCallback? onSignedOut;

  String? get accessToken => _access;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    server = prefs.getString('server') ?? AppConfig.defaultServer;
    try {
      _refresh = await _storage.read(key: 'refresh');
    } catch (_) {
      _refresh = null;
    }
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
    await _storage.delete(key: 'refresh');
  }

  /// true bila berhasil masuk, false bila server meminta kode verifikasi dua langkah.
  Future<bool> login(String username, String password, String? code) async {
    final r = await _raw('POST', '/auth/login', data: {'username': username, 'password': password, if (code != null) 'code': code});
    final data = Map<String, dynamic>.from(r.data as Map);
    if (data['mfaRequired'] == true) return false;
    await _save(data);
    return true;
  }

  /// Tanpa login: memeriksa kode sekolah dan mengambil pilihan jabatan.
  Future<Map<String, dynamic>> registerInfo(String code) async => Map<String, dynamic>.from((await _raw('GET', '/auth/register?code=${Uri.encodeQueryComponent(code)}')).data as Map);

  /// Membuat akun karyawan dan langsung membuka sesinya, untuk lanjut merekam wajah.
  /// Mengembalikan ID karyawan yang dibuat server.
  Future<String> register(Map<String, dynamic> body) async {
    final r = Map<String, dynamic>.from((await _raw('POST', '/auth/register', data: body)).data as Map);
    await _save(r);
    return r['employeeNo'] as String;
  }

  Future<void> logout() async {
    try {
      await post('/auth/logout');
    } catch (_) {
      // Tetap keluar di perangkat walau server tidak terjangkau.
    }
    await clear();
  }

  /// Beberapa permintaan bersamaan berbagi satu proses refresh, karena token hanya berlaku sekali.
  Future<bool> refresh() => _refreshing ??= _doRefresh().whenComplete(() => _refreshing = null);

  Future<bool> _doRefresh() async {
    if (_refresh == null) return false;
    try {
      final r = await _raw('POST', '/auth/refresh', data: {'refreshToken': _refresh});
      await _save(Map<String, dynamic>.from(r.data as Map));
      return true;
    } on ApiException catch (e) {
      if (e.status == 401) {
        await clear();
        onSignedOut?.call();
        return false;
      }
      rethrow;
    }
  }

  Future<Response<dynamic>> _raw(String method, String path, {Object? data, ResponseType type = ResponseType.json}) async {
    if (server.isEmpty) throw ApiException('Alamat server belum diisi');
    try {
      return await _dio.request<dynamic>(
        '$server/api$path',
        data: data,
        options: Options(method: method, responseType: type, headers: {if (_access != null && !path.startsWith('/auth/login') && !path.startsWith('/auth/refresh') && !path.startsWith('/auth/register')) 'Authorization': 'Bearer $_access'}),
      );
    } on DioException catch (e) {
      final body = e.response?.data;
      final status = e.response?.statusCode;
      final message = body is Map ? body['message'] : null;
      if (status == null) throw ApiException('Server tidak dapat dihubungi. Periksa internet dan alamat server');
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

  Future<dynamic> get(String path) => _send('GET', path);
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
