# PRD NexaPresensi

Dokumen kebutuhan produk dari awal sampai akhir. Versi 2.1, 1 Januari 2027.

| Hal | Isi |
|---|---|
| Produk | Aplikasi absensi, pemantauan, dan penggajian karyawan untuk satu sekolah dengan jenjang TK, SD, SMP, SMA, dan SMK |
| Bentuk | Aplikasi Android untuk karyawan dan admin, serta dashboard web untuk admin |
| Status | Semua kebutuhan di bab 6 sudah dibuat, dan alur utamanya lulus uji otomatis. Belum diuji coba dengan karyawan nyata |
| Dokumen terkait | PRD Frontend (tampilan), PRIVASI (data wajah), STATUS (hasil uji), PEMASANGAN (server) |

## 1. Ringkasan

Karyawan absen dari ponsel. Aplikasi memastikan **tempatnya benar** lewat GPS atau QR Code, lalu memastikan **orangnya benar** lewat wajah. Jam kerja yang tercatat dikalikan gaji per jam, sehingga di akhir bulan admin tinggal mencari nama karyawan dan mengunduh Excel berisi total jam dan total gaji.

> **Aturan utama:** tidak ada wajah terdaftar, tidak ada absensi. Wajah yang direkam saat mendaftar menjadi izin untuk setiap absen, baik lewat GPS maupun QR Code.

## 2. Masalah dan tujuan

### 2.1 Masalah

| Masalah sekarang | Akibatnya |
|---|---|
| Absen kertas bisa dititipkan ke teman | Data kehadiran tidak bisa dipercaya |
| Rekap dihitung manual setiap bulan | Memakan waktu admin dan rawan salah |
| Gaji dihitung dari rekap manual | Salah hitung berujung keluhan karyawan |
| Izin dan sakit disampaikan lisan atau lewat chat | Tidak ada bukti saat rekap dibuat |

### 2.2 Tujuan dan ukuran berhasil

| Tujuan | Target | Cara mengukur |
|---|---|---|
| Absen cepat | Selesai dalam 30 detik | Catat waktu dari tombol ditekan sampai cap muncul, saat uji coba |
| Absen tidak bisa dititipkan | Tidak ada absen tersimpan tanpa wajah yang cocok, kecuali koreksi yang disetujui admin | Periksa catatan absensi dan audit log |
| Gaji tanpa ketik ulang | Rekap satu karyawan dari pencarian sampai Excel dalam 1 menit | Coba langsung bersama admin |
| Hitungan gaji benar | Selisih Rp0 dibanding hitungan manual | Bandingkan 5 karyawan pada bulan pertama |

Target di atas belum diukur di sekolah. Angkanya perlu disepakati sebelum uji coba.

## 3. Pengguna dan hak akses

| Peran | Siapa | Kebutuhan utama |
|---|---|---|
| **Karyawan** | Guru, wali kelas, dan staff | Mendaftar sendiri, absen cepat, mengajukan izin dan sakit, melihat kehadiran dan jam kerjanya |
| **Admin sekolah** | Tata usaha atau operator | Menyetujui pendaftar, mengatur jadwal dan lokasi, memeriksa absensi, menghitung gaji |
| **Kepala sekolah** | Pimpinan | Memantau kehadiran, memutuskan izin, menyetujui gaji |
| **Super Admin** | Pemilik sistem | Mengelola profil sekolah, akun admin, dan hak akses |

### 3.1 Hak akses awal

| Kemampuan | Super Admin | Admin | Kepala sekolah | Karyawan |
|---|---|---|---|---|
| Profil sekolah, akun admin, hak akses | Ya | Tidak | Tidak | Tidak |
| Lokasi, metode, kebijakan, jadwal | Ya | Ya | Tidak | Tidak |
| Melihat data karyawan dan absensi | Ya | Ya | Ya | Miliknya saja |
| Mengelola karyawan dan pendaftar | Ya | Ya | Tidak | Tidak |
| Memeriksa dan mengoreksi absensi | Ya | Ya | Tidak | Mengajukan saja |
| Menampilkan QR Code | Ya | Ya | Tidak | Tidak |
| Memutuskan izin dan sakit | Ya | Ya | Ya | Mengajukan saja |
| Rekap absensi | Ya | Ya | Ya | Miliknya saja |
| Rekap gaji dan hitungan total gaji | Ya | Ya | Ya | Tidak |
| Slip gaji yang sudah disetujui | Ya | Ya | Ya | Miliknya saja |
| Menghitung dan mengatur gaji | Ya | Ya | Tidak | Tidak |
| Menyetujui gaji | Ya | Tidak | Ya | Tidak |
| Asisten dan laporan analisis | Ya | Ya | Ya | Tidak |
| Audit log | Ya | Ya | Tidak | Tidak |

