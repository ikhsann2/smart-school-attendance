# PRD Frontend NexaPresensi

Dokumen kebutuhan tampilan dari awal sampai akhir. Versi 2.1, 1 Januari 2027.

| Hal | Isi |
|---|---|
| Cakupan | Aplikasi Android untuk karyawan dan admin, serta dashboard web untuk admin. Keduanya dari satu kode Flutter |
| Pembaca | Desainer, pembuat aplikasi, dan penguji |
| Pasangan dokumen | PRD NexaPresensi, untuk aturan bisnis dan alasan setiap fitur |

## 1. Arah desain

Aplikasi ini dibuka setiap pagi di gerbang sekolah. Tampilannya mengambil benda yang memang ada di sana: **halaman sekolah, bendera, kartu absen kertas, dan cap stempel**. Satu momen yang harus diingat orang adalah **cap jatuh di kartu absen**.

### 1.1 Prinsip

1. **Satu layar, satu tugas.** Di beranda karyawan hanya ada satu tombol besar.
2. **Selalu jelaskan alasannya.** Bila absen ditutup atau ditolak, layar menyebut sebabnya dan langkah berikutnya.
3. **Gerak punya sebab.** Benda bergerak karena didorong, ditarik, atau dijatuhkan. Selain itu diam.
4. **Tenang untuk admin.** Admin bekerja lama di layar ini, jadi padat, rapi, dan minim animasi.

### 1.2 Yang dihindari supaya tidak tampak buatan AI

| Kebiasaan umum | Gantinya di sini |
|---|---|
| Semua kartu memudar dari bawah satu per satu | Halaman langsung tampil. Hanya data baru yang bergerak |
| Garis pemindai bercahaya di atas wajah | Goresan kapur yang menunjukkan arah menoleh |
| Centang hijau membesar | Cap stempel jatuh dan kartu tertekan |
| Gradien ungu-biru, kaca buram, dan neon | Langit yang warnanya mengikuti jam sebenarnya |
| Gerakan sama rata di semua tempat | Setiap benda bergerak sesuai beratnya |

## 2. Pengguna dan perangkat

| Pengguna | Perangkat utama | Keadaan saat memakai |
|---|---|---|
| Karyawan | Ponsel Android, layar 360 px ke atas | Berdiri, terburu-buru, di luar ruangan, satu tangan |
| Admin | Laptop atau ponsel | Duduk, mencari dan memeriksa banyak data |
| Kepala sekolah | Ponsel | Sebentar, untuk menyetujui atau memantau |
| Layar QR di gerbang | Laptop atau tablet | Dilihat dari jarak sekitar satu meter |

## 3. Peta layar dan navigasi

![Peta layar](gambar/prd-peta-layar.png)

| Aturan | Perilaku |
|---|---|
| Menu karyawan | Empat pilihan di bawah: Beranda, Riwayat, Pengajuan, Profil |
| Menu admin | Tetap di kiri pada lebar 1000 px ke atas. Di bawah itu menjadi laci menu |
| Hak akses | Menu yang tidak boleh dibuka tidak ditampilkan |
| Belum masuk | Semua alamat mengarah ke halaman Masuk |
| Kata sandi sementara | Hanya halaman Ganti kata sandi yang bisa dibuka |
| Pendaftar baru | Langsung diarahkan merekam wajah |
| Formulir | Lembar bawah di ponsel, dialog selebar maksimal 560 px di layar lebar |

## 4. Sistem desain

### 4.1 Warna

| Nama | Kode | Dipakai untuk |
|---|---|---|
| Biru tua | `#1769AA` | Tombol utama, judul menu, logo |
| Biru langit | `#38A7F5` | Grafik, garis menu aktif, status izin |
| Biru muda | `#87CEEB` | Menu terpilih, lingkaran inisial |
| Latar biru | `#EAF6FF` | Panel ringkasan, latar menu |
| Teks | `#1D2939` | Teks utama |
| Teks redup | `#667085` | Keterangan |
| Tinta cap | `#C8343C` | Cap dan merah bendera |
| Kertas | `#FFFBF1` | Kartu absen |
| Hijau | `#16A36A` | Hadir, disetujui |
| Kuning | `#E5A000` | Terlambat, menunggu |
| Merah | `#E5484D` | Sakit, ditolak |
| Abu tua | `#475467` | Tanpa keterangan |

Tombol memakai biru tua, karena teks putih di atas biru muda sulit dibaca. Status selalu disertai tulisan, tidak hanya warna.

