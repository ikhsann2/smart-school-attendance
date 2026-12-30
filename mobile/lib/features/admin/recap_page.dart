import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/format.dart';
import '../../providers/providers.dart';
import '../../services/files.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import '../history/recap_view.dart';
import 'admin_shell.dart';

class RecapPage extends ConsumerStatefulWidget {
  const RecapPage({super.key});
  @override
  ConsumerState<RecapPage> createState() => _RecapPageState();
}

class _RecapPageState extends ConsumerState<RecapPage> {
  DateTime _m = DateTime(DateTime.now().year, DateTime.now().month);
  String _q = '';
  String? _level;
  @override
  Widget build(BuildContext context) {
    final q = 'year=${_m.year}&month=${_m.month}', name = 'rekap-${_m.year}-${_m.month}';
    return AdminPage(
      actions: [
        MonthPicker(value: _m, onChanged: (v) => setState(() => _m = v)),
        BusyButton(outlined: true, icon: Icons.picture_as_pdf_outlined, label: 'PDF', onPressed: () => saveFile(context, ref, ref.read(schoolFilterProvider) == null ? '/reports/recap/export?$q&format=pdf' : '/reports/recap/export?$q&format=pdf&schoolId=${ref.read(schoolFilterProvider)}', '$name.pdf', mimePdf)),
        BusyButton(outlined: true, icon: Icons.table_view_outlined, label: 'Excel', onPressed: () => saveFile(context, ref, ref.read(schoolFilterProvider) == null ? '/reports/recap/export?$q&format=xlsx' : '/reports/recap/export?$q&format=xlsx&schoolId=${ref.read(schoolFilterProvider)}', '$name.xlsx', mimeXlsx)),
      ],
      children: [
        TextField(onChanged: (v) => setState(() => _q = v.toLowerCase()), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Cari nama atau ID')),
        const Gap(10),
        Wrap(spacing: 6, children: [for (final l in ['TK', 'SD', 'SMP']) FilterChip(label: Text(l), selected: _level == l, onSelected: (v) => setState(() => _level = v ? l : null))]),
        const Gap(),
        Fetch(withSchool(ref, '/reports/recap?$q'), builder: (_, d) {
          final l = asList(d).where((r) => (_level == null || r['level'] == _level) && '${r['fullName']} ${r['employeeNo']}'.toLowerCase().contains(_q)).toList();
          if (l.isEmpty) return const EmptyState('Tidak ada data untuk bulan ini.');
          return Panel(padding: EdgeInsets.zero, child: Column(children: [
            for (final r in l) ...[
              ListTile(
                title: Text(r['fullName'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text('Hadir ${r['present']} dari ${r['workdays']} hari, telat ${r['late']}, sakit ${r['sick']}, izin ${r['leave']}, tanpa ket. ${r['absent']}\nJam kerja ${durasi(r['workedMin'] as num)}, lembur ${durasi(r['overtimeMin'] as num)}'), isThreeLine: true,
                trailing: Text(r['attendancePct'] == null ? '-' : '${r['attendancePct']}%', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text)),
                onTap: () => showForm<void>(context, r['fullName'] as String, Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Fetch('/reports/employees/${r['employeeId']}?$q', builder: (_, x) => RecapView(asJson(x))), const Gap(),
                  BusyButton(outlined: true, icon: Icons.download, label: 'Unduh PDF', onPressed: () => saveFile(context, ref, '/reports/employees/${r['employeeId']}/export?$q&format=pdf', 'absensi-${r['employeeNo']}-${_m.year}-${_m.month}.pdf', mimePdf)),
                ])),
              ),
              const Divider(),
            ],
          ]));
        }),
      ],
    );
  }
}
