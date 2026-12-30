import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';

class HomePage extends ConsumerWidget {
  const HomePage({super.key, required this.onTab});
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).valueOrNull, e = me?.employee;
    if (me == null || e == null) return const EmptyState('Akun ini belum terhubung ke data karyawan.');
    final name = e['fullName'] as String;
    return RefreshIndicator(
      onRefresh: () async {
        ref.invalidate(fetchProvider);
        await ref.read(sessionProvider.notifier).reload().catchError((Object _) {});
      },
      child: ListView(padding: const EdgeInsets.all(18), children: [
        Row(children: [
          CircleAvatar(radius: 26, backgroundColor: AppColors.sky, child: Text(name.characters.first.toUpperCase(), style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.text))),
          const Gap(),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Halo, ${name.split(' ').first}', style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w800)),
            Text('${e['position']}, ${me.school?['name'] ?? ''}', style: const TextStyle(color: AppColors.muted)),
          ])),
          IconButton(tooltip: 'Notifikasi', onPressed: () => context.push('/notifications'), icon: const Icon(Icons.notifications_outlined)),
        ]),
        const Gap(18),
        Fetch('/attendance/today', builder: (_, d) => _Today(asJson(d))),
        const Gap(14),
        Row(children: [
          Expanded(child: _Shortcut(Icons.medical_services_outlined, 'Sakit', () => showLeaveFromHome(context, 'SICK'))),
          const Gap(10),
          Expanded(child: _Shortcut(Icons.event_note_outlined, 'Izin', () => showLeaveFromHome(context, 'LEAVE'))),
          const Gap(10),
          Expanded(child: _Shortcut(Icons.history, 'Riwayat', () => onTab(1))),
        ]),
        const Gap(14),
        Panel(
          title: 'Jadwal minggu ini',
          child: Fetch('/schedules/mine', builder: (_, d) => Column(children: [
                for (final s in asList(d).take(7))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Row(children: [
                      Expanded(child: Text(tanggalIso(s['date'] as String))),
                      Text(s['isWorkday'] == true ? '${s['startTime']} - ${s['endTime']}' : 'Libur', style: TextStyle(fontWeight: FontWeight.w600, color: s['isWorkday'] == true ? AppColors.text : AppColors.muted)),
                    ]),
                  ),
              ])),
        ),
      ]),
    );
  }

  void showLeaveFromHome(BuildContext context, String type) => onTab(2);
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(this.icon, this.label, this.onTap);
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.light,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(borderRadius: BorderRadius.circular(14), onTap: onTap, child: Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Column(children: [Icon(icon, color: AppColors.deep), const Gap(6), Text(label, style: const TextStyle(fontWeight: FontWeight.w600))]))),
      );
}

class _Today extends StatelessWidget {
  const _Today(this.d);
  final Json d;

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
            const Text('Pilih cara absen', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
            const Gap(14),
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
    final Widget action;
    if (d['approval'] == 'PENDING' && face != null) {
      action = const Row(children: [Icon(Icons.hourglass_top, color: Colors.white), Gap(), Expanded(child: Text('Pendaftaran terkirim. Anda bisa absen setelah admin menyetujui.', style: TextStyle(color: Colors.white)))]);
    } else if (face != 'APPROVED') {
      action = Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(face == 'PENDING' ? 'Pendaftaran wajah sedang diperiksa admin.' : face == 'REJECTED' ? 'Pendaftaran wajah ditolak. Silakan ulangi.' : 'Daftarkan wajah dulu untuk mulai absen.', style: const TextStyle(color: Colors.white)),
        if (face != 'PENDING') ...[const Gap(), FilledButton(style: _white, onPressed: () => context.go('/enroll'), child: const Text('Daftar wajah'))],
      ]);
    } else if (sched == null) {
      action = const Text('Tidak ada jadwal kerja hari ini.', style: TextStyle(color: Colors.white));
    } else if (hasOut) {
      action = const Text('Absensi hari ini sudah lengkap. Terima kasih.', style: TextStyle(color: Colors.white));
    } else {
      action = SizedBox(
        height: 64,
        child: FilledButton.icon(
          style: _white,
          onPressed: () => _attend(context, hasIn ? 'CHECK_OUT' : 'CHECK_IN'),
          icon: Icon(hasIn ? Icons.logout : Icons.login, size: 26),
          label: Text(hasIn ? 'Absen Pulang' : 'Absen Masuk', style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
        ),
      );
    }
    return Appear(
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(color: AppColors.deep, borderRadius: BorderRadius.circular(20)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _Clock(DateTime.parse(d['serverTime'] as String)),
          const Gap(4),
          Text(sched == null ? 'Hari libur' : 'Jadwal ${sched['startTime']} - ${sched['endTime']}', style: const TextStyle(color: AppColors.light)),
          const Gap(16),
          Row(children: [
            Expanded(child: _Time('Masuk', rec?['checkIn'] as String?)),
            Expanded(child: _Time('Pulang', rec?['checkOut'] as String?)),
            if (rec != null) Container(decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(99)), child: Pill.status(rec['status'] as String)),
          ]),
          const Gap(18),
          action,
        ]),
      ),
    );
  }

  static final _white = FilledButton.styleFrom(backgroundColor: Colors.white, foregroundColor: AppColors.deep, minimumSize: const Size.fromHeight(50));
}

class _Time extends StatelessWidget {
  const _Time(this.label, this.value);
  final String label;
  final String? value;
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: AppColors.light)),
        Text(value ?? '--:--', style: const TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w700)),
      ]);
}

/// Jam mengikuti waktu server, sehingga jam ponsel yang salah tidak membingungkan.
class _Clock extends StatefulWidget {
  const _Clock(this.server);
  final DateTime server;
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
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(tanggal(n), style: const TextStyle(color: AppColors.light)),
      Text('${two(n.hour)}:${two(n.minute)}:${two(n.second)}', style: const TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
    ]);
  }
}
