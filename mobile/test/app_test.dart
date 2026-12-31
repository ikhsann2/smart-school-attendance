import 'dart:typed_data';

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
import 'package:image/image.dart' as img;
import 'package:smart_school_attendance/features/face_verification/face_guide.dart';
import 'package:smart_school_attendance/features/history/recap_view.dart';
import 'package:smart_school_attendance/main.dart';
import 'package:smart_school_attendance/providers/providers.dart';
import 'package:smart_school_attendance/services/api.dart';
import 'package:smart_school_attendance/themes/app_theme.dart';
import 'package:smart_school_attendance/widgets/logo.dart';
import 'package:smart_school_attendance/widgets/scene.dart';
import 'package:smart_school_attendance/widgets/stamp.dart';

/// Server tiruan di memori; jawaban meniru bentuk API asli.
class FakeApi extends Api {
  FakeApi({this.me, this.record, this.leave});
  final Json? me, record, leave;
  final sent = <String>[];
  @override
  bool get hasSession => me != null;
  @override
  Future<bool> refresh() async => true;
  @override
  Future<Map<String, dynamic>> loadMe() async => asJson(await get('/auth/me'));
  @override
  Future<void> clear() async {}
  @override
  Future<bool> login(String username, String password, String? code) async => throw ApiException('ID atau kata sandi salah', 401);
  @override
  Future<void> setServer(String value) async => server = value;
  @override
  Future<Uint8List> download(String path) async { sent.add(path); return Uint8List(3); }
  @override
  Future<dynamic> put(String path, [Object body = const <String, dynamic>{}]) async { sent.add('$path $body'); return <String, dynamic>{}; }
  @override
  Future<dynamic> post(String path, [Object body = const <String, dynamic>{}]) async { sent.add(path); return <String, dynamic>{}; }
  @override
  Future<dynamic> get(String path) async => switch (path.split('?').first) {
        '/auth/me' => me,
        '/attendance/today' => {'date': '2026-12-07', 'serverTime': '2026-12-07T00:00:00.000Z', 'schedule': {'startTime': '07:00', 'endTime': '14:00'}, 'method': 'EITHER', 'faceStatus': 'APPROVED', 'record': record, 'leave': leave},
        '/schedules/mine' => [{'date': '2026-12-07', 'isWorkday': true, 'startTime': '07:00', 'endTime': '14:00'}],
        '/monitoring/today' => {'summary': {'total': 2, 'present': 1, 'late': 1, 'leave': 0, 'sick': 0, 'notYet': 1, 'off': 0, 'working': 1, 'pct': 50}, 'items': [{'employeeId': 'a', 'fullName': 'Guru Satu', 'employeeNo': 'SD-001', 'level': 'SD', 'position': 'Guru', 'kind': 'TEACHER', 'status': 'LATE', 'checkIn': '07:05', 'checkOut': null, 'method': 'GPS', 'distanceM': 12, 'review': 'NONE'}, {'employeeId': 'b', 'fullName': 'Staff Dua', 'employeeNo': 'SD-002', 'level': 'SD', 'position': 'Tata Usaha', 'kind': 'STAFF', 'status': 'PENDING', 'checkIn': null, 'checkOut': null, 'method': null, 'distanceM': null, 'review': 'NONE'}]},
        '/monitoring/trend' => {'daily': [for (var i = 10; i < 24; i++) {'date': '2026-12-$i', 'onTime': i - 10, 'late': 1}], 'levels': [{'level': 'SD', 'present': 9}]},
        '/reports/employees/a' => recap,
        '/reference' => {
            'levels': [for (final c in ['TK', 'SD', 'SMP', 'SMA', 'SMK']) {'id': 'l$c', 'code': c, 'name': 'Jenjang $c', 'employees': 2}], 'positions': [{'id': 'p1', 'name': 'Guru'}],
            'schools': [{'id': 's', 'name': 'Sekolah Uji', 'address': null, 'timezone': 'Asia/Jakarta', 'hourlyRate': 15000, 'registrationCode': null}],
          },
        '/reports/pay' => payRows(Uri.parse(path).queryParameters),
        '/payroll/estimate' => {'workedMin': 630, 'overtimeMin': 0, 'hourlyRate': 15000, 'base': 157500, 'overtime': 0, 'allowance': 0, 'deduction': 0, 'net': 157500},
        '/payroll' => {'totalNet': 157500, 'items': [{'id': 'g', 'status': 'DRAFT', 'base': 157500, 'overtime': 0, 'net': 157500, 'employee': {'fullName': 'Guru Satu', 'employeeNo': 'SD-0001'}, 'snapshot': {'attendance': {'workedMin': 630}, 'setting': {'hourlyRate': 15000}, 'allowances': [], 'deductions': []}}]},
        '/payroll/settings/a' => {'hourlyRate': null, 'schoolRate': 15000, 'components': []},
        _ => <dynamic>[],
      };
}

