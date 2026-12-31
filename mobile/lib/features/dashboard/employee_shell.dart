import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/providers.dart';
import '../../widgets/stamp.dart';
import '../../widgets/ui.dart';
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
    final pages = const [HomePage(), HistoryPage(), LeavePage(), ProfilePage()];
    return Scaffold(
      body: OfflineBar(child: SafeArea(top: _tab != 0, child: Center(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 640), child: pages[_tab])))),
      bottomNavigationBar: PencilNav(index: _tab, onTap: (i) => setState(() => _tab = i), items: const [(Icons.home_outlined, 'Beranda'), (Icons.calendar_month_outlined, 'Riwayat'), (Icons.description_outlined, 'Pengajuan'), (Icons.person_outline, 'Profil')]),
    );
  }
}
