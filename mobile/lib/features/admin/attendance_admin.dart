import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import 'admin_shell.dart';

const flagLabel = {'MOCK_LOCATION': 'Indikasi lokasi palsu', 'REPEATED_ATTEMPTS': 'Banyak percobaan gagal', 'UNUSUAL_CHECKOUT': 'Pulang jauh setelah jadwal', 'CORRECTED': 'Hasil koreksi'};

class ReviewPage extends ConsumerWidget {
  const ReviewPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.read(apiProvider);
    return AdminPage(children: [
      const Text('Tanda di bawah adalah indikasi, bukan bukti. Periksa dulu sebelum memutuskan.', style: TextStyle(color: AppColors.muted)),
      const Gap(),
      Fetch(withSchool(ref, '/attendance/reviews'), builder: (_, d) {
        final l = asList(d);
        if (l.isEmpty) return const EmptyState('Tidak ada absensi yang perlu diperiksa.', icon: Icons.task_alt);
        return Column(children: [
          for (final r in l)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('${r['fullName']} (${r['employeeNo']})', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                Text('${tanggalIso(r['date'] as String)}, masuk ${r['checkIn'] ?? '--:--'}, pulang ${r['checkOut'] ?? '--:--'}, jadwal pulang ${r['scheduledEnd'] ?? '--:--'}'),
                const Gap(8),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final f in r['flags'] as List) Pill(flagLabel[f] ?? '$f', AppColors.warning), if ((r['extraMin'] as int) >= 30) Pill('${durasi(r['extraMin'] as int)} setelah jadwal', AppColors.primary)]),
                const Gap(10),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (r['review'] == 'NEEDS_REVIEW') ...[
                    FilledButton(onPressed: () => run(context, ref, () => api.post('/attendance/records/${r['id']}/review', {'approve': true}), ok: 'Absensi diterima'), child: const Text('Terima')),
                    OutlinedButton(onPressed: () async {
                      final note = await askText(context, 'Tolak absensi', 'Alasan', required: true, action: 'Tolak');
                      if (note != null && context.mounted) await run(context, ref, () => api.post('/attendance/records/${r['id']}/review', {'approve': false, 'note': note}), ok: 'Absensi ditolak');
                    }, child: const Text('Tolak')),
                  ],
                  if ((r['extraMin'] as int) >= 30)
                    OutlinedButton(onPressed: () async {
                      final v = await askText(context, 'Setujui lembur', 'Menit lembur (maksimal ${r['extraMin']})', required: true, type: TextInputType.number, action: 'Setujui');
                      final n = int.tryParse(v ?? '');
                      if (v == null || !context.mounted) return;
                      if (n == null) return toast(context, 'Isi dengan angka', error: true);
                      await run(context, ref, () => api.post('/attendance/records/${r['id']}/overtime', {'minutes': n}), ok: 'Lembur disetujui');
                    }, child: const Text('Setujui lembur')),
                ]),
              ])),
            ),
        ]);
      }),
    ]);
  }
}

class CorrectionsPage extends ConsumerWidget {
  const CorrectionsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    Future<void> decide(Json c, String status) async {
      final note = await askText(context, status == 'APPROVED' ? 'Setujui koreksi' : 'Tolak koreksi', 'Catatan', required: status != 'APPROVED', action: status == 'APPROVED' ? 'Setujui' : 'Tolak');
      if (note == null || !context.mounted) return;
      await run(context, ref, () => ref.read(apiProvider).post('/attendance/corrections/${c['id']}/decide', {'status': status, if (note.isNotEmpty) 'note': note}), ok: 'Keputusan disimpan');
    }

    return AdminPage(children: [
      Fetch(withSchool(ref, '/attendance/corrections'), builder: (_, d) {
        final l = asList(d);
        if (l.isEmpty) return const EmptyState('Belum ada koreksi absensi.', icon: Icons.task_alt);
        return Column(children: [
          for (final c in l)
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [Expanded(child: Text('${c['employee'] == null ? '' : asJson(c['employee'])['fullName']}', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))), Pill.request(c['status'] as String)]),
                Text('${tanggalIso(c['date'] as String)}, masuk ${c['checkIn'] ?? 'tetap'}, pulang ${c['checkOut'] ?? 'tetap'}'), Text(c['reason'] as String, style: const TextStyle(color: AppColors.muted)),
                if (c['status'] == 'PENDING') ...[const Gap(10), Wrap(spacing: 8, children: [FilledButton(onPressed: () => decide(c, 'APPROVED'), child: const Text('Setujui')), OutlinedButton(onPressed: () => decide(c, 'REJECTED'), child: const Text('Tolak'))])],
              ])),
            ),
        ]);
      }),
    ]);
  }
}
