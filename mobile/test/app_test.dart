import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_school_attendance/config/app_config.dart';
import 'package:smart_school_attendance/core/format.dart';
import 'package:smart_school_attendance/features/admin/admin_shell.dart';
import 'package:smart_school_attendance/features/admin/dashboard_page.dart';
import 'package:smart_school_attendance/features/attendance/attend_page.dart';
import 'package:smart_school_attendance/features/auth/auth_pages.dart';
import 'package:smart_school_attendance/features/dashboard/home_page.dart';
import 'package:smart_school_attendance/features/history/recap_view.dart';
import 'package:smart_school_attendance/main.dart';
import 'package:smart_school_attendance/providers/providers.dart';
import 'package:smart_school_attendance/services/api.dart';
import 'package:smart_school_attendance/themes/app_theme.dart';
import 'package:smart_school_attendance/widgets/scene.dart';
import 'package:smart_school_attendance/widgets/stamp.dart';

/// Server tiruan di memori; jawaban meniru bentuk API asli.
class FakeApi extends Api {
  FakeApi({this.me});
  final Json? me;
  final sent = <String>[];
  @override
  bool get hasSession => me != null;
  @override
  Future<bool> refresh() async => true;
  @override
  Future<void> clear() async {}
  @override
  Future<bool> login(String username, String password, String? code) async => throw ApiException('ID atau kata sandi salah', 401);
  @override
  Future<void> setServer(String value) async => server = value;
  @override
  Future<dynamic> post(String path, [Object body = const <String, dynamic>{}]) async { sent.add(path); return <String, dynamic>{}; }
  @override
  Future<dynamic> get(String path) async => switch (path.split('?').first) {
        '/auth/me' => me,
        '/attendance/today' => {'date': '2026-12-07', 'serverTime': '2026-12-07T00:00:00.000Z', 'schedule': {'startTime': '07:00', 'endTime': '14:00'}, 'method': 'EITHER', 'faceStatus': 'APPROVED', 'record': null},
        '/schedules/mine' => [{'date': '2026-12-07', 'isWorkday': true, 'startTime': '07:00', 'endTime': '14:00'}],
        '/monitoring/today' => {'summary': {'total': 2, 'present': 1, 'late': 1, 'leave': 0, 'sick': 0, 'notYet': 1, 'off': 0, 'working': 1, 'pct': 50}, 'items': [{'employeeId': 'a', 'fullName': 'Guru Satu', 'employeeNo': 'SD-001', 'level': 'SD', 'position': 'Guru', 'kind': 'TEACHER', 'status': 'LATE', 'checkIn': '07:05', 'checkOut': null, 'method': 'GPS', 'distanceM': 12, 'review': 'NONE'}, {'employeeId': 'b', 'fullName': 'Staff Dua', 'employeeNo': 'SD-002', 'level': 'SD', 'position': 'Tata Usaha', 'kind': 'STAFF', 'status': 'PENDING', 'checkIn': null, 'checkOut': null, 'method': null, 'distanceM': null, 'review': 'NONE'}]},
        '/monitoring/trend' => {'daily': [for (var i = 10; i < 24; i++) {'date': '2026-12-$i', 'onTime': i - 10, 'late': 1}], 'levels': [{'level': 'SD', 'present': 9}]},
        '/reports/employees/a' => recap,
        _ => <dynamic>[],
      };
}

final Json recap = {
      'workdays': 2, 'present': 1, 'late': 1, 'sick': 0, 'leave': 0, 'absent': 1, 'workedMin': 415, 'overtimeMin': 0, 'lateMin': 5, 'attendancePct': 50, 'previous': {'attendancePct': null, 'late': 0},
      'days': [for (var i = 1; i <= 31; i++) {'date': '2026-12-${'$i'.padLeft(2, '0')}', 'status': i == 1 ? 'LATE' : i == 2 ? 'ABSENT' : 'OFF', 'checkIn': i == 1 ? '07:05' : null, 'checkOut': null}],
};

Json user(String role, {bool change = false}) => {
      'id': 'u', 'username': 'x', 'role': role, 'mustChangePassword': change, 'mfaEnabled': false, 'permissions': role == 'ADMIN' ? ['attendance.view', 'ai.use', 'employee.view'] : <String>[],
      'school': {'id': 's', 'name': 'SD Uji', 'level': 'SD'},
      'employee': role == 'EMPLOYEE' ? {'id': 'a', 'employeeNo': 'SD-001', 'fullName': 'Siti Aminah', 'position': 'Guru', 'faceStatus': 'APPROVED'} : null,
    };

