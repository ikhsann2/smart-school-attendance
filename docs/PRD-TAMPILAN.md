# PRD Tampilan: NexaPresensi

Versi 1.1, 31 Desember 2026

## 1. Arah

Aplikasi ini dipakai setiap pagi di gerbang sekolah. Tampilannya mengambil benda yang memang ada di sana: **halaman sekolah, bendera, kartu absen kertas, dan cap stempel**. Bukan dashboard teknologi yang bisa dipasang di produk apa saja.

Satu momen yang harus diingat orang: **cap jatuh di kartu absen.**

### Logo

Huruf **N** dari satu garis tebal. Kaki kanannya lebih pendek dan diberi kepala kuning, sehingga terbaca sebagai orang yang hadir. Hanya dua warna di atas biru, tanpa gradien dan bayangan, supaya tetap jelas sebesar ikon notifikasi.

Saat aplikasi dibuka: N ditulis dalam satu tarikan, kepala jatuh dan memantul ke tempatnya, nama keluar dari balik logo, lalu lembar biru ditarik ke atas. Seluruhnya sekitar 2,5 detik dan mengikuti pengaturan kurangi gerakan di ponsel.

## 2. Yang dihindari

| Kebiasaan tampilan buatan AI | Gantinya di sini |
|---|---|
| Semua kartu muncul memudar dari bawah satu per satu | Halaman langsung tampil. Hanya data baru yang bergerak |
| Garis pemindai bercahaya di atas wajah | Goresan kapur yang menunjukkan ke mana harus menoleh |
| Centang hijau membesar | Cap stempel jatuh, kartu ikut bergetar |
| Gradien ungu-biru, kaca buram, cahaya neon | Langit yang warnanya mengikuti jam sebenarnya |
| Gerakan halus dan sama rata di semua tempat | Setiap benda bergerak sesuai beratnya |

## 3. Bahasa gerak

Gerak punya sebab. Kalau tidak ada benda yang mendorong, menarik, atau menjatuhkannya, ia diam.

| Benda | Gerak | Alasan |
|---|---|---|
| Cap | Jatuh cepat (170 ms), memantul sedikit, miring beberapa derajat, getar ponsel | Tangan orang tidak pernah mengecap lurus sempurna |
| Kartu | Tertekan saat dicap, lalu kembali | Kertas menerima tekanan |
| Bendera | Berkibar dengan gelombang yang makin besar ke ujung | Ujung tiang diam, ujung kain bebas |
| Awan | Bergeser pelan, tiap awan beda kecepatan | Yang jauh tampak lebih lambat |
| Tombol utama | Turun saat ditekan, naik saat dilepas | Tombol punya ketebalan |
| Garis menu aktif | Ditarik seperti goresan pensil dari kiri ke kanan | Orang menggaris dari kiri |
| Panah arahan wajah | Bergoyang ke arah yang diminta, dua kali lalu jeda | Seperti teman yang menunjuk |

Semua garis gambar dibuat sedikit goyah dan ketebalannya tidak rata. Goyahannya tetap, tidak berganti tiap frame, supaya tidak berkedip.

Pengaturan "hapus animasi" di ponsel dihormati: semua benda langsung di posisi akhirnya.

## 4. Warna dan huruf

Warna mengikuti rencana awal: biru langit `#38A7F5` dan `#87CEEB`, latar `#FFFFFF` dan `#EAF6FF`, biru tua `#1769AA`, teks `#1D2939`. Merah bendera dan tinta cap memakai `#C8343C`. Biru tua dipakai untuk tombol karena teks putih di atas biru muda sulit dibaca.

Huruf: **Plus Jakarta Sans** untuk semua teks. Tulisan pada cap memakai huruf tebal dengan jarak lebar.

## 5. Layar

### Masuk dan daftar
Bagian atas adalah halaman sekolah dengan bendera berkibar. Pendaftaran tiga langkah digambar sebagai jalan setapak menuju sekolah: kode, data diri, wajah.

### Beranda karyawan
- Langit mengikuti jam: fajar, siang, sore, malam. Matahari bergeser sesuai waktu server.
- Di bawahnya kartu absen kertas berlubang dengan kolom **Masuk** dan **Pulang**. Kolom yang sudah terisi bercap.
- Satu tombol besar yang menonjol. Tidak ada tombol lain yang bersaing.

### Rekam wajah
- Bingkai lonjong dari goresan kapur. Setiap gerakan yang selesai menebalkan sebagian garisnya.
- Panah dan lengkung senyum digambar langsung di atas kamera.

### Hasil absen
Kartu absen kosong, lalu cap jatuh: **HADIR**, **TERLAMBAT**, atau **PULANG**, lengkap dengan jam dari server.

### Admin
Admin bekerja lama di layar ini, jadi tenang dan padat. Animasi hanya untuk baris absensi yang baru masuk dan hitungan mundur QR.

## 6. Diterima bila

1. Semua tombol punya nama yang terbaca pembaca layar dan tinggi minimal 48 px.
2. Tampil benar di lebar 360 px dan dengan huruf ponsel diperbesar 1,3 kali.
3. Tidak ada animasi yang berjalan saat "hapus animasi" aktif.
4. Gambar pemandangan tidak pernah menutupi atau menunda tombol absen.
5. Lulus tes tampilan otomatis.
