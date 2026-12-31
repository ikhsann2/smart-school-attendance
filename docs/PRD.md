# PRD: NexaPresensi

Versi 1.2, 31 Desember 2026

## 1. Masalah dan tujuan

Absensi kertas bisa dititipkan, rekap bulanan memakan waktu, dan perhitungan gaji rawan salah. Aplikasi ini memastikan yang absen benar-benar orangnya, di tempat dan waktu yang benar, lalu mengalirkan datanya sampai ke slip gaji.

Berhasil bila:

- Karyawan selesai absen dalam waktu kurang dari 30 detik.
- Tidak ada absensi tersimpan tanpa wajah yang cocok, kecuali koreksi yang disetujui admin.
- Rekap bulanan dan slip gaji keluar tanpa pengetikan ulang.

Target waktu di atas belum diukur di ponsel nyata.

## 2. Aturan utama

> **Tidak ada wajah terdaftar, tidak ada absensi.** Wajah yang direkam saat pendaftaran menjadi otorisasi untuk setiap absen, baik lewat GPS maupun QR Code.

GPS dan QR hanya membuktikan *tempat*. Wajah membuktikan *orang*. Keduanya selalu diperiksa bersama, dan keputusan akhirnya dibuat server, bukan ponsel.

## 3. Pengguna

| Peran | Kebutuhan utama |
|---|---|
| **Karyawan** (guru, wali kelas, staff) | Daftar sendiri, absen cepat, ajukan izin dan sakit, lihat rekap dan slip gaji |
| **Admin sekolah** | Setujui pendaftar, atur jadwal dan lokasi, periksa absensi, hitung gaji |
| **Kepala sekolah** | Pantau kehadiran, putuskan izin, setujui gaji |
| **Super Admin** | Kelola profil sekolah, akun admin, dan hak akses |

## 4. Alur karyawan

### 4.1 Daftar (wajib, sekali)

1. Karyawan memilih **Daftar akun karyawan** dan memasukkan **kode sekolah** dari admin.
2. Memilih jenjang (TK, SD, SMP, SMA, atau SMK), lalu mengisi nama, jabatan, telepon, dan kata sandi. Sistem membuat ID karyawan (misalnya SD-0007) yang dipakai untuk masuk.
3. Membaca dan menyetujui pemrosesan data wajah.
4. Merekam wajah: lurus, toleh kiri, toleh kanan, senyum.
5. Status menjadi **menunggu persetujuan**. Karyawan sudah bisa masuk, tetapi belum bisa absen.
6. Admin memastikan orangnya, lalu menyetujui. Akun dan wajah aktif bersamaan.

Bila ditolak, seluruh data pendaftaran termasuk wajah dihapus.

### 4.2 Absen masuk dan pulang

```mermaid
flowchart LR
  A[Tekan Absen] --> B{Wajah terdaftar\ndan disetujui?}
  B -- Belum --> X[Arahkan ke daftar wajah]
  B -- Ya --> C{Metode}
  C -- GPS --> D[Dalam radius sekolah?]
  C -- QR --> E[QR sah dan belum kedaluwarsa?]
  D --> F[Kamera: gerakan acak]
  E --> F
  F --> G{Wajah cocok dengan\nyang didaftarkan?}
  G -- Ya --> H[Tersimpan]
  G -- Tidak --> Y[Ditolak dan dicatat]
```

### 4.3 Lainnya

Pengajuan sakit dan izin dengan foto bukti, koreksi bila lupa absen, kalender bulanan, dan slip gaji.

## 5. Kebutuhan fungsional

| Kode | Kebutuhan | Diterima bila |
|---|---|---|
| F1 | Daftar sendiri dengan kode sekolah | Kode salah atau ditutup ditolak; ID ganda ditolak |
| F2 | Rekam wajah saat daftar | Empat gerakan terbaca, satu wajah, cukup terang, tidak mirip akun lain |
| F3 | Persetujuan admin | Sebelum disetujui, absen, koreksi, dan pengajuan ditolak server |
| F4 | Absen GPS + wajah | Di luar radius atau wajah orang lain ditolak |
| F5 | Absen QR + wajah | QR berganti 5 detik, sekali pakai per karyawan, terikat sekolah dan jenis absen |
| F6 | Jam kerja | Pulang lewat jadwal dicatat terpisah, bukan lembur otomatis |
| F7 | Izin dan sakit | Lampiran diperiksa isinya; keputusan bercatatan. Ditutup untuk hari yang sudah diabsen, di aplikasi dan di server |
| F7a | Absen saat izin atau sakit | Pada tanggal izin atau sakit sehari penuh, absen masuk ditutup sejak pengajuan dikirim, dan dibuka lagi bila admin menolak. Izin untuk hari lain dan izin per jam tidak menutup absen hari ini |
| F8 | Pemantauan langsung | Absen baru muncul di layar admin tanpa muat ulang |
| F9 | Rekap dan gaji | PDF dan Excel; gaji yang disetujui tidak berubah |
| F9a | Gaji per jam | Gaji = total jam kerja sebulan x gaji per jam (awal Rp15.000), dihitung sampai menit. Admin bisa mengubah tarif untuk semua atau satu karyawan |
| F9b | Rekap gaji karyawan | Cari nama atau ID, saring jenjang, pilih tanggal bebas sampai satu tahun, dan coba tarif lain. Hasilnya total jam, kehadiran, dan gaji, dengan Excel berumus yang tersimpan ke folder Download |
| F10 | Satu sekolah | Hanya ada satu sekolah. Jenjang melekat pada karyawan dan bisa punya jadwal sendiri |

## 6. Privasi dan keamanan

- Foto wajah tidak disimpan. Yang disimpan hanya template angka terenkripsi.
- Karyawan dapat menghapus data wajahnya sendiri. Setelah itu ia tidak bisa absen sampai mendaftar ulang.
- Karyawan yang wajahnya gagal dikenali atau menolak direkam dicatat lewat absensi manual yang harus disetujui.
- Rincian: [PRIVASI.md](PRIVASI.md).

## 7. Di luar cakupan saat ini

Notifikasi push saat aplikasi tertutup, iOS, foto profil, asisten berbasis model bahasa besar.

## 8. Risiko terbuka

| Risiko | Penanganan |
|---|---|
| Akurasi wajah belum diukur pada karyawan nyata | Uji coba kelompok kecil, lalu setel ambang batas |
| Liveness dasar bisa dikelabui video yang disiapkan khusus | Gerakan acak, pemeriksaan admin, tidak dipakai sebagai satu-satunya bukti sanksi |
| Kode sekolah tersebar ke orang luar | Admin dapat mengganti atau menutup kode; semua pendaftar tetap perlu disetujui |
| Server gratis berhenti | Pindah ke server berbayar sebelum dipakai resmi |

Rancangan tampilan ada di [PRD-TAMPILAN.md](PRD-TAMPILAN.md). Status pengujian ada di [STATUS.md](STATUS.md).
