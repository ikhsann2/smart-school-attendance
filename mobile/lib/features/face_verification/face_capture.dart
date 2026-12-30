import 'dart:async';
import 'dart:math' as math;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_mlkit_face_detection/google_mlkit_face_detection.dart';
import 'package:screen_brightness/screen_brightness.dart';

import '../../themes/app_theme.dart';
import '../../widgets/scene.dart';
import '../../widgets/ui.dart';
import 'face_guide.dart';

const faceSteps = {
  'FRONT': ('Lihat lurus ke kamera', 'Wajah netral, jangan tersenyum', Icons.face),
  'TURN_LEFT': ('Toleh ke kiri', 'Putar kepala sedikit ke kiri Anda', Icons.arrow_back),
  'TURN_RIGHT': ('Toleh ke kanan', 'Putar kepala sedikit ke kanan Anda', Icons.arrow_forward),
  'SMILE': ('Tersenyum', 'Lihat lurus, lalu tersenyum lebar', Icons.sentiment_very_satisfied),
};

enum _Phase { live, manual, counting, sending, failed }

/// Kamera wajah. Di Android wajah dibaca langsung di ponsel dan foto diambil sendiri saat posisinya pas.
/// Di web, atau bila pembacaan langsung tidak jalan, foto diambil dengan hitungan mundur.
/// Foto hanya di memori, tidak masuk galeri.
class FaceCapture extends StatefulWidget {
  const FaceCapture({super.key, required this.steps, required this.onDone});
  final List<String> steps;
  final Future<void> Function(List<Uint8List> frames) onDone;
  @override
  State<FaceCapture> createState() => _FaceCaptureState();
}