### 4.2 Huruf

Semua teks memakai **Plus Jakarta Sans**.

| Pemakaian | Ukuran | Ketebalan |
|---|---|---|
| Jam di beranda | 46 | 800 |
| Total gaji | 28 sampai 30 | 800 |
| Judul halaman karyawan | 22 | 800 |
| Judul bagian | 16 sampai 17 | 700 sampai 800 |
| Isi | 14 sampai 16 | 400 sampai 600 |
| Keterangan kecil | 12 sampai 13 | 400 |

### 4.3 Bentuk dan jarak

| Hal | Ukuran |
|---|---|
| Tinggi tombol | Minimal 48 px |
| Sudut tombol dan kotak isian | 12 px |
| Sudut panel | 10 px, dengan garis tepi `#DCE8F2` |
| Tepi halaman | 18 sampai 20 px |
| Lebar isi karyawan | Maksimal 640 px |

### 4.4 Logo

Huruf **N** dari satu garis tebal. Kaki kanannya lebih pendek dan diberi kepala kuning, sehingga terbaca sebagai orang yang hadir. Tanpa gradien dan bayangan, supaya jelas sebesar ikon.

### 4.5 Komponen

| Komponen | Kegunaan | Aturan |
|---|---|---|
| Tombol menonjol | Absen Masuk dan Absen Pulang | Satu per layar. Turun saat ditekan |
| Tombol biasa | Aksi utama dan aksi kedua | Menampilkan putaran saat bekerja dan tidak bisa ditekan dua kali |
| Panel | Mengelompokkan isi | Judul di atas, aksi di kanan |
| Label status | Hadir, Terlambat, Disetujui, dan lainnya | Titik warna ditambah tulisan |
| Kartu absen | Jam masuk dan pulang | Kertas berlubang dengan dua kolom |
| Cap | Hasil absen | HADIR, TERLAMBAT, atau PULANG |
| Halaman sekolah | Beranda dan Masuk | Tidak boleh menutupi atau menunda tombol |
| Kalender | Kehadiran sebulan | Tujuh kolom. Rincian muncul saat ditekan |
| Pemilih bulan | Rekap dan gaji | Bulan yang belum berjalan tidak bisa dipilih |
| Baris offline | Semua halaman | Muncul di atas selama server tidak terjangkau |

## 5. Bahasa gerak

| Benda | Gerak | Alasan |
|---|---|---|
| Logo saat dibuka | N ditulis satu tarikan, kepala jatuh, nama keluar, lembar biru ditarik ke atas. Sekitar 2,5 detik | Memperkenalkan merek sekali, lalu selesai |
| Cap | Jatuh 170 ms, memantul sedikit, miring beberapa derajat, ponsel bergetar | Tangan orang tidak pernah mengecap lurus |
| Kartu absen | Tertekan tepat saat dicap | Kertas menerima tekanan |
| Bendera | Gelombang makin besar ke ujung | Ujung tiang diam, ujung kain bebas |
| Awan | Bergeser pelan dengan kecepatan berbeda | Yang jauh tampak lebih lambat |
| Garis menu aktif | Ditarik seperti pensil dari kiri | Orang menggaris dari kiri |
| Panah arahan wajah | Bergoyang dua kali, lalu jeda | Seperti teman yang menunjuk |
| Jejak kaki | Melangkah menuju titik saat menunggu lokasi | Menunjukkan aplikasi masih bekerja |
| Pindah halaman | Lembar baru digeser menutup yang lama, 320 ms | Seperti menumpuk kertas |
| Baris absen baru | Terselip dari atas, 420 ms | Menandai data yang baru datang |

Garis gambar dibuat sedikit goyah, tetapi tetap di tempatnya supaya tidak berkedip. Bila pengaturan **hapus animasi** di ponsel aktif, semua benda langsung berada di posisi akhirnya.

## 6. Layar karyawan

![Halaman masuk, beranda, dan riwayat](gambar/prd-karyawan.png)

### 6.1 Masuk

| Bagian | Isi |
|---|---|
| Isi | Halaman sekolah, ID pengguna, kata sandi, tombol Masuk, tombol Daftar akun karyawan |
| Bila akun diingat | "Selamat datang kembali", nama dan ID, satu tombol Masuk tanpa kata sandi, dan pilihan Pakai akun lain |
| Bila gagal | Pesan dari server. Kotak kode 6 angka muncul bila verifikasi dua langkah aktif |

