import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../themes/app_theme.dart';
import 'ui.dart';

/// Angka acak tetap untuk satu bentuk, supaya garis goyah tetapi tidak berkedip.
double _wob(int seed) {
  final v = math.sin(seed * 127.1 + 311.7) * 43758.5453;
  return (v - v.floorToDouble()) * 2 - 1;
}

/// Garis pensil: bergelombang sedikit dan ketebalannya berubah sepanjang goresan.
void pencil(Canvas canvas, List<Offset> points, Color color, {double width = 2.4, int seed = 1, double upTo = 1}) {
  if (points.length < 2 || upTo <= 0) return;
  final path = Path()..moveTo(points.first.dx, points.first.dy);
  var n = seed;
  for (var i = 1; i < points.length; i++) {
    final a = points[i - 1], b = points[i], d = b - a, len = d.distance;
    if (len == 0) continue;
    final normal = Offset(-d.dy, d.dx) / len, sway = math.min(len * .03, 2.2);
    final m1 = a + d * .33 + normal * (_wob(n++) * sway), m2 = a + d * .66 + normal * (_wob(n++) * sway);
    path.cubicTo(m1.dx, m1.dy, m2.dx, m2.dy, b.dx, b.dy);
  }
  for (final m in path.computeMetrics()) {
    final total = m.length * upTo;
    const piece = 9.0;
    for (var s = 0.0, k = 0; s < total; s += piece, k++) {
      canvas.drawPath(
        m.extractPath(s, math.min(s + piece + .6, total)),
        Paint()..color = color..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeWidth = width * (1 + .22 * math.sin(k * .7 + seed) + .1 * _wob(seed + k)),
      );
    }
  }
}

List<Offset> arc(Rect r, double start, double sweep, [int n = 14]) => [
      for (var i = 0; i <= n; i++) r.center + Offset(math.cos(start + sweep * i / n) * r.width / 2, math.sin(start + sweep * i / n) * r.height / 2),
    ];

class _Sky {
  const _Sky(this.top, this.bottom, this.hill, this.dark);
  final Color top, bottom, hill;
  final bool dark;
}

_Sky _skyAt(double h) {
  const night = _Sky(Color(0xFF0F2F4F), Color(0xFF245A86), Color(0xFF1C4A5C), true);
  const dawn = _Sky(Color(0xFF7DBDEB), Color(0xFFFFE3C2), Color(0xFF7DB98B), false);
  const day = _Sky(Color(0xFF5BB6F4), Color(0xFFD6EEFD), Color(0xFF86C48C), false);
  const dusk = _Sky(Color(0xFF3F7FB5), Color(0xFFFFC79A), Color(0xFF5F9A7C), false);
  _Sky mix(_Sky a, _Sky b, double t) => _Sky(Color.lerp(a.top, b.top, t)!, Color.lerp(a.bottom, b.bottom, t)!, Color.lerp(a.hill, b.hill, t)!, t < .5 ? a.dark : b.dark);
  if (h < 4.5 || h >= 19) return night;
  if (h < 5.5) return mix(night, dawn, h - 4.5);
  if (h < 8) return mix(dawn, day, (h - 5.5) / 2.5);
  if (h < 16) return day;
  if (h < 18) return mix(day, dusk, (h - 16) / 2);
  return mix(dusk, night, h - 18);
}

/// true bila teks di atas langit harus terang.
bool skyIsDark(DateTime t) => _skyAt(t.hour + t.minute / 60).dark;

/// Halaman sekolah: langit sesuai jam, matahari atau bulan, awan, gedung, dan bendera.
class SchoolScene extends StatefulWidget {
  const SchoolScene({super.key, required this.time, this.height = 210, this.child});
  final DateTime time;
  final double height;
  final Widget? child;
  @override
  State<SchoolScene> createState() => _SchoolSceneState();
}

class _SchoolSceneState extends State<SchoolScene> with SingleTickerProviderStateMixin {
  // Satu putaran panjang; semua gerakan memakai kelipatan bulat agar sambungannya tidak terlihat.
  late final _c = AnimationController(vsync: this, duration: const Duration(seconds: 60), value: .1);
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
  Widget build(BuildContext context) => ConstrainedBox(
        constraints: BoxConstraints(minHeight: widget.height),
        child: Stack(children: [
          Positioned.fill(child: ExcludeSemantics(child: RepaintBoundary(child: ClipRect(child: CustomPaint(painter: _ScenePainter(_c, widget.time.hour + widget.time.minute / 60)))))),
          SizedBox(height: widget.height, width: double.infinity),
          ?widget.child,
        ]),
      );
}

