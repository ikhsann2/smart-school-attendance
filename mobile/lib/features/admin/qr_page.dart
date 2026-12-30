import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import 'admin_shell.dart';
import 'dashboard_page.dart';

/// Layar QR untuk dipajang di sekolah. Token baru diminta dari server setiap 5 detik.
class QrPage extends ConsumerStatefulWidget {
  const QrPage({super.key});
  @override
  ConsumerState<QrPage> createState() => _QrPageState();
}

class _QrPageState extends ConsumerState<QrPage> with SingleTickerProviderStateMixin {
  late final _ring = AnimationController(vsync: this, duration: const Duration(seconds: 5));
  String? _location, _token, _error;
  String _type = 'CHECK_IN';
  Timer? _timer;
  int _run = 0;

  void _start(String school, String location) {
    _timer?.cancel();
    _location = location;
    final run = ++_run;
    Future<void> next() async {
      if (!mounted || run != _run) return;
      var wait = const Duration(seconds: 5);
      try {
        final r = asJson(await ref.read(apiProvider).post('/attendance/qr', {'schoolId': school, 'locationId': location, 'type': _type}));
        if (!mounted || run != _run) return;
        wait = Duration(milliseconds: r['rotateMs'] as int);
        setState(() { _token = r['token'] as String; _error = null; });
        _ring.duration = wait;
        _ring.forward(from: 0);
      } catch (e) {
        if (!mounted || run != _run) return;
        setState(() { _token = null; _error = '$e'; });
      }
      _timer = Timer(wait, next);
    }

    next();
  }

  @override
  void dispose() {
    _run++;
    _timer?.cancel();
    _ring.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final school = activeSchool(ref);
    if (school == null) return const NeedSchool();
    return Fetch('/locations?schoolId=$school', builder: (context, d) {
      final locs = asList(d);
      if (locs.isEmpty) return const EmptyState('Buat titik absensi dulu di menu Lokasi dan metode.', icon: Icons.place_outlined);
      if (_location == null) WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted && _location == null) _start(school, locs.first['id'] as String); });
      final qr = Panel(
        child: Column(children: [
          SegmentedButton<String>(
            segments: const [ButtonSegment(value: 'CHECK_IN', label: Text('Masuk'), icon: Icon(Icons.login)), ButtonSegment(value: 'CHECK_OUT', label: Text('Pulang'), icon: Icon(Icons.logout))],
            selected: {_type}, onSelectionChanged: (v) { setState(() { _type = v.first; _token = null; }); _start(school, _location ?? locs.first['id'] as String); },
          ),
          if (locs.length > 1) DropdownButton<String>(value: _location ?? locs.first['id'] as String, items: [for (final l in locs) DropdownMenuItem(value: l['id'] as String, child: Text(l['name'] as String))], onChanged: (v) { setState(() => _token = null); _start(school, v!); }),
          const Gap(18),
          AspectRatio(
            aspectRatio: 1,
            child: _token != null
                ? AnimatedSwitcher(duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 180), child: QrImageView(key: ValueKey(_token), data: _token!, errorCorrectionLevel: QrErrorCorrectLevel.M, semanticsLabel: 'QR Code absensi', backgroundColor: Colors.white))
                : Center(child: _error == null ? const CircularProgressIndicator() : Text(_error!, textAlign: TextAlign.center)),
          ),
          const Gap(14),
          AnimatedBuilder(
            animation: _ring,
            builder: (_, _) {
              final left = 5 * (1 - _ring.value);
              return Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                SizedBox.square(dimension: 48, child: Stack(fit: StackFit.expand, alignment: Alignment.center, children: [CircularProgressIndicator(value: 1 - _ring.value, strokeWidth: 5, color: AppColors.primary, backgroundColor: AppColors.light), Center(child: Text('${left.ceil()}', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)))])),
                const Gap(), const Text('Kode berganti otomatis'),
              ]);
            },
          ),
        ]),
      );
      const list = Panel(title: 'Kehadiran hari ini', child: LiveList(limit: 30));
      return LayoutBuilder(builder: (_, c) => SingleChildScrollView(
            padding: const EdgeInsets.all(18),
            child: c.maxWidth < 820
                ? Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [qr, const Gap(14), list])
                : Row(crossAxisAlignment: CrossAxisAlignment.start, children: [SizedBox(width: (c.maxWidth * .45).clamp(340.0, 560.0), child: qr), const Gap(16), const Expanded(child: list)]),
          ));
    });
  }
}