class _FaceCaptureState extends State<FaceCapture> with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  static final _canDetect = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  CameraController? _cam;
  FaceDetector? _detector;
  final _guide = FaceGuide();
  final _frames = <Uint8List>[];
  _Phase _phase = _canDetect ? _Phase.live : _Phase.manual;
  String? _error, _hint;
  int _count = 0, _reopened = 0;
  bool _opening = false, _reading = false, _away = false;
  DateTime _lastFrame = DateTime.now(), _progress = DateTime.now();
  Timer? _watch;
  late final _scan = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800));

  int get _step => math.min(_frames.length, widget.steps.length - 1);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_canDetect) {
      _detector = FaceDetector(options: FaceDetectorOptions(enableClassification: true, minFaceSize: .25, performanceMode: FaceDetectorMode.fast));
      _watch = Timer.periodic(const Duration(seconds: 1), (_) => _checkCamera());
    }
    _bright(true);
    _open();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion(context) ? _scan.stop() : _scan.repeat();
  }

  /// Layar dibuat paling terang selama kamera wajah terbuka, lalu dikembalikan.
  Future<void> _bright(bool on) async {
    if (kIsWeb) return;
    try {
      final s = ScreenBrightness.instance;
      on ? await s.setApplicationScreenBrightness(1) : await s.resetApplicationScreenBrightness();
    } catch (_) {
      // Tidak semua ponsel mengizinkan; absen tetap bisa berjalan.
    }
  }

  Future<void> _open() async {
    if (_opening || !mounted) return;
    _opening = true;
    CameraController? c;
    try {
      await _close();
      final all = await availableCameras();
      if (all.isEmpty) throw CameraException('none', 'Kamera tidak ditemukan');
      final front = all.where((c) => c.lensDirection == CameraLensDirection.front);
      c = CameraController(front.isEmpty ? all.first : front.first, ResolutionPreset.high, enableAudio: false, imageFormatGroup: _canDetect ? ImageFormatGroup.nv21 : ImageFormatGroup.jpeg);
      await c.initialize();
      if (!mounted || _away) {
        await c.dispose();
        return;
      }
      _lastFrame = _progress = DateTime.now();
      if (_canDetect) await c.startImageStream(_onFrame);
      setState(() { _cam = c; _error = null; });
      // Cahaya diukur di wajah, bukan di latar, supaya wajah tidak gelap saat membelakangi cahaya.
      unawaited(c.setExposurePoint(const Offset(.5, .45)).catchError((Object _) {}));
    } on CameraException catch (e) {
      unawaited(c?.dispose().catchError((Object _) {}));
      if (mounted) setState(() => _error = e.code.contains('Denied') ? 'Izin kamera ditolak. Aktifkan lewat pengaturan ponsel.' : 'Kamera tidak dapat dibuka (${e.description ?? e.code})');
    } finally {
      _opening = false;
    }
  }

  Future<void> _close() async {
    final c = _cam;
    if (c == null) return;
    if (mounted) setState(() => _cam = null);
    await c.dispose().catchError((Object _) {});
  }

  /// Bila gambar berhenti mengalir (misalnya kamera direbut aplikasi lain), kamera dibuka ulang sendiri.
  void _checkCamera() {
    if (_away || _opening || _error != null || _phase != _Phase.live || _cam == null) return;
    final now = DateTime.now();
    if (now.difference(_lastFrame).inSeconds >= 3) {
      if (_reopened++ < 3) {
        _open();
      } else {
        setState(() => _error = 'Kamera tidak mengirim gambar. Tutup aplikasi lain yang memakai kamera, lalu coba lagi.');
      }
    } else {
      setState(() {}); // tombol cara manual muncul setelah beberapa saat
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _away = true;
      if (_phase == _Phase.live) _restart();
      _close();
    } else if (state == AppLifecycleState.resumed && _away) {
      _away = false;
      _open();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _watch?.cancel();
    _scan.dispose();
    _cam?.dispose();
    _detector?.close();
    _bright(false);
    super.dispose();
  }

  void _restart() {
    _frames.clear();
    _guide.reset();
    _hint = null;
    _progress = DateTime.now();
  }

  int _rotation(CameraController c) {
    final turned = const {DeviceOrientation.portraitUp: 0, DeviceOrientation.landscapeLeft: 90, DeviceOrientation.portraitDown: 180, DeviceOrientation.landscapeRight: 270}[c.value.deviceOrientation]!;
    final s = c.description.sensorOrientation;
    return c.description.lensDirection == CameraLensDirection.front ? (s + turned) % 360 : (s - turned + 360) % 360;
  }

  Future<void> _onFrame(CameraImage image) async {
    _lastFrame = DateTime.now();
    final cam = _cam;
    if (_reading || cam == null || !mounted || _phase != _Phase.live) return;
    _reading = true;
    try {
      if (image.planes.length != 1) throw const FormatException('bukan NV21');
      final bytes = image.planes.first.bytes, w = image.width, h = image.height, stride = bytes.length * 2 ~/ (h * 3), rotation = _rotation(cam);
      final light = brightness(bytes, w, h, stride);
      final found = await _detector!.processImage(InputImage.fromBytes(
        bytes: bytes,
        metadata: InputImageMetadata(size: Size(stride.toDouble(), h.toDouble()), rotation: InputImageRotationValue.fromRawValue(rotation)!, format: InputImageFormat.nv21, bytesPerRow: stride),
      ));
      if (!mounted || _phase != _Phase.live) return;
      final upW = rotation % 180 == 0 ? w : h, upH = rotation % 180 == 0 ? h : w;
      final hint = _guide.check(widget.steps[_step], [
        for (final f in found)
          LiveFace(
            yaw: f.headEulerAngleY ?? 0, pitch: f.headEulerAngleX ?? 0, roll: f.headEulerAngleZ ?? 0, smile: f.smilingProbability ?? 0,
            size: f.boundingBox.width / upW, x: f.boundingBox.center.dx / upW, y: f.boundingBox.center.dy / upH,
          ),
      ], light);
      if (hint != null) {
        if (hint != _hint) setState(() => _hint = hint);
        return;
      }
      final box = found.single.boundingBox, side = math.max(box.width, box.height) * 2.6;
      final jpg = await compute(cropFace, (nv21: bytes, width: w, height: h, stride: stride, rotation: rotation, left: box.center.dx - side / 2, top: box.center.dy - side / 2, size: side));
      if (!mounted || _phase != _Phase.live) return;
      unawaited(HapticFeedback.mediumImpact());
      _guide.next();
      setState(() { _frames.add(jpg); _hint = null; _progress = DateTime.now(); });
      if (_frames.length == widget.steps.length) await _send();
    } catch (e) {
      debugPrint('Pembacaan wajah langsung gagal: $e');
      if (mounted && _phase == _Phase.live && DateTime.now().difference(_progress).inSeconds > 5) setState(() { _restart(); _phase = _Phase.manual; });
    } finally {
      _reading = false;
    }
  }

  Future<void> _send() async {
    setState(() => _phase = _Phase.sending);
    await widget.onDone([..._frames]);
    // Bila berhasil, halaman ini sudah diganti.
    if (mounted) setState(() { _restart(); _phase = _Phase.failed; });
  }

  Future<void> _countdown() async {
    final cam = _cam;
    if (cam == null) return;
    setState(() { _restart(); _phase = _Phase.counting; });
    try {
      if (cam.value.isStreamingImages) await cam.stopImageStream();
      for (var i = 0; i < widget.steps.length; i++) {
        for (var n = i == 0 ? 2 : 3; n > 0; n--) {
          if (!mounted || _cam != cam) return;
          setState(() => _count = n);
          await Future<void>.delayed(const Duration(milliseconds: 800));
        }
        if (!mounted || _cam != cam) return;
        setState(() => _count = 0);
        final shot = await (await cam.takePicture()).readAsBytes();
        if (!mounted) return;
        setState(() => _frames.add(shot));
      }
      await _send();
    } on CameraException {
      if (mounted) toast(context, 'Foto gagal diambil. Coba lagi', error: true);
    } finally {
      if (mounted && _phase == _Phase.counting) setState(() { _restart(); _phase = _Phase.manual; });
    }
  }

  void _again() {
    if (!_canDetect || !(_cam?.value.isStreamingImages ?? false)) {
      setState(() => _phase = _Phase.manual);
      return;
    }
    setState(() { _restart(); _phase = _Phase.live; });
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) return EmptyState(_error!, icon: Icons.no_photography_outlined, action: FilledButton(onPressed: () { _reopened = 0; _open(); }, child: const Text('Coba lagi')));
    final cam = _cam;
    if (cam == null) return const ColoredBox(color: Colors.white, child: Center(child: CircularProgressIndicator()));
    final sending = _phase == _Phase.sending, guiding = _phase == _Phase.live || _phase == _Phase.counting, info = faceSteps[widget.steps[_step]]!;
    final slow = _phase == _Phase.live && DateTime.now().difference(_progress).inSeconds >= 15;
    return ColoredBox(
      color: Colors.white,
      child: Column(children: [
        Expanded(
          child: Stack(fit: StackFit.expand, children: [
            ClipRect(
              child: FittedBox(
                fit: BoxFit.cover,
                child: SizedBox(width: cam.value.previewSize?.height ?? 480, height: cam.value.previewSize?.width ?? 640, child: CameraPreview(cam)),
              ),
            ),
            CustomPaint(painter: _ChalkPainter(_scan, step: _frames.length, total: widget.steps.length, kind: guiding ? widget.steps[_step] : null)),
            if (_phase == _Phase.counting && _count > 0)
              Center(child: Text('$_count', style: const TextStyle(fontSize: 84, fontWeight: FontWeight.w800, color: Colors.white, shadows: [Shadow(blurRadius: 14)]))),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
          child: SafeArea(
            top: false,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Semantics(
                liveRegion: true,
                child: Row(children: [
                  Icon(sending ? Icons.verified_user_outlined : info.$3, color: AppColors.deep, size: 34),
                  const Gap(),
                  Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(sending ? 'Mencocokkan wajah' : _phase == _Phase.failed ? 'Belum berhasil' : info.$1, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700)),
                    Text(sending ? 'Tunggu sebentar' : _phase == _Phase.failed ? 'Ulangi dengan wajah menghadap cahaya' : _hint ?? info.$2, style: const TextStyle(color: AppColors.muted)),
                  ])),
                  if (guiding || sending) Text('${_frames.length}/${widget.steps.length}', style: const TextStyle(fontWeight: FontWeight.w800, color: AppColors.muted)),
                ]),
              ),
              if (_phase == _Phase.failed) ...[const Gap(14), FilledButton(onPressed: _again, child: const Text('Coba lagi'))],
              if (_phase == _Phase.manual) ...[const Gap(14), FilledButton(onPressed: _countdown, child: const Text('Mulai'))],
              if (slow) ...[const Gap(14), OutlinedButton(onPressed: _countdown, child: const Text('Pakai hitungan mundur'))],
            ]),
          ),
        ),
      ]),
    );
  }
}