class _ScenePainter extends CustomPainter {
  _ScenePainter(this.t, this.hour) : super(repaint: t);
  final Animation<double> t;
  final double hour;

  @override
  void paint(Canvas canvas, Size size) {
    final sky = _skyAt(hour), w = size.width, h = size.height, turn = t.value * 2 * math.pi, ground = h - 26;
    canvas.drawRect(Offset.zero & size, Paint()..shader = LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [sky.top, sky.bottom]).createShader(Offset.zero & size));

    // Matahari bergerak dari timur ke barat antara 05.30 dan 18.30; di luar itu bulan.
    final sunUp = hour >= 5.5 && hour < 18.5, p = sunUp ? (hour - 5.5) / 13 : ((hour + 5.5) % 24) / 11;
    // Lintasannya di sisi kanan supaya tidak menabrak tulisan di kiri atas.
    final orb = Offset(w * (.56 + .37 * p), ground - 34 - (h - 96) * math.sin(math.pi * p.clamp(0.0, 1.0)));
    if (sunUp) {
      canvas.drawCircle(orb, 17, Paint()..color = const Color(0xFFFFD25E));
      for (var i = 0; i < 9; i++) {
        final a = i * 2 * math.pi / 9 + .12 * math.sin(turn * 6 + i), dir = Offset(math.cos(a), math.sin(a));
        pencil(canvas, [orb + dir * 23, orb + dir * (30 + 3 * _wob(i))], const Color(0xFFFFD25E), width: 2.6, seed: i);
      }
    } else {
      canvas.drawPath(Path.combine(PathOperation.difference, Path()..addOval(Rect.fromCircle(center: orb, radius: 15)), Path()..addOval(Rect.fromCircle(center: orb + const Offset(7, -4), radius: 13))), Paint()..color = const Color(0xFFF4F1DE));
      for (var i = 0; i < 16; i++) {
        final tw = .45 + .4 * math.sin(turn * (5 + i % 4) + i * 1.7);
        canvas.drawCircle(Offset(w * (.5 + .5 * _wob(i + 40)), h * (.26 + .24 * _wob(i + 80))), 1.1 + .5 * _wob(i).abs(), Paint()..color = Colors.white.withValues(alpha: tw));
      }
    }

    // Awan: yang jauh lebih kecil dan lebih lambat.
    for (var i = 0; i < 3; i++) {
      final s = 1 - i * .22, span = w + 170, x = (w * (.15 + i * .36) + span * t.value * (2 - i.clamp(0, 1))) % span - 85, y = h * (.2 + .13 * i);
      final cloud = Path()
        ..addOval(Rect.fromCenter(center: Offset(x, y), width: 46 * s, height: 26 * s))
        ..addOval(Rect.fromCenter(center: Offset(x + 21 * s, y - 8 * s), width: 38 * s, height: 32 * s))
        ..addOval(Rect.fromCenter(center: Offset(x + 43 * s, y + 1 * s), width: 44 * s, height: 23 * s));
      canvas.drawPath(cloud, Paint()..color = Colors.white.withValues(alpha: sky.dark ? .13 : .82));
    }

    final hill = Path()..moveTo(0, ground - 12);
    hill.quadraticBezierTo(w * .2, ground - 36, w * .46, ground - 10);
    hill.quadraticBezierTo(w * .75, ground - 34, w, ground - 16);
    canvas.drawPath(hill..lineTo(w, h)..lineTo(0, h)..close(), Paint()..color = Color.lerp(sky.hill, sky.bottom, .45)!);

    _school(canvas, Offset(w - math.min(w * .3, 190), ground), sky);

    final grass = Path()..moveTo(0, ground);
    for (var x = 0.0; x <= w; x += 26) {
      grass.quadraticBezierTo(x + 13, ground - 3 + 3 * _wob(x.toInt()), x + 26, ground + 1.5 * _wob(x.toInt() + 5));
    }
    canvas.drawPath(grass..lineTo(w, h)..lineTo(0, h)..close(), Paint()..color = sky.hill);