### 6.2 Daftar akun

Tiga langkah digambar sebagai jalan setapak menuju sekolah.

| Langkah | Isi | Tidak bisa lanjut bila |
|---|---|---|
| 1. Kode | Kode sekolah | Kode salah atau pendaftaran ditutup |
| 2. Data diri | Nama, jenjang, jabatan, telepon, kata sandi dua kali. Setelah itu ID otomatis ditampilkan besar | Ada isian wajib yang kosong, kata sandi kurang dari 10 karakter, atau tidak sama |
| 3. Wajah | Penjelasan data wajah, kotak persetujuan, lalu kamera | Persetujuan belum dicentang |

### 6.3 Beranda

Urutan dari atas: sapaan dan jam, kartu absen, satu tindakan utama, tombol Sakit dan Izin, lalu jadwal minggu ini. Langit mengikuti jam server: fajar, siang, senja, atau malam.

Bagian tindakan utama berubah sesuai keadaan:

| Keadaan | Yang tampil |
|---|---|
| Menunggu persetujuan admin | Pemberitahuan, tanpa tombol |
| **Sakit atau izin hari ini** | "Absen ditutup karena Anda mengajukan izin untuk hari ini", tanpa tombol |
| Wajah belum terdaftar atau ditolak | Penjelasan dan tombol Daftar wajah |
| Wajah sedang diperiksa | Pemberitahuan, tanpa tombol |
| Tidak ada jadwal | "Tidak ada jadwal kerja hari ini" |
| Belum absen | Tombol **Absen Masuk** |
| Sudah masuk | Tombol **Absen Pulang**. Sakit dan Izin menjadi abu-abu, dengan pilihan izin untuk hari lain |
| Sudah pulang | "Absensi hari ini lengkap" |

### 6.4 Absen

| Tahap | Tampilan |
|---|---|
| 1. Pilih cara | Lembar bawah: Lokasi GPS atau Pindai QR Code. Dilewati bila sekolah hanya memakai satu cara |
| 2. Periksa tempat | Jejak kaki menuju titik, atau kamera belakang untuk QR |
| 3. Wajah | Bingkai lonjong dari kapur, satu petunjuk singkat, potret otomatis saat posisi pas |
| 4. Hasil | Kartu absen, jam server, lalu cap jatuh |
| Bila gagal | Alasan yang jelas, tombol Coba lagi dan Kembali |

Petunjuk kamera singkat dan langsung, misalnya "Dekatkan ponsel" atau "Tahan sebentar". Tepi layar menjadi terang supaya wajah terlihat di tempat gelap.

### 6.5 Riwayat, Pengajuan, dan Profil

| Layar | Isi | Aksi |
|---|---|---|
| Riwayat | Persentase hadir, ringkasan, kalender berwarna, koreksi saya. Tidak ada angka gaji | Ganti bulan, unduh PDF, ajukan koreksi |
| Pengajuan | Tombol Sakit dan Izin, daftar pengajuan dengan status dan catatan admin | Kirim pengajuan dengan tanggal, alasan, dan foto |
| Profil | Data diri dan slip gaji | Unduh slip, ganti kata sandi, daftar atau hapus wajah, keluar |
| Notifikasi | Daftar pesan | Buka dari ikon lonceng |

## 7. Layar admin

![Dashboard admin](gambar/dashboard.png)

### 7.1 Daftar layar

| Layar | Isi | Aksi utama |
|---|---|---|
| Dashboard | Persentase hari ini, jumlah tiap status, grafik 14 hari, per jenjang, absensi terbaru | Melihat |
| Monitoring | Semua karyawan hari ini dengan jam, metode, dan status | Cari dan saring |
| Data karyawan | Kode sekolah, pendaftar yang menunggu, daftar karyawan | Setujui, tolak, tambah, ubah, atur ulang kata sandi atau wajah |
| Profil sekolah | Nama, alamat, zona waktu, jumlah karyawan per jenjang | Ubah |
| Pemeriksaan absensi | Absen yang ditandai janggal dan calon lembur | Terima, tolak, setujui lembur |
| Koreksi absensi | Permintaan koreksi dengan alasan | Setujui, tolak |
| QR Code | Kode besar, hitungan mundur 5 detik, kehadiran hari ini | Ganti Masuk atau Pulang |
| Lokasi dan metode | Titik, radius, cara absen | Tambah titik dari lokasi sekarang |
| Pengajuan izin, Pengajuan sakit | Daftar menurut status, dengan bukti | Setujui, minta perbaikan, tolak |
| Jadwal kerja | Jadwal aktif dan sasarannya | Buat, akhiri |
| Rekap absensi | Daftar bulanan semua karyawan | Unduh PDF dan Excel |
| **Rekap gaji karyawan** | Lihat bagian 7.2 | Cari dan unduh Excel |
| Penggajian | Gaji per jam, total, status tiap karyawan | Ubah tarif, hitung, ajukan, setujui, tandai dibayar |
| Laporan analisis | Ringkasan bulan dan pola yang perlu diperhatikan | Melihat |
| Asisten | Tanya jawab dengan contoh pertanyaan | Bertanya |
| Akun admin | Daftar akun admin dan kepala sekolah | Buat, nonaktifkan |
| Audit log | Jejak perubahan | Melihat |
| Pengaturan | Keamanan akun, kebijakan bukti, hak akses | Aktifkan verifikasi dua langkah |