/// Kertas putih di sekeliling wajah: selain bingkai, ikut menerangi wajah seperti lampu.
/// Tiap gerakan yang selesai menebalkan bagiannya, dan arah berikutnya digambar di atasnya.
class _ChalkPainter extends CustomPainter {
  _ChalkPainter(this.t, {required this.step, required this.total, required this.kind}) : super(repaint: t);
  final Animation<double> t;
  final int step, total;
  final String? kind;
  @override
  void paint(Canvas canvas, Size size) {
    final w = math.min(size.width * .76, size.height * .62), oval = Rect.fromCenter(center: size.center(Offset(0, size.height * .02)), width: w, height: w * 1.3);
    canvas.drawPath(Path()..fillType = PathFillType.evenOdd..addRect(Offset.zero & size)..addOval(oval), Paint()..color = Colors.white);
    const top = -math.pi / 2;
    pencil(canvas, arc(oval, top, 2 * math.pi, 40), AppColors.deep.withValues(alpha: .6), width: 3, seed: 11);
    if (step > 0) pencil(canvas, arc(oval, top, 2 * math.pi * step / total, 40), AppColors.success, width: 8, seed: 14);
    // Dua ayunan lalu jeda, seperti orang menunjuk.
    final k = t.value < .7 ? math.sin(t.value / .7 * 2 * math.pi).abs() : 0.0;
    const chalk = AppColors.deep;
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
