import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Hasil baca satu bingkai kamera. Sudut dalam derajat, posisi dan ukuran relatif terhadap gambar (0-1).
class LiveFace {
  const LiveFace({required this.yaw, this.pitch = 0, this.roll = 0, this.smile = 0, this.size = .5, this.x = .5, this.y = .5});
  final double yaw, pitch, roll, smile, size, x, y;
}

/// Menentukan kapan foto boleh diambil. Foto yang miring, jauh, atau kabur adalah penyebab utama
/// wajah pemiliknya sendiri ditolak, jadi hanya bingkai yang memenuhi semua syarat yang diambil.
class FaceGuide {
  double _front = 0, _turnSign = 0, _lastYaw = 999;
  int _steady = 0;

  void reset() { _front = 0; _turnSign = 0; next(); }
  void next() { _steady = 0; _lastYaw = 999; }

  /// null berarti ambil foto sekarang; selain itu petunjuk untuk pengguna.
  String? check(String step, List<LiveFace> faces, double light) {
    final hint = _problem(step, faces, light);
    if (hint != null) {
      next();
      return hint;
    }
    final f = faces.single, still = (f.yaw - _lastYaw).abs() < 7;
    _lastYaw = f.yaw;
    _steady = still ? _steady + 1 : 0;
    // Dua bingkai berturut-turut hampir tidak bergerak: gambar tajam.
    if (_steady < 1) return 'Tahan sebentar';
    if (step == 'FRONT') _front = f.yaw;
    if (step.startsWith('TURN')) _turnSign = (f.yaw - _front).sign * (step == 'TURN_LEFT' ? 1 : -1);
    return null;
  }

  String? _problem(String step, List<LiveFace> faces, double light) {
    if (light < 40) return 'Terlalu gelap, cari tempat lebih terang';
    if (faces.isEmpty) return 'Arahkan wajah ke dalam bingkai';
    if (faces.length > 1) return 'Pastikan hanya satu wajah';
    final f = faces.single;
    if (f.size < .28) return 'Dekatkan ponsel';
    if (f.size > .85) return 'Jauhkan ponsel sedikit';
    if ((f.x - .5).abs() > .2 || (f.y - .48).abs() > .2) return 'Geser wajah ke tengah';
    if (f.pitch.abs() > 20) return 'Sejajarkan ponsel dengan wajah';
    if (f.roll.abs() > 16) return 'Tegakkan kepala';
    final turn = f.yaw - _front;
    switch (step) {
      case 'FRONT':
        if (f.yaw.abs() > 8) return 'Lihat lurus ke kamera';
        if (f.smile > .5) return 'Wajah netral dulu';
      case 'SMILE':
        if (turn.abs() > 12) return 'Lihat lurus ke kamera';
        if (f.smile < .8) return 'Tersenyum lebih lebar';
      default:
        if (turn.abs() < 18) return 'Toleh sedikit lagi';
        if (turn.abs() > 34) return 'Terlalu jauh, kembali sedikit';
        // Sebagian kamera depan mencerminkan gambar, jadi arah dinilai dari toleh pertama.
        if (_turnSign != 0 && turn.sign * (step == 'TURN_LEFT' ? 1 : -1) != _turnSign) return 'Toleh ke arah sebaliknya';
    }
    return null;
  }
}

typedef CropJob = ({Uint8List nv21, int width, int height, int stride, int rotation, double left, double top, double size});

/// Kecerahan rata-rata bagian tengah (0-255), dari sebagian kecil piksel agar ringan.
double brightness(Uint8List nv21, int width, int height, int stride) {
  var sum = 0, n = 0;
  for (var y = height ~/ 4; y < height * 3 ~/ 4; y += 12) {
    for (var x = width ~/ 4; x < width * 3 ~/ 4; x += 12) {
      sum += nv21[y * stride + x];
      n++;
    }
  }
  return n == 0 ? 0 : sum / n;
}

/// Memotong area wajah langsung dari bingkai kamera (NV21) lalu menjadikannya JPEG tegak.
/// Wajah selalu di tengah; bagian di luar bingkai diisi warna tepi. Wajah mengisi gambar, sehingga server mendapat detail lebih banyak dari berkas yang lebih kecil.
Uint8List cropFace(CropJob j) {
  final upW = j.rotation % 180 == 0 ? j.width : j.height, upH = j.rotation % 180 == 0 ? j.height : j.width;
  final out = math.min(640, j.size.round());
  final rgb = Uint8List(out * out * 3), uv = j.stride * j.height;
  var o = 0;
  for (var v = 0; v < out; v++) {
    final y = (j.top + (v + .5) * j.size / out).floor().clamp(0, upH - 1);
    for (var u = 0; u < out; u++) {
      final x = (j.left + (u + .5) * j.size / out).floor().clamp(0, upW - 1);
      final (sx, sy) = switch (j.rotation) {
        90 => (y, j.height - 1 - x),
        180 => (j.width - 1 - x, j.height - 1 - y),
        270 => (j.width - 1 - y, x),
        _ => (x, y),
      };
      final c = uv + (sy >> 1) * j.stride + (sx & ~1), l = j.nv21[sy * j.stride + sx], cr = j.nv21[c] - 128, cb = j.nv21[c + 1] - 128;
      rgb[o++] = (l + 1.402 * cr).round().clamp(0, 255);
      rgb[o++] = (l - .344 * cb - .714 * cr).round().clamp(0, 255);
      rgb[o++] = (l + 1.772 * cb).round().clamp(0, 255);
    }
  }
  return img.encodeJpg(img.Image.fromBytes(width: out, height: out, bytes: rgb.buffer, numChannels: 3), quality: 92);
}
