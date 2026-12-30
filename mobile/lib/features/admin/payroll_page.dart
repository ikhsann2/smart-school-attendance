import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../providers/providers.dart';
import '../../services/files.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import 'admin_shell.dart';

class PayrollPage extends ConsumerStatefulWidget {
  const PayrollPage({super.key});
  @override
  ConsumerState<PayrollPage> createState() => _PayrollPageState();
}

class _PayrollPageState extends ConsumerState<PayrollPage> {
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);

  Future<void> _set(List<Json> items, String to, String ask) async {
    if (!await confirm(context, ask, '${items.length} karyawan, total ${rupiah(items.fold<num>(0, (a, x) => a + (x['net'] as num)))}.', 'Lanjutkan') || !mounted) return;
    var done = 0;
    await run(context, ref, () async {
      for (final p in items) {
        await ref.read(apiProvider).post('/payroll/${p['id']}/status', {'status': to});
        done++;
      }
    });
    if (mounted && done > 0) toast(context, '$done dari ${items.length} payroll diperbarui', error: done < items.length);
    ref.invalidate(fetchProvider);
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).valueOrNull!, school = activeSchool(ref), q = 'year=${_m.year}&month=${_m.month}';
    if (school == null) return const NeedSchool();
    return AdminPage(
      actions: [
        MonthPicker(value: _m, onChanged: (v) => setState(() => _m = v)),
        if (me.can('payroll.manage')) BusyButton(icon: Icons.calculate_outlined, label: 'Hitung gaji', onPressed: () => run(context, ref, () => ref.read(apiProvider).post('/payroll/generate', {'schoolId': school, 'year': _m.year, 'month': _m.month}), ok: 'Perhitungan selesai')),
        BusyButton(outlined: true, icon: Icons.table_view_outlined, label: 'Excel', onPressed: () => saveFile(context, ref, '/payroll/export?$q&schoolId=$school', 'payroll-${_m.year}-${_m.month}.xlsx', mimeXlsx)),
      ],
      children: [
        Fetch('/payroll?$q&schoolId=$school', builder: (_, d) {
          final data = asJson(d), l = asList(data['items']);
          if (l.isEmpty) return const EmptyState('Belum ada perhitungan gaji untuk bulan ini. Atur komponen gaji di Data karyawan, lalu tekan Hitung gaji.', icon: Icons.payments_outlined);
          List<Json> st(String s) => l.where((p) => p['status'] == s).toList();
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Panel(
              color: AppColors.light,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(rupiah(data['totalNet'] as num), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)), Text('Total gaji bersih ${l.length} karyawan', style: const TextStyle(color: AppColors.muted)), const Gap(),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (me.can('payroll.manage') && st('DRAFT').isNotEmpty) FilledButton(onPressed: () => _set(st('DRAFT'), 'PENDING_APPROVAL', 'Ajukan semua draf?'), child: const Text('Ajukan persetujuan')),
                  if (me.can('payroll.approve') && st('PENDING_APPROVAL').isNotEmpty) ...[
                    FilledButton(onPressed: () => _set(st('PENDING_APPROVAL'), 'APPROVED', 'Setujui payroll?'), child: const Text('Setujui semua')),
                    OutlinedButton(onPressed: () => _set(st('PENDING_APPROVAL'), 'DRAFT', 'Kembalikan ke draf?'), child: const Text('Kembalikan')),
                  ],
                  if (me.can('payroll.manage') && st('APPROVED').isNotEmpty) FilledButton(onPressed: () => _set(st('APPROVED'), 'PAID', 'Tandai sudah dibayar?'), child: const Text('Tandai sudah dibayar')),
                ]),
              ]),
            ),
            const Gap(14),
            Panel(padding: EdgeInsets.zero, child: Column(children: [
              for (final p in l) ...[
                ExpansionTile(
                  shape: const Border(), title: Text(asJson(p['employee'])['fullName'] as String, style: const TextStyle(fontWeight: FontWeight.w600)), subtitle: Text(rupiah(p['net'] as num)),
                  trailing: Pill(payrollLabel[p['status']]!, statusColor(p['status'] as String)), childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  children: [
                    _line('Gaji pokok', p['base'] as num),
                    for (final x in asList(asJson(p['snapshot'])['allowances'])) _line(x['label'] as String, x['amount'] as num),
                    _line('Lembur disetujui', p['overtime'] as num),
                    for (final x in asList(asJson(p['snapshot'])['deductions'])) _line(x['label'] as String, -(x['amount'] as num)),
                    const Divider(), _line('Gaji bersih', p['net'] as num, bold: true), const Gap(),
                    BusyButton(outlined: true, icon: Icons.download, label: 'Slip gaji PDF', onPressed: () => saveFile(context, ref, '/payroll/${p['id']}/slip', 'slip-${asJson(p['employee'])['employeeNo']}-${_m.year}-${_m.month}.pdf', mimePdf)),
                  ],
                ),
                const Divider(),
              ],
            ])),
          ]);
        }),
      ],
    );
  }

  Widget _line(String a, num b, {bool bold = false}) => Padding(padding: const EdgeInsets.symmetric(vertical: 4), child: Row(children: [Expanded(child: Text(a, style: TextStyle(fontWeight: bold ? FontWeight.w700 : null))), Text(rupiah(b), style: TextStyle(fontWeight: bold ? FontWeight.w700 : null))]));
}

