#!/usr/bin/env bash
# Alur nyata di emulator: daftar -> rekam wajah -> disetujui -> absen QR (kamera belakang lalu depan) -> absen pulang GPS.
set -uo pipefail
cd "$(dirname "$0")"; OUT=${OUT:-/tmp/hasil}; mkdir -p "$OUT"; export MAESTRO_CLI_NO_ANALYTICS=1
APP=id.smartschool.smart_school_attendance
shot() { adb exec-out screencap -p > "$OUT/$1.png"; }
fail() { echo "GAGAL: $1"; shot gagal; screen > "$OUT/gagal.xml"; adb logcat -d > "$OUT/logcat.txt"; exit 1; }
flow() { (cd "$OUT" && maestro test --no-ansi "$OLDPWD/$1" "${@:2}") || fail "$1"; }
screen() { adb shell uiautomator dump /sdcard/u.xml >/dev/null 2>&1; adb shell cat /sdcard/u.xml 2>/dev/null; }
# Memotret layar tiap beberapa detik sampai teks yang ditunggu muncul.
until_text() { local end=$((SECONDS + $3)) i=0; while [ $SECONDS -lt $end ]; do [ $i -lt 8 ] && shot "$2-$i"; i=$((i+1)); X=$(screen); echo "$X" | grep -oE 'content-desc="[^"]+"' | tail -4 | tr '\n' ' ' >> "$OUT/teks.txt"; echo >> "$OUT/teks.txt"; if echo "$X" | grep -qE "$1"; then echo "OK: $1 (${SECONDS}s)"; shot "$2-selesai"; return 0; fi; sleep 1; done; fail "tidak muncul: $1"; }

adb wait-for-device; adb logcat -G 8M; adb logcat -c
adb reverse tcp:3000 tcp:3000; adb emu geo fix 106.8 -6.2
adb shell settings put global hide_error_dialogs 1; adb shell settings put system screen_brightness 40; sleep 15
adb install -r "$APK" || fail pasang
# Rekam animasi pembuka, lalu ikon di daftar aplikasi.
adb shell pm grant $APP android.permission.CAMERA; adb shell screenrecord --time-limit 12 --size 540x1200 /sdcard/buka.mp4 & sleep 2
adb shell am start -W -n $APP/.MainActivity >/dev/null; wait $!; adb pull /sdcard/buka.mp4 "$OUT/" >/dev/null; ffmpeg -v error -y -i "$OUT/buka.mp4" -vf fps=8 "$OUT/buka-%02d.png"
adb shell input keyevent HOME; sleep 2; adb shell input swipe 500 1900 500 500 300; sleep 3; shot 00-ikon
flow daftar.yaml -e KODE="$KODE"
until_text 'Tunggu verifikasi admin|Pendaftaran terkirim' 03-rekam-wajah 150
adb shell dumpsys display | grep -iE 'brightness' | grep -iE 'override|mWindowManagerBrightness' | head -5
node siapkan.mjs setujui || fail setujui
touch /tmp/qr.txt.tampil
flow absen_qr.yaml
until_text 'Lihat lurus|Toleh|Tersenyum|Mencocokkan|Absen masuk tercatat' 05-pindai-qr 60
rm /tmp/qr.txt.tampil
until_text 'Absen masuk tercatat|Tercatat terlambat' 06-wajah-setelah-qr 150
(while true; do adb emu geo fix 106.8 -6.2 >/dev/null; sleep 1; done) >/dev/null 2>&1 & GEO=$!; trap 'kill $GEO' EXIT
flow absen_gps.yaml
until_text 'Absen pulang tercatat' 08-wajah-gps 150
flow gaji.yaml
# Aplikasi ditutup paksa, server tidak terjangkau: tetap masuk dengan data terakhir.
adb shell am force-stop $APP; adb reverse --remove-all; adb shell am start -W -n $APP/.MainActivity >/dev/null
until_text 'Offline, data terakhir' 10-offline 60
grep -q 'Halo, Guru' <<<"$X" || fail 'beranda tidak terbuka saat offline'
adb reverse tcp:3000 tcp:3000
flow keluar.yaml
# Izin hari ini: tombol absen hilang. Lalu admin mencari satu karyawan dan mengunduh Excel ke folder Download.
ID=$(node siapkan.mjs izin) || fail izin
flow izin.yaml -e ID="$ID"
flow rekap.yaml
F=$(adb shell ls /sdcard/Download | tr -d '\r' | grep -m1 'rekap-gaji-SMK-0001.*xlsx') || fail 'Excel tidak ada di folder Download'
adb pull "/sdcard/Download/$F" "$OUT/rekap.xlsx" >/dev/null; python3 -c "
import zipfile,sys; z=zipfile.ZipFile(sys.argv[1]); s=''.join(z.read(n).decode() for n in z.namelist() if n.endswith('.xml')); assert 'TOTAL GAJI' in s and 'Guru Uji' in s" "$OUT/rekap.xlsx" || fail 'isi Excel salah'; echo "OK: $F tersimpan"
# Isi penyimpanan aplikasi dibuka sebagai root: kata sandi, nama, dan token tidak boleh terbaca.
adb root >/dev/null; sleep 4; adb wait-for-device
adb shell "ls -R /data/data/$APP/shared_prefs"; [ "$(adb shell "ls /data/data/$APP/shared_prefs | wc -l" | tr -d '\r')" -gt 0 ] || fail 'penyimpanan aplikasi tidak terbaca'
for x in kata-sandi-uji 'Guru Uji' refreshToken employeeNo; do [ -z "$(adb shell "grep -rl '$x' /data/data/$APP 2>/dev/null")" ] || fail "tersimpan tanpa enkripsi: $x"; done; echo 'OK: penyimpanan terenkripsi'
adb logcat -d > "$OUT/logcat.txt"
grep -E 'FATAL EXCEPTION' "$OUT/logcat.txt" && fail crash
echo SEMUA LULUS
