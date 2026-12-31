import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../themes/app_theme.dart';
import 'ui.dart';

const _yellow = Color(0xFFFFC83D);

/// Logo NexaPresensi: huruf N yang kaki kanannya menjadi orang yang hadir.
class NexaMark extends StatelessWidget {
  const NexaMark({super.key, this.size = 40, this.color = Colors.white});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => ExcludeSemantics(child: CustomPaint(size: Size.square(size), painter: _MarkPainter(color)));
}

/// Logo dan nama berdampingan.
class NexaBrand extends StatelessWidget {
  const NexaBrand({super.key, this.size = 24, this.color = AppColors.deep});
  final double size;
  final Color color;
  @override
  Widget build(BuildContext context) => FittedBox(fit: BoxFit.scaleDown, alignment: Alignment.centerLeft, child: Row(mainAxisSize: MainAxisSize.min, children: [
        NexaMark(size: size * 1.45, color: color), Gap(size * .3),
        Text('NexaPresensi', style: TextStyle(fontSize: size, fontWeight: FontWeight.w800, letterSpacing: -.4, color: color)),
      ]));
}

class _MarkPainter extends CustomPainter {
  const _MarkPainter(this.color, {this.line = 1, this.head = 1});
  final Color color;
  /// Bagian garis yang sudah tergambar, dan posisi jatuh kepala (0 di atas, 1 di tempatnya).
  final double line, head;
  static final _n = Path()..moveTo(168, 362)..lineTo(168, 158)..lineTo(344, 362)..lineTo(344, 248);
  @override
  void paint(Canvas canvas, Size size) {
    // Kotak gambar 304 satuan di sekitar tanda, dari kanvas asli 512.
    canvas.scale(size.width / 304);
    canvas.translate(-108, -104);
    if (line > 0) {
      final m = _n.computeMetrics().first;
      canvas.drawPath(line >= 1 ? _n : m.extractPath(0, m.length * line), Paint()..color = color..style = PaintingStyle.stroke..strokeWidth = 60..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round);
    }
    if (head > 0) canvas.drawCircle(Offset(344, 158 - 230 * (1 - head)), 38, Paint()..color = _yellow.withValues(alpha: math.min(1, head * 4)));
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.line != line || old.head != head || old.color != color;
}

/// Pembuka aplikasi: N ditulis dalam satu tarikan, kepala jatuh ke tempatnya, lalu nama keluar dari balik logo.
/// Setelah itu lembar biru ditarik ke atas, begitu [ready].
class SplashOverlay extends StatefulWidget {
  const SplashOverlay({super.key, required this.ready, required this.onDone});
  final bool ready;
  final VoidCallback onDone;
  @override
  State<SplashOverlay> createState() => _SplashOverlayState();
}

class _SplashOverlayState extends State<SplashOverlay> with TickerProviderStateMixin {
  late final _in = AnimationController(vsync: this, duration: const Duration(milliseconds: 2000));
  late final _out = AnimationController(vsync: this, duration: const Duration(milliseconds: 460));
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (reduceMotion(context)) _in.value = .8;
    _in.forward().whenComplete(_leave);
    _out.addStatusListener((s) { if (s == AnimationStatus.completed) widget.onDone(); });
  }

  @override
  void didUpdateWidget(SplashOverlay old) {
    super.didUpdateWidget(old);
    _leave();
  }

  void _leave() {
    if (mounted && widget.ready && _in.isCompleted && !_out.isAnimating && !_out.isCompleted) _out.forward();
  }

  @override
  void dispose() {
    _in.dispose();
    _out.dispose();
    super.dispose();
  }

  double _part(double a, double b, Curve c) => c.transform(((_in.value - a) / (b - a)).clamp(0.0, 1.0));

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: Listenable.merge([_in, _out]),
        builder: (context, _) {
          final up = Curves.easeInOutCubic.transform(_out.value), name = _part(.6, .84, Curves.easeOutQuart);
          return FractionalTranslation(
            translation: Offset(0, -1.12 * up),
            child: CustomPaint(
              painter: _SheetPainter(up),
              child: Center(
                child: Semantics(
                  label: 'NexaPresensi', excludeSemantics: true,
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: FittedBox(
                      child: Row(mainAxisSize: MainAxisSize.min, children: [
                        CustomPaint(size: const Size.square(92), painter: _MarkPainter(Colors.white, line: _part(0, .4, Curves.easeInOutCubic), head: _part(.36, .6, Curves.bounceOut))),
                        ClipRect(
                          child: Align(
                            alignment: Alignment.centerRight, widthFactor: name,
                            child: const Padding(
                              padding: EdgeInsets.only(left: 14),
                              child: Text('NexaPresensi', style: TextStyle(fontFamily: 'PlusJakartaSans', fontSize: 40, fontWeight: FontWeight.w800, letterSpacing: -.8, color: Colors.white, decoration: TextDecoration.none)),
                            ),
                          ),
                        ),
                      ]),
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      );
}

/// Lembar biru yang tepi bawahnya melengkung saat ditarik.
class _SheetPainter extends CustomPainter {
  const _SheetPainter(this.up);
  final double up;
  @override
  void paint(Canvas canvas, Size size) {
    final bend = math.sin(up * math.pi) * size.height * .11;
    canvas.drawPath(
      Path()..lineTo(size.width, 0)..lineTo(size.width, size.height)..quadraticBezierTo(size.width / 2, size.height + bend, 0, size.height)..close(),
      Paint()..color = AppColors.deep,
    );
  }

  @override
  bool shouldRepaint(_SheetPainter old) => old.up != up;
}
