import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import '../gps/location_service.dart';
import 'admin_shell.dart';
import 'employees_page.dart';

class SchoolsPage extends ConsumerWidget {
  const SchoolsPage({super.key});
  static const zones = {'Asia/Jakarta': 'WIB', 'Asia/Makassar': 'WITA', 'Asia/Jayapura': 'WIT'};
  @override
  Widget build(BuildContext context, WidgetRef ref) => AdminPage(children: [
        Fetch('/reference', builder: (_, d) {
          final r = asJson(d), s = asList(r['schools']).first;
          return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Panel(
              title: s['name'] as String,
              action: TextButton.icon(onPressed: () => showForm<void>(context, 'Ubah profil sekolah', _SchoolForm(s)), icon: const Icon(Icons.edit_outlined), label: const Text('Ubah')),
              child: Text('${s['address'] ?? 'Alamat belum diisi'}\nZona waktu ${zones[s['timezone']] ?? s['timezone']}', style: const TextStyle(color: AppColors.muted)),
            ),
            const Gap(14),
            Panel(
              title: 'Jenjang',
              child: Column(children: [
                for (final l in asList(r['levels']))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 9),
                    child: Row(children: [
                      SizedBox(width: 52, child: Text(l['code'] as String, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800, color: AppColors.deep))),
                      Expanded(child: Text(l['name'] as String)), Text('${l['employees'] ?? 0} karyawan', style: const TextStyle(fontWeight: FontWeight.w600)),
                    ]),
                  ),
              ]),
            ),
          ]);
        }),
      ]);
}

class _SchoolForm extends ConsumerStatefulWidget {
  const _SchoolForm(this.old);
  final Json old;
  @override
  ConsumerState<_SchoolForm> createState() => _SchoolFormState();
}

class _SchoolFormState extends ConsumerState<_SchoolForm> {
  final _form = GlobalKey<FormState>();
  late final _name = TextEditingController(text: widget.old['name'] as String?), _addr = TextEditingController(text: widget.old['address'] as String?);
  late String _tz = widget.old['timezone'] as String;
  @override
  void dispose() {
    _name.dispose();
    _addr.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Nama sekolah'), validator: (v) => (v ?? '').trim().length < 3 ? 'Minimal 3 huruf' : null),
          const Gap(),
          DropdownButtonFormField<String>(initialValue: _tz, decoration: const InputDecoration(labelText: 'Zona waktu'), onChanged: (v) => _tz = v!, items: [for (final z in SchoolsPage.zones.entries) DropdownMenuItem(value: z.key, child: Text(z.value))]),
          const Gap(),
          TextFormField(controller: _addr, decoration: const InputDecoration(labelText: 'Alamat (opsional)')),
          const Gap(16),
          BusyButton(label: 'Simpan', onPressed: () async {
            if (!_form.currentState!.validate()) return;
            final body = {'name': _name.text.trim(), 'timezone': _tz, 'address': _addr.text.trim()};
            if (await run(context, ref, () => ref.read(apiProvider).patch('/schools/${widget.old['id']}', body), ok: 'Tersimpan') && context.mounted) Navigator.pop(context);
          }),
        ]),
      );
}