Super Admin dapat mengubah hak Admin dan Kepala sekolah di Pengaturan. Tidak seorang pun dapat memutuskan absensi, izin, koreksi, atau gaji miliknya sendiri.

## 4. Cakupan

### 4.1 Termasuk

- Satu sekolah dengan lima jenjang. Jenjang melekat pada karyawan.
- Pendaftaran karyawan, absen masuk dan pulang, izin, sakit, dan koreksi.
- Jadwal kerja, pemantauan langsung, rekap, penggajian, dan slip gaji.
- Aplikasi Android dan dashboard web dengan satu akun yang sama.

### 4.2 Tidak termasuk saat ini

- Banyak sekolah dalam satu aplikasi, absensi siswa, dan aplikasi iPhone.
- Notifikasi saat aplikasi tertutup. Notifikasi sekarang tampil di dalam aplikasi.
- Transfer gaji ke bank serta potongan pajak dan BPJS otomatis.
- Absen tanpa internet. Saat offline, karyawan hanya bisa melihat data terakhirnya.

## 5. Alur utama

### 5.1 Karyawan mendaftar

1. Admin membagikan **kode sekolah** (8 huruf dan angka).
2. Karyawan memilih **Daftar akun karyawan** dan memasukkan kode.
3. Karyawan memilih jenjang dan jabatan, lalu mengisi nama, nomor telepon, dan kata sandi. Sistem membuat **ID otomatis**, misalnya SD-0007, sehingga nama yang sama tidak menimbulkan ID ganda.
4. Karyawan membaca dan menyetujui pemakaian data wajah.
5. Karyawan merekam wajah: lurus, toleh kiri, toleh kanan, dan senyum.
6. Admin memastikan orangnya, lalu menyetujui. Akun dan wajah aktif bersamaan.

Bila ditolak, akun dan data wajahnya dihapus.

### 5.2 Absen masuk dan pulang

![Alur absen masuk](gambar/prd-alur-absen.png)

Absen pulang memakai alur yang sama tanpa pemeriksaan sakit dan izin. Semua keputusan dibuat server, bukan ponsel.

### 5.3 Izin dan sakit

1. Karyawan memilih **Sakit** atau **Izin**, tanggal, alasan, dan foto bukti.
2. Bila tanggalnya hari ini, absen masuk **langsung ditutup** sejak pengajuan dikirim.
3. Admin atau kepala sekolah menyetujui, menolak, atau meminta perbaikan.
4. Bila ditolak atau diminta diperbaiki, absen hari itu terbuka lagi.

### 5.4 Lupa absen

Karyawan mengajukan koreksi berisi tanggal, jam, dan alasan. Admin memutuskan. Setelah disetujui, jam kerja dihitung ulang dan data lama tetap tersimpan sebagai riwayat.

### 5.5 Hari gajian

1. Admin membuka **Rekap gaji karyawan** dan mencari nama atau ID.
2. Admin memilih bulan, atau tanggal awal dan akhir.
3. Aplikasi menampilkan kehadiran, total jam, dan total gaji.
4. Admin menekan **Unduh Excel**.

Bila sekolah memakai persetujuan resmi, menu **Penggajian** menjalankan tahap berikut:

![Status penggajian](gambar/prd-status-gaji.png)

## 6. Kebutuhan fungsional

Prioritas: **W** wajib agar aplikasi bisa dipakai, **P** penting, **T** tambahan.

### 6.1 Akun dan pendaftaran

| Kode | Kebutuhan | Diterima bila | Prioritas |
|---|---|---|---|
| A1 | Daftar sendiri dengan kode sekolah | Kode salah atau pendaftaran yang ditutup ditolak. Admin dapat mengganti dan menutup kode | W |
| A2 | ID karyawan otomatis | ID berisi jenjang dan nomor urut. Dua orang yang mendaftar bersamaan tidak mendapat ID sama | W |
| A3 | Persetujuan admin | Sebelum disetujui, karyawan tidak bisa absen, mengajukan izin, atau mengajukan koreksi | W |
| A4 | Tetap masuk | Setelah login pertama, aplikasi terbuka tanpa kata sandi. Berlaku 90 hari sejak pemakaian terakhir untuk karyawan dan 14 hari untuk admin | W |
| A5 | Keluar dengan pilihan ingat akun | Karyawan masuk lagi dengan satu tombol. Admin tetap mengisi kata sandi | P |
| A6 | Atur ulang kata sandi oleh admin | Kata sandi sementara tampil sekali, wajib diganti, dan semua sesi lama mati | W |
| A7 | Penguncian akun | Lima kali salah kata sandi mengunci akun 15 menit | W |
| A8 | Verifikasi dua langkah | Kode 6 angka dari aplikasi autentikator diminta saat login | P |

