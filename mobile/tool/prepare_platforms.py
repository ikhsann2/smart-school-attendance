"""Menyiapkan folder android/ dan web/ dari templat resmi Flutter, lalu memasang izin dan nama aplikasi."""
import json, pathlib, re, shutil, subprocess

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
    s = re.sub(r'android:label="[^"]*"', 'android:label="NexaPresensi"', s, count=1)
    s = s.replace('<application', '<application\n        android:allowBackup="false"\n        android:usesCleartextTraffic="false"', 1)
    m.write_text(s)

# Menyimpan unduhan langsung ke folder Download tanpa izin penyimpanan (Android 10 ke atas).
k = root / 'android/app/src/main/kotlin/id/smartschool/smart_school_attendance/MainActivity.kt'
assert k.exists()
k.write_text('''package id.smartschool.smart_school_attendance

import android.content.ContentValues
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "nexa/berkas").setMethodCallHandler { call, result ->
            try {
                when (call.method) {
                    "simpan" -> result.success(save(call.argument("nama")!!, call.argument("jenis")!!, call.argument("isi")!!))
                    "buka" -> {
                        val view = Intent(Intent.ACTION_VIEW).setDataAndType(Uri.parse(call.argument("uri")), call.argument("jenis")).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                        startActivity(view)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            } catch (e: Exception) {
                result.error("berkas", e.message, null)
            }
        }
    }

    private fun save(name: String, mime: String, bytes: ByteArray): String? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return null
        val values = ContentValues().apply {
            put(MediaStore.MediaColumns.DISPLAY_NAME, name)
            put(MediaStore.MediaColumns.MIME_TYPE, mime)
            put(MediaStore.MediaColumns.RELATIVE_PATH, Environment.DIRECTORY_DOWNLOADS)
            put(MediaStore.MediaColumns.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, values) ?: return null
        try {
            contentResolver.openOutputStream(uri)!!.use { it.write(bytes) }
        } catch (e: Exception) {
            contentResolver.delete(uri, null, null)
            throw e
        }
        contentResolver.update(uri, ContentValues().apply { put(MediaStore.MediaColumns.IS_PENDING, 0) }, null, null)
        return uri.toString()
    }
}
''')

g = root / 'android/app/build.gradle.kts'
t = g.read_text()
t = t.replace('minSdk = flutter.minSdkVersion', 'minSdk = 24')
g.write_text(t)

# Ikon aplikasi dari logo, dan layar pembuka biru polos yang menyambung ke animasi logo.
res, icons = root / 'android/app/src/main/res', root / 'tool/ikon'
for d in ['mdpi', 'hdpi', 'xhdpi', 'xxhdpi', 'xxxhdpi']:
    shutil.copy(icons / f'mipmap-{d}.png', res / f'mipmap-{d}/ic_launcher.png')
def write(name, text):
    p = res / name
    p.parent.mkdir(exist_ok=True)
    p.write_text('<?xml version="1.0" encoding="utf-8"?>\n' + text)
def vector(stem, dot):
    return f'''<vector xmlns:android="http://schemas.android.com/apk/res/android" android:width="108dp" android:height="108dp" android:viewportWidth="108" android:viewportHeight="108">
  <group android:translateX="15" android:translateY="15.6" android:scaleX=".15" android:scaleY=".15">
    <path android:pathData="M168,362V158L344,362V248" android:strokeColor="{stem}" android:strokeWidth="60" android:strokeLineCap="round" android:strokeLineJoin="round"/>
    <path android:pathData="M306,158a38,38 0,1 1,76 0a38,38 0,1 1,-76 0" android:fillColor="{dot}"/>
  </group>
</vector>'''
write('drawable/ic_foreground.xml', vector('#FFFFFF', '#FFC83D'))
write('drawable/ic_monochrome.xml', vector('#FFFFFF', '#FFFFFF'))
write('drawable/kosong.xml', '<shape xmlns:android="http://schemas.android.com/apk/res/android"><solid android:color="@android:color/transparent"/></shape>')
write('values/nexa.xml', '<resources><color name="nexa">#1769AA</color></resources>')
write('mipmap-anydpi-v26/ic_launcher.xml', '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android"><background android:drawable="@color/nexa"/><foreground android:drawable="@drawable/ic_foreground"/><monochrome android:drawable="@drawable/ic_monochrome"/></adaptive-icon>')
for d in ['drawable', 'drawable-v21']:
    write(f'{d}/launch_background.xml', '<layer-list xmlns:android="http://schemas.android.com/apk/res/android"><item android:drawable="@color/nexa"/></layer-list>')
for v, parent in [('values', 'Light'), ('values-night', 'Black')]:
    f = res / v / 'styles.xml'
    # Android 12 ke atas menampilkan ikon sendiri lebih dulu; dikosongkan supaya logo tidak muncul dua kali.
    launch = f'''<style name="LaunchTheme" parent="@android:style/Theme.{parent}.NoTitleBar">
        <item name="android:windowBackground">@drawable/launch_background</item>
        <item name="android:windowSplashScreenBackground">@color/nexa</item>
        <item name="android:windowSplashScreenAnimatedIcon">@drawable/kosong</item>
    </style>'''
    write(f'{v}-v31/styles.xml', '<resources>' + launch + re.search(r'<style name="NormalTheme".*?</style>', f.read_text(), re.S)[0] + '</resources>')

for f in ['192', '512', 'maskable-192', 'maskable-512']:
    shutil.copy(icons / f'web-{f}.png', root / f'web/icons/Icon-{f}.png')
shutil.copy(icons / 'favicon.png', root / 'web/favicon.png')
mf = root / 'web/manifest.json'
j = json.loads(mf.read_text())
j.update(name='NexaPresensi', short_name='NexaPresensi', description='Absensi dan penggajian karyawan sekolah', background_color='#1769AA', theme_color='#1769AA')
mf.write_text(json.dumps(j, indent=2))

w = root / 'web/index.html'
h = w.read_text().replace('<title>smart_school_attendance</title>', '<title>NexaPresensi</title>').replace('<html>', '<html lang="id">').replace('<body>', '<body style="background:#1769AA">').replace('content="smart_school_attendance"', 'content="NexaPresensi"')
w.write_text(h)
for f in ['test/widget_test.dart']:
    (root / f).unlink(missing_ok=True)
