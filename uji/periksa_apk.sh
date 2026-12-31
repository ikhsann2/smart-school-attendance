#!/usr/bin/env bash
# Pemeriksaan keamanan APK sebelum terbit. Pemakaian: periksa_apk.sh berkas.apk
set -euo pipefail
APK=$1; BT=$(ls -d "$ANDROID_HOME"/build-tools/* | sort -V | tail -1); bad=0
no() { echo "TIDAK AMAN: $1"; bad=1; }
M=$("$BT/aapt2" dump xmltree --file AndroidManifest.xml "$APK")
echo "$M" | grep -q 'debuggable.*=true' && no "APK bisa dibongkar debugger"
echo "$M" | grep -q 'allowBackup.*=false' || no "data aplikasi ikut cadangan"
echo "$M" | grep -q 'usesCleartextTraffic.*=false' || no "sambungan tanpa enkripsi diizinkan"
IZIN='INTERNET|CAMERA|ACCESS_FINE_LOCATION|ACCESS_COARSE_LOCATION|ACCESS_NETWORK_STATE|VIBRATE|WAKE_LOCK'
"$BT/aapt2" dump permissions "$APK" | grep "uses-permission" | grep -vE "android\.permission\.($IZIN)'|DYNAMIC_RECEIVER_NOT_EXPORTED" && no "ada izin yang tidak diperlukan"
"$BT/apksigner" verify --verbose --print-certs "$APK" | tee /tmp/ttd.txt | grep -E 'v2 scheme|SHA-256' ; grep -q 'v2 scheme.*true' /tmp/ttd.txt || no "tanda tangan v2 tidak ada"
T=$(mktemp -d); unzip -q "$APK" -d "$T"
grep -rlaE 'BEGIN (RSA |EC )?PRIVATE KEY|AKIA[0-9A-Z]{16}|postgres(ql)?://[^ ]+:[^ ]+@|awal-super-admin' "$T" && no "ada rahasia di dalam APK"
strings -n 8 "$T"/lib/arm64-v8a/libapp.so | grep -oE 'https?://[a-z0-9.-]+\.(app|com|id)' | sort -u
strings -n 8 "$T"/lib/arm64-v8a/libapp.so | grep -qE '^https://[a-z0-9.-]+\.up\.railway\.app' || no "alamat server bukan HTTPS"
[ $bad = 0 ] && echo "APK AMAN" || exit 1