### 6.2 Wajah

| Kode | Kebutuhan | Diterima bila | Prioritas |
|---|---|---|---|
| B1 | Rekam wajah saat mendaftar | Empat gerakan terbaca, hanya satu wajah, cukup terang, dan orangnya sama | W |
| B2 | Cegah wajah ganda | Wajah yang mirip akun lain ditolak dan dicatat | W |
| B3 | Potret otomatis | Foto diambil hanya saat posisi, jarak, dan cahaya pas. Layar menjadi terang untuk membantu di tempat gelap | P |
| B4 | Gerakan acak saat absen | Dua gerakan dipilih acak setiap absen. Foto diam ditolak | W |
| B5 | Hapus data wajah | Karyawan dapat menghapusnya sendiri. Setelah itu ia tidak bisa absen sampai mendaftar lagi | W |

### 6.3 Absensi

| Kode | Kebutuhan | Diterima bila | Prioritas |
|---|---|---|---|
| C1 | Absen GPS dan wajah | Di luar radius ditolak dengan keterangan jarak. Sinyal dengan akurasi lebih dari 100 m ditolak | W |
| C2 | Absen QR dan wajah | QR berganti tiap 5 detik, sekali pakai per karyawan, dan terikat jenis absen. QR lama atau palsu ditolak | W |
| C3 | Pilihan metode | Admin memilih GPS, QR, salah satu, atau keduanya, untuk semua atau per jabatan | W |
| C4 | Batas waktu | Absen di luar waktu yang diatur ditolak dengan alasan | W |
| C5 | Satu catatan per hari | Absen masuk dan pulang kedua kali ditolak | W |
| C6 | Tanda kejanggalan | Lokasi palsu, percobaan gagal berulang, dan pulang jauh setelah jadwal ditandai untuk diperiksa | P |
| C7 | Koreksi absensi | Berlaku untuk 45 hari terakhir dan hanya setelah disetujui admin | W |
| C8 | Absensi manual oleh admin | Tersedia untuk wajah yang gagal dikenali. Tetap perlu disetujui dan dicatat | P |

### 6.4 Izin dan sakit

| Kode | Kebutuhan | Diterima bila | Prioritas |
|---|---|---|---|
| D1 | Pengajuan dengan bukti | Bukti JPG, PNG, atau PDF sampai 5 MB. Isi file diperiksa, bukan hanya namanya | W |
| D2 | Kebijakan bukti | Admin menentukan bukti wajib atau tidak. Awalnya wajib untuk sakit dan tidak wajib untuk izin | P |
| D3 | Izin menutup absen | Pada tanggal sakit atau izin sehari penuh, absen masuk ditutup di aplikasi dan ditolak server. Izin untuk hari lain tidak memengaruhi hari ini | W |
| D4 | Absen menutup izin | Setelah absen masuk, sakit dan izin untuk hari itu ditutup. Izin untuk hari lain tetap bisa | W |
| D5 | Izin per jam | Berlaku untuk satu hari dengan jam mulai dan selesai. Tidak menutup absen | P |
| D6 | Keputusan bercatatan | Penolakan dan permintaan perbaikan wajib disertai catatan | W |

### 6.5 Jadwal dan pemantauan

| Kode | Kebutuhan | Diterima bila | Prioritas |
|---|---|---|---|
| E1 | Jadwal bertingkat | Jadwal dapat dibuat untuk sekolah, jenjang, jabatan, atau satu karyawan. Yang lebih khusus menang | W |
| E2 | Hari libur dan tanggal khusus | Jadwal satu tanggal mengalahkan jadwal mingguan | W |
| E3 | Dashboard langsung | Absen baru muncul tanpa memuat ulang halaman | W |
| E4 | Monitoring | Daftar hari ini dapat dicari dan disaring menurut jenjang, jenis karyawan, dan status | W |
| E5 | Pengingat | Notifikasi di dalam aplikasi bila belum absen masuk atau pulang. Tidak dikirim ke yang sakit atau izin | T |