List<Json> payRows(Map<String, String> q) {
  final rate = int.parse(q['rate'] ?? '15000');
  Json row(String id, String no, String name, String level, int min) => {
        'employeeId': id, 'employeeNo': no, 'fullName': name, 'level': level, 'position': 'Guru', 'workdays': 20, 'present': 19, 'late': 1, 'sick': 1, 'leave': 0, 'absent': 0, 'noCheckout': 1, 'workedMin': min, 'overtimeMin': 0,
        'hourlyRate': rate, 'overtimeRate': rate, 'base': min * rate ~/ 60, 'overtime': 0, 'allowance': 0, 'deduction': 0, 'net': min * rate ~/ 60, 'allowances': <dynamic>[], 'deductions': <dynamic>[], 'months': [{'month': '2026-12', 'present': 19, 'workedMin': min, 'overtimeMin': 0, 'pay': 0}],
        if (q['employeeId'] != null) 'days': [{'date': '2026-12-01', 'status': 'PRESENT', 'checkIn': '06:55', 'checkOut': '14:00', 'workedMin': 420, 'overtimeMin': 0, 'lateMin': 0}, {'date': '2026-12-02', 'status': 'SICK', 'checkIn': null, 'checkOut': null, 'workedMin': 0, 'overtimeMin': 0, 'lateMin': 0}],
      };
  return [row('a', 'SD-0001', 'Guru Satu', 'SD', 7980), row('b', 'SMK-0002', 'Guru Dua', 'SMK', 600)].where((r) => q['employeeId'] == null || q['employeeId'] == r['employeeId']).toList();
}

final Json recap = {
      'workdays': 2, 'present': 1, 'late': 1, 'sick': 0, 'leave': 0, 'absent': 1, 'workedMin': 415, 'overtimeMin': 0, 'lateMin': 5, 'attendancePct': 50, 'previous': {'attendancePct': null, 'late': 0},
      'days': [for (var i = 1; i <= 31; i++) {'date': '2026-12-${'$i'.padLeft(2, '0')}', 'status': i == 1 ? 'LATE' : i == 2 ? 'ABSENT' : 'OFF', 'checkIn': i == 1 ? '07:05' : null, 'checkOut': null}],
};

Json user(String role, {bool change = false}) => {
      'id': 'u', 'username': 'x', 'role': role, 'mustChangePassword': change, 'mfaEnabled': false, 'permissions': role == 'ADMIN' ? ['attendance.view', 'ai.use', 'employee.view'] : <String>[],
      'school': {'id': 's', 'name': 'Sekolah Uji'},
      'employee': role == 'EMPLOYEE' ? {'id': 'a', 'employeeNo': 'SD-001', 'fullName': 'Siti Aminah', 'position': 'Guru', 'faceStatus': 'APPROVED'} : null,
    };

