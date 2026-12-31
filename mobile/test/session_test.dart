import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:smart_school_attendance/features/auth/auth_pages.dart';
import 'package:smart_school_attendance/features/dashboard/home_page.dart';
import 'package:smart_school_attendance/main.dart';
import 'package:smart_school_attendance/providers/providers.dart';
import 'package:smart_school_attendance/services/api.dart';

const pass = 'kata-sandi-rahasia';

/// Server tiruan dengan aturan sesi yang sama: token berganti setiap refresh, yang lama tertinggal dua langkah ditolak.
class Server implements HttpClientAdapter {
  bool down = false, admin = false;
  String? token;
  int n = 0;
  final calls = <String>[];
  @override
  void close({bool force = false}) {}
  Map<String, dynamic> open() => {'accessToken': 'akses-$n', 'refreshToken': token = 'segar-${++n}'};
  @override
  Future<ResponseBody> fetch(RequestOptions o, Stream<Uint8List>? body, Future<void>? cancel) async {
    if (down) throw DioException.connectionError(requestOptions: o, reason: 'mati');
    final path = o.uri.path.replaceFirst('/api', '');
    calls.add(path);
    ResponseBody ok(Object d, [int s = 200]) => ResponseBody.fromString(jsonEncode(d), s, headers: {'content-type': ['application/json']});
    final data = o.data is Map ? o.data as Map : const {};
    switch (path) {
      case '/auth/login':
        return data['password'] == pass ? ok(open()) : ok({'message': 'ID atau kata sandi salah'}, 401);
      case '/auth/refresh':
        return data['refreshToken'] == token ? ok(open()) : ok({'message': 'Silakan masuk kembali'}, 401);
      case '/auth/forget':
        if (data['refreshToken'] == token) token = null;
        return ok({'ok': true});
      case '/auth/me':
        return ok({
          'id': 'u', 'username': admin ? 'superadmin' : 'sd-0001', 'role': admin ? 'SUPER_ADMIN' : 'EMPLOYEE', 'mustChangePassword': false, 'mfaEnabled': false, 'permissions': <String>[], 'school': {'id': 's', 'name': 'Sekolah Uji'},
          'employee': admin ? null : {'id': 'a', 'employeeNo': 'SD-0001', 'fullName': 'Siti Aminah', 'position': 'Guru', 'level': 'SD', 'faceStatus': 'APPROVED'},
        });
      case '/attendance/today':
        return ok({'date': '2026-12-07', 'serverTime': '2026-12-07T00:00:00.000Z', 'approval': 'APPROVED', 'schedule': {'startTime': '07:00', 'endTime': '14:00'}, 'method': 'EITHER', 'faceStatus': 'APPROVED', 'record': {'status': 'PRESENT', 'checkIn': '06:55', 'checkOut': null, 'review': 'NONE', 'lateMin': 0}});
      default:
        return ok(<dynamic>[]);
    }
  }
}

void main() {
  const storage = FlutterSecureStorage();
  late Server server;
  setUp(() {
    SharedPreferences.setMockInitialValues({'server': 'https://uji.sekolah.id'});
    FlutterSecureStorage.setMockInitialValues({});
    server = Server();
  });
  Future<Api> start() async {
    final api = Api(dio: Dio()..httpClientAdapter = server);
    await api.load();
    return api;
  }

  // Dio memakai timer, yang tidak berjalan di dalam waktu tiruan testWidgets.
  Future<void> signIn(WidgetTester t) => t.runAsync(() async {
        final first = await start();
        await first.login('sd-0001', pass, null);
        await first.loadMe();
      });

  Future<void> settle(WidgetTester t) async {
    for (var i = 0; i < 12; i++) {
      await t.pump(const Duration(milliseconds: 150));
    }
  }

  Future<Api> open(WidgetTester t) async {
    t.view.physicalSize = const Size(400, 1000);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(const SizedBox());
    final api = await start();
    await t.pumpWidget(ProviderScope(overrides: [apiProvider.overrideWithValue(api)], child: const NexaApp(splash: false)));
    await settle(t);
    return api;
  }

  test('kata sandi tidak pernah disimpan di ponsel', () async {
    final api = await start();
    await api.login('sd-0001', pass, null);
    await api.loadMe();
    await api.get('/attendance/today');
    expect((await storage.readAll()).keys, containsAll(['refresh', 'me', 'cache']));
    await api.logout(remember: true);
    final left = await storage.readAll();
    expect(left.keys, ['saved']);
    expect(left.toString(), isNot(contains(pass)));
    expect((await SharedPreferences.getInstance()).getKeys(), {'server'});
  });

  test('admin: sesi ditutup di server saat keluar, hanya ID yang diingat', () async {
    server.admin = true;
    final api = await start();
    await api.login('superadmin', pass, null);
    await api.loadMe();
    await api.get('/notifications');
    expect((await storage.readAll()).keys, isNot(contains('cache')));
    await api.logout(remember: true);
    expect(server.token, isNull);
    expect(api.saved?.username, 'superadmin');
    expect(api.saved?.token, isNull);
  });

  testWidgets('tetap masuk setelah aplikasi ditutup, juga saat offline', (t) async {
    await signIn(t);
    await open(t);
    expect(find.byType(HomePage), findsOneWidget);
    server.down = true;
    await open(t);
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.text('Halo, Siti'), findsOneWidget);
    expect(find.text('06:55'), findsOneWidget);
    expect(find.textContaining('Offline, data terakhir'), findsOneWidget);
    server.down = false;
    await t.pump(const Duration(seconds: 16));
    await settle(t);
    expect(find.textContaining('Offline'), findsNothing);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('keluar lalu masuk lagi tanpa kata sandi, dan bisa dihapus dari ponsel', (t) async {
    await signIn(t);
    final api = await open(t);
    Future<void> leave() async {
      await t.tap(find.text('Profil'));
      await settle(t);
      await t.tap(find.text('Keluar'));
      await settle(t);
      await t.tap(find.widgetWithText(FilledButton, 'Keluar'));
      await settle(t);
    }

    await leave();
    expect(find.text('Siti Aminah'), findsOneWidget);
    expect(find.byType(TextFormField), findsNothing);
    await t.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await settle(t);
    expect(find.byType(HomePage), findsOneWidget);
    await leave();
    await t.tap(find.byTooltip('Hapus akun dari HP ini'));
    await settle(t);
    await t.tap(find.widgetWithText(FilledButton, 'Hapus'));
    await settle(t);
    expect(server.token, isNull);
    expect(await storage.readAll(), isEmpty);
    expect(find.byType(LoginPage), findsOneWidget);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(api.saved, isNull);
    await t.pumpWidget(const SizedBox());
  });

  testWidgets('sesi yang dicabut admin tidak bisa dipakai lagi', (t) async {
    await signIn(t);
    server.token = 'dicabut';
    await open(t);
    expect(find.byType(HomePage), findsNothing);
    expect(find.byType(TextFormField), findsNWidgets(2));
    expect(find.text('SD-0001'), findsOneWidget);
    expect((await storage.readAll()).keys, ['saved']);
    await t.pumpWidget(const SizedBox());
  });
}
