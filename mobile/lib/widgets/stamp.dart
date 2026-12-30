import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../themes/app_theme.dart';
import 'scene.dart';
import 'ui.dart';

/// Cetakan cap: bingkai ganda, tinta tidak rata, sedikit miring.
class StampMark extends StatelessWidget {
  const StampMark(this.text, {super.key, this.color = AppColors.ink, this.angle = -.12, this.size = 1, this.below});
  final String text;
  final String? below;
  final Color color;
  final double angle, size;

  factory StampMark.of(String status, {bool out = false, double size = 1, String? below}) => StampMark(
        out ? 'PULANG' : status == 'LATE' ? 'TERLAMBAT' : 'HADIR',
        color: out ? AppColors.deep : status == 'LATE' ? const Color(0xFFB36B00) : const Color(0xFF11794F),
        angle: out ? .07 : status == 'LATE' ? -.09 : -.13, size: size, below: below,
      );

  @override
  Widget build(BuildContext context) => Transform.rotate(
        angle: angle,
        child: CustomPaint(
          foregroundPainter: _Ink(text.hashCode),
          child: CustomPaint(
            painter: _StampFrame(color, text.length),
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: 15 * size, vertical: 9 * size),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(text, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 18 * size, height: 1.1, fontWeight: FontWeight.w800, letterSpacing: 2.2 * size, color: color)),
                if (below != null) Text(below!, textScaler: TextScaler.noScaling, style: TextStyle(fontSize: 10.5 * size, fontWeight: FontWeight.w700, letterSpacing: 1.1, color: color)),
              ]),
            ),
          ),
        ),
      );
}

class _StampFrame extends CustomPainter {
  _StampFrame(this.color, this.seed);
  final Color color;
  final int seed;
  @override
  void paint(Canvas canvas, Size size) {
    List<Offset> box(double i) => [Offset(i, i), Offset(size.width - i, i), Offset(size.width - i, size.height - i), Offset(i, size.height - i), Offset(i, i)];
    pencil(canvas, box(1), color, width: 2.8, seed: seed);
    pencil(canvas, box(5), color, width: 1.1, seed: seed + 9);
  }

  @override
  bool shouldRepaint(_StampFrame old) => old.color != color;
}

/// Bintik kertas yang tidak terkena tinta.
class _Ink extends CustomPainter {
  _Ink(this.seed);
  final int seed;
  @override
  void paint(Canvas canvas, Size size) {
    final r = math.Random(seed), p = Paint()..color = AppColors.paper.withValues(alpha: .8);
    for (var i = 0; i < size.width * size.height / 85; i++) {
      canvas.drawCircle(Offset(r.nextDouble() * size.width, r.nextDouble() * size.height), .3 + r.nextDouble() * .85, p);
    }
  }

  @override
  bool shouldRepaint(_Ink old) => false;
}

/// Kartu absen kertas dengan lubang gantungan dan kolom Masuk dan Pulang.
class TimeCard extends StatelessWidget {
  const TimeCard({super.key, required this.title, required this.checkIn, required this.checkOut, this.status, this.inStamp, this.outStamp});
  final String title;
  final String? checkIn, checkOut, status;
  final Widget? inStamp, outStamp;

  @override
  Widget build(BuildContext context) => CustomPaint(
        painter: _CardPainter(),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 34, 20, 16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.text)),
            const Gap(10),
            CustomPaint(
              painter: _Rule(),
              child: IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Expanded(child: _Slot('Masuk', checkIn, inStamp ?? (checkIn == null ? null : StampMark.of(status ?? 'PRESENT', size: .72)))),
                  const VerticalDivider(width: 1, color: AppColors.cardLine),
                  Expanded(child: _Slot('Pulang', checkOut, outStamp ?? (checkOut == null ? null : StampMark.of('PRESENT', out: true, size: .72)))),
                ]),
              ),
            ),
          ]),
        ),
      );
}

class _Slot extends StatelessWidget {
  const _Slot(this.label, this.time, this.stamp);
  final String label;
  final String? time;
  final Widget? stamp;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
        child: Column(children: [
          Text(label, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          Text(time ?? '--:--', style: TextStyle(fontSize: 27, height: 1.25, fontWeight: FontWeight.w800, color: time == null ? AppColors.cardLine : AppColors.text, fontFeatures: const [FontFeature.tabularFigures()])),
          SizedBox(height: 48, child: Center(child: stamp == null ? null : FittedBox(fit: BoxFit.scaleDown, child: Padding(padding: const EdgeInsets.all(5), child: stamp)))),
        ]),
      );
}

final CustomPainter cardPainter = _CardPainter();

