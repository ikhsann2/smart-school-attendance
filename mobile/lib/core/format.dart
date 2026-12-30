const bulan = ['Januari', 'Februari', 'Maret', 'April', 'Mei', 'Juni', 'Juli', 'Agustus', 'September', 'Oktober', 'November', 'Desember'];
const hari = ['Senin', 'Selasa', 'Rabu', 'Kamis', 'Jumat', 'Sabtu', 'Minggu'];

String rupiah(num value) {
  final digits = value.abs().round().toString();
  final out = StringBuffer();
  for (var i = 0; i < digits.length; i++) {
    if (i > 0 && (digits.length - i) % 3 == 0) out.write('.');
    out.write(digits[i]);
  }
  return '${value < 0 ? '-' : ''}Rp $out';
}

String tanggal(DateTime d) => '${hari[d.weekday - 1]}, ${d.day} ${bulan[d.month - 1]} ${d.year}';
String tanggalIso(String iso) {
  final d = DateTime.tryParse(iso);
  return d == null ? iso : tanggal(d);
}

String ymd(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
String durasi(num minutes) => '${minutes ~/ 60}j ${(minutes % 60).round()}m';