class LocationsPage extends ConsumerWidget {
  const LocationsPage({super.key});
  static const modes = {'EITHER': 'GPS atau QR Code', 'GPS': 'GPS saja', 'QR': 'QR Code saja', 'BOTH': 'GPS dan QR Code'};
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final school = schoolId(ref), edit = ref.watch(sessionProvider).valueOrNull!.can('policy.manage');
    return AdminPage(children: [
      Panel(
        title: 'Titik absensi GPS',
        action: edit ? TextButton.icon(onPressed: () => showForm<void>(context, 'Tambah titik absensi', _LocationForm(school)), icon: const Icon(Icons.add), label: const Text('Tambah')) : null,
        child: Fetch('/locations?schoolId=$school', builder: (_, d) {
          final l = asList(d);
          if (l.isEmpty) return const EmptyState('Belum ada titik. Karyawan belum bisa absen sebelum titik ini dibuat.', icon: Icons.place_outlined);
          return Column(children: [
            for (final x in l)
              ListTile(
                contentPadding: EdgeInsets.zero, leading: const Icon(Icons.place, color: AppColors.deep), title: Text(x['name'] as String), subtitle: Text('Radius ${x['radiusM']} m\n${x['latitude']}, ${x['longitude']}'), isThreeLine: true,
                trailing: edit ? IconButton(tooltip: 'Hapus', icon: const Icon(Icons.delete_outline), onPressed: () async {
                  if (await confirm(context, 'Hapus ${x['name']}?', 'Karyawan tidak bisa lagi absen di titik ini.', 'Hapus', danger: true) && context.mounted) await run(context, ref, () => ref.read(apiProvider).delete('/locations/${x['id']}'), ok: 'Titik dihapus');
                }) : null,
              ),
          ]);
        }),
      ),
      const Gap(14),
      Panel(
        title: 'Metode absensi',
        child: Fetch('/reference', builder: (_, refData) => Fetch('/methods?schoolId=$school', builder: (_, d) {
              final l = asList(d), positions = asList(asJson(refData)['positions']);
              String? modeOf(String? p) => l.where((m) => m['positionId'] == p).map((m) => m['mode'] as String).firstOrNull;
              Widget row(String label, String? positionId) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 5),
                    child: Row(children: [
                      Expanded(child: Text(label)),
                      DropdownButton<String>(
                        value: modeOf(positionId), hint: const Text('Ikut sekolah'), underline: const SizedBox.shrink(),
                        onChanged: edit ? (v) => run(context, ref, () => ref.read(apiProvider).put('/methods', {'schoolId': school, 'mode': v, if (positionId != null) 'positionId': positionId}), ok: 'Metode disimpan') : null,
                        items: [for (final m in modes.entries) DropdownMenuItem(value: m.key, child: Text(m.value))],
                      ),
                    ]),
                  );
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Semua metode tetap memakai verifikasi wajah.', style: TextStyle(color: AppColors.muted)),
                row('Seluruh sekolah', null), const Divider(), for (final p in positions) row(p['name'] as String, p['id'] as String),
              ]);
            })),
      ),
    ]);
  }
}

class _LocationForm extends ConsumerStatefulWidget {
  const _LocationForm(this.school);
  final String school;
  @override
  ConsumerState<_LocationForm> createState() => _LocationFormState();
}

class _LocationFormState extends ConsumerState<_LocationForm> {
  final _form = GlobalKey<FormState>(), _name = TextEditingController(), _lat = TextEditingController(), _lng = TextEditingController();
  double _radius = 100;
  @override
  void dispose() {
    for (final c in [_name, _lat, _lng]) {
      c.dispose();
    }
    super.dispose();
  }

  String? _range(String? v, double max) {
    final n = double.tryParse((v ?? '').trim());
    return n == null || n.abs() > max ? 'Angka tidak valid' : null;
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          TextFormField(controller: _name, decoration: const InputDecoration(labelText: 'Nama titik', hintText: 'Gerbang utama'), validator: wajib),
          const Gap(),
          BusyButton(outlined: true, icon: Icons.my_location, label: 'Pakai lokasi saya sekarang', onPressed: () async {
            try {
              final p = await readLocation();
              _lat.text = p.latitude.toStringAsFixed(6);
              _lng.text = p.longitude.toStringAsFixed(6);
              if (context.mounted) toast(context, 'Akurasi sekitar ${p.accuracy.round()} m');
            } catch (e) {
              if (context.mounted) toast(context, '$e', error: true);
            }
          }),
          const Gap(),
          Row(children: [
            Expanded(child: TextFormField(controller: _lat, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'Latitude'), validator: (v) => _range(v, 90))),
            const Gap(),
            Expanded(child: TextFormField(controller: _lng, keyboardType: const TextInputType.numberWithOptions(decimal: true, signed: true), decoration: const InputDecoration(labelText: 'Longitude'), validator: (v) => _range(v, 180))),
          ]),
          const Gap(),
          Text('Radius ${_radius.round()} m'),
          Slider(value: _radius, min: 30, max: 500, divisions: 47, label: '${_radius.round()} m', onChanged: (v) => setState(() => _radius = v)),
          BusyButton(label: 'Simpan', onPressed: () async {
            if (!_form.currentState!.validate()) return;
            if (await run(context, ref, () => ref.read(apiProvider).post('/locations', {'schoolId': widget.school, 'name': _name.text.trim(), 'latitude': double.parse(_lat.text.trim()), 'longitude': double.parse(_lng.text.trim()), 'radiusM': _radius.round()}), ok: 'Titik disimpan') && context.mounted) Navigator.pop(context);
          }),
        ]),
      );
}