class _CardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final hole = Rect.fromCenter(center: Offset(size.width / 2, 18), width: 44, height: 11);
    final card = Path.combine(PathOperation.difference, Path()..addRRect(RRect.fromRectAndRadius(Offset.zero & size, const Radius.circular(7))), Path()..addRRect(RRect.fromRectAndRadius(hole, const Radius.circular(6))));
    canvas.drawPath(card.shift(const Offset(0, 5)), Paint()..color = const Color(0x24102A43)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7));
    canvas.drawPath(card, Paint()..color = AppColors.paper);
    canvas.drawPath(card, Paint()..color = AppColors.cardLine..style = PaintingStyle.stroke);
    // Serat kertas.
    final r = math.Random(7), p = Paint()..color = const Color(0x0F7A5B2E)..strokeWidth = .8;
    for (var i = 0; i < 60; i++) {
      final o = Offset(r.nextDouble() * size.width, 32 + r.nextDouble() * (size.height - 36));
      canvas.drawLine(o, o + Offset(3 + r.nextDouble() * 6, r.nextDouble() * 2 - 1), p);
    }
  }

  @override
  bool shouldRepaint(_CardPainter old) => false;
}

class _Rule extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    pencil(canvas, [Offset.zero, Offset(size.width, 0)], AppColors.cardLine, width: 1.4, seed: 5);
  }

  @override
  bool shouldRepaint(_Rule old) => false;
}

/// Menjatuhkan cap ke [child]. Kartu tertekan tepat saat cap menyentuh kertas.
class StampDrop extends StatefulWidget {
  const StampDrop({super.key, required this.builder});
  final Widget Function(BuildContext context, Widget Function(Widget stamp) stamped) builder;
  @override
  State<StampDrop> createState() => _StampDropState();
}

class _StampDropState extends State<StampDrop> with SingleTickerProviderStateMixin {
  static const _hit = .56; // cap menyentuh kertas
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 980));
  bool _buzzed = false, _started = false;

  @override
  void initState() {
    super.initState();
    _c.addListener(() {
      if (!_buzzed && _c.value >= _hit) {
        _buzzed = true;
        HapticFeedback.heavyImpact();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    reduceMotion(context) ? _c.value = 1 : _c.forward();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  Widget _stamped(Widget stamp) => AnimatedBuilder(
        animation: _c,
        child: stamp,
        builder: (_, child) {
          // Diam sejenak, jatuh makin cepat, memipih sedikit, lalu diangkat.
          final fall = Curves.easeInCubic.transform(((_c.value - (_hit - .18)) / .18).clamp(0.0, 1.0));
          final after = ((_c.value - _hit) / .16).clamp(0.0, 1.0), squash = _c.value < _hit ? 0.0 : .07 * math.sin(math.pi * after);
          return Opacity(opacity: fall == 0 ? 0 : (.35 + .65 * fall), child: Transform.scale(scale: 2.7 - 1.7 * fall - squash, child: Transform.rotate(angle: .22 * (1 - fall), child: child)));
        },
      );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        child: widget.builder(context, _stamped),
        builder: (_, child) {
          final a = ((_c.value - _hit) / (1 - _hit)).clamp(0.0, 1.0), push = _c.value < _hit ? 0.0 : math.exp(-5 * a) * math.cos(a * 15);
          return Transform.translate(offset: Offset(0, 9 * push), child: Transform.rotate(angle: .012 * push, child: child));
        },
      );
}

/// Tombol dengan ketebalan: turun saat ditekan, naik saat dilepas.
class PushButton extends StatefulWidget {
  const PushButton({super.key, required this.label, required this.icon, required this.onPressed});
  final String label;
  final IconData icon;
  final VoidCallback onPressed;
  @override
  State<PushButton> createState() => _PushButtonState();
}

class _PushButtonState extends State<PushButton> {
  bool _down = false;
  void _set(bool v) => setState(() => _down = v);
  @override
  Widget build(BuildContext context) {
    const depth = 7.0;
    return Semantics(container: true, 
      button: true, label: widget.label, excludeSemantics: true, onTap: widget.onPressed,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        actions: {ActivateIntent: CallbackAction<ActivateIntent>(onInvoke: (_) { widget.onPressed(); return null; })},
        child: GestureDetector(
          onTapDown: (_) { _set(true); HapticFeedback.lightImpact(); },
          onTapCancel: () => _set(false),
          onTapUp: (_) { _set(false); widget.onPressed(); },
          child: Container(
            padding: const EdgeInsets.only(bottom: depth),
            decoration: BoxDecoration(color: const Color(0xFF0E4A7B), borderRadius: BorderRadius.circular(16)),
            child: AnimatedContainer(
              duration: Duration(milliseconds: _down ? 40 : 130), curve: Curves.easeOut,
              transform: Matrix4.translationValues(0, _down ? depth - 1 : 0, 0),
              constraints: const BoxConstraints(minHeight: 66), padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12), alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.deep, borderRadius: BorderRadius.circular(16)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [Icon(widget.icon, color: Colors.white, size: 27), const Gap(), Flexible(child: Text(widget.label, style: const TextStyle(color: Colors.white, fontSize: 21, fontWeight: FontWeight.w800)))]),
            ),
          ),
        ),
      ),
    );
  }
}