    _flag(canvas, Offset(w - math.min(w * .3, 190) - 82, ground + 4), turn, sky);
  }

  void _school(Canvas canvas, Offset base, _Sky sky) {
    final ink = sky.dark ? const Color(0xFF0B2236) : const Color(0xFF3B4A5A), wall = Paint()..color = sky.dark ? const Color(0xFFC9D3DB) : const Color(0xFFFFF8EC);
    final roof = Paint()..color = sky.dark ? const Color(0xFF8C4038) : const Color(0xFFD9705B), glass = Paint()..color = sky.dark ? const Color(0xFFFFD98A) : const Color(0xFF9FD3F5);
    final x = base.dx, y = base.dy;
    final body = Rect.fromLTRB(x - 58, y - 44, x + 58, y);
    canvas.drawRect(body, wall);
    canvas.drawRect(Rect.fromLTRB(x - 17, y - 58, x + 17, y), wall);
    void poly(List<Offset> o, Paint p) => canvas.drawPath(Path()..addPolygon(o, true), p);
    final left = [Offset(x - 64, y - 43), Offset(x - 54, y - 59), Offset(x - 16, y - 59), Offset(x - 16, y - 43)], right = [Offset(x + 16, y - 43), Offset(x + 16, y - 59), Offset(x + 54, y - 59), Offset(x + 64, y - 43)], mid = [Offset(x - 23, y - 57), Offset(x + 1, y - 79), Offset(x + 23, y - 57)];
    for (final r in [left, right, mid]) {
      poly(r, roof);
      pencil(canvas, [...r, r.first], ink, width: 1.7, seed: r.length + r.first.dx.toInt());
    }
    pencil(canvas, [body.bottomLeft, body.topLeft], ink, width: 1.7, seed: 3);
    pencil(canvas, [body.bottomRight, body.topRight], ink, width: 1.7, seed: 4);
    for (final dx in [-50.0, -33.0, 23.0, 40.0]) {
      final win = Rect.fromLTWH(x + dx, y - 33, 11, 14);
      canvas.drawRect(win, glass);
      pencil(canvas, [win.topLeft, win.topRight, win.bottomRight, win.bottomLeft, win.topLeft], ink, width: 1.3, seed: dx.toInt() + 60);
    }
    final door = Rect.fromLTWH(x - 7, y - 23, 14, 23);
    canvas.drawRect(door, Paint()..color = AppColors.deep);
    pencil(canvas, [door.bottomLeft, door.topLeft, door.topRight, door.bottomRight], ink, width: 1.5, seed: 9);
    // Jam dinding menunjuk waktu sebenarnya.
    final clock = Offset(x, y - 45);
    canvas.drawCircle(clock, 7.5, Paint()..color = Colors.white);
    pencil(canvas, arc(Rect.fromCircle(center: clock, radius: 7.5), 0, 2 * math.pi), ink, width: 1.4, seed: 12);
    Offset hand(double turns, double len) => clock + Offset(math.sin(turns * 2 * math.pi), -math.cos(turns * 2 * math.pi)) * len;
    canvas.drawLine(clock, hand(hour / 12, 3.6), Paint()..color = ink..strokeWidth = 1.5..strokeCap = StrokeCap.round);
    canvas.drawLine(clock, hand(hour % 1, 5.4), Paint()..color = ink..strokeWidth = 1.1..strokeCap = StrokeCap.round);
  }

  /// Gelombang membesar ke ujung kain; sisi tiang tetap diam.
  void _flag(Canvas canvas, Offset foot, double turn, _Sky sky) {
    final top = foot - const Offset(0, 112);
    pencil(canvas, [foot, top], sky.dark ? const Color(0xFFB8C4CE) : const Color(0xFF6B7785), width: 3, seed: 21);
    canvas.drawCircle(top, 3, Paint()..color = const Color(0xFFE0B84C));
    const w = 46.0, h = 30.0, n = 14;
    Offset at(double u, double v) {
      final sway = u * u, y = math.sin(turn * 24 - u * 5.2) * 4.6 * sway + math.sin(turn * 41 - u * 9) * 1.3 * sway;
      return top + Offset(u * w - sway * 2.5 * (1 + math.sin(turn * 24 - u * 5)), 4 + v * h + y + u * 2.5);
    }

    void band(double a, double b, Color c) {
      final p = Path()..moveTo(at(0, a).dx, at(0, a).dy);
      for (var i = 1; i <= n; i++) {
        p.lineTo(at(i / n, a).dx, at(i / n, a).dy);
      }
      for (var i = n; i >= 0; i--) {
        p.lineTo(at(i / n, b).dx, at(i / n, b).dy);
      }
      canvas.drawPath(p..close(), Paint()..color = c);
    }

    band(0, .5, AppColors.ink);
    band(.5, 1, Colors.white);
    // Lipatan kain.
    for (final u in [.36, .7]) {
      canvas.drawLine(at(u, .06), at(u + .03, .94), Paint()..color = const Color(0x1F000000)..strokeWidth = 4);
    }
  }

  @override
  bool shouldRepaint(_ScenePainter old) => old.hour != hour;
}
