# Status fitur

## Diuji otomatis

Tes backend memakai PostgreSQL asli:

- Login, penguncian akun, rotasi refresh token, verifikasi dua langkah, hak akses, dan pagar data sekolah
- Radius GPS, QR 5 detik (kedaluwarsa, pemakaian ulang, token palsu), siaran real-time
- Jam kerja, keterlambatan, dan lembur yang harus disetujui
- Izin dan sakit dengan lampiran, koreksi absensi, rekap, PDF, Excel
- Gaji per jam (tarif sekolah, tarif khusus karyawan, lembur), dan payroll beserta snapshot dan persetujuan terpisah
- Tanya jawab asisten dan deteksi pola

Alur absensi pada tes memakai pembaca wajah tiruan. Model wajah asli diuji terpisah dengan beberapa foto contoh.

Aplikasi Flutter diuji dengan tes tampilan, lalu versi webnya dijalankan bersama server asli dan data contoh untuk memeriksa layar admin dan karyawan. Alur daftar akun sampai cap absen dijalankan utuh dengan kamera tiruan dan pembaca wajah tiruan. APK diperiksa isi, izin, dan tanda tangannya.

Setiap versi juga dipasang di emulator Android 14 sebelum boleh terbit. Uji itu menjalankan alur utuh dengan server dan model wajah asli, memakai video orang sungguhan sebagai kamera: daftar akun, ID otomatis, rekam wajah, disetujui admin, absen masuk QR (kamera belakang lalu depan), sakit dan izin tertutup, lalu absen pulang GPS. Riwayat karyawan juga diperiksa supaya tidak menampilkan angka gaji. Video: [intel-iot-devkit/sample-videos](https://github.com/intel-iot-devkit/sample-videos).

## Sesi dan offline

Karyawan tetap masuk 90 hari sejak pemakaian terakhir, admin 14 hari. Saat offline, karyawan dapat melihat data terakhirnya; absen tetap memerlukan internet karena wajah, lokasi, dan QR diperiksa server. HP hilang: admin menekan **Atur ulang kata sandi** di Data karyawan, dan semua sesi karyawan itu langsung mati.

## Rekap gaji karyawan

Total gaji = total jam kerja x gaji per jam, ditambah lembur yang disetujui. Tunjangan dan potongan bulanan hanya ikut bila rentangnya bulan utuh, sehingga hasilnya sama dengan menu Penggajian. Hari tanpa absen pulang belum punya jam kerja dan ditandai. Tarif yang diketik di halaman rekap hanya berlaku untuk hitungan itu; tarif tetap diubah di Penggajian.

## Belum diuji

- Akurasi wajah (FAR, FRR) dan bias pada karyawan nyata
- Ketahanan liveness terhadap serangan video atau topeng
- Kamera, GPS, dan pemindai QR di berbagai merek ponsel
- Uji penetrasi dan uji beban

Sebelum dipakai resmi, uji coba dulu dengan sekelompok kecil karyawan yang setuju, lalu sesuaikan `FACE_MATCH_THRESHOLD`. Angka lebih kecil lebih ketat. Nilai awal 0.42 belum dikalibrasi.

## Perbedaan dari rencana awal

| Rencana | Yang dibuat | Alasan |
|---|---|---|
| Folder `admin-dashboard` terpisah | Satu aplikasi Flutter untuk karyawan dan admin | Satu kode, dan admin bisa bekerja dari ponsel maupun web |
| Tabel `sick_requests` dan `leave_requests` | Satu tabel dengan kolom jenis | Alurnya sama, sehingga aturan tidak terduplikasi |
| QR sekali pakai untuk semua orang | Sekali pakai per karyawan | Beberapa orang dapat memindai kode yang sama dalam 5 detik |
| Google Maps | Tombol "Pakai lokasi saya sekarang" | Google Maps memerlukan kunci API berbayar |
| Object storage | Lampiran terenkripsi di database | Lebih sederhana untuk dipasang |
| BullMQ | Penjadwal bawaan NestJS | Pengingat ringan, belum memerlukan antrean |

## Belum ada

- Notifikasi push saat aplikasi tertutup (butuh Firebase). Saat ini notifikasi tampil di dalam aplikasi.
- Versi iOS, foto profil, lampiran PDF dari ponsel (server sudah menerimanya)
- Asisten berbasis model bahasa besar. Asisten sekarang mengenali pertanyaan umum yang sudah ditentukan.