### 6.6 Rekap dan gaji

| Kode | Kebutuhan | Diterima bila | Prioritas |
|---|---|---|---|
| F1 | Rekap bulanan | Daftar semua karyawan dapat diunduh sebagai PDF dan Excel | W |
| F2 | Rekap gaji satu karyawan | Dapat dicari dengan nama, ID, dan jenjang, untuk tanggal bebas sampai satu tahun | W |
| F3 | Excel siap pakai | Berisi rincian harian, kehadiran, total jam, tarif, dan total gaji. Total ikut berubah bila tarif diganti di Excel | W |
| F4 | Gaji per jam | Tarif awal Rp15.000. Admin dapat mengubahnya untuk semua atau satu karyawan | W |
| F5 | Tarif coba-coba | Tarif yang diketik di halaman rekap hanya berlaku untuk hitungan itu | P |
| F6 | Peringatan lupa absen pulang | Hari tanpa absen pulang ditandai, karena jamnya belum terhitung | W |
| F7 | Persetujuan gaji | Admin mengajukan, kepala sekolah menyetujui. Gaji yang sudah diajukan tidak berubah walau datanya berubah | P |
| F8 | Hitungan gaji hanya untuk admin | Tarif dan total gaji berjalan tidak tampil di aplikasi karyawan, dan server menolak permintaannya | W |
| F9 | Slip gaji PDF | Karyawan mengunduh setelah gaji disetujui | P |

### 6.7 Bantuan dan pengawasan

| Kode | Kebutuhan | Diterima bila | Prioritas |
|---|---|---|---|
| G1 | Asisten tanya jawab | Menjawab dari database sesuai hak akses. Tidak bisa mengubah data | T |
| G2 | Laporan analisis | Menampilkan ringkasan bulan dan pola yang perlu diperhatikan sebagai indikasi, bukan tuduhan | T |
| G3 | Audit log | Perubahan penting mencatat siapa, apa, dan kapan | W |

## 7. Aturan bisnis

### 7.1 Status kehadiran

| Status | Kapan dipakai |
|---|---|
| Hadir | Absen masuk sebelum jadwal atau masih dalam toleransi |
| Terlambat | Absen masuk melewati toleransi. Menit terlambat dihitung dari jam jadwal |
| Sakit, Izin | Pengajuan sehari penuh yang sudah disetujui |
| Tanpa keterangan | Hari kerja yang sudah lewat tanpa absen dan tanpa pengajuan yang disetujui |
| Belum absen | Hari ini atau hari kerja yang belum lewat |
| Libur | Tidak ada jadwal, hari libur, atau sebelum karyawan bergabung |

Persentase hadir = hari hadir ÷ (hadir + sakit + izin + tanpa keterangan).

### 7.2 Jam kerja

- Dihitung hanya di dalam jadwal, sampai menit, dan dikurangi waktu istirahat bila diatur.
- Datang lebih awal tidak menambah jam kerja.
- Waktu setelah jadwal pulang dicatat terpisah. Waktu itu menjadi lembur hanya bila admin menyetujui.
- Tanpa absen pulang, jam kerja hari itu nol sampai dikoreksi.

### 7.3 Rumus gaji

> **Gaji = total jam kerja × gaji per jam**

| Bagian | Aturan |
|---|---|
| Menit | Ikut dihitung. 1 jam 30 menit = 1,5 jam |
| Lembur disetujui | Memakai tarif yang sama, kecuali tarif lembur diisi |
| Tunjangan dan potongan | Awalnya nol. Komponen bulanan hanya ikut bila rekapnya bulan penuh |
| Contoh | 139 jam 25 menit × Rp15.000 = Rp2.091.250 |

### 7.4 Nilai awal yang dapat diubah

| Pengaturan | Nilai awal | Tempat mengubah |
|---|---|---|
| Gaji per jam | Rp15.000 | Penggajian |
| Radius lokasi | 100 m | Lokasi dan metode |
| Absen masuk dibuka | 90 menit sebelum jadwal | Jadwal kerja |
| Absen masuk ditutup | 240 menit setelah jadwal mulai | Jadwal kerja |
| Batas absen pulang | 360 menit setelah jadwal selesai | Jadwal kerja |
| Metode absen | GPS atau QR Code | Lokasi dan metode |

