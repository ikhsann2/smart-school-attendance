import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import 'admin_shell.dart';

class ReportPage extends ConsumerStatefulWidget {
  const ReportPage({super.key});
  @override
  ConsumerState<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends ConsumerState<ReportPage> {
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);
  @override
  Widget build(BuildContext context) {
    final q = 'year=${_m.year}&month=${_m.month}';
    return AdminPage(actions: [MonthPicker(value: _m, onChanged: (v) => setState(() => _m = v))], children: [
      Fetch(withSchool(ref, '/ai/report?$q'), builder: (_, d) {
        final r = asJson(d);
        return Panel(title: 'Ringkasan ${r['period']}', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [for (final p in r['paragraphs'] as List) Padding(padding: const EdgeInsets.only(bottom: 10), child: SelectableText('$p', style: const TextStyle(height: 1.5))), Text('Sumber: ${r['source']}', style: const TextStyle(fontSize: 12.5, color: AppColors.muted))]));
      }),
      const Gap(14),
      Fetch(withSchool(ref, '/ai/anomalies?$q'), builder: (_, d) {
        final r = asJson(d), l = asList(r['items']);
        return Panel(title: 'Pola yang perlu diperhatikan', child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r['note'] as String, style: const TextStyle(color: AppColors.muted)), if (l.isEmpty) const Padding(padding: EdgeInsets.only(top: 12), child: Text('Tidak ada pola yang menonjol bulan ini.')),
          for (final a in l) ListTile(contentPadding: EdgeInsets.zero, title: Text('${a['fullName']} (${a['employeeNo']})'), subtitle: Text((a['reasons'] as List).join('\n')), trailing: Pill(a['level'] == 'TINGGI' ? 'Tinggi' : 'Sedang', a['level'] == 'TINGGI' ? AppColors.danger : AppColors.warning)),
        ]));
      }),
    ]);
  }
}

class AssistantPage extends ConsumerStatefulWidget {
  const AssistantPage({super.key});
  @override
  ConsumerState<AssistantPage> createState() => _AssistantPageState();
}

class _AssistantPageState extends ConsumerState<AssistantPage> {
  static const _examples = ['Berapa guru SD yang terlambat bulan ini?', 'Siapa karyawan yang paling sering tidak hadir?', 'Siapa yang belum absen pulang hari ini?', 'Berapa total gaji seluruh staff bulan ini?', 'Tampilkan rekap absensi guru TK bulan Desember'];
  final _input = TextEditingController(), _chat = <(String, Json?)>[];
  bool _busy = false;
  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  Future<void> _ask(String q) async {
    if (q.trim().length < 3 || _busy) return;
    _input.clear();
    setState(() => _busy = true);
    try {
      final s = ref.read(schoolFilterProvider), r = asJson(await ref.read(apiProvider).post('/ai/ask', {'question': q.trim(), if (s != null) 'schoolId': s}));
      if (mounted) setState(() => _chat.insert(0, (q, r)));
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(
          child: ListView(reverse: _chat.isNotEmpty, padding: const EdgeInsets.all(18), children: [
            if (_chat.isEmpty) ...[
              const Text('Tanyakan data absensi atau gaji', style: TextStyle(fontSize: 21, fontWeight: FontWeight.w800)), const Gap(6),
              const Text('Jawaban dihitung langsung dari database sesuai hak akses Anda. Asisten tidak bisa mengubah data.', style: TextStyle(color: AppColors.muted)), const Gap(16),
              Wrap(spacing: 8, runSpacing: 8, children: [for (final e in _examples) ActionChip(label: Text(e), onPressed: () => _ask(e))]),
            ],
            for (final (q, r) in _chat)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Align(alignment: Alignment.centerRight, child: Container(padding: const EdgeInsets.all(12), decoration: BoxDecoration(color: AppColors.sky, borderRadius: BorderRadius.circular(14)), child: Text(q))), const Gap(8),
                  Panel(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    SelectableText(r!['answer'] as String, style: const TextStyle(fontSize: 16, height: 1.4)),
                    for (final x in asList(r['rows'])) Padding(padding: const EdgeInsets.only(top: 6), child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Text(x['label'] as String)), const Gap(), Flexible(child: Text(x['value'] as String, textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600)))])),
                    if ((r['source'] as String).isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text('Sumber: ${r['source']}', style: const TextStyle(fontSize: 12.5, color: AppColors.muted))),
                  ])),
                ]),
              ),
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 14),
            child: TextField(controller: _input, maxLength: 300, onSubmitted: _ask, textInputAction: TextInputAction.send, decoration: InputDecoration(counterText: '', labelText: 'Tulis pertanyaan', suffixIcon: _busy ? const Padding(padding: EdgeInsets.all(12), child: SizedBox.square(dimension: 20, child: CircularProgressIndicator(strokeWidth: 2))) : IconButton(tooltip: 'Kirim', icon: const Icon(Icons.send), onPressed: () => _ask(_input.text)))),
          ),
        ),
      ]);
}
