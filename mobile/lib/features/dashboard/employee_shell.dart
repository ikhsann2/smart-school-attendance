import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/providers.dart';
import '../history/history_page.dart';
import '../leave/leave_page.dart';
import '../profile/profile_page.dart';
import 'home_page.dart';

class EmployeeShell extends ConsumerStatefulWidget {
  const EmployeeShell({super.key});
  @override
  ConsumerState<EmployeeShell> createState() => _EmployeeShellState();
}

class _EmployeeShellState extends ConsumerState<EmployeeShell> {
  int _tab = 0;
  @override
  Widget build(BuildContext context) {
    ref.watch(liveProvider); // menjaga sambungan notifikasi tetap hidup
    final pages = [HomePage(onTab: (i) => setState(() => _tab = i)), const HistoryPage(), const LeavePage(), const ProfilePage()];
    return Scaffold(
      body: SafeArea(child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: pages[_tab]))),
      bottomNavigationBar: NavigationBar(selectedIndex: _tab, onDestinationSelected: (i) => setState(() => _tab = i), destinations: const [
        NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home), label: 'Beranda'),
        NavigationDestination(icon: Icon(Icons.calendar_month_outlined), selectedIcon: Icon(Icons.calendar_month), label: 'Riwayat'),
        NavigationDestination(icon: Icon(Icons.description_outlined), selectedIcon: Icon(Icons.description), label: 'Pengajuan'),
        NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profil'),
      ]),
    );
  }
}