class RegisterApi extends FakeApi {
  Json? current;
  Map<String, dynamic>? body;
  @override
  bool get hasSession => current != null;
  @override
  Future<Map<String, dynamic>> registerInfo(String code) async => code == 'KODE2345' ? {'school': 'Sekolah Uji', 'levels': [{'id': 'l1', 'code': 'SD', 'name': 'Sekolah Dasar'}, {'id': 'l2', 'code': 'SMK', 'name': 'Sekolah Menengah Kejuruan'}], 'positions': [{'id': 'p1', 'name': 'Guru'}]} : throw ApiException('Kode sekolah salah atau pendaftaran sedang ditutup', 404);
  @override
  Future<String> register(Map<String, dynamic> b) async { body = b; current = user('EMPLOYEE')..['employee'] = {...asJson(user('EMPLOYEE')['employee']), 'faceStatus': null, 'approval': 'PENDING'}; return 'SD-0007'; }
  @override
  Future<dynamic> get(String path) async => path == '/auth/me' ? current : super.get(path);
}

Future<void> settle(WidgetTester t) async {
  for (var i = 0; i < 12; i++) {
    await t.pump(const Duration(milliseconds: 150));
  }
}

Future<FakeApi> open(WidgetTester t, Json? me, {Size size = const Size(400, 860), Json? record, Json? leave}) async {
  t.view.physicalSize = size;
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.reset);
  final api = FakeApi(me: me, record: record, leave: leave);
  await t.pumpWidget(ProviderScope(overrides: [apiProvider.overrideWithValue(api)], child: const NexaApp(splash: false)));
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
    await t.pumpWidget(ProviderScope(overrides: [apiProvider.overrideWithValue(api)], child: const NexaApp(splash: false)));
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
    expect(find.text('Sekolah Uji'), findsOneWidget);
    for (final f in {'Nama lengkap': 'Guru Baru', 'Nomor telepon': '081234567890', 'Buat kata sandi': 'kata-sandi-uji', 'Ulangi kata sandi': 'kata-sandi-uji'}.entries) {
      await t.enterText(find.widgetWithText(TextFormField, f.key), f.value);
    }
    await t.tap(find.text('Lanjut rekam wajah'));
    await settle(t);
    expect(find.text('Pilih jenjang'), findsOneWidget);
    await t.tap(find.widgetWithText(DropdownButtonFormField<String>, 'Jenjang'));
    await settle(t);
    await t.tap(find.text('SMK - Sekolah Menengah Kejuruan').last);
    await settle(t);
    await t.tap(find.widgetWithText(DropdownButtonFormField<String>, 'Jabatan'));
    await settle(t);
    await t.tap(find.text('Guru').last);
    await settle(t);
    await t.tap(find.text('Lanjut rekam wajah'));
    await settle(t);
    expect(api.body?.containsKey('employeeNo'), isFalse);
    expect(api.body?['levelId'], 'l2');
    expect(find.text('SD-0007'), findsOneWidget);
    await t.tap(find.text('Lanjut'));
    await settle(t);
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

  testWidgets('sakit dan izin tertutup setelah absen, terbuka sebelum absen', (t) async {
    OutlinedButton button(String s) => t.widget<OutlinedButton>(find.ancestor(of: find.text(s), matching: find.bySubtype<OutlinedButton>()));
    await open(t, user('EMPLOYEE'));
    expect(button('Sakit').onPressed, isNotNull);
    await t.pumpWidget(const SizedBox());
    await open(t, user('EMPLOYEE'), record: {'status': 'PRESENT', 'checkIn': '06:55', 'checkOut': null, 'review': 'NONE', 'lateMin': 0});
    expect(button('Sakit').onPressed, isNull);
    expect(button('Izin').onPressed, isNull);
    expect(find.text('Ditutup karena Anda sudah absen hari ini.'), findsOneWidget);
  });

  testWidgets('sakit atau izin hari ini menutup absen', (t) async {
    await open(t, user('EMPLOYEE'), leave: {'type': 'LEAVE', 'status': 'PENDING', 'endDate': '2026-12-07'});
    expect(find.text('Absen Masuk'), findsNothing);
    expect(find.textContaining('Absen ditutup karena Anda mengajukan izin'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    await open(t, user('EMPLOYEE'), leave: {'type': 'SICK', 'status': 'APPROVED', 'endDate': '2026-12-08'});
    expect(find.text('Absen Masuk'), findsNothing);
    expect(find.text('Absen ditutup karena Anda sakit sampai Selasa, 8 Desember 2026.'), findsOneWidget);
    // Sudah terlanjur absen masuk sebelum aturan ini ada: tetap bisa absen pulang.
    await t.pumpWidget(const SizedBox());
    await open(t, user('EMPLOYEE'), leave: {'type': 'LEAVE', 'status': 'PENDING', 'endDate': '2026-12-07'}, record: {'status': 'PRESENT', 'checkIn': '06:55', 'checkOut': null, 'review': 'NONE', 'lateMin': 0});
    expect(find.text('Absen Pulang'), findsOneWidget);
  });

  testWidgets('rekap gaji: cari, jenjang, tarif, dan unduh Excel', (t) async {
    final admin = user('ADMIN')..['permissions'] = ['attendance.view', 'report.view', 'payroll.view'];
    final api = await open(t, admin, size: const Size(1280, 1500));
    await t.tap(find.text('Rekap gaji karyawan'));
    await settle(t);
    expect(find.text('Rp 2.145.000'), findsOneWidget); // 143 jam x 15.000
    await t.tap(find.widgetWithText(FilterChip, 'SMK'));
    await settle(t);
    expect(find.text('Rp 150.000'), findsNWidgets(2)); // tersisa satu orang: rinciannya langsung tampil
    expect(find.text('Rincian harian'), findsOneWidget);
    await t.tap(find.widgetWithText(FilterChip, 'SMK'));
    await t.enterText(find.widgetWithText(TextField, 'Cari nama atau ID karyawan'), 'sd-0001');
    await settle(t);
    expect(find.text('133j 0m x Rp 15.000'), findsOneWidget);
    expect(find.textContaining('1 hari belum absen pulang'), findsOneWidget);
    expect(find.text('06:55 - 14:00, 7j 0m'), findsOneWidget);
    await t.enterText(find.widgetWithText(TextField, 'Gaji per jam untuk rekap ini'), '20000');
    await t.pump(const Duration(milliseconds: 700));
    await settle(t);
    expect(find.text('133j 0m x Rp 20.000'), findsOneWidget);
    await t.tap(find.text('Unduh Excel'));
    await settle(t);
    expect(api.sent.last, allOf(startsWith('/reports/pay/export?from='), endsWith('&rate=20000&employeeId=a')));
    await t.enterText(find.widgetWithText(TextField, 'Cari nama atau ID karyawan'), 'tidak ada');
    await settle(t);
    expect(find.text('Tidak ada karyawan yang cocok.'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  testWidgets('rekap gaji di layar ponsel tidak meluap', (t) async {
    await open(t, user('ADMIN')..['permissions'] = ['attendance.view', 'report.view', 'payroll.view'], size: const Size(360, 3000));
    await t.tap(find.byIcon(Icons.menu));
    await settle(t);
    await t.tap(find.text('Rekap gaji karyawan'));
    await settle(t);
    await t.tap(find.text('Guru Satu'));
    await settle(t);
    expect(find.text('Rincian harian'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('panduan wajah hanya memotret saat posisi pas', () {
    final g = FaceGuide();
    String? see(String step, LiveFace f, {double light = 120}) { g.check(step, [f], light); return g.check(step, [f], light); }
    expect(g.check('FRONT', const [], 120), contains('bingkai'));
    expect(see('FRONT', const LiveFace(yaw: 0), light: 20), contains('gelap'));
    expect(see('FRONT', const LiveFace(yaw: 0, size: .15)), 'Dekatkan ponsel');
    expect(see('FRONT', const LiveFace(yaw: 18)), contains('lurus'));
    expect(see('FRONT', const LiveFace(yaw: 0, smile: .9)), contains('netral'));
    g.next();
    expect(g.check('FRONT', const [LiveFace(yaw: 2)], 120), 'Tahan sebentar');
    expect(g.check('FRONT', const [LiveFace(yaw: 2)], 120), isNull);
    g.next();
    expect(see('TURN_LEFT', const LiveFace(yaw: 10)), contains('sedikit lagi'));
    g.next();
    expect(see('TURN_LEFT', const LiveFace(yaw: 28)), isNull);
    g.next();
    expect(see('TURN_RIGHT', const LiveFace(yaw: 28)), contains('sebaliknya'));
    expect(see('TURN_RIGHT', const LiveFace(yaw: -28)), isNull);
    expect(see('SMILE', const LiveFace(yaw: 0, smile: .2)), contains('Tersenyum'));
    expect(see('SMILE', const LiveFace(yaw: 0, smile: .95)), isNull);
  });

  test('potongan wajah tegak untuk semua arah sensor', () {
    // Gambar tegak 40x60 dengan kotak terang di kiri atas, lalu diputar seperti keluaran sensor.
    const upW = 40, upH = 60;
    for (final r in [0, 90, 180, 270]) {
      final w = r % 180 == 0 ? upW : upH, h = r % 180 == 0 ? upH : upW, b = Uint8List(w * h * 3 ~/ 2)..fillRange(w * h, w * h * 3 ~/ 2, 128);
      for (var y = 0; y < 20; y++) {
        for (var x = 0; x < 20; x++) {
          final (sx, sy) = switch (r) { 90 => (y, h - 1 - x), 180 => (w - 1 - x, h - 1 - y), 270 => (w - 1 - y, x), _ => (x, y) };
          b[sy * w + sx] = 240;
        }
      }
      final out = img.decodeJpg(cropFace((nv21: b, width: w, height: h, stride: w, rotation: r, left: 0, top: 0, size: 40)))!;
      expect((out.width, out.height), (40, 40));
      expect(out.getPixel(5, 5).r, greaterThan(200), reason: 'rotasi $r');
      expect(out.getPixel(35, 5).r, lessThan(60), reason: 'rotasi $r');
      expect(out.getPixel(5, 35).r, lessThan(60), reason: 'rotasi $r');
    }
  });

  testWidgets('animasi pembuka tampil dulu, lalu menghilang sendiri', (t) async {
    t.view.physicalSize = const Size(400, 860);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    await t.pumpWidget(ProviderScope(overrides: [apiProvider.overrideWithValue(FakeApi())], child: const NexaApp()));
    for (final ms in [300, 500, 500]) {
      await t.pump(Duration(milliseconds: ms));
      expect(find.byType(SplashOverlay), findsOneWidget);
    }
    await settle(t);
    expect(find.byType(SplashOverlay), findsNothing);
    expect(find.byType(LoginPage), findsOneWidget);
  });

  testWidgets('gaji per jam: karyawan melihat perkiraan, admin mengubah tarif', (t) async {
    await open(t, user('EMPLOYEE'), size: const Size(400, 1800));
    await t.tap(find.text('Riwayat'));
    await settle(t);
    expect(find.text('Rp 157.500'), findsNWidgets(2));
    expect(find.text('10j 30m x Rp 15.000'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    final api = await open(t, user('ADMIN')..['permissions'] = ['attendance.view', 'payroll.view', 'payroll.manage', 'school.manage'], size: const Size(1280, 1200));
    await t.tap(find.text('Penggajian'));
    await settle(t);
    expect(find.text('Rp 15.000'), findsOneWidget);
    await t.tap(find.text('Ubah'));
    await settle(t);
    await t.enterText(find.widgetWithText(TextFormField, 'Gaji per jam'), '20000');
    await t.pump();
    expect(find.textContaining('160 jam sebulan = Rp 3.200.000'), findsOneWidget);
    await t.tap(find.widgetWithText(FilledButton, 'Simpan'));
    await settle(t);
    expect(api.sent, contains('/payroll/rate {hourlyRate: 20000}'));
    await t.tap(find.text('Profil sekolah'));
    await settle(t);
    for (final c in ['TK', 'SD', 'SMP', 'SMA', 'SMK']) {
      expect(find.text(c), findsOneWidget);
    }
    expect(find.text('Tambah sekolah'), findsNothing);
    expect(t.takeException(), isNull);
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
