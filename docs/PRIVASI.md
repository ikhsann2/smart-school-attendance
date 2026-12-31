# Privasi data wajah

UU No. 27 Tahun 2022 tentang Pelindungan Data Pribadi menggolongkan data biometrik sebagai data pribadi yang bersifat spesifik. Dokumen ini menjelaskan cara aplikasi memperlakukannya, bukan nasihat hukum. Mintalah pendapat ahli hukum sebelum dipakai resmi.

- **Persetujuan.** Kamera pendaftaran baru terbuka setelah karyawan membaca tujuan dan mencentang persetujuan. Waktu dan versi persetujuan dicatat.
- **Yang disimpan.** Template angka terenkripsi AES-256-GCM. Foto pendaftaran dan foto absen hanya diproses di memori, tidak disimpan.
- **Akses.** API tidak pernah mengirim template. Admin hanya melihat statusnya.
- **Penghapusan.** Karyawan dapat menghapus sendiri lewat Profil. Template juga dihapus saat data karyawan dihapus.
- **Alternatif.** Karyawan yang tidak setuju atau gagal dikenali dapat dicatat lewat absensi manual yang harus disetujui dan masuk audit log.
- **Lokasi.** Dibaca sekali saat absen. Tidak ada pelacakan di latar belakang. Riwayat sesi absensi (termasuk koordinat) dihapus setelah 90 hari.

Tugas sekolah: menetapkan penanggung jawab data, masa simpan catatan absensi dan gaji, serta prosedur bila terjadi kebocoran.

## Data di ponsel

Aplikasi menyimpan token sesi, identitas, dan absensi terakhir milik karyawan itu sendiri, terenkripsi dengan kunci di Android Keystore. Kata sandi dan foto wajah tidak disimpan. Data hilang saat keluar dengan pilihan ingat akun dimatikan, atau saat akun dihapus dari HP.