class AdminsPage extends ConsumerWidget {
  const AdminsPage({super.key});
  static const roles = {'ADMIN': 'Admin sekolah', 'PRINCIPAL': 'Kepala sekolah', 'SUPER_ADMIN': 'Super Admin'};
  @override
  Widget build(BuildContext context, WidgetRef ref) => AdminPage(
        actions: [FilledButton.icon(onPressed: () => showForm<void>(context, 'Tambah akun admin', const _AdminForm()), icon: const Icon(Icons.add), label: const Text('Tambah akun'))],
        children: [
          Fetch('/admins', builder: (_, d) => Panel(padding: EdgeInsets.zero, child: Column(children: [
                for (final u in asList(d)) ...[
                  ListTile(
                    title: Text(u['username'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text('${roles[u['role']]}\nVerifikasi dua langkah ${u['mfaEnabled'] == true ? 'aktif' : 'belum aktif'}'), isThreeLine: true,
                    trailing: Switch(value: u['active'] == true, onChanged: (_) => run(context, ref, () => ref.read(apiProvider).post('/admins/${u['id']}/toggle'))),
                  ),
                  const Divider(),
                ],
              ]))),
        ],
      );
}

class _AdminForm extends ConsumerStatefulWidget {
  const _AdminForm();
  @override
  ConsumerState<_AdminForm> createState() => _AdminFormState();
}

class _AdminFormState extends ConsumerState<_AdminForm> {
  final _form = GlobalKey<FormState>(), _user = TextEditingController();
  String _role = 'ADMIN';
  @override
  void dispose() {
    _user.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButtonFormField<String>(initialValue: _role, decoration: const InputDecoration(labelText: 'Peran'), onChanged: (v) => setState(() => _role = v!), items: [for (final r in AdminsPage.roles.entries) DropdownMenuItem(value: r.key, child: Text(r.value))]),
          const Gap(),
          TextFormField(controller: _user, autocorrect: false, decoration: const InputDecoration(labelText: 'ID pengguna', hintText: 'admin.sekolah'), validator: (v) => RegExp(r'^[a-z0-9._@-]{4,60}$').hasMatch(v ?? '') ? null : 'Minimal 4 huruf kecil atau angka'),
          const Gap(16),
          BusyButton(label: 'Buat akun', onPressed: () async {
            if (!_form.currentState!.validate()) return;
            Json? r;
            if (await run(context, ref, () async => r = asJson(await ref.read(apiProvider).post('/admins', {'username': _user.text, 'role': _role}))) && context.mounted) {
              await showCredentials(context, r!);
              if (context.mounted) Navigator.pop(context);
            }
          }),
        ]),
      );
}

class AuditPage extends ConsumerStatefulWidget {
  const AuditPage({super.key});
  @override
  ConsumerState<AuditPage> createState() => _AuditPageState();
}

class _AuditPageState extends ConsumerState<AuditPage> {
  int _page = 1;
  @override
  Widget build(BuildContext context) => AdminPage(children: [
        Fetch('/audit-logs?page=$_page', builder: (_, d) {
          final l = asList(d);
          return Column(children: [
            if (l.isEmpty) const EmptyState('Tidak ada catatan.'),
            if (l.isNotEmpty)
              Panel(padding: EdgeInsets.zero, child: Column(children: [
                for (final a in l) ...[
                  ListTile(dense: true, title: Text('${a['username'] ?? 'sistem'}: ${a['action']} ${a['entity']}'), subtitle: Text('${DateTime.parse(a['at'] as String).toLocal().toString().substring(0, 19)}${a['detail'] != null ? '\n${a['detail']}' : ''}', maxLines: 3, overflow: TextOverflow.ellipsis)),
                  const Divider(),
                ],
              ])),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              IconButton(tooltip: 'Lebih baru', onPressed: _page > 1 ? () => setState(() => _page--) : null, icon: const Icon(Icons.chevron_left)), Text('Halaman $_page'),
              IconButton(tooltip: 'Lebih lama', onPressed: l.length == 50 ? () => setState(() => _page++) : null, icon: const Icon(Icons.chevron_right)),
            ]),
          ]);
        }),
      ]);
}
