import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import 'admin_shell.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => AdminPage(children: [
        if (ref.watch(sessionProvider).valueOrNull?.can('ai.use') ?? false)
          Fetch(withSchool(ref, '/ai/recommendations'), lines: 1, builder: (_, d) {
            final l = asList(d);
            if (l.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Panel(color: AppColors.light, title: 'Perlu ditindaklanjuti', child: Wrap(spacing: 8, runSpacing: 8, children: [
                for (final r in l) ActionChip(label: Text(r['text'] as String), avatar: const Icon(Icons.arrow_forward, size: 16), onPressed: () => ref.read(adminTabProvider.notifier).state = r['target'] == 'face' ? 'employees' : r['target'] as String),
              ])),
            );
          }),
        Fetch(withSchool(ref, '/monitoring/today'), builder: (_, d) => _Summary(asJson(asJson(d)['summary']))),
        const Gap(14),
        Fetch(withSchool(ref, '/monitoring/trend'), builder: (context, d) => _Trend(asJson(d))),
        const Gap(14),
        const Panel(title: 'Absensi terbaru', child: LiveList(limit: 8)),
      ]);
}

class _Summary extends StatelessWidget {
  const _Summary(this.s);
  final Json s;
  @override
  Widget build(BuildContext context) {
    final items = [
      ('Hadir', s['present'], AppColors.success), ('Terlambat', s['late'], AppColors.warning), ('Izin', s['leave'], AppColors.primary), ('Sakit', s['sick'], AppColors.danger),
      ('Belum absen', s['notYet'], AppColors.neutral), ('Sedang bekerja', s['working'], AppColors.deep),
    ];
    return Panel(
      child: Wrap(spacing: 34, runSpacing: 18, crossAxisAlignment: WrapCrossAlignment.center, children: [
        Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          s['pct'] == null ? const Text('Belum ada jadwal', style: TextStyle(fontSize: 26, fontWeight: FontWeight.w800)) : CountUp((s['pct'] as num).toDouble(), suffix: '%', style: const TextStyle(fontSize: 42, fontWeight: FontWeight.w800, height: 1.1)),
          Text('kehadiran hari ini dari ${s['total']} karyawan', style: const TextStyle(color: AppColors.muted)),
        ]),
        for (final i in items)
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            CountUp(i.$2 as num, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w700)),
            Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 8, height: 8, decoration: BoxDecoration(color: i.$3, shape: BoxShape.circle)), const Gap(6), Text(i.$1, style: const TextStyle(color: AppColors.muted))]),
          ]),
      ]),
    );
  }
}

class _Trend extends StatelessWidget {
  const _Trend(this.d);
  final Json d;
  @override
  Widget build(BuildContext context) {
    final daily = asList(d['daily']), levels = asList(d['levels']);
    final max = daily.fold<int>(1, (m, x) => (x['onTime'] as int) + (x['late'] as int) > m ? (x['onTime'] as int) + (x['late'] as int) : m);
    final maxLevel = levels.fold<int>(1, (m, x) => (x['present'] as int) > m ? x['present'] as int : m);
    final dur = reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 500);
    final left = Panel(
      title: 'Kehadiran 14 hari',
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(
          height: 170,
          child: TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1), duration: dur, curve: Curves.easeOutCubic,
            builder: (_, v, _) => Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
              for (final x in daily)
                Expanded(
                  child: Tooltip(
                    message: '${x['date']}: ${x['onTime']} tepat waktu, ${x['late']} terlambat',
                    child: Column(mainAxisAlignment: MainAxisAlignment.end, children: [
                      Container(height: 130 * v * (x['late'] as int) / max, margin: const EdgeInsets.symmetric(horizontal: 3), color: AppColors.warning),
                      Container(height: 130 * v * (x['onTime'] as int) / max, margin: const EdgeInsets.symmetric(horizontal: 3), color: AppColors.primary),
                      const Gap(6),
                      Text((x['date'] as String).substring(8), style: const TextStyle(fontSize: 11.5, color: AppColors.muted)),
                    ]),
                  ),
                ),
            ]),
          ),
        ),
        const Gap(10),
        const Wrap(spacing: 14, children: [_Key(AppColors.primary, 'Tepat waktu'), _Key(AppColors.warning, 'Terlambat')]),
      ]),
    );
    final right = Panel(
      title: 'Kehadiran per jenjang',
      child: levels.isEmpty
          ? const Text('Belum ada absensi dalam 14 hari terakhir.', style: TextStyle(color: AppColors.muted))
          : Column(children: [
              for (final l in levels)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Row(children: [
                    SizedBox(width: 44, child: Text(l['level'] as String, style: const TextStyle(fontWeight: FontWeight.w700))),
                    Expanded(child: LinearProgressIndicator(value: (l['present'] as int) / maxLevel, minHeight: 14, borderRadius: BorderRadius.circular(6), color: AppColors.primary, backgroundColor: AppColors.light)),
                    const Gap(10), Text('${l['present']}'),
                  ]),
                ),
            ]),
    );
    return LayoutBuilder(builder: (_, c) => c.maxWidth < 820 ? Column(children: [left, const Gap(14), right]) : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(flex: 2, child: left), const Gap(14), Expanded(child: right)]));
  }
}

