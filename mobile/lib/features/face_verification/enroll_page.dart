import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/stamp.dart';
import '../../widgets/ui.dart';
import 'face_capture.dart';

class EnrollPage extends ConsumerStatefulWidget {
  const EnrollPage({super.key});
  @override
  ConsumerState<EnrollPage> createState() => _EnrollPageState();
}

class _EnrollPageState extends ConsumerState<EnrollPage> {
  bool _agree = false, _camera = false;

  static const _points = [
    (Icons.flag_outlined, 'Tujuan', 'Wajah ini menjadi izin setiap kali Anda absen, lewat GPS maupun QR Code. Tidak dipakai untuk hal lain.'),
    (Icons.lock_outline, 'Yang disimpan', 'Kode angka hasil pengukuran wajah, dalam bentuk terenkripsi. Foto diproses lalu dibuang.'),
    (Icons.visibility_off_outlined, 'Akses', 'Admin hanya melihat status pendaftaran, bukan data wajah Anda.'),
    (Icons.delete_outline, 'Penghapusan', 'Anda dapat menghapusnya kapan saja lewat Profil. Data juga dihapus saat Anda berhenti bekerja.'),
  ];

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text('Daftar wajah'), leading: IconButton(tooltip: 'Nanti saja', icon: const Icon(Icons.close), onPressed: () => context.go('/home'))),
        body: _camera
            ? FaceCapture(
                steps: const ['FRONT', 'TURN_LEFT', 'TURN_RIGHT', 'SMILE'],
                onDone: (frames) async {
                  final ok = await run(context, ref, () => ref.read(apiProvider).upload('/faces/enroll', 'frames', frames, {'consent': 'true'}), ok: 'Wajah terkirim. Tunggu verifikasi admin');
                  if (!ok) return;
                  await ref.read(sessionProvider.notifier).reload();
                  if (context.mounted) context.go('/home');
                },
              )
            : ListView(padding: const EdgeInsets.all(20), children: [
                if (ref.watch(sessionProvider).valueOrNull?.employee?['approval'] == 'PENDING') const Padding(padding: EdgeInsets.only(bottom: 18), child: StepPath(3)),
                const Text('Persetujuan data wajah', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
                const Gap(6),
                const Text('Data wajah termasuk data pribadi yang dilindungi. Baca dulu sebelum melanjutkan.', style: TextStyle(color: AppColors.muted)),
                const Gap(16),
                for (final p in _points) ListTile(contentPadding: EdgeInsets.zero, leading: Icon(p.$1, color: AppColors.deep), title: Text(p.$2, style: const TextStyle(fontWeight: FontWeight.w700)), subtitle: Text(p.$3)),
                const Gap(8),
                CheckboxListTile(value: _agree, onChanged: (v) => setState(() => _agree = v ?? false), controlAffinity: ListTileControlAffinity.leading, contentPadding: EdgeInsets.zero, title: const Text('Saya setuju data wajah saya diproses untuk absensi.')),
                const Gap(12),
                FilledButton(onPressed: _agree ? () => setState(() => _camera = true) : null, child: const Text('Buka kamera')),
                const Gap(12),
                const Text('Tidak setuju? Hubungi admin untuk pencatatan absensi yang diawasi.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
              ]),
      );
}
