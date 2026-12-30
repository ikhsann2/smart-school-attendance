import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../themes/app_theme.dart';
import '../../widgets/scene.dart';
import '../../widgets/ui.dart';

const faceSteps = {
  'FRONT': ('Lihat lurus ke kamera', 'Wajah netral, jangan tersenyum', Icons.face),
  'TURN_LEFT': ('Toleh ke kiri', 'Putar kepala sedikit ke kiri Anda', Icons.arrow_back),
  'TURN_RIGHT': ('Toleh ke kanan', 'Putar kepala sedikit ke kanan Anda', Icons.arrow_forward),
  'SMILE': ('Tersenyum', 'Lihat lurus, lalu tersenyum lebar', Icons.sentiment_very_satisfied),
};

/// Mengambil satu foto untuk tiap gerakan. Foto hanya di memori, tidak masuk galeri.
class FaceCapture extends StatefulWidget {
  const FaceCapture({super.key, required this.steps, required this.onDone});
  final List<String> steps;
  final Future<void> Function(List<Uint8List> frames) onDone;
  @override
  State<FaceCapture> createState() => _FaceCaptureState();
}

class _FaceCaptureState extends State<FaceCapture> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  CameraController? _cam;
  String? _error;
  int _step = -1, _count = 0;
  bool _sending = false;
  late final _scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _open();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion(context) ? _scan.stop() : _scan.repeat();
  }

  Future<void> _open() async {
    try {
      final all = await availableCameras();
      if (all.isEmpty) throw CameraException('none', 'Kamera tidak ditemukan');
      final front = all.where((c) => c.lensDirection == CameraLensDirection.front);
      final c = CameraController(front.isEmpty ? all.first : front.first, ResolutionPreset.high, enableAudio: false, imageFormatGroup: ImageFormatGroup.jpeg);
      await c.initialize();
      if (!mounted) return c.dispose();
      setState(() { _cam = c; _error = null; });
    } on CameraException catch (e) {
      if (mounted) setState(() => _error = e.code.contains('Denied') ? 'Izin kamera ditolak. Aktifkan lewat pengaturan ponsel.' : 'Kamera tidak dapat dibuka (${e.description ?? e.code})');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      final c = _cam;
      setState(() { _cam = null; _step = -1; });
      c?.dispose();
    } else if (state == AppLifecycleState.resumed && _cam == null) {
      _open();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _scan.dispose();
    _cam?.dispose();
    super.dispose();
  }

  Future<void> _start() async {
    final frames = <Uint8List>[];
    try {
      for (var i = 0; i < widget.steps.length; i++) {
        for (var n = i == 0 ? 2 : 3; n > 0; n--) {
          if (!mounted || _cam == null) return;
          setState(() { _step = i; _count = n; });
          await Future<void>.delayed(const Duration(milliseconds: 800));
        }
        if (!mounted || _cam == null) return;
        setState(() => _count = 0);
        frames.add(await (await _cam!.takePicture()).readAsBytes());
      }
      if (!mounted) return;
      setState(() => _sending = true);
      await widget.onDone(frames);
    } on CameraException {
      if (mounted) toast(context, 'Foto gagal diambil. Coba lagi', error: true);
    } finally {
      if (mounted) setState(() { _step = -1; _sending = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return EmptyState(_error!, icon: Icons.no_photography_outlined, action: FilledButton(onPressed: _open, child: const Text('Coba lagi')));
    final cam = _cam;
    if (cam == null) return const Center(child: CircularProgressIndicator());
    final running = _step >= 0, info = faceSteps[widget.steps[running ? _step : 0]]!;
    return Column(children: [
      Expanded(
        child: Stack(fit: StackFit.expand, children: [
          ClipRect(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(width: cam.value.previewSize?.height ?? 480, height: cam.value.previewSize?.width ?? 640, child: CameraPreview(cam)),
            ),
          ),
          CustomPaint(painter: _ChalkPainter(_scan, step: _sending ? widget.steps.length : math.max(0, _step), total: widget.steps.length, kind: running && !_sending ? widget.steps[_step] : null)),
          if (running && !_sending && _count > 0)
            Center(child: Text('$_count', style: const TextStyle(fontSize: 84, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(blurRadius: 14)]))),
        ]),
      ),
      Container(
        color: Colors.white,
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: SafeArea(
          top: false,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Semantics(
              liveRegion: true,
              child: Row(children: [
                Icon(_sending ? Icons.verified_user_outlined : info.$3, color: AppColors.deep, size: 34),
                const Gap(),
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_sending ? 'Mencocokkan wajah' : info.$1, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                  Text(_sending ? 'Tunggu sebentar' : info.$2, style: const TextStyle(color: AppColors.muted)),
                ])),
              ]),
            ),
            const Gap(14),
            FilledButton(onPressed: running || _sending ? null : _start, child: Text(running || _sending ? 'Ikuti petunjuk di atas' : 'Mulai')),
          ]),
        ),
      ),
    ]);
  }
}

/// Bingkai kapur. Tiap gerakan yang selesai menebalkan bagiannya, dan arah berikutnya digambar di kamera.
class _ChalkPainter extends CustomPainter {
  _ChalkPainter(this.t, {required this.step, required this.total, required this.kind}) : super(repaint: t);
  final Animation<double> t;
  final int step, total;
  final String? kind;
  @override
  void paint(Canvas canvas, Size size) {
    final w = math.min(size.width * .7, size.height * .62), oval = Rect.fromCenter(center: size.center(Offset(0, -size.height * .02)), width: w, height: w * 1.3);
    canvas.drawPath(Path()..fillType = PathFillType.evenOdd..addRect(Offset.zero & size)..addOval(oval), Paint()..color = const Color(0x8C17324A));
    const top = -math.pi / 2;
    pencil(canvas, arc(oval, top, 2 * math.pi, 40), Colors.white.withValues(alpha: .8), width: 3, seed: 11);
    if (step > 0) pencil(canvas, arc(oval, top, 2 * math.pi * step / total, 40), const Color(0xFFFFD25E), width: 7, seed: 14);
    // Dua ayunan lalu jeda, seperti orang menunjuk.
    final k = t.value < .7 ? math.sin(t.value / .7 * 2 * math.pi).abs() : 0.0;
    const chalk = Color(0xFFFFF3D0);
    if (kind == 'TURN_LEFT' || kind == 'TURN_RIGHT') {
      final s = kind == 'TURN_LEFT' ? -1.0 : 1.0, y = oval.top - 20, x = oval.center.dx + s * (16 + 20 * k);
      final tip = Offset(x + s * 34, y);
      pencil(canvas, [Offset(x - s * 34, y + 7), Offset(x, y - 5), tip], chalk, width: 6, seed: 3);
      pencil(canvas, [tip + Offset(-s * 15, -13), tip, tip + Offset(-s * 13, 14)], chalk, width: 6, seed: 5);
    } else if (kind == 'SMILE') {
      pencil(canvas, arc(Rect.fromCenter(center: Offset(oval.center.dx, oval.top - 38), width: 66, height: 34 + 16 * k), .25, math.pi - .5), chalk, width: 6, seed: 8);
    }
  }

  @override
  bool shouldRepaint(_ChalkPainter old) => old.step != step || old.kind != kind;
}
