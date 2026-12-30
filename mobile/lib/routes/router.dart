import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/admin/admin_shell.dart';
import '../features/attendance/attend_page.dart';
import '../features/auth/auth_pages.dart';
import '../features/auth/register_page.dart';
import '../features/dashboard/employee_shell.dart';
import '../features/face_verification/enroll_page.dart';
import '../features/profile/notifications_page.dart';
import '../providers/providers.dart';
import '../widgets/ui.dart';

final routerProvider = Provider<GoRouter>((ref) {
  final refresh = ValueNotifier(0);
  ref.listen(sessionProvider, (_, _) => refresh.value++);
  ref.onDispose(refresh.dispose);

  GoRoute page(String path, Widget Function(GoRouterState s) build) => GoRoute(
        path: path,
        pageBuilder: (context, s) => CustomTransitionPage(
          key: s.pageKey,
          child: build(s),
          transitionDuration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 240),
          transitionsBuilder: (_, a, _, child) => FadeTransition(
            opacity: a,
            child: SlideTransition(position: Tween(begin: const Offset(.03, 0), end: Offset.zero).chain(CurveTween(curve: Curves.easeOutCubic)).animate(a), child: child),
          ),
        ),
      );

  return GoRouter(
    initialLocation: '/',
    refreshListenable: refresh,
    redirect: (_, s) {
      final state = ref.read(sessionProvider), at = s.matchedLocation;
      if (state.isLoading && !state.hasValue) return at == '/loading' ? null : '/loading';
      if (state.hasError) return at == '/loading' ? null : '/loading';
      final me = state.valueOrNull;
      if (me == null) return at == '/login' || at == '/register' ? null : '/login';
      if (me.mustChangePassword) return at == '/password' ? null : '/password';
      final home = me.isAdmin ? '/admin' : '/home';
      if (at == '/' || at == '/loading' || at == '/login' || at == '/register') {
        // Pendaftar baru langsung diarahkan merekam wajah.
        final e = me.employee;
        return e != null && e['approval'] == 'PENDING' && e['faceStatus'] == null ? '/enroll' : home;
      }
      if (at.startsWith('/admin') && !me.isAdmin) return home;
      if ((at == '/home' || at.startsWith('/attend') || at == '/enroll') && me.isAdmin) return home;
      return null;
    },
    routes: [
      page('/', (_) => const LoadingPage()),
      page('/loading', (_) => const LoadingPage()),
      page('/login', (_) => const LoginPage()),
      page('/register', (_) => const RegisterPage()),
      page('/password', (_) => const ChangePasswordPage()),
      page('/home', (_) => const EmployeeShell()),
      page('/attend/:type/:method', (s) => AttendPage(type: s.pathParameters['type']!, method: s.pathParameters['method']!)),
      page('/enroll', (_) => const EnrollPage()),
      page('/notifications', (_) => const NotificationsPage()),
      page('/admin', (_) => const AdminShell()),
    ],
  );
});
