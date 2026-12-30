import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import 'ai_pages.dart';
import 'attendance_admin.dart';
import 'dashboard_page.dart';
import 'employees_page.dart';
import 'organization_pages.dart';
import 'payroll_page.dart';
import 'qr_page.dart';
import 'recap_page.dart';
import 'requests_page.dart';
import 'schedules_page.dart';
import 'settings_page.dart';

class _Menu {
  const _Menu(this.id, this.label, this.icon, this.perm, this.build);
  final String id, label;
  final IconData icon;
  final String? perm;
  final Widget Function() build;
}

final _menus = <_Menu>[
  _Menu('dashboard', 'Dashboard', Icons.space_dashboard_outlined, 'attendance.view', () => const DashboardPage()),
  _Menu('monitoring', 'Monitoring', Icons.groups_outlined, 'attendance.view', () => const MonitoringPage()),
  _Menu('employees', 'Data karyawan', Icons.badge_outlined, 'employee.view', () => const EmployeesPage()),
  _Menu('schools', 'Sekolah dan jenjang', Icons.school_outlined, 'school.manage', () => const SchoolsPage()),
  _Menu('review', 'Pemeriksaan absensi', Icons.fact_check_outlined, 'attendance.review', () => const ReviewPage()),
  _Menu('correction', 'Koreksi absensi', Icons.edit_calendar_outlined, 'attendance.review', () => const CorrectionsPage()),
  _Menu('qr', 'QR Code', Icons.qr_code_2, 'qr.issue', () => const QrPage()),
  _Menu('gps', 'Lokasi dan metode', Icons.place_outlined, 'attendance.view', () => const LocationsPage()),
  _Menu('leave', 'Pengajuan izin', Icons.event_note_outlined, 'leave.decide', () => const RequestsPage(type: 'LEAVE')),
  _Menu('sick', 'Pengajuan sakit', Icons.medical_services_outlined, 'leave.decide', () => const RequestsPage(type: 'SICK')),
  _Menu('schedule', 'Jadwal kerja', Icons.schedule, 'attendance.view', () => const SchedulesPage()),
  _Menu('recap', 'Rekap absensi', Icons.calendar_month_outlined, 'report.view', () => const RecapPage()),
  _Menu('payroll', 'Penggajian', Icons.payments_outlined, 'payroll.view', () => const PayrollPage()),
  _Menu('report', 'Laporan analisis', Icons.insights_outlined, 'ai.use', () => const ReportPage()),
  _Menu('ai', 'Asisten', Icons.forum_outlined, 'ai.use', () => const AssistantPage()),
  _Menu('admins', 'Akun admin', Icons.admin_panel_settings_outlined, 'admin.manage', () => const AdminsPage()),
  _Menu('audit', 'Audit log', Icons.receipt_long_outlined, 'audit.view', () => const AuditPage()),
  _Menu('settings', 'Pengaturan', Icons.settings_outlined, null, () => const SettingsPage()),
];

final adminTabProvider = StateProvider<String>((ref) => 'dashboard');

class AdminShell extends ConsumerWidget {
  const AdminShell({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).valueOrNull;
    if (me == null) return const Scaffold();
    ref.watch(liveProvider);
    final menus = _menus.where((m) => m.perm == null || me.can(m.perm!)).toList();
    final id = ref.watch(adminTabProvider), current = menus.firstWhere((m) => m.id == id, orElse: () => menus.first);
    final wide = MediaQuery.sizeOf(context).width >= 1000;
    final nav = Material(
      color: AppColors.light,
      child: SafeArea(
        child: ListView(padding: const EdgeInsets.all(12), children: [
          const Padding(padding: EdgeInsets.fromLTRB(10, 10, 10, 18), child: Text('Smart School\nAttendance', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, height: 1.2))),
          for (final m in menus)
            Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: ListTile(
                dense: true, leading: Icon(m.icon, size: 21), title: Text(m.label, style: const TextStyle(fontSize: 14.5, fontWeight: FontWeight.w600)),
                selected: m.id == current.id, selectedTileColor: AppColors.sky, selectedColor: AppColors.text, iconColor: AppColors.deep, textColor: AppColors.text,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                onTap: () {
                  ref.read(adminTabProvider.notifier).state = m.id;
                  if (!wide) Navigator.pop(context);
                },
              ),
            ),
        ]),
      ),
    );
    final page = AnimatedSwitcher(
      duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 220),
      layoutBuilder: (child, old) => Stack(fit: StackFit.expand, children: [...old, ?child]),
      child: KeyedSubtree(key: ValueKey('${current.id}-${ref.watch(schoolFilterProvider)}'), child: current.build()),
    );
    return Scaffold(
      appBar: AppBar(
        title: Text(current.label),
        automaticallyImplyLeading: !wide,
        actions: [
          if (me.role == 'SUPER_ADMIN') const _SchoolSwitch(),
          IconButton(tooltip: 'Notifikasi', onPressed: () => context.push('/notifications'), icon: const Icon(Icons.notifications_outlined)),
          IconButton(tooltip: 'Keluar', onPressed: () => ref.read(sessionProvider.notifier).logout(), icon: const Icon(Icons.logout)),
        ],
      ),
      drawer: wide ? null : Drawer(child: nav),
      body: wide ? Row(children: [SizedBox(width: 244, child: nav), Expanded(child: page)]) : page,
    );
  }
}

class _SchoolSwitch extends ConsumerWidget {
  const _SchoolSwitch();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final data = ref.watch(fetchProvider('/reference')).valueOrNull, value = ref.watch(schoolFilterProvider);
    final schools = data == null ? <Json>[] : asList(asJson(data)['schools']);
    final name = schools.where((s) => s['id'] == value).map((s) => s['name'] as String).firstOrNull ?? 'Semua sekolah';
    return PopupMenuButton<String>(
      tooltip: 'Pilih sekolah',
      onSelected: (v) => ref.read(schoolFilterProvider.notifier).state = v.isEmpty ? null : v,
      itemBuilder: (_) => [const PopupMenuItem(value: '', child: Text('Semua sekolah')), for (final s in schools) PopupMenuItem(value: s['id'] as String, child: Text('${asJson(s['level'])['code']} - ${s['name']}'))],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Row(mainAxisSize: MainAxisSize.min, children: [ConstrainedBox(constraints: BoxConstraints(maxWidth: MediaQuery.sizeOf(context).width < 600 ? 90 : 220), child: Text(name, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600))), const Icon(Icons.expand_more)]),
      ),
    );
  }
}

/// Sekolah yang berlaku untuk aksi: milik admin, atau pilihan Super Admin.
String? activeSchool(WidgetRef ref) => (ref.watch(sessionProvider).valueOrNull?.school?['id'] as String?) ?? ref.watch(schoolFilterProvider);

class NeedSchool extends StatelessWidget {
  const NeedSchool({super.key});
  @override
  Widget build(BuildContext context) => const EmptyState('Pilih satu sekolah di bagian atas untuk membuka halaman ini.', icon: Icons.school_outlined);
}

/// Kerangka halaman admin.
class AdminPage extends StatelessWidget {
  const AdminPage({super.key, required this.children, this.actions = const []});
  final List<Widget> children, actions;
  @override
  Widget build(BuildContext context) => ListView(padding: const EdgeInsets.all(18), children: [
        if (actions.isNotEmpty) Padding(padding: const EdgeInsets.only(bottom: 14), child: Wrap(spacing: 10, runSpacing: 10, crossAxisAlignment: WrapCrossAlignment.center, children: actions)),
        ...children,
      ]);
}