class RegisterApi extends FakeApi {
  Json? current;
  Map<String, dynamic>? body;
  @override
  bool get hasSession => current != null;
  @override
  Future<Map<String, dynamic>> registerInfo(String code) async => code == 'KODE2345' ? {'school': 'SD Uji', 'level': 'SD', 'positions': [{'id': 'p1', 'name': 'Guru'}]} : throw ApiException('Kode sekolah salah atau pendaftaran sedang ditutup', 404);
  @override
  Future<void> register(Map<String, dynamic> b) async { body = b; current = user('EMPLOYEE')..['employee'] = {...asJson(user('EMPLOYEE')['employee']), 'faceStatus': null, 'approval': 'PENDING'}; }
  @override
  Future<dynamic> get(String path) async => path == '/auth/me' ? current : super.get(path);
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

Future<FakeApi> open(WidgetTester t, Json? me, {Size size = const Size(400, 860)}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = FakeApi(me: me);
  await t.pumpWidget(ProviderScope(overrides: [apiProvider.overrideWithValue(api)], child: const SmartSchoolApp()));
  await settle(t);
  return api;
}

void main() {
  test('format', () {
    expect(rupiah(3225000), 'Rp 3.225.000');
    expect(rupiah(-500), '-Rp 500');
    expect(durasi(415), '6j 55m');
    expect(tanggalIso('2026-12-07'), 'Senin, 7 Desember 2026');
  });

  test('alamat server hanya HTTPS', () {
    expect(AppConfig.normalizeServer('absen.sekolah.id/'), 'https://absen.sekolah.id');
    expect(AppConfig.normalizeServer('http://absen.sekolah.id'), isNull);
    expect(AppConfig.normalizeServer('http://localhost:3000'), 'http://localhost:3000');
    expect(AppConfig.normalizeServer(''), isNull);
  });

  testWidgets('login memvalidasi isian dan menampilkan kesalahan server', (t) async {
    await open(t, null);
    expect(find.byType(LoginPage), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await settle(t);
    expect(find.text('Wajib diisi'), findsNWidgets(2));
    final f = find.byType(TextFormField);
    await t.enterText(f.at(0), 'https://absen.sekolah.id');
    await t.enterText(f.at(1), 'sd-001');
    await t.enterText(f.at(2), 'salah');
    await t.tap(find.widgetWithText(FilledButton, 'Masuk'));
    await settle(t);
    expect(find.text('ID atau kata sandi salah'), findsOneWidget);
  });

  testWidgets('daftar akun: kode sekolah, data diri, lalu rekam wajah', (t) async {
    t.view.physicalSize = const Size(400, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final api = RegisterApi()..server = 'https://absen.sekolah.id';
    await t.pumpWidget(ProviderScope(overrides: [apiProvider.overrideWithValue(api)], child: const SmartSchoolApp()));
    await settle(t);
    await t.tap(find.text('Daftar akun karyawan'));
    await settle(t);
    await t.enterText(find.byType(TextFormField), 'SALAH');
    await t.tap(find.text('Lanjut'));
    await settle(t);
    expect(find.textContaining('Kode sekolah salah'), findsOneWidget);
    await t.enterText(find.byType(TextFormField), 'KODE2345');
    await t.tap(find.text('Lanjut'));
    await settle(t);
    expect(find.text('SD Uji'), findsOneWidget);
    for (final f in {'Nama lengkap': 'Guru Baru', 'ID karyawan atau NIP': 'SD-900', 'Nomor telepon': '081234567890', 'Buat kata sandi': 'kata-sandi-uji', 'Ulangi kata sandi': 'kata-sandi-uji'}.entries) {
      await t.enterText(find.widgetWithText(TextFormField, f.key), f.value);
    }
    await t.tap(find.widgetWithText(DropdownButtonFormField<String>, 'Jabatan'));
    await settle(t);
    await t.tap(find.text('Guru').last);
    await settle(t);
    await t.tap(find.text('Lanjut rekam wajah'));
    await settle(t);
    expect(api.body?['employeeNo'], 'SD-900');
    expect(api.body?['positionId'], 'p1');
    expect(find.text('Persetujuan data wajah'), findsOneWidget);
  });

  testWidgets('kata sandi awal wajib diganti', (t) async {
    await open(t, user('EMPLOYEE', change: true));
    expect(find.byType(ChangePasswordPage), findsOneWidget);
  });

  testWidgets('beranda karyawan: tombol absen dan pilihan metode', (t) async {
    await open(t, user('EMPLOYEE'));
    expect(find.byType(HomePage), findsOneWidget);
    expect(find.text('Halo, Siti'), findsOneWidget);
    await t.tap(find.text('Absen Masuk'));
    await settle(t);
    expect(find.text('Lokasi GPS'), findsOneWidget);
    expect(find.text('Pindai QR Code'), findsOneWidget);
    expect(find.byType(AttendPage), findsNothing);
    for (final tab in ['Riwayat', 'Pengajuan', 'Profil']) {
      await t.tapAt(const Offset(200, 40));
      await settle(t);
      await t.tap(find.descendant(of: find.byType(PencilNav), matching: find.text(tab)));
      await settle(t);
      expect(t.takeException(), isNull);
    }
  });

  testWidgets('admin: menu mengikuti hak akses, dashboard dan filter monitoring', (t) async {
    await open(t, user('ADMIN'), size: const Size(1300, 900));
    expect(find.byType(DashboardPage), findsOneWidget);
    expect(find.text('Penggajian'), findsNothing);
    expect(find.text('Guru Satu'), findsOneWidget);
    await t.tap(find.text('Monitoring'));
    await settle(t);
    expect(find.text('Staff Dua'), findsOneWidget);
    await t.tap(find.widgetWithText(FilterChip, 'Terlambat'));
    await settle(t);
    expect(find.text('Staff Dua'), findsNothing);
    expect(find.text('Guru Satu'), findsOneWidget);
  });

  testWidgets('admin di layar ponsel memakai laci menu', (t) async {
    await open(t, user('ADMIN'));
    expect(find.byType(AdminShell), findsOneWidget);
    expect(t.takeException(), isNull);
    await t.tap(find.byTooltip('Open navigation menu').evaluate().isNotEmpty ? find.byTooltip('Open navigation menu') : find.byIcon(Icons.menu));
    await settle(t);
    expect(find.text('Data karyawan'), findsOneWidget);
  });

  testWidgets('layar sempit dengan huruf besar, siang dan malam, tidak meluap', (t) async {
    t.view.physicalSize = const Size(360, 740);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    for (final hour in [6, 12, 17, 22]) {
      await t.pumpWidget(MaterialApp(theme: buildTheme(), home: MediaQuery(data: const MediaQueryData(size: Size(360, 740), textScaler: TextScaler.linear(1.3)), child: Scaffold(body: ListView(children: [
        SchoolScene(time: DateTime(2026, 12, 7, hour, 20)),
        const TimeCard(title: 'Senin', checkIn: '07:05', checkOut: '14:02', status: 'LATE'),
        PushButton(label: 'Absen Masuk', icon: Icons.login, onPressed: () {}),
        const StepPath(2),
      ])))));
      await t.pump(const Duration(seconds: 1));
      expect(t.takeException(), isNull);
    }
    expect(find.text('TERLAMBAT'), findsOneWidget);
  });

  testWidgets('tanpa animasi: cap langsung di posisi akhir dan tidak ada gerakan berjalan', (t) async {
    await t.pumpWidget(MaterialApp(theme: buildTheme(), home: MediaQuery(data: const MediaQueryData(disableAnimations: true), child: Scaffold(body: Column(children: [
      SchoolScene(time: DateTime(2026, 12, 7, 8)),
      StampDrop(builder: (_, stamped) => stamped(StampMark.of('PRESENT'))),
    ])))));
    await t.pumpAndSettle();
    expect(find.text('HADIR'), findsOneWidget);
  });

  testWidgets('kalender rekap', (t) async {
    await t.pumpWidget(MaterialApp(theme: buildTheme(), home: Scaffold(body: SingleChildScrollView(child: RecapView(recap)))));
    expect(find.text('50% hadir'), findsOneWidget);
    expect(find.text('31'), findsOneWidget);
    expect(t.takeException(), isNull);
  });
}
