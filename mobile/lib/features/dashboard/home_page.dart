import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/scene.dart';
import '../../widgets/stamp.dart';
import '../../widgets/ui.dart';
import '../leave/leave_page.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).valueOrNull, e = me?.employee;
    if (me == null || e == null) return const EmptyState('Akun ini belum terhubung ke data karyawan.');
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(fetchProvider);
        await ref.read(sessionProvider.notifier).reload().catchError((Object _) {});
      },
      child: ListView(padding: EdgeInsets.zero, children: [
        Fetch('/attendance/today', builder: (_, d) => _Today(asJson(d), name: e['fullName'] as String, place: '${e['position']}, ${me.school?['name'] ?? ''}')),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const LeaveButtons(),
            const Gap(26),
            const Text('Jadwal minggu ini', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
            const Gap(6),
            Fetch('/schedules/mine', builder: (_, d) => Column(children: [
                  for (final s in asList(d).take(7)) ...[
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 11),
                      child: Row(children: [
                        Expanded(child: Text(tanggalIso(s['date'] as String))),
                        Text(s['isWorkday'] == true ? '${s['startTime']} - ${s['endTime']}' : 'Libur', style: TextStyle(fontWeight: FontWeight.w700, color: s['isWorkday'] == true ? AppColors.text : AppColors.muted)),
                      ]),
                    ),
                    const Divider(),
                  ],
                ])),
          ]),
        ),
      ]),
    );
  }
}

class _Today extends StatelessWidget {
  const _Today(this.d, {required this.name, required this.place});
  final Json d;
  final String name, place;

  void _attend(BuildContext context, String type) {
    final mode = d['method'] as String;
    if (mode != 'EITHER') {
      context.go('/attend/$type/$mode');
      return;
    }
    showModalBottomSheet<void>(
      context: context,
      builder: (c) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Absen lewat mana?', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
            const Text('Setelah itu wajah Anda dicocokkan.', style: TextStyle(color: AppColors.muted)),
            const Gap(16),
            FilledButton.icon(onPressed: () { Navigator.pop(c); context.go('/attend/$type/GPS'); }, icon: const Icon(Icons.my_location), label: const Text('Lokasi GPS')),
            const Gap(10),
            OutlinedButton.icon(onPressed: () { Navigator.pop(c); context.go('/attend/$type/QR'); }, icon: const Icon(Icons.qr_code_scanner), label: const Text('Pindai QR Code')),
          ]),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final rec = d['record'] == null ? null : asJson(d['record']), sched = d['schedule'] == null ? null : asJson(d['schedule']);
    final hasIn = rec?['checkIn'] != null, hasOut = rec?['checkOut'] != null, face = d['faceStatus'] as String?;
    final server = DateTime.parse(d['serverTime'] as String).toLocal(), light = skyIsDark(server), on = light ? Colors.white : AppColors.text;
    final leave = d['leave'] == null || hasIn ? null : asJson(d['leave']);
    final Widget action;
    if (d['approval'] == 'PENDING' && face != null) {
      action = const _Note(Icons.hourglass_top, 'Pendaftaran terkirim. Anda bisa absen setelah admin menyetujui.');
    } else if (leave != null) {
      action = _Note(Icons.event_busy_outlined, leaveNote(leave, d['date'] as String));
    } else if (face == null || face == 'REJECTED') {
      action = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _Note(Icons.face, face == null ? 'Wajah Anda belum terdaftar. Tanpa itu, absen GPS maupun QR tidak bisa dipakai.' : 'Pendaftaran wajah ditolak. Silakan rekam ulang.'),
        const Gap(14),
        PushButton(label: 'Daftar wajah', icon: Icons.face, onPressed: () => context.go('/enroll')),
      ]);
    } else if (face == 'PENDING') {
      action = const _Note(Icons.hourglass_top, 'Pendaftaran wajah sedang diperiksa admin.');
    } else if (sched == null) {
      action = const _Note(Icons.weekend_outlined, 'Tidak ada jadwal kerja hari ini.');
    } else if (hasOut) {
      action = const _Note(Icons.task_alt, 'Absensi hari ini lengkap. Terima kasih.');
    } else {
      action = PushButton(label: hasIn ? 'Absen Pulang' : 'Absen Masuk', icon: hasIn ? Icons.logout : Icons.login, onPressed: () => _attend(context, hasIn ? 'CHECK_OUT' : 'CHECK_IN'));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      SchoolScene(
        time: server, height: 262 + MediaQuery.paddingOf(context).top,
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 10, 0),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Halo, ${name.split(' ').first}', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: on)),
                Text(place, style: TextStyle(color: on, fontWeight: FontWeight.w600)),
                const Gap(6),
                _Clock(server, on),
              ])),
              IconButton(tooltip: 'Notifikasi', color: on, onPressed: () => context.push('/notifications'), icon: const Icon(Icons.notifications_outlined)),
            ]),
          ),
        ),
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 0),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TimeCard(title: '${tanggal(server)}${sched == null ? '' : '\nJadwal ${sched['startTime']} - ${sched['endTime']}'}', checkIn: rec?['checkIn'] as String?, checkOut: rec?['checkOut'] as String?, status: rec?['status'] as String?),
          const Gap(20),
          action,
        ]),
      ),
    ]);
  }
}

/// Alasan absen ditutup karena sakit atau izin pada hari itu.
String leaveNote(Json l, String today) {
  final kind = l['type'] == 'SICK' ? 'sakit' : 'izin', end = l['endDate'] as String;
  if (l['status'] == 'PENDING') return 'Absen ditutup karena Anda mengajukan $kind untuk hari ini. Pengajuan sedang diperiksa admin.';
  return 'Absen ditutup karena Anda $kind ${end == today ? 'hari ini' : 'sampai ${tanggalIso(end)}'}.';
}

class _Note extends StatelessWidget {
  const _Note(this.icon, this.text);
  final IconData icon;
  final String text;
  @override
  Widget build(BuildContext context) => Row(children: [Icon(icon, color: AppColors.deep), const Gap(), Expanded(child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)))]);
}

/// Jam mengikuti waktu server, sehingga jam ponsel yang salah tidak membingungkan.
class _Clock extends StatefulWidget {
  const _Clock(this.server, this.color);
  final DateTime server;
  final Color color;
  @override
  State<_Clock> createState() => _ClockState();
}

class _ClockState extends State<_Clock> {
  late Duration _offset = widget.server.difference(DateTime.now());
  late final Timer _t;
  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 1), (_) => setState(() {}));
  }

  @override
  void didUpdateWidget(_Clock old) {
    super.didUpdateWidget(old);
    if (old.server != widget.server) _offset = widget.server.difference(DateTime.now());
  }

  @override
  void dispose() {
    _t.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final n = DateTime.now().add(_offset).toLocal();
    String two(int v) => v.toString().padLeft(2, '0');
    return Text('${two(n.hour)}:${two(n.minute)}', style: TextStyle(color: widget.color, fontSize: 46, height: 1.1, fontWeight: FontWeight.w800, fontFeatures: const [FontFeature.tabularFigures()]));
  }
}
