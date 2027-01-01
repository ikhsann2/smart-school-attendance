# Panduan pemasangan

Semua dikerjakan lewat browser. Tidak perlu memasang Flutter, Android Studio, atau Android SDK.

## 1. Server

### Pilihan A: Render (paling mudah)

1. Buat akun di https://render.com dan hubungkan GitHub.
2. **New > Blueprint**, pilih repo ini. File `render.yaml` mengatur semuanya.
3. Tekan **Apply**. Kata sandi awal Super Admin dibuat otomatis; lihat di layanan **smart-school-attendance > Environment > SEED_ADMIN_PASSWORD**. ID-nya `superadmin`.
4. Tunggu selesai, lalu salin alamatnya, misalnya `https://smart-school-attendance.onrender.com`.

Batas paket gratis Render: server tidur setelah 15 menit tanpa pengunjung, memori hanya 512 MB, dan **database gratis kedaluwarsa setelah 30 hari**. Cocok untuk mencoba, bukan untuk pemakaian sekolah sehari-hari.

Render bisa meminta kartu pembayaran untuk verifikasi, termasuk untuk paket gratis.

### Pilihan B: Railway (percobaan tanpa kartu)

1. Buat proyek di https://railway.com, tambahkan **PostgreSQL**, lalu tambahkan repo ini lewat alamat GitHub-nya. File `railway.json` mengatur sisanya.
2. Pasang **volume** di `/data` pada layanan server. Kunci rahasia dibuat otomatis di sana.
3. Isi variabel: `DATABASE_URL=${{Postgres.DATABASE_URL}}`, `RAILWAY_RUN_UID=0`, `PORT=3000`.
4. Di **Settings > Networking**, tekan **Generate Domain** dengan port 3000.
5. Kata sandi awal `superadmin` tampil sekali di log pemasangan pertama.

### Pilihan C: Server sendiri (VPS)

```bash
git clone https://github.com/ikhsann2/smart-school-attendance && cd smart-school-attendance
printf 'POSTGRES_PASSWORD=%s\nJWT_SECRET=%s\nDATA_KEY=%s\n' "$(openssl rand -hex 24)" "$(openssl rand -hex 32)" "$(openssl rand -hex 32)" > .env
docker compose up -d --build
docker compose logs app | grep "Super Admin"
```

Aplikasi Android hanya menerima alamat `https://`, jadi pasang reverse proxy dengan sertifikat (misalnya Caddy) di depan port 3000.

**Kunci tanda tangan APK.** Di GitHub buka Settings > Secrets and variables > Actions, lalu buat rahasia `SIGNING_PASSWORD` berisi minimal 20 karakter acak dan simpan salinannya. Kunci APK lalu disimpan terenkripsi di rilis. Tanpa itu kunci hanya ada di cache Actions, yang bisa hilang bila tujuh hari tidak dipakai.

**Simpan salinan `DATA_KEY`.** Bila hilang, data wajah dan lampiran tidak bisa dibuka lagi.

## 2. APK

Unduh dari halaman Releases di ponsel, lalu izinkan pemasangan dari browser. Saat masuk pertama kali, isi alamat server.

Agar alamat server terisi otomatis: di GitHub buka **Settings > Secrets and variables > Actions > Variables**, buat `API_URL` berisi alamat server, lalu jalankan ulang workflow.

Kunci tanda tangan APK disimpan di cache GitHub, yang bisa terhapus bila lama tidak ada build. Kalau itu terjadi, versi lama harus dihapus dari ponsel sebelum memasang versi baru. Sebelum dipakai resmi, buat keystore tetap (alias `androiddebugkey`, kata sandi `android`) dan simpan isinya dalam base64 sebagai secret `SIGNING_KEYSTORE`.

## 3. Urutan pengaturan awal

1. Super Admin: isi profil sekolah (sudah dibuat otomatis), lalu buat akun admin dan kepala sekolah. Atur gaji per jam di menu Penggajian.
2. Aktifkan verifikasi dua langkah di Pengaturan.
3. Admin: tambah titik GPS (berdiri di sekolah, tekan "Pakai lokasi saya sekarang"), pilih metode, buat jadwal.
4. Admin: bagikan kode pendaftaran dari menu Data karyawan. Karyawan mendaftar sendiri di aplikasi dan merekam wajah.
5. Admin: setujui pendaftar setelah memastikan orangnya. Admin juga tetap bisa menambah karyawan sendiri.

## Cadangan database

```bash
docker compose exec -T db pg_dump -U app -Fc app > cadangan-$(date +%F).dump
docker compose exec -T db pg_restore -U app -d app --clean < cadangan-2026-12-30.dump
```

Dokumentasi API ada di `/api/docs`, hanya saat server dijalankan untuk pengembangan. Di server sekolah halaman itu ditutup.

## Pengaturan rahasia

Nilai di bawah ini hanya diisi di server (Railway: **Variables**) atau di file `.env` di komputer sendiri. Jangan pernah mengunggahnya ke GitHub.

| Nama | Kegunaan |
|---|---|
| `DATABASE_URL` | Alamat database |
| `JWT_SECRET` | Menandatangani sesi masuk, minimal 32 karakter acak |
| `DATA_KEY` | Mengenkripsi data wajah dan lampiran |
| `SEED_ADMIN_PASSWORD` | Kata sandi awal Super Admin, opsional |
| `REDIS_URL`, `CORS_ORIGIN`, `FACE_MATCH_THRESHOLD`, `PORT` | Opsional |
