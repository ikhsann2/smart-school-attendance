import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../themes/app_theme.dart';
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
    reduceMotion(context) ? _scan.stop() : _scan.repeat(reverse: true);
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
          AnimatedBuilder(animation: _scan, builder: (_, _) => CustomPaint(painter: _OvalPainter(_scan.value, running || _sending))),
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
                  Text(_sending ? 'Memeriksa wajah' : info.$1, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                  Text(_sending ? 'Tunggu sebentar' : info.$2, style: const TextStyle(color: AppColors.muted)),
                ])),
              ]),
            ),
            const Gap(14),
            LinearProgressIndicator(value: _sending ? null : (running ? (_step + 1) / widget.steps.length : 0), borderRadius: BorderRadius.circular(9), minHeight: 6, color: AppColors.primary, backgroundColor: AppColors.light),
            const Gap(14),
            FilledButton(onPressed: running || _sending ? null : _start, child: Text(running || _sending ? 'Ikuti petunjuk di atas' : 'Mulai')),
          ]),
        ),
      ),
    ]);
  }
}

class _OvalPainter extends CustomPainter {
  _OvalPainter(this.t, this.active);
  final double t;
  final bool active;
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width * .68, oval = Rect.fromCenter(center: size.center(Offset(0, -size.height * .02)), width: w, height: (w * 1.32).clamp(0.0, size.height * .86));
    canvas.drawPath(Path()..fillType = PathFillType.evenOdd..addRect(Offset.zero & size)..addOval(oval), Paint()..color = const Color(0x99102A43));
    canvas.drawOval(oval, Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = active ? AppColors.primary : Colors.white);
    if (!active) return;
    canvas.save();
    canvas.clipPath(Path()..addOval(oval));
    final y = oval.top + oval.height * t;
    canvas.drawRect(Rect.fromLTWH(oval.left, y - 26, oval.width, 26), Paint()..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0x0038A7F5), Color(0x9938A7F5)]).createShader(Rect.fromLTWH(oval.left, y - 26, oval.width, 26)));
    canvas.restore();
  }

  @override
  bool shouldRepaint(_OvalPainter old) => old.t != t || old.active != active;
}
