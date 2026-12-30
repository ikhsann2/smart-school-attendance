import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import 'admin_shell.dart';

class SettingsPage extends ConsumerWidget {
  const SettingsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).valueOrNull!, school = activeSchool(ref), api = ref.read(apiProvider);
    return AdminPage(children: [
      Panel(title: 'Keamanan akun', child: Column(children: [
        ListTile(contentPadding: EdgeInsets.zero, leading: const Icon(Icons.lock_outline), title: const Text('Ganti kata sandi'), onTap: () => context.push('/password')),
        ListTile(
          contentPadding: EdgeInsets.zero, leading: const Icon(Icons.phonelink_lock_outlined), title: const Text('Verifikasi dua langkah'),
          subtitle: Text(me.mfaEnabled ? 'Aktif' : 'Sangat disarankan untuk akun admin'),
          trailing: me.mfaEnabled ? const Icon(Icons.verified, color: AppColors.success) : FilledButton(onPressed: () async {
            Json? r;
            if (await run(context, ref, () async => r = asJson(await api.post('/auth/mfa/setup'))) && context.mounted) await showForm<void>(context, 'Aktifkan verifikasi dua langkah', _Mfa(r!));
          }, child: const Text('Aktifkan')),
        ),
      ])),
      const Gap(14),
      if (me.can('policy.manage') && school != null)
        Panel(title: 'Kebijakan bukti pengajuan', child: Fetch('/reference', lines: 2, builder: (_, d) {
          final s = asList(asJson(d)['schools']).firstWhere((x) => x['id'] == school);
          Widget sw(String k, String t) => SwitchListTile(contentPadding: EdgeInsets.zero, title: Text(t), value: s[k] == true, onChanged: (v) => run(context, ref, () => api.patch('/schools/$school/policy', {k: v}), ok: 'Kebijakan disimpan'));
          return Column(children: [sw('requireProofSick', 'Wajib lampiran untuk sakit'), sw('requireProofLeave', 'Wajib lampiran untuk izin')]);
        })),
      if (me.can('permission.manage')) ...[const Gap(14), const Panel(title: 'Hak akses peran', child: _Permissions())],
    ]);
  }
}

class _Mfa extends ConsumerStatefulWidget {
  const _Mfa(this.data);
  final Json data;
  @override
  ConsumerState<_Mfa> createState() => _MfaState();
}

class _MfaState extends ConsumerState<_Mfa> {
  final _code = TextEditingController();
  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text('Pindai dengan aplikasi autentikator, lalu masukkan kode 6 angka yang muncul.'), const Gap(),
        Center(child: QrImageView(data: widget.data['uri'] as String, size: 200)), SelectableText('Kode manual: ${widget.data['secret']}', textAlign: TextAlign.center), const Gap(),
        TextField(controller: _code, keyboardType: TextInputType.number, maxLength: 6, decoration: const InputDecoration(labelText: 'Kode 6 angka')),
        BusyButton(label: 'Aktifkan', onPressed: () async {
          if (!await run(context, ref, () => ref.read(apiProvider).post('/auth/mfa/enable', {'code': _code.text.trim()}), ok: 'Verifikasi dua langkah aktif')) return;
          await ref.read(sessionProvider.notifier).reload();
          if (context.mounted) Navigator.pop(context);
        }),
      ]);
}

const _permLabel = {
  'policy.manage': 'Atur lokasi, metode, kebijakan', 'employee.view': 'Lihat karyawan', 'employee.manage': 'Kelola karyawan', 'schedule.manage': 'Atur jadwal', 'attendance.view': 'Lihat absensi', 'attendance.review': 'Periksa dan koreksi absensi',
  'qr.issue': 'Tampilkan QR Code', 'leave.decide': 'Putuskan izin dan sakit', 'report.view': 'Lihat rekap', 'payroll.view': 'Lihat gaji', 'payroll.manage': 'Kelola gaji', 'payroll.approve': 'Setujui gaji', 'ai.use': 'Pakai asisten dan analisis', 'audit.view': 'Lihat audit log',
};

class _Permissions extends ConsumerWidget {
  const _Permissions();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Fetch('/role-permissions', builder: (_, d) {
        final all = asList(d);
        Set<String> of(String role) => {for (final x in all) if (x['role'] == role) x['permission'] as String};
        final a = of('ADMIN'), p = of('PRINCIPAL');
        Widget box(String role, Set<String> set, String k) => SizedBox(width: 72, child: Checkbox(semanticLabel: '${_permLabel[k]} untuk $role', value: set.contains(k), onChanged: (v) => run(context, ref, () => ref.read(apiProvider).put('/role-permissions/$role', {'permissions': (v == true ? {...set, k} : set.difference({k})).toList()}))));
        return Column(children: [
          const Row(children: [Expanded(child: SizedBox.shrink()), SizedBox(width: 72, child: Text('Admin', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700))), SizedBox(width: 72, child: Text('Kepsek', textAlign: TextAlign.center, style: TextStyle(fontWeight: FontWeight.w700)))]),
          for (final k in _permLabel.keys) Row(children: [Expanded(child: Text(_permLabel[k]!)), box('ADMIN', a, k), box('PRINCIPAL', p, k)]),
        ]);
      });
}
