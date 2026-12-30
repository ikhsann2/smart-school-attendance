import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';

class NotificationsPage extends ConsumerWidget {
  const NotificationsPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
        appBar: AppBar(title: const Text('Notifikasi'), actions: [TextButton(onPressed: () => run(context, ref, () => ref.read(apiProvider).post('/notifications/read-all')), child: const Text('Tandai dibaca'))]),
        body: ListView(padding: const EdgeInsets.all(16), children: [
          Fetch('/notifications', builder: (_, d) {
            final l = asList(d);
            if (l.isEmpty) return const EmptyState('Belum ada notifikasi.', icon: Icons.notifications_none);
            return Column(children: [
              for (final n in l)
                ListTile(
                  leading: Icon(n['readAt'] == null ? Icons.circle : Icons.circle_outlined, size: 12, color: n['readAt'] == null ? AppColors.primary : AppColors.neutral),
                  title: Text(n['title'] as String, style: TextStyle(fontWeight: n['readAt'] == null ? FontWeight.w700 : FontWeight.w500)), subtitle: Text(n['body'] as String),
                ),
            ]);
          }),
        ]),
      );
}