/// Menu bawah dengan garis pensil di bawah pilihan aktif.
class PencilNav extends StatelessWidget {
  const PencilNav({super.key, required this.index, required this.onTap, required this.items});
  final int index;
  final ValueChanged<int> onTap;
  final List<(IconData, String)> items;
  @override
  Widget build(BuildContext context) => Material(
        color: Colors.white,
        child: SafeArea(
          top: false,
          child: Container(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.line))),
            child: Row(children: [
              for (final (i, it) in items.indexed)
                Expanded(
                  child: Semantics(
                    selected: i == index, button: true,
                    child: InkWell(
                      onTap: () => onTap(i),
                      child: Padding(
                        padding: const EdgeInsets.only(top: 9, bottom: 7),
                        child: Column(mainAxisSize: MainAxisSize.min, children: [
                          Icon(it.$1, color: i == index ? AppColors.deep : AppColors.muted),
                          const Gap(2),
                          Text(it.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: i == index ? FontWeight.w800 : FontWeight.w600, color: i == index ? AppColors.deep : AppColors.muted)),
                          SizedBox(
                            height: 8, width: 54,
                            child: i != index ? null : TweenAnimationBuilder<double>(
                              key: ValueKey(index), tween: Tween(begin: 0, end: 1), duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 260), curve: Curves.easeInOut,
                              builder: (_, v, _) => CustomPaint(painter: _Underline(v, i)),
                            ),
                          ),
                        ]),
                      ),
                    ),
                  ),
                ),
            ]),
          ),
        ),
      );
}

class _Underline extends CustomPainter {
  _Underline(this.v, this.seed);
  final double v;
  final int seed;
  @override
  void paint(Canvas canvas, Size size) => pencil(canvas, [const Offset(2, 5), Offset(size.width * .55, 3.4), Offset(size.width - 2, 4.6)], AppColors.primary, width: 3, seed: seed + 3, upTo: v);
  @override
  bool shouldRepaint(_Underline old) => old.v != v;
}

/// Tiga langkah pendaftaran sebagai jalan setapak.
class StepPath extends StatelessWidget {
  const StepPath(this.step, {super.key});
  final int step;
  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Langkah $step dari 3',
        excludeSemantics: true,
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: math.max(0, step - 2) / 2, end: (step - 1) / 2), duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 620), curve: Curves.easeInOut,
          builder: (_, v, _) => SizedBox(
            height: 62,
            child: CustomPaint(
              painter: _PathPainter(v),
              child: Row(crossAxisAlignment: CrossAxisAlignment.end, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
                for (final (i, t) in ['Kode', 'Data diri', 'Wajah'].indexed) SizedBox(width: 72, child: Text(t, textAlign: TextAlign.center, style: TextStyle(fontSize: 13, fontWeight: i == step - 1 ? FontWeight.w800 : FontWeight.w600, color: i < step ? AppColors.deep : AppColors.muted))),
              ]),
            ),
          ),
        ),
      );
}

class _PathPainter extends CustomPainter {
  _PathPainter(this.v);
  final double v;
  @override
  void paint(Canvas canvas, Size size) {
    final a = const Offset(36, 24), c = Offset(size.width - 36, 24), b = Offset(size.width / 2, 24);
    final line = [a, Offset((a.dx + b.dx) / 2, 13), b, Offset((b.dx + c.dx) / 2, 33), c];
    pencil(canvas, line, AppColors.line, width: 5, seed: 2);
    pencil(canvas, line, AppColors.primary, width: 5, seed: 2, upTo: v);
    for (final (i, o) in [a, b, c].indexed) {
      final on = v >= i / 2 - .02;
      canvas.drawCircle(o, 11, Paint()..color = on ? AppColors.deep : Colors.white);
      pencil(canvas, arc(Rect.fromCircle(center: o, radius: 11), -1.4, 2 * math.pi + .25), on ? AppColors.deep : AppColors.neutral, width: 2, seed: i + 30);
      if (v > i / 2 + .02) pencil(canvas, [o + const Offset(-4.5, 0), o + const Offset(-1, 4), o + const Offset(5.5, -4.5)], Colors.white, width: 2.4, seed: i);
    }
  }

  @override
  bool shouldRepaint(_PathPainter old) => old.v != v;
}
