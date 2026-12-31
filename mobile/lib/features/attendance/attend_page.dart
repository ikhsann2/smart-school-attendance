import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/scene.dart';
import '../../widgets/stamp.dart';
import '../../widgets/ui.dart';
import '../face_verification/face_capture.dart';
import '../gps/location_service.dart';
import '../qr_scan/scan_view.dart';

/// Alur absen: lokasi dan/atau QR, lalu wajah, lalu hasil. Semua keputusan dibuat server.
class AttendPage extends ConsumerStatefulWidget {
  const AttendPage({super.key, required this.type, required this.method});
  final String type; // CHECK_IN / CHECK_OUT
  final String method; // GPS / QR / BOTH
  @override
  ConsumerState<AttendPage> createState() => _AttendPageState();
}

class _AttendPageState extends ConsumerState<AttendPage> {
  String? _error;
  Json? _session, _result;
  String _status = 'Memeriksa lokasi Anda';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _begin());
  }

  Future<void> _begin() async {
    setState(() { _error = null; _session = null; });
    try {
      final body = <String, dynamic>{'type': widget.type};
      if (widget.method != 'QR') {
        setState(() => _status = 'Memeriksa lokasi Anda');
        final p = await readLocation();
        body.addAll({'latitude': p.latitude, 'longitude': p.longitude, 'accuracyM': p.accuracy, 'isMocked': p.isMocked});
      }
      if (widget.method != 'GPS') {
        if (!mounted) return;
        final qr = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const ScanPage()));
        if (qr == null) {
          if (mounted) context.go('/home');
          return;
        }
        body['qrToken'] = qr;
      }
      if (!mounted) return;
      setState(() => _status = 'Menghubungi server');
      final r = asJson(await ref.read(apiProvider).post('/attendance/start', body));
      if (mounted) setState(() => _session = r);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _finish(List<dynamic> frames) async {
    try {
      final r = asJson(await ref.read(apiProvider).upload('/attendance/sessions/${_session!['sessionId']}/complete', 'frames', frames.cast()));
      ref.invalidate(fetchProvider);
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (!mounted) return;
      final text = '$e';
      text.contains('Mulai lagi') ? setState(() { _error = text; _session = null; }) : toast(context, text, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.type == 'CHECK_IN' ? 'Absen masuk' : 'Absen pulang';
    final Widget body;
    if (_result != null) {
      body = _Done(_result!);
    } else if (_error != null) {
      body = Center(child: EmptyState(_error!, icon: Icons.error_outline, action: Wrap(spacing: 10, children: [OutlinedButton(onPressed: () => context.go('/home'), child: const Text('Kembali')), FilledButton(onPressed: _begin, child: const Text('Coba lagi'))])));
    } else if (_session != null) {
      body = FaceCapture(steps: ['FRONT', ...(_session!['challenges'] as List).cast<String>()], onDone: _finish);
    } else {
      body = Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const _Pulse(), const Gap(24), Text(_status, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))]));
    }
    return Scaffold(appBar: AppBar(title: Text(title), leading: IconButton(tooltip: 'Tutup', icon: const Icon(Icons.close), onPressed: () => context.go('/home'))), body: body);
  }
}

/// Kaki melangkah menuju titik: menunggu lokasi atau server.
class _Pulse extends StatefulWidget {
  const _Pulse();
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2400), value: .9);
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion(context) ? _c.stop() : _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SizedBox(width: 230, height: 90, child: ExcludeSemantics(child: CustomPaint(painter: _Steps(_c))));
}

class _Steps extends CustomPainter {
  _Steps(this.t) : super(repaint: t);
  final Animation<double> t;
  @override
  void paint(Canvas canvas, Size size) {
    // Tujuh jejak bergantian kiri dan kanan, lalu semuanya memudar dan mulai lagi.
    const n = 7;
    final fade = t.value > .88 ? 1 - (t.value - .88) / .12 : 1.0;
    for (var i = 0; i < n; i++) {
      if (t.value * 1.2 < (i + .5) / n) break;
      final o = Offset(16 + i * 25.0, 56 + (i.isEven ? -9 : 9));
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.rotate(math.pi / 2 + (i.isEven ? -.14 : .14));
      final p = Paint()..color = AppColors.deep.withValues(alpha: fade * (.35 + .65 * i / n));
      canvas.drawOval(const Rect.fromLTWH(-4.5, -11, 9, 13), p);
      canvas.drawOval(const Rect.fromLTWH(-3.6, 4, 7.2, 7), p);
      canvas.restore();
    }
    final pin = Offset(size.width - 20, 58);
    pencil(canvas, [pin, pin + const Offset(-11, -20), ...arc(Rect.fromCenter(center: pin + const Offset(0, -29), width: 25, height: 25), 2.6, 4.2), pin + const Offset(11, -20), pin], AppColors.ink, width: 3, seed: 4);
    canvas.drawCircle(pin + const Offset(0, -29), 4.5, Paint()..color = AppColors.ink);
  }

  @override
  bool shouldRepaint(_Steps old) => false;
}

class _Done extends StatelessWidget {
  const _Done(this.r);
  final Json r;
  @override
  Widget build(BuildContext context) {
    final out = r['type'] == 'CHECK_OUT', late = !out && r['status'] == 'LATE', review = r['review'] == 'NEEDS_REVIEW', time = r['time'] as String;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            StampDrop(
              builder: (_, stamped) => CustomPaint(
                painter: cardPainter,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 44, 20, 34),
                  child: Column(children: [
                    Text(out ? 'Pulang' : 'Masuk', style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
                    Text(time, style: const TextStyle(fontSize: 58, height: 1.15, fontWeight: FontWeight.w800, fontFeatures: [FontFeature.tabularFigures()])),
                    const Gap(18),
                    stamped(StampMark.of(r['status'] as String, out: out, size: 1.55, below: 'NEXAPRESENSI')),
                  ]),
                ),
              ),
            ),
            const Gap(30),
            Text(out ? 'Absen pulang tercatat' : late ? 'Tercatat terlambat ${r['lateMin']} menit' : 'Absen masuk tercatat', textAlign: TextAlign.center, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
            if (review) const Padding(padding: EdgeInsets.only(top: 8), child: Text('Admin akan memeriksa absensi ini karena ada data yang perlu dipastikan.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted))),
            const Gap(26),
            FilledButton(onPressed: () => context.go('/home'), child: const Text('Selesai')),
          ]),
        ),
      ),
    );
  }
}
