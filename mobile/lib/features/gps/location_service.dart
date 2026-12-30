import 'package:geolocator/geolocator.dart';

import '../../services/api.dart';

/// Lokasi dibaca sekali saat absen, tidak pernah dilacak terus-menerus.
Future<Position> readLocation() async {
  if (!await Geolocator.isLocationServiceEnabled()) throw ApiException('GPS mati. Nyalakan lokasi di ponsel Anda');
  var p = await Geolocator.checkPermission();
  if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
  if (p == LocationPermission.deniedForever) throw ApiException('Izin lokasi ditolak. Aktifkan lewat pengaturan ponsel');
  if (p == LocationPermission.denied) throw ApiException('Izin lokasi dibutuhkan untuk absensi GPS');
  try {
    return await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.best, timeLimit: Duration(seconds: 25)));
  } catch (_) {
    throw ApiException('Lokasi tidak ditemukan. Pindah ke tempat terbuka lalu coba lagi');
  }
}
