import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'providers/providers.dart';
import 'routes/router.dart';
import 'services/api.dart';
import 'themes/app_theme.dart';
import 'widgets/logo.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final api = Api();
  await api.load();
  runApp(ProviderScope(overrides: [apiProvider.overrideWithValue(api)], child: const NexaApp()));
}

class NexaApp extends ConsumerStatefulWidget {
  const NexaApp({super.key, this.splash = true});
  final bool splash;
  @override
  ConsumerState<NexaApp> createState() => _NexaAppState();
}

class _NexaAppState extends ConsumerState<NexaApp> {
  late bool _splash = widget.splash;
  @override
  Widget build(BuildContext context) => MaterialApp.router(
        title: 'NexaPresensi',
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        locale: const Locale('id'),
        supportedLocales: const [Locale('id')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        routerConfig: ref.watch(routerProvider),
        builder: (_, child) => Stack(children: [
          ?child,
          if (_splash) Positioned.fill(child: BlockSemantics(child: AbsorbPointer(child: SplashOverlay(ready: !ref.watch(sessionProvider).isLoading, onDone: () => setState(() => _splash = false))))),
        ]),
      );
}
