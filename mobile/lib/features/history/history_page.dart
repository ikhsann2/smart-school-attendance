import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../providers/providers.dart';
import '../../services/files.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import 'recap_view.dart';

class HistoryPage extends ConsumerStatefulWidget {
  const HistoryPage({super.key});
  @override
  ConsumerState<HistoryPage> createState() => _HistoryPageState();
}

class _HistoryPageState extends ConsumerState<HistoryPage> {
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);
  @override
  Widget build(BuildContext context) {
    final id = ref.watch(sessionProvider).valueOrNull?.employee?['id'];
    if (id == null) return const EmptyState('Belum ada data.');
    final q = 'year=${_m.year}&month=${_m.month}';
    return ListView(padding: const EdgeInsets.all(18), children: [
      Row(children: [const Expanded(child: Text('Riwayat', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800))), MonthPicker(value: _m, onChanged: (v) => setState(() => _m = v))]),
      const Gap(),
      Fetch('/reports/employees/$id?$q', builder: (_, d) => RecapView(asJson(d))),
      const Gap(),
      Fetch('/payroll/estimate?$q', lines: 1, builder: (_, d) => PayEstimate(asJson(d))),
      const Gap(),
      BusyButton(outlined: true, icon: Icons.download, label: 'Unduh PDF', onPressed: () => saveFile(context, ref, '/reports/employees/$id/export?$q&format=pdf', 'absensi-${_m.year}-${_m.month}.pdf', mimePdf)),
      const Gap(),
      OutlinedButton.icon(onPressed: () => showForm<void>(context, 'Ajukan koreksi absensi', const CorrectionForm()), icon: const Icon(Icons.edit_calendar_outlined), label: const Text('Ajukan koreksi')),
      const Gap(),
      Panel(
        title: 'Koreksi saya',
        child: Fetch('/attendance/corrections', lines: 1, builder: (_, d) {
          final l = asList(d);
          if (l.isEmpty) return const Text('Belum ada koreksi.');
          return Column(children: [for (final c in l.take(10)) ListTile(contentPadding: EdgeInsets.zero, title: Text(tanggalIso(c['date'] as String)), subtitle: Text('${c['reason']}${c['decisionNote'] != null ? '\nCatatan: ${c['decisionNote']}' : ''}'), trailing: Pill.request(c['status'] as String))]);
        }),
      ),
    ]);
  }
}

/// Gaji berjalan: jam kerja yang sudah tercatat dikali gaji per jam.
class PayEstimate extends StatelessWidget {
  const PayEstimate(this.d, {super.key});
  final Json d;
  @override
  Widget build(BuildContext context) {
    Widget line(String a, num b, [String sign = '']) => Padding(padding: const EdgeInsets.only(top: 6), child: Row(children: [Expanded(child: Text(a, style: const TextStyle(color: AppColors.muted))), Text('$sign${rupiah(b)}', style: const TextStyle(fontWeight: FontWeight.w600))]));
    return Panel(
      title: 'Perkiraan gaji bulan ini',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(rupiah(d['net'] as num), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
        line('${durasi(d['workedMin'] as num)} x ${rupiah(d['hourlyRate'] as num)}', d['base'] as num),
        if ((d['overtime'] as num) > 0) line('Lembur ${durasi(d['overtimeMin'] as num)}', d['overtime'] as num),
        if ((d['allowance'] as num) > 0) line('Tunjangan', d['allowance'] as num),
        if ((d['deduction'] as num) > 0) line('Potongan', d['deduction'] as num, '-'),
        const Gap(8),
        const Text('Jam dihitung setelah absen pulang. Angka akhir ada di slip gaji.', style: TextStyle(fontSize: 13, color: AppColors.muted)),
      ]),
    );
  }
}

class CorrectionForm extends ConsumerStatefulWidget {
  const CorrectionForm({super.key, this.employeeId});
  final String? employeeId;
  @override
  ConsumerState<CorrectionForm> createState() => _CorrectionFormState();
}

class _CorrectionFormState extends ConsumerState<CorrectionForm> {
  DateTime _date = DateTime.now();
  TimeOfDay? _in, _out;
  final _reason = TextEditingController();
  @override
  void dispose() {
    _reason.dispose();
    super.dispose();
  }

  String? _hm(TimeOfDay? t) => t == null ? null : '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
  Future<void> _pick(bool start) async {
    final t = await showTimePicker(context: context, initialTime: (start ? _in : _out) ?? TimeOfDay(hour: start ? 7 : 14, minute: 0));
    if (t != null) setState(() => start ? _in = t : _out = t);
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        OutlinedButton.icon(
          onPressed: () async {
            final d = await showDatePicker(context: context, initialDate: _date, firstDate: DateTime.now().subtract(const Duration(days: 45)), lastDate: DateTime.now());
            if (d != null) setState(() => _date = d);
          },
          icon: const Icon(Icons.event), label: Text(tanggal(_date)),
        ),
        const Gap(),
        Row(children: [
          Expanded(child: OutlinedButton(onPressed: () => _pick(true), child: Text('Masuk ${_hm(_in) ?? '--:--'}'))),
          const Gap(),
          Expanded(child: OutlinedButton(onPressed: () => _pick(false), child: Text('Pulang ${_hm(_out) ?? '--:--'}'))),
        ]),
        const Gap(),
        TextField(controller: _reason, maxLines: 3, minLines: 1, decoration: const InputDecoration(labelText: 'Alasan')),
        const Gap(16),
        BusyButton(
          label: 'Kirim',
          onPressed: () async {
            final ok = await run(context, ref, () => ref.read(apiProvider).post('/attendance/corrections', {
                  if (widget.employeeId != null) 'employeeId': widget.employeeId, 'date': ymd(_date), if (_in != null) 'checkIn': _hm(_in), if (_out != null) 'checkOut': _hm(_out), 'reason': _reason.text.trim(),
                }), ok: 'Koreksi dikirim');
            if (ok && context.mounted) Navigator.pop(context);
          },
        ),
      ]);
}
