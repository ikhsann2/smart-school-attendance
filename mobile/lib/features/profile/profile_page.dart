import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/format.dart';
import '../../providers/providers.dart';
import '../../services/files.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).valueOrNull, e = me?.employee;
    if (me == null || e == null) return const EmptyState('Akun ini belum terhubung ke data karyawan.');
    final rows = [('ID karyawan', e['employeeNo']), ('Sekolah', '${me.school?['level']} ${me.school?['name']}'), ('Jabatan', e['position']), ('Kelas', e['className']), ('Telepon', e['phone']), ('Email', e['email'])];
    return ListView(padding: const EdgeInsets.all(18), children: [
      Text(e['fullName'] as String, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
      const Gap(14),
      Panel(child: Column(children: [
        for (final r in rows) if (r.$2 != null) Padding(padding: const EdgeInsets.symmetric(vertical: 7), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: 110, child: Text(r.$1, style: const TextStyle(color: AppColors.muted))), Expanded(child: Text('${r.$2}', style: const TextStyle(fontWeight: FontWeight.w600)))])),
      ])),
      const Gap(),
      Panel(
        title: 'Slip gaji',
        child: Fetch('/payroll/mine', lines: 1, builder: (_, d) {
          final l = asList(d);
          if (l.isEmpty) return const Text('Belum ada slip gaji yang disetujui.');
          return Column(children: [
            for (final p in l)
              ListTile(
                contentPadding: EdgeInsets.zero, title: Text('${bulan[(p['month'] as int) - 1]} ${p['year']}'), subtitle: Text('${rupiah(p['net'] as num)}, ${payrollLabel[p['status']]}'),
                trailing: IconButton(tooltip: 'Unduh slip', icon: const Icon(Icons.download), onPressed: () => saveFile(context, ref, '/payroll/${p['id']}/slip', 'slip-${p['year']}-${p['month']}.pdf', mimePdf)),
              ),
          ]);
        }),
      ),
      const Gap(),
      Panel(padding: EdgeInsets.zero, child: Column(children: [
        ListTile(leading: const Icon(Icons.lock_outline), title: const Text('Ganti kata sandi'), onTap: () => context.push('/password')),
        if (e['faceStatus'] == null || e['faceStatus'] == 'REJECTED') ListTile(leading: const Icon(Icons.face), title: const Text('Daftar wajah'), onTap: () => context.go('/enroll'))
        else ListTile(
          leading: const Icon(Icons.delete_outline), title: const Text('Hapus data wajah saya'), subtitle: Text(e['faceStatus'] == 'APPROVED' ? 'Wajah terdaftar' : 'Menunggu verifikasi'),
          onTap: () async {
            if (!await confirm(context, 'Hapus data wajah?', 'Data wajah dihapus permanen. Anda tidak bisa absen lewat aplikasi sampai mendaftar lagi.', 'Hapus', danger: true) || !context.mounted) return;
            if (await run(context, ref, () => ref.read(apiProvider).delete('/faces/me'), ok: 'Data wajah dihapus')) await ref.read(sessionProvider.notifier).reload();
          },
        ),
        ListTile(leading: const Icon(Icons.logout), title: const Text('Keluar'), onTap: () => ref.read(sessionProvider.notifier).logout()),
      ])),
    ]);
  }
}