### 7.2 Rekap gaji karyawan

![Hasil rekap gaji satu karyawan](gambar/prd-rekap-gaji.png)

Urutan dari atas mengikuti cara admin bekerja:

1. **Cari** nama atau ID. Hasil menyaring sambil mengetik.
2. **Saring** jenjang: TK, SD, SMP, SMA, atau SMK.
3. **Pilih waktu:** satu bulan, atau tanggal awal dan akhir.
4. **Gaji per jam** untuk hitungan ini. Kosong berarti memakai tarif tersimpan.
5. **Hasil** dan tombol **Unduh Excel**.

| Keadaan | Tampilan |
|---|---|
| Banyak karyawan | Total gaji dan total jam semua, lalu daftar. Tekan satu nama untuk rincian |
| Tinggal satu karyawan | Rinciannya langsung tampil tanpa ditekan |
| Rentang lebih dari satu bulan | Ditambah ringkasan per bulan |
| Ada hari tanpa absen pulang | Peringatan kuning dan arahan ke Koreksi absensi |
| Tidak ada yang cocok | "Tidak ada karyawan yang cocok" |
| Selesai mengunduh di Android 10 ke atas | "Tersimpan di folder Download", dengan tombol Buka dan Bagikan |
| Selesai mengunduh di browser | File terunduh seperti biasa dan namanya ditampilkan |

### 7.3 QR Code di gerbang

![Layar QR Code](gambar/qr.png)

Kode memakai hitam di atas putih supaya mudah dipindai. Hitungan mundur menunjukkan kapan kode berganti. Nama karyawan muncul di samping begitu absennya tercatat.

## 8. Keadaan layar

Setiap layar yang memuat data wajib menangani semua keadaan ini.

| Keadaan | Tampilan |
|---|---|
| Memuat | Kerangka abu-abu seukuran isinya |
| Kosong | Ikon dan satu kalimat, dengan tombol bila ada yang bisa dilakukan |
| Gagal | Alasan dan tombol Coba lagi |
| Offline, karyawan | Baris gelap di atas berisi waktu data terakhir. Data lama tetap terbaca |
| Offline, admin | Pemberitahuan tidak tersambung. Data admin tidak disimpan di ponsel |
| Berhasil | Pesan singkat di bawah |
| Aksi berbahaya | Dialog konfirmasi yang menyebut akibatnya, dengan tombol merah |

## 9. Bahasa di layar

| Aturan | Contoh |
|---|---|
| Kata sehari-hari, bukan istilah teknis | "Sinyal GPS lemah. Pindah ke tempat terbuka lalu coba lagi" |
| Tombol menyebut tindakannya | "Kirim pengajuan", bukan "OK" |
| Penolakan menyebut alasan dan angkanya | "Anda berada 240 m dari Gerbang. Batasnya 100 m" |
| Tidak menuduh | "Tanda di bawah adalah indikasi, bukan bukti" |
| Jam dan uang ditulis tetap sama | `139j 25m` dan `Rp 2.091.250` |

## 10. Aksesibilitas dan ukuran layar

1. Setiap tombol punya nama yang dibaca pembaca layar, termasuk tombol yang hanya berupa ikon.
2. Tinggi tombol minimal 48 px.
3. Tampil benar pada lebar 360 px dan huruf ponsel yang diperbesar 1,3 kali.
4. Status tidak dibedakan dengan warna saja.
5. Animasi berhenti bila pengaturan hapus animasi aktif.
6. Data admin ditampilkan sebagai daftar, bukan tabel lebar, supaya terbaca di ponsel.

