import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../providers/providers.dart';
import '../../services/files.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import 'admin_shell.dart';

String _pendek(DateTime d) => '${d.day} ${bulan[d.month - 1]} ${d.year}';

/// Cari karyawan, pilih tanggal, lihat jam kerja dan gajinya, lalu unduh Excel.
class PayReportPage extends ConsumerStatefulWidget {
  const PayReportPage({super.key});
  @override
  ConsumerState<PayReportPage> createState() => _PayReportPageState();
}

class _PayReportPageState extends ConsumerState<PayReportPage> {
  late DateTime _from, _to;
  final _search = TextEditingController(), _rateText = TextEditingController();
  String _q = '';
  String? _level;
  int? _rate;
  Timer? _typing;

  @override
  void initState() {
    super.initState();
    _month(DateTime.now());
  }

  @override
  void dispose() {
    _typing?.cancel();
    _search.dispose();
    _rateText.dispose();
    super.dispose();
  }

  void _month(DateTime m) {
    _from = DateTime(m.year, m.month);
    _to = DateTime(m.year, m.month + 1, 0);
  }

  Future<void> _pick(bool start) async {
    final d = await showDatePicker(context: context, initialDate: start ? _from : _to, firstDate: DateTime(2020), lastDate: DateTime(DateTime.now().year, DateTime.now().month + 1, 0), helpText: start ? 'Dari tanggal' : 'Sampai tanggal');
    if (d == null || !mounted) return;
    setState(() {
      start ? _from = d : _to = d;
      if (_from.isAfter(_to)) start ? _to = d : _from = d;
    });
  }

  void _rateChanged(String v) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 600), () => setState(() => _rate = int.tryParse(v)));
  }

  @override
  Widget build(BuildContext context) {
    final base = 'from=${ymd(_from)}&to=${ymd(_to)}${_rate == null ? '' : '&rate=$_rate'}';
    return AdminPage(children: [
      TextField(
        controller: _search, onChanged: (v) => setState(() => _q = v.trim().toLowerCase()), textInputAction: TextInputAction.search,
        decoration: InputDecoration(
          labelText: 'Cari nama atau ID karyawan', prefixIcon: const Icon(Icons.search),
          suffixIcon: _q.isEmpty ? null : IconButton(tooltip: 'Hapus pencarian', icon: const Icon(Icons.close), onPressed: () => setState(() { _search.clear(); _q = ''; })),
        ),
      ),
      const Gap(10),
      Wrap(spacing: 6, runSpacing: 6, children: [for (final l in jenjang) FilterChip(label: Text(l), selected: _level == l, onSelected: (v) => setState(() => _level = v ? l : null))]),
      const Gap(),
      Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: [
        MonthPicker(value: _from, onChanged: (v) => setState(() => _month(v))),
        OutlinedButton.icon(onPressed: () => _pick(true), icon: const Icon(Icons.event), label: Text('Dari ${_pendek(_from)}')),
        OutlinedButton.icon(onPressed: () => _pick(false), icon: const Icon(Icons.event), label: Text('Sampai ${_pendek(_to)}')),
      ]),
      const Gap(),
      TextField(
        controller: _rateText, onChanged: _rateChanged, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
        decoration: const InputDecoration(labelText: 'Gaji per jam untuk rekap ini', prefixText: 'Rp ', helperText: 'Kosongkan untuk memakai tarif yang tersimpan di Penggajian.', helperMaxLines: 2),
      ),
      const Gap(18),
      Fetch('/reports/pay?$base', builder: (_, d) {
        final l = asList(d).where((r) => (_level == null || r['level'] == _level) && (_q.isEmpty || '${r['fullName']}'.toLowerCase().contains(_q) || '${r['employeeNo']}'.toLowerCase().contains(_q))).toList();
        if (l.isEmpty) return const EmptyState('Tidak ada karyawan yang cocok.', icon: Icons.person_search_outlined);
        if (l.length == 1) return _Person(l.first['employeeId'] as String, base, ymd(_from), ymd(_to), key: ValueKey(l.first['employeeId']));
        num sum(String k) => l.fold<num>(0, (a, r) => a + (r[k] as num));
        final filter = '${_q.isEmpty ? '' : '&q=${Uri.encodeQueryComponent(_q)}'}${_level == null ? '' : '&level=$_level'}';
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Panel(
            color: AppColors.light,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Total gaji ${l.length} karyawan', style: const TextStyle(color: AppColors.muted)),
              Text(rupiah(sum('net')), style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800)),
              Text('Total jam kerja ${durasi(sum('workedMin') + sum('overtimeMin'))}', style: const TextStyle(fontWeight: FontWeight.w600)),
              const Gap(12),
              BusyButton(icon: Icons.download, label: 'Unduh Excel', onPressed: () => saveFile(context, ref, '/reports/pay/export?$base$filter', 'rekap-gaji-karyawan-${ymd(_from)}-${ymd(_to)}.xlsx', mimeXlsx)),
            ]),
          ),
          const Gap(),
          Panel(padding: EdgeInsets.zero, child: Column(children: [
            for (final r in l) ...[
              ListTile(
                title: Text(r['fullName'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('${r['employeeNo']}, ${r['level']}\nHadir ${r['present']} dari ${r['workdays']} hari, ${durasi((r['workedMin'] as num) + (r['overtimeMin'] as num))}'), isThreeLine: true,
                trailing: Text(rupiah(r['net'] as num), style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w700, color: AppColors.text)),
                onTap: () => showForm<void>(context, 'Rekap karyawan', _Person(r['employeeId'] as String, base, ymd(_from), ymd(_to))),
              ),
              const Divider(),
            ],
          ])),
        ]);
      }),
    ]);
  }
}