## 8. Kebutuhan nonfungsional

### 8.1 Keamanan

| Lapisan | Kebutuhan |
|---|---|
| Database | Tidak dapat dibuka dari internet umum. Data wajah dan lampiran dienkripsi |
| Server | Semua alamat memeriksa login dan hak akses. Percobaan dibatasi. Kata sandi disimpan sebagai hash |
| Aplikasi | Hanya HTTPS. Kata sandi tidak disimpan di ponsel. Kunci masuk terenkripsi dan dapat dimatikan dari server |
| Sebelum terbit | Pemeriksaan keamanan server, kode, dan APK berjalan otomatis. Bila satu gagal, APK tidak terbit |

### 8.2 Privasi

- Foto wajah tidak disimpan. Yang disimpan adalah angka hasil pengukuran, dalam bentuk terenkripsi.
- Lokasi hanya dibaca saat absen. Riwayat percobaan absen, termasuk koordinatnya, dihapus setelah 90 hari.
- Karyawan yang menolak direkam dapat dicatat lewat absensi manual yang disetujui admin.
- Data biometrik termasuk data pribadi spesifik menurut UU No. 27 Tahun 2022. Sekolah perlu meminta pendapat ahli hukum sebelum pemakaian resmi.

### 8.3 Keandalan dan perangkat

| Hal | Kebutuhan |
|---|---|
| Ponsel | Android 7 ke atas dengan kamera depan dan GPS. Unduhan masuk ke folder Download pada Android 10 ke atas |
| Sinyal putus | Aplikasi tetap terbuka dengan data terakhir dan tersambung lagi sendiri |
| Waktu | Selalu memakai jam server sesuai zona waktu sekolah (WIB, WITA, atau WIT) |
| Cadangan data | Wajib tersedia sebelum pemakaian resmi. **Saat ini belum ada** |
| Bahasa | Seluruh aplikasi berbahasa Indonesia |

## 9. Rancangan sistem

![Rancangan sistem](gambar/prd-arsitektur.png)

| Bagian | Teknologi |
|---|---|
| Aplikasi dan dashboard | Flutter |
| Server | Node.js dengan NestJS, WebSocket untuk kabar langsung |
| Database | PostgreSQL dengan Prisma |
| Pengenal wajah | face-api di server sendiri. ML Kit di ponsel untuk memandu posisi |
| Laporan | ExcelJS dan PDFKit |
| Pembuatan APK | GitHub Actions |
| Tempat server | Railway |

### 9.1 Data utama

| Data | Isi pokok |
|---|---|
| Sekolah dan jenjang | Nama, zona waktu, gaji per jam, kode pendaftaran, kebijakan bukti |
| Akun dan sesi | ID, hash kata sandi, peran, sesi ponsel yang aktif |
| Karyawan | ID otomatis, nama, jenjang, jabatan, kelas, status persetujuan |
| Wajah | Angka terenkripsi, status, waktu persetujuan |
| Jadwal, lokasi, metode | Jam kerja, titik GPS dan radius, cara absen |
| Absensi | Jam masuk dan pulang, menit kerja, terlambat, lembur, tanda pemeriksaan |
| Pengajuan dan koreksi | Tanggal, alasan, bukti, keputusan, catatan |
| Gaji | Tarif, komponen, hasil per bulan, riwayat persetujuan |
| Notifikasi dan audit log | Pesan untuk pengguna dan jejak perubahan |

### 9.2 Kelompok alamat server

| Kelompok | Kegunaan |
|---|---|
| `/auth`, `/auth/register` | Masuk, sesi, kata sandi, verifikasi dua langkah, pendaftaran |
| `/employees`, `/registrations`, `/faces` | Karyawan, persetujuan pendaftar, wajah |
| `/attendance` | Mulai dan selesai absen, QR, pemeriksaan, koreksi |
| `/leaves` | Pengajuan sakit dan izin |
| `/schedules`, `/locations`, `/methods` | Aturan absensi |
| `/monitoring`, `/reports`, `/reports/pay` | Pemantauan, rekap, rekap gaji dan Excel |
| `/payroll` | Tarif, hitung gaji, persetujuan, slip |
| `/ai`, `/notifications`, `/audit-logs` | Asisten, notifikasi, jejak perubahan |

## 10. Rencana pengujian

