import 'package:flutter/material.dart';

import '../../core/format.dart';
import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';

/// Ringkasan bulanan satu karyawan: angka, kalender berwarna, dan perbandingan bulan lalu.
class RecapView extends StatelessWidget {
  const RecapView(this.r, {super.key});
  final Json r;

  @override
  Widget build(BuildContext context) {
    final days = asList(r['days']), prev = asJson(r['previous']);
    final lead = DateTime.parse(days.first['date'] as String).weekday - 1;
    final facts = [
      ('Hari kerja', '${r['workdays']}'), ('Hadir', '${r['present']}'), ('Terlambat', '${r['late']}'), ('Sakit', '${r['sick']}'), ('Izin', '${r['leave']}'), ('Tanpa ket.', '${r['absent']}'),
      ('Jam kerja', durasi(r['workedMin'] as num)), ('Lembur', durasi(r['overtimeMin'] as num)), ('Total telat', '${r['lateMin']} mnt'),
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        color: AppColors.light,
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(r['attendancePct'] == null ? 'Belum ada hari kerja' : '${r['attendancePct']}% hadir', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          Text(prev['attendancePct'] == null ? 'Bulan lalu belum ada data' : 'Bulan lalu ${prev['attendancePct']}%, terlambat ${prev['late']} kali', style: const TextStyle(color: AppColors.muted)),
          const Gap(14),
          Wrap(spacing: 22, runSpacing: 12, children: [
            for (final f in facts) SizedBox(width: 84, child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [Text(f.$2, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)), Text(f.$1, style: const TextStyle(fontSize: 12.5, color: AppColors.muted))])),
          ]),
        ]),
      ),
      const Gap(),
      Panel(
        child: Column(children: [
          Row(children: [for (final h in hari) Expanded(child: Text(h.substring(0, 3), textAlign: TextAlign.center, style: const TextStyle(fontSize: 12, color: AppColors.muted)))]),
          const Gap(8),
          GridView.count(
            crossAxisCount: 7, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 5, crossAxisSpacing: 5,
            children: [
              for (var i = 0; i < lead; i++) const SizedBox.shrink(),
              for (final d in days) _Day(d),
            ],
          ),
          const Gap(),
          Wrap(spacing: 8, runSpacing: 6, children: [for (final s in ['PRESENT', 'LATE', 'LEAVE', 'SICK', 'ABSENT']) Pill.status(s)]),
        ]),
      ),
    ]);
  }
}

class _Day extends StatelessWidget {
  const _Day(this.d);
  final Json d;
  @override
  Widget build(BuildContext context) {
    final s = d['status'] as String, plain = s == 'OFF' || s == 'PENDING', n = DateTime.parse(d['date'] as String).day;
    final info = '${tanggalIso(d['date'] as String)}: ${statusLabel[s]}${d['checkIn'] != null ? ', ${d['checkIn']} - ${d['checkOut'] ?? '--:--'}' : ''}';
    return Tooltip(
      message: info,
      triggerMode: TooltipTriggerMode.tap,
      child: Container(
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: plain ? Colors.white : statusColor(s).withValues(alpha: .2),
          border: Border.all(color: plain ? AppColors.line : statusColor(s), style: s == 'ABSENT' ? BorderStyle.solid : BorderStyle.solid, width: s == 'ABSENT' ? 2 : 1),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text('$n', style: TextStyle(fontWeight: FontWeight.w600, color: plain ? AppColors.muted : AppColors.text)),
      ),
    );
  }
}
