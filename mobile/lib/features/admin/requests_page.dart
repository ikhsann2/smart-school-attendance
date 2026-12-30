import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../providers/providers.dart';
import '../../services/files.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import 'admin_shell.dart';

class RequestsPage extends ConsumerStatefulWidget {
  const RequestsPage({super.key, required this.type});
  final String type;
  @override
  ConsumerState<RequestsPage> createState() => _RequestsPageState();
}

class _RequestsPageState extends ConsumerState<RequestsPage> {
  String? _status = 'PENDING';

  Future<void> _decide(Json r, String status, String title) async {
    final note = await askText(context, title, 'Catatan untuk karyawan', required: status != 'APPROVED', action: 'Kirim');
    if (note == null || !mounted) return;
    await run(context, ref, () => ref.read(apiProvider).post('/leaves/${r['id']}/decide', {'status': status, if (note.isNotEmpty) 'note': note}), ok: 'Keputusan dikirim');
  }

  Future<void> _open(Json r) async {
    final mime = asJson(r['document'])['mime'] as String, path = '/leaves/${r['id']}/document';
    if (mime == mimePdf) return saveFile(context, ref, path, 'lampiran.pdf', mimePdf);
    try {
      final b = await ref.read(apiProvider).download(path);
      if (mounted) await showDialog<void>(context: context, builder: (c) => Dialog(child: Column(mainAxisSize: MainAxisSize.min, children: [Flexible(child: InteractiveViewer(child: Image.memory(b))), TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup'))])));
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) => AdminPage(children: [
        Wrap(spacing: 6, children: [for (final s in requestLabel.entries) ChoiceChip(label: Text(s.value), selected: _status == s.key, onSelected: (_) => setState(() => _status = s.key))]),
        const Gap(14),
        Fetch(withSchool(ref, '/leaves?type=${widget.type}&status=$_status'), builder: (_, d) {
          final l = asList(d);
          if (l.isEmpty) return const EmptyState('Tidak ada pengajuan di sini.', icon: Icons.task_alt);
          return Column(children: [
            for (final (i, r) in l.indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Appear(index: i, child: Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [Expanded(child: Text(asJson(r['employee'])['fullName'] as String, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))), Pill.request(r['status'] as String)]),
                  Text(r['startDate'] == r['endDate'] ? '${tanggalIso(r['startDate'] as String)}${r['startTime'] != null ? ', ${r['startTime']} - ${r['endTime']}' : ''}' : '${tanggalIso(r['startDate'] as String)} s.d. ${tanggalIso(r['endDate'] as String)}'),
                  const Gap(4), Text(r['reason'] as String), if (r['note'] != null) Text(r['note'] as String, style: const TextStyle(color: AppColors.muted)),
                  if (r['decisionNote'] != null) Text('Catatan: ${r['decisionNote']}', style: const TextStyle(color: AppColors.muted)),
                  const Gap(10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    if (r['document'] != null) OutlinedButton.icon(onPressed: () => _open(r), icon: const Icon(Icons.attachment), label: const Text('Lihat bukti')),
                    if (r['status'] == 'PENDING') ...[
                      FilledButton(onPressed: () => _decide(r, 'APPROVED', 'Setujui pengajuan'), child: const Text('Setujui')),
                      OutlinedButton(onPressed: () => _decide(r, 'NEEDS_FIX', 'Minta perbaikan'), child: const Text('Minta perbaikan')),
                      OutlinedButton(onPressed: () => _decide(r, 'REJECTED', 'Tolak pengajuan'), child: const Text('Tolak')),
                    ],
                  ]),
                ]))),
              ),
          ]);
        }),
      ]);
}