| Lapisan | Yang diuji | Status |
|---|---|---|
| Server | Aturan absensi, gaji, hak akses, dan Excel dengan database asli | Lulus otomatis |
| Tampilan | Alur dan ukuran layar karyawan dan admin | Lulus otomatis |
| Emulator Android | Daftar, rekam wajah, absen QR dan GPS, offline, izin, dan unduh Excel | Lulus otomatis |
| Keamanan | Alamat server, pustaka, kode, isi APK, dan penyimpanan ponsel | Lulus otomatis |
| Ponsel asli | Kamera, GPS, dan QR di beberapa merek | **Belum** |
| Akurasi wajah | Salah terima dan salah tolak pada karyawan nyata | **Belum** |
| Uji penetrasi | Pemeriksaan oleh pihak luar | **Belum** |

## 11. Tahap peluncuran

Jumlah orang dan lama waktu di tahap 2 adalah usulan yang bisa disesuaikan sekolah.

| Tahap | Pekerjaan | Boleh lanjut bila |
|---|---|---|
| 1. Pembuatan | Semua kebutuhan di bab 6 | Uji otomatis lulus. **Selesai** |
| 2. Uji coba kecil | 5 sampai 10 karyawan memakai aplikasi 2 minggu bersama absen kertas | Tidak ada wajah orang lain yang diterima, dan jam kerja cocok dengan kertas |
| 3. Siap resmi | Server berbayar, cadangan harian, verifikasi dua langkah untuk semua admin, pendapat ahli hukum | Pemulihan cadangan pernah dicoba dan berhasil |
| 4. Pakai penuh | Semua karyawan. Absen kertas tetap menjadi cadangan pada bulan pertama | Gaji bulan pertama cocok dengan hitungan manual |

## 12. Risiko

| Risiko | Dampak | Penanganan |
|---|---|---|
| Paket percobaan server habis dan tidak ada cadangan | Data absensi dan gaji hilang | Naik ke paket berbayar dan aktifkan cadangan sebelum tahap 3. Sampai saat itu, unduh Excel secara rutin |
| Akurasi wajah belum diukur | Karyawan ditolak, atau orang lain diterima | Uji coba kecil, lalu setel ambang kecocokan |
| Video yang disiapkan khusus mengelabui kamera | Absen palsu | Gerakan acak dan pemeriksaan admin. Jangan jadikan satu-satunya bukti sanksi |
| Kode sekolah tersebar | Orang luar mendaftar | Ganti atau tutup kode. Semua pendaftar tetap perlu disetujui |
| Karyawan lupa absen pulang | Gaji kurang | Pengingat, tanda di rekap, dan koreksi |
| Kunci tanda tangan APK hilang | Versi baru tidak bisa dipasang di atas versi lama | Isi rahasia `SIGNING_PASSWORD` di GitHub dan simpan salinannya |

## 13. Keputusan yang masih terbuka

| Pertanyaan | Yang memutuskan |
|---|---|
| Apakah hari sakit dan izin tetap dibayar? Sekarang tidak dibayar karena jam kerjanya nol | Sekolah |
| Berapa toleransi terlambat, dan apakah ada potongan? | Sekolah |
| Apakah kepala sekolah harus menyetujui gaji setiap bulan, atau cukup Excel? | Sekolah |
| Siapa penanggung jawab data pribadi, dan berapa lama data disimpan? | Sekolah |
| Server berbayar mana yang dipakai untuk peluncuran resmi? | Pemilik produk |

## 14. Istilah

| Istilah | Arti |
|---|---|
| Liveness | Pemeriksaan bahwa yang di depan kamera orang hidup, bukan foto |
| Radius | Jarak terjauh dari titik sekolah yang masih diterima |
| Toleransi | Menit setelah jam masuk yang belum dianggap terlambat |
| Audit log | Catatan siapa mengubah apa dan kapan |
| APK | Berkas pemasangan aplikasi Android |

## 15. Riwayat dokumen

| Versi | Perubahan |
|---|---|
| 1.0 sampai 1.1 | Rancangan awal, pendaftaran dengan wajah, ID otomatis |
| 1.2 | Nama NexaPresensi, satu sekolah lima jenjang, gaji per jam |
| 2.0 | Disusun ulang lengkap. Ditambah tetap masuk dan offline, izin menutup absen, rekap gaji ke Excel, tahap peluncuran, dan keputusan terbuka |
| 2.1 | Perkiraan gaji dihapus dari halaman karyawan. Hitungan gaji hanya terlihat oleh admin, kepala sekolah, dan Super Admin (F8, bab 3.1) |