class PaySettingForm extends ConsumerWidget {
  const PaySettingForm({super.key, required this.employeeId});
  final String employeeId;
  @override
  Widget build(BuildContext context, WidgetRef ref) => Fetch('/payroll/settings/$employeeId', builder: (_, d) => _PayFields(employeeId, asJson(d)));
}

class _Comp {
  _Comp(this.kind, [String name = '', String amount = '']) : name = TextEditingController(text: name), amount = TextEditingController(text: amount);
  String kind;
  final TextEditingController name, amount;
}

class _PayFields extends ConsumerStatefulWidget {
  const _PayFields(this.id, this.data);
  final String id;
  final Json data;
  @override
  ConsumerState<_PayFields> createState() => _PayFieldsState();
}

class _PayFieldsState extends ConsumerState<_PayFields> {
  static const _labels = {'baseSalary': 'Gaji pokok per bulan', 'attendanceAllowancePerDay': 'Tunjangan kehadiran per hari', 'overtimePerHour': 'Lembur per jam', 'latePerMinute': 'Potongan telat per menit', 'absentPerDay': 'Potongan tanpa keterangan per hari'};
  final _form = GlobalKey<FormState>();
  late final _c = {for (final k in _labels.keys) k: TextEditingController(text: '${widget.data[k] ?? 0}')};
  late final _comps = [for (final x in asList(widget.data['components'])) _Comp(x['kind'] as String, x['name'] as String, '${x['amount']}')];
  @override
  void dispose() {
    for (final c in [..._c.values, for (final x in _comps) ...[x.name, x.amount]]) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _money(TextEditingController c, String label) => TextFormField(controller: c, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly], decoration: InputDecoration(labelText: label, prefixText: 'Rp '), validator: (v) { final n = int.tryParse(v ?? ''); return n == null || n > 1000000000 ? 'Angka tidak valid' : null; });

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          const Text('Isi 0 bila tidak berlaku. Sesuaikan potongan dengan perjanjian kerja dan aturan ketenagakerjaan.', style: TextStyle(color: AppColors.muted)), const Gap(),
          for (final l in _labels.entries) Padding(padding: const EdgeInsets.only(bottom: 12), child: _money(_c[l.key]!, l.value)),
          for (final x in _comps)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Panel(color: AppColors.light, child: Column(children: [
                Row(children: [
                  Expanded(child: DropdownButtonFormField<String>(initialValue: x.kind, items: const [DropdownMenuItem(value: 'ALLOWANCE', child: Text('Tunjangan')), DropdownMenuItem(value: 'DEDUCTION', child: Text('Potongan'))], onChanged: (v) => x.kind = v!)),
                  IconButton(tooltip: 'Hapus', onPressed: () => setState(() => _comps.remove(x)), icon: const Icon(Icons.close)),
                ]),
                const Gap(8), TextFormField(controller: x.name, decoration: const InputDecoration(labelText: 'Nama, misalnya Transportasi'), validator: (v) => (v ?? '').trim().length < 2 ? 'Wajib diisi' : null), const Gap(8), _money(x.amount, 'Jumlah per bulan'),
              ])),
            ),
          OutlinedButton.icon(onPressed: () => setState(() => _comps.add(_Comp('ALLOWANCE'))), icon: const Icon(Icons.add), label: const Text('Tambah komponen')), const Gap(16),
          BusyButton(label: 'Simpan', onPressed: () async {
            if (!_form.currentState!.validate()) return;
            final ok = await run(context, ref, () => ref.read(apiProvider).put('/payroll/settings/${widget.id}', {
                  for (final e in _c.entries) e.key: int.parse(e.value.text), 'components': [for (final x in _comps) {'name': x.name.text.trim(), 'kind': x.kind, 'amount': int.parse(x.amount.text)}],
                }), ok: 'Komponen gaji disimpan');
            if (ok && context.mounted) Navigator.pop(context);
          }),
        ]),
      );
}