## 11. Kebutuhan teknis frontend

### 11.1 Teknologi

| Kebutuhan | Pilihan |
|---|---|
| Kerangka | Flutter, Material 3 |
| Keadaan dan data | Riverpod |
| Perpindahan halaman | GoRouter |
| Hubungan ke server | Dio lewat HTTPS, Socket.IO untuk kabar langsung |
| Kamera dan QR | camera, mobile_scanner |
| Pemandu wajah | Google ML Kit di ponsel |
| Penyimpanan aman | flutter_secure_storage dengan Android Keystore |

### 11.2 Susunan folder

| Folder | Isi |
|---|---|
| `mobile/lib/features` | Satu folder per bagian: masuk, absen, wajah, izin, riwayat, admin, dan lainnya |
| `mobile/lib/widgets` | Komponen bersama: logo, halaman sekolah, cap, panel, tombol |
| `mobile/lib/themes` | Warna dan gaya dasar |
| `mobile/lib/services` | Hubungan ke server, kabar langsung, unduhan |
| `mobile/lib/providers` | Sesi dan data yang dipakai bersama |
| `mobile/test` | Uji tampilan |

### 11.3 Data per layar

| Layar | Alamat server |
|---|---|
| Beranda | `/attendance/today`, `/schedules/mine` |
| Absen | `/attendance/start`, `/attendance/sessions/:id/complete` |
| Riwayat | `/reports/employees/:id`, `/attendance/corrections` |
| Pengajuan | `/leaves`, `/leaves/mine` |
| Profil | `/auth/me`, `/payroll/mine`, `/faces/me` |
| Dashboard dan Monitoring | `/monitoring/today`, `/monitoring/trend`, kabar langsung |
| Data karyawan | `/employees`, `/registrations`, `/faces/pending` |
| Rekap gaji karyawan | `/reports/pay`, `/reports/pay/export` |
| Penggajian | `/payroll`, `/payroll/rate`, `/payroll/generate` |

### 11.4 Data yang disimpan di ponsel

| Data | Karyawan | Admin |
|---|---|---|
| Kata sandi | Tidak pernah | Tidak pernah |
| Kunci masuk terenkripsi | Ya, sampai 90 hari sejak pemakaian terakhir | Ya, sampai 14 hari |
| Data terakhir untuk offline | Ya, terenkripsi | Tidak |
| Foto wajah | Tidak pernah | Tidak pernah |

## 12. Diterima bila

| No | Syarat | Cara memeriksa |
|---|---|---|
| 1 | Karyawan baru dapat mendaftar sampai absen pertama tanpa bantuan | Uji coba dengan 5 karyawan |
| 2 | Tombol absen terlihat tanpa menggulir pada ponsel biasa | Tangkapan layar 400 × 860 px |
| 3 | Saat izin atau sakit, tombol absen tidak ada | Uji otomatis dan emulator |
| 4 | Admin menemukan satu karyawan dan mengunduh Excel dalam 1 menit | Coba langsung bersama admin |
| 5 | Tidak ada tulisan terpotong pada lebar 360 px dan huruf 1,3 kali | Uji otomatis |
| 6 | Aplikasi ditutup dan offline, karyawan tetap melihat data terakhir | Emulator |
| 7 | Semua keadaan di bab 8 tersedia | Periksa per layar |

Syarat 3, 5, dan 6 sudah lulus uji otomatis. Syarat 1 dan 4 menunggu uji coba di sekolah.

## 13. Pengembangan berikutnya

| Rencana | Alasan |
|---|---|
| Notifikasi saat aplikasi tertutup | Pengingat absen pulang mengurangi jam kerja yang hilang |
| Foto profil | Memudahkan admin mengenali karyawan |
| Lampiran PDF dari ponsel | Surat dokter sering berbentuk PDF. Server sudah menerimanya |
| Aplikasi iPhone | Bila ada karyawan yang memakainya |

## 14. Riwayat dokumen

| Versi | Perubahan |
|---|---|
| 1.0 sampai 1.1 | Arah desain, bahasa gerak, logo |
| 2.0 | Disusun ulang lengkap. Ditambah peta layar, sistem desain, rincian setiap layar, rekap gaji, keadaan layar, dan kebutuhan teknis |
| 2.1 | Panel perkiraan gaji dihapus dari Riwayat karyawan (bagian 6.5 dan 11.3) |