/// Hasil satu karyawan: gaji, kehadiran, per bulan, dan rincian harian.
class _Person extends ConsumerWidget {
  const _Person(this.id, this.base, this.from, this.to, {super.key});
  final String id, base, from, to;

  Widget _line(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Row(children: [
          Expanded(child: Text(a, style: TextStyle(color: bold ? AppColors.text : AppColors.muted, fontWeight: bold ? FontWeight.w700 : null))),
          Text(b, style: const TextStyle(fontWeight: FontWeight.w700)),
        ]),
      );

  @override
  Widget build(BuildContext context, WidgetRef ref) => Fetch('/reports/pay?$base&employeeId=$id', builder: (_, d) {
        final l = asList(d);
        if (l.isEmpty) return const EmptyState('Data karyawan tidak ditemukan.');
        final r = l.first, over = r['overtimeMin'] as num, worked = r['workedMin'] as num, months = asList(r['months']), forgot = r['noCheckout'] as num? ?? 0;
        final facts = [('Hari kerja', r['workdays']), ('Hadir', r['present']), ('Terlambat', r['late']), ('Sakit', r['sick']), ('Izin', r['leave']), ('Tanpa ket.', r['absent'])];
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Panel(
            color: AppColors.light,
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r['fullName'] as String, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text('${r['employeeNo']}, ${r['level']}, ${r['position']}', style: const TextStyle(color: AppColors.muted)),
              Text(from == to ? tanggalIso(from) : '${_pendek(DateTime.parse(from))} s.d. ${_pendek(DateTime.parse(to))}', style: const TextStyle(color: AppColors.muted)),
              const Gap(14),
              const Text('Total gaji', style: TextStyle(color: AppColors.muted)),
              Text(rupiah(r['net'] as num), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
              _line('${durasi(worked)} x ${rupiah(r['hourlyRate'] as num)}', rupiah(r['base'] as num)),
              if (over > 0) _line('Lembur ${durasi(over)} x ${rupiah(r['overtimeRate'] as num)}', rupiah(r['overtime'] as num)),
              for (final x in asList(r['allowances'])) _line(x['label'] as String, rupiah(x['amount'] as num)),
              for (final x in asList(r['deductions'])) _line('Potongan: ${x['label']}', rupiah(-(x['amount'] as num))),
              _line('Total jam kerja', durasi(worked + over), bold: true),
              const Gap(16),
              Wrap(spacing: 22, runSpacing: 12, children: [
                for (final f in facts) SizedBox(width: 84, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text('${f.$2}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)), Text(f.$1, style: const TextStyle(fontSize: 12.5, color: AppColors.muted))])),
              ]),
              if (forgot > 0) ...[
                const Gap(14),
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [const Icon(Icons.warning_amber_rounded, color: AppColors.warning), const Gap(8), Expanded(child: Text('$forgot hari belum absen pulang, jadi jam kerjanya belum terhitung. Perbaiki di Koreksi absensi.'))]),
              ],
              const Gap(16),
              BusyButton(icon: Icons.download, label: 'Unduh Excel', onPressed: () => saveFile(context, ref, '/reports/pay/export?$base&employeeId=$id', 'rekap-gaji-${r['employeeNo']}-$from-$to.xlsx', mimeXlsx)),
            ]),
          ),
          if (months.length > 1) ...[
            const Gap(),
            Panel(title: 'Per bulan', child: Column(children: [for (final m in months) _line('${bulan[int.parse((m['month'] as String).substring(5)) - 1]} ${(m['month'] as String).substring(0, 4)}, ${m['present']} hari, ${durasi((m['workedMin'] as num) + (m['overtimeMin'] as num))}', rupiah(m['pay'] as num))])),
          ],
          const Gap(),
          Panel(
            title: 'Rincian harian',
            child: Column(children: [
              for (final x in asList(r['days']))
                if (x['status'] != 'OFF' && x['status'] != 'PENDING') ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Row(children: [
                      Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tanggalIso(x['date'] as String), style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (x['checkIn'] != null) Text('${x['checkIn']} - ${x['checkOut'] ?? 'belum pulang'}, ${durasi((x['workedMin'] as num) + (x['overtimeMin'] as num))}', style: const TextStyle(color: AppColors.muted)),
                      ])),
                      const Gap(8),
                      Pill.status(x['status'] as String),
                    ]),
                  ),
                  const Divider(),
                ],
            ]),
          ),
        ]);
      });
}