class _Key extends StatelessWidget {
  const _Key(this.color, this.label);
  final Color color;
  final String label;
  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [Container(width: 11, height: 11, color: color), const Gap(6), Text(label, style: const TextStyle(fontSize: 13))]);
}

/// Daftar absensi yang masuk lewat WebSocket. Tersinkron dengan data hari ini saat pertama dibuka.
class LiveList extends ConsumerWidget {
  const LiveList({super.key, this.limit = 20});
  final int limit;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final school = activeSchool(ref), live = ref.watch(liveProvider).where((x) => school == null || x['schoolId'] == school).toList();
    return Fetch(withSchool(ref, '/monitoring/today'), builder: (_, d) {
      final seen = <String>{};
      final rows = <Json>[
        for (final x in live) if (seen.add('${x['employeeId']}${x['type']}')) x,
        for (final x in asList(asJson(d)['items'])) ...[
          if (x['checkOut'] != null && seen.add('${x['employeeId']}CHECK_OUT')) {...x, 'type': 'CHECK_OUT', 'time': x['checkOut']},
          if (x['checkIn'] != null && seen.add('${x['employeeId']}CHECK_IN')) {...x, 'type': 'CHECK_IN', 'time': x['checkIn']},
        ],
      ]..sort((a, b) => (b['time'] as String).compareTo(a['time'] as String));
      if (rows.isEmpty) return const EmptyState('Belum ada yang absen hari ini.', icon: Icons.hourglass_empty);
      return Column(children: [
        for (final r in rows.take(limit))
          SlipIn(
            key: ValueKey('${r['employeeId']}${r['type']}'), fresh: live.contains(r),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(children: [
                CircleAvatar(radius: 18, backgroundColor: AppColors.sky, child: Text((r['fullName'] as String).characters.first, style: const TextStyle(color: AppColors.text, fontWeight: FontWeight.w700))),
                const Gap(),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r['fullName'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text('${r['employeeNo']}, ${r['position']}, ${r['type'] == 'CHECK_IN' ? 'masuk' : 'pulang'}', style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                ])),
                Column(crossAxisAlignment: CrossAxisAlignment.end, children: [Text(r['time'] as String, style: const TextStyle(fontWeight: FontWeight.w700)), Pill.status(r['status'] as String)]),
              ]),
            ),
          ),
      ]);
    });
  }
}

class MonitoringPage extends ConsumerStatefulWidget {
  const MonitoringPage({super.key});
  @override
  ConsumerState<MonitoringPage> createState() => _MonitoringPageState();
}

class _MonitoringPageState extends ConsumerState<MonitoringPage> {
  String _q = '';
  String? _level, _kind, _status;
  Widget _chips(Map<String, String> options, String? value, ValueChanged<String?> set) => Wrap(spacing: 6, runSpacing: 6, children: [for (final o in options.entries) FilterChip(label: Text(o.value), selected: value == o.key, onSelected: (on) => setState(() => set(on ? o.key : null)))]);

  @override
  Widget build(BuildContext context) => AdminPage(children: [
        TextField(onChanged: (v) => setState(() => _q = v.toLowerCase()), decoration: const InputDecoration(prefixIcon: Icon(Icons.search), labelText: 'Cari nama atau ID karyawan')),
        const Gap(),
        Wrap(spacing: 20, runSpacing: 8, children: [
          _chips(const {'TK': 'TK', 'SD': 'SD', 'SMP': 'SMP'}, _level, (v) => _level = v),
          _chips(const {'TEACHER': 'Guru', 'HOMEROOM': 'Wali kelas', 'STAFF': 'Staff'}, _kind, (v) => _kind = v),
          _chips(const {'PRESENT': 'Hadir', 'LATE': 'Terlambat', 'SICK': 'Sakit', 'LEAVE': 'Izin', 'PENDING': 'Belum absen'}, _status, (v) => _status = v),
        ]),
        const Gap(14),
        Fetch(withSchool(ref, '/monitoring/today'), builder: (_, d) {
          final rows = asList(asJson(d)['items']).where((r) =>
              (_level == null || r['level'] == _level) && (_kind == null || r['kind'] == _kind) && (_status == null || r['status'] == _status) &&
              ('${r['fullName']} ${r['employeeNo']}'.toLowerCase().contains(_q))).toList();
          if (rows.isEmpty) return const EmptyState('Tidak ada karyawan yang cocok.');
          return Panel(
            padding: EdgeInsets.zero,
            child: Column(children: [
              for (final r in rows) ...[
                ListTile(
                  title: Text(r['fullName'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${r['employeeNo']}, ${r['level']}, ${r['position']}\nMasuk ${r['checkIn'] ?? '--:--'}, pulang ${r['checkOut'] ?? '--:--'}${r['method'] != null ? ', ${r['method']}' : ''}${r['distanceM'] != null ? ', ${(r['distanceM'] as num).round()} m dari titik' : ''}'),
                  isThreeLine: true,
                  trailing: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [Pill.status(r['status'] as String), if (r['review'] == 'NEEDS_REVIEW') const Text('perlu diperiksa', style: TextStyle(fontSize: 12, color: AppColors.muted))]),
                ),
                const Divider(),
              ],
            ]),
          );
        }),
      ]);
}
