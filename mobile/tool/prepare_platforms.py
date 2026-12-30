"""Menyiapkan folder android/ dan web/ dari templat resmi Flutter, lalu memasang izin dan nama aplikasi."""
import pathlib, re, subprocess

root = pathlib.Path(__file__).resolve().parent.parent
subprocess.run(['flutter', 'create', '--platforms=android,web', '--org', 'id.smartschool', '--project-name', 'smart_school_attendance', '--no-pub', '.'], cwd=root, check=True)

m = root / 'android/app/src/main/AndroidManifest.xml'
s = m.read_text()
if 'android.permission.CAMERA' not in s:
    perms = ''.join(f'    <uses-permission android:name="android.permission.{p}"/>\n' for p in ['INTERNET', 'CAMERA', 'ACCESS_FINE_LOCATION', 'ACCESS_COARSE_LOCATION'])
    # Izin bawaan plugin yang tidak dipakai aplikasi ini dibuang.
    perms += ''.join(f'    <uses-permission android:name="android.permission.{p}" tools:node="remove"/>\n' for p in ['RECORD_AUDIO', 'WRITE_EXTERNAL_STORAGE', 'READ_EXTERNAL_STORAGE'])
    s = s.replace('<manifest ', '<manifest xmlns:tools="http://schemas.android.com/tools" ', 1)
    s = re.sub(r'(<manifest[^>]*>\n)', lambda x: x[1] + perms, s, count=1)
    s = re.sub(r'android:label="[^"]*"', 'android:label="Smart School"', s, count=1)
    s = s.replace('<application', '<application\n        android:allowBackup="false"\n        android:usesCleartextTraffic="false"', 1)
    m.write_text(s)

g = root / 'android/app/build.gradle.kts'
t = g.read_text()
t = t.replace('minSdk = flutter.minSdkVersion', 'minSdk = 24')
g.write_text(t)

w = root / 'web/index.html'
h = w.read_text().replace('<title>smart_school_attendance</title>', '<title>Smart School Attendance</title>').replace('<html>', '<html lang="id">')
w.write_text(h)
for f in ['test/widget_test.dart']:
    (root / f).unlink(missing_ok=True)
