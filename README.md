<div align="center">

<img src="docs/gambar/logo.svg" width="112" alt="Logo NexaPresensi: huruf N yang kaki kanannya membentuk orang">

# NexaPresensi

**Absen cukup dengan ponsel dan wajah. Rekap dan gaji dihitung otomatis.**

Aplikasi absensi, pemantauan, dan penggajian karyawan untuk satu sekolah dengan jenjang TK, SD, SMP, SMA, dan SMK.

[![Build APK](https://github.com/ikhsann2/smart-school-attendance/actions/workflows/build.yml/badge.svg)](https://github.com/ikhsann2/smart-school-attendance/actions/workflows/build.yml)
![Flutter](https://img.shields.io/badge/Flutter-02569B?logo=flutter&logoColor=white)
![NestJS](https://img.shields.io/badge/NestJS-E0234E?logo=nestjs&logoColor=white)
![PostgreSQL](https://img.shields.io/badge/PostgreSQL-4169E1?logo=postgresql&logoColor=white)

### [📱 Unduh APK Android](https://github.com/ikhsann2/smart-school-attendance/releases/latest/download/NexaPresensi.apk)

</div>

<div align="center">
<img src="docs/gambar/karyawan.png" width="86%" alt="Animasi pembuka, halaman masuk, kartu absen, dan perkiraan gaji berjalan">

<img src="docs/gambar/dashboard.png" width="86%" alt="Dashboard admin dengan persentase kehadiran dan grafik 14 hari">

<sub>Nama dan angka pada gambar adalah data contoh.</sub>
</div>

## Apa masalah yang diselesaikan?

Absensi kertas mudah dititipkan, rekap bulanan memakan waktu, dan perhitungan gaji rawan salah. Di sini karyawan absen dari ponsel, sistem memastikan **orangnya benar** dan **tempatnya benar**, lalu datanya mengalir sendiri sampai ke slip gaji.

## Cara kerjanya

1. 📍 **Pastikan tempatnya.** Karyawan berada di area sekolah (GPS), atau memindai QR Code di layar sekolah yang berganti tiap 5 detik.
2. 🙂 **Pastikan orangnya.** Kamera meminta gerakan acak, misalnya menoleh lalu tersenyum, supaya foto cetak tidak bisa dipakai.
3. ⚡ **Langsung tercatat.** Nama muncul di layar admin saat itu juga.
4. 📊 **Akhir bulan tinggal unduh.** Rekap PDF dan Excel siap, gaji terhitung, dan menunggu persetujuan kepala sekolah.

<div align="center"><img src="docs/gambar/qr.png" width="80%" alt="QR Code yang berganti tiap 5 detik di samping daftar hadir"></div>

## Fitur

| Untuk karyawan | Untuk admin dan kepala sekolah |
|---|---|
| Daftar akun sendiri dari ponsel dengan rekam wajah | Setujui pendaftar baru sekali klik |
| Absen masuk dan pulang (GPS atau QR + wajah) | Dashboard dan monitoring real-time |
| Ajukan sakit dan izin dengan foto bukti | Setujui, tolak, atau minta perbaikan pengajuan |
| Kalender absensi berwarna dan unduh PDF | Jadwal per sekolah, jenjang, jabatan, atau karyawan |
| Ajukan koreksi bila lupa absen | Rekap bulanan PDF dan Excel |
| Lihat perkiraan gaji berjalan dan unduh slip | Atur gaji per jam; total jam sebulan dihitung menjadi gaji |
| Tetap masuk setelah aplikasi ditutup, dan data terakhir terbaca saat offline | Setiap APK lolos pemeriksaan keamanan otomatis |
| Absen tertutup otomatis pada hari sakit atau izin | Cari satu karyawan, pilih tanggal, lalu unduh jam kerja dan gajinya ke Excel |
| Hapus data wajah kapan saja | Asisten tanya jawab, deteksi pola janggal, audit log |

Rancangan lengkapnya: [PRD produk](docs/PRD.md) dan [PRD tampilan](docs/PRD-TAMPILAN.md).

## Teknologi

| Bagian | Yang dipakai |
|---|---|
| Aplikasi Android dan dashboard web | Flutter, Dart, Material 3, Riverpod, GoRouter, Dio |
| Server | Node.js, TypeScript, NestJS, Socket.IO, Swagger |
| Database | PostgreSQL, Prisma, Redis (opsional, untuk banyak server) |
| Pengenalan wajah | face-api (TensorFlow.js, WebAssembly), berjalan di server sendiri |
| Laporan | PDFKit, ExcelJS |
| Otomatisasi | GitHub Actions, Docker |

## Algoritma di dalamnya

| Kebutuhan | Algoritma | Penjelasan singkat |
|---|---|---|
| Memilih saat memotret | Google ML Kit di ponsel | Foto diambil otomatis hanya saat wajah lurus, tajam, terang, dan jaraknya pas; layar ikut menerangi wajah |
| Menemukan wajah | Tiny Face Detector (CNN) | Mencari letak wajah di foto |
| Mengenali orang | ResNet-34, 128 angka per wajah | Wajah diubah menjadi 128 angka, lalu dibandingkan jaraknya (Euclidean) |
| Mencegah foto palsu | Tantangan gerak acak + 68 titik wajah | Arah kepala dan senyum dihitung dari titik wajah |
| Cek lokasi | Rumus Haversine | Menghitung jarak ponsel ke sekolah dalam meter |
| QR sekali pakai | HMAC-SHA256 + masa berlaku | QR tidak bisa dibuat orang luar atau dipakai ulang |
| Tetap masuk | Token sesi berputar (*refresh token rotation*) di Android Keystore | Kata sandi tidak pernah disimpan di ponsel; salinan token yang dicuri mematikan sesinya |
| Kata sandi | Argon2id | Kata sandi tidak pernah disimpan apa adanya |
| Gaji per jam | Total menit kerja sebulan ÷ 60 × tarif | Contoh: 160 jam × Rp15.000 = Rp2.400.000. Tarif bisa diatur untuk semua atau per karyawan |
| ID karyawan otomatis | Sequence PostgreSQL | Nomor urut seperti SD-0007, tidak mungkin kembar walau nama sama |
| Data wajah dan lampiran | AES-256-GCM | Dienkripsi sebelum masuk database |
| Verifikasi dua langkah | TOTP (RFC 6238) | Kode 6 angka dari aplikasi autentikator |
| Pola janggal | Median dan MAD | Membandingkan karyawan dengan kebiasaannya sendiri |
| Asisten | Pencocokan maksud kalimat ke kueri tetap | Tidak menulis SQL dan tidak bisa mengubah data |

## Memulai

1. **Pasang server.** Ikuti [panduan pemasangan](docs/PEMASANGAN.md). Aplikasi membutuhkan server agar data semua karyawan terkumpul.
2. **Unduh APK** di ponsel, lalu isi alamat server saat pertama masuk.
3. Masuk sebagai Super Admin, isi profil sekolah dan gaji per jam, lalu buat akun admin, titik GPS, dan jadwal.
4. Bagikan **kode sekolah** (menu Data karyawan). Karyawan memilih **Daftar akun karyawan**, memilih jenjang, mengisi data, mendapat ID otomatis, merekam wajah, lalu menunggu persetujuan admin.

## Keamanan yang diperiksa sebelum setiap APK terbit

- Semua alamat server dicoba tanpa login dan dengan akun karyawan biasa
- Pustaka server dipindai terhadap celah yang sudah diketahui (npm audit)
- Kode dan seluruh riwayatnya dipindai dari rahasia yang tertinggal (gitleaks) dan pola berbahaya (Semgrep)
- APK: tidak bisa di-debug, hanya HTTPS, izin seperlunya, tanpa rahasia di dalamnya, tanda tangan sah
- Di emulator, penyimpanan aplikasi dibuka sebagai root untuk memastikan kata sandi dan data tidak terbaca

Bila salah satu gagal, APK tidak terbit. Ini mengurangi risiko, tetapi tidak menggantikan uji penetrasi oleh pihak luar.

## Susunan proyek

```
mobile/    Aplikasi Flutter (karyawan, admin, dan dashboard web)
backend/   Server NestJS, skema database, dan tes
docs/      Panduan pemasangan, privasi, dan status fitur
```

## Kejujuran soal kemampuan

Akurasi wajah **belum diukur** pada karyawan nyata, dan pemeriksaan liveness di sini tingkat dasar, bukan sistem bersertifikat. Rincian yang sudah dan belum diuji ada di [status fitur](docs/STATUS.md). Baca juga [privasi data wajah](docs/PRIVASI.md) sebelum dipakai.
