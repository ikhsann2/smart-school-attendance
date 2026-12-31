import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import '../history/history_page.dart';
import 'admin_shell.dart';
import 'payroll_page.dart';

Future<void> showCredentials(BuildContext context, Json r) => showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (c) => AlertDialog(
        title: const Text('Akun siap'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Berikan langsung ke pemilik akun. Kata sandi ini hanya tampil sekali dan wajib diganti saat pertama masuk.'),
          const Gap(16),
          SelectableText('ID: ${r['username']}\nKata sandi: ${r['temporaryPassword']}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600)),
        ]),
        actions: [
          TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: 'ID: ${r['username']}\nKata sandi: ${r['temporaryPassword']}')), child: const Text('Salin')),
          FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Selesai')),
        ],
      ),
    );

class EmployeesPage extends ConsumerStatefulWidget {
  const EmployeesPage({super.key});
  @override
  ConsumerState<EmployeesPage> createState() => _EmployeesPageState();
}

class _EmployeesPageState extends ConsumerState<EmployeesPage> {
  final _search = TextEditingController();
  String _q = '';
  String? _level;
  int _page = 1;
  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final me = ref.watch(sessionProvider).valueOrNull!, manage = me.can('employee.manage');
    return AdminPage(
      actions: [if (manage) FilledButton.icon(onPressed: () => showForm<void>(context, 'Tambah karyawan', const EmployeeForm()), icon: const Icon(Icons.person_add_alt), label: const Text('Tambah karyawan'))],
      children: [
        if (manage) ...[const _SchoolCode(), const _Registrations()],
        if (manage)
          Fetch('/faces/pending', lines: 1, builder: (_, d) {
            final l = asList(d);
            if (l.isEmpty) return const SizedBox.shrink();
            return Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Panel(
                color: AppColors.light, title: 'Pendaftaran wajah menunggu',
                child: Column(children: [
                  const Text('Pastikan orangnya benar, misalnya dengan bertemu langsung, sebelum menyetujui.', style: TextStyle(color: AppColors.muted)),
                  for (final f in l)
                    ListTile(
                      contentPadding: EdgeInsets.zero, title: Text(asJson(f['employee'])['fullName'] as String), subtitle: Text(asJson(f['employee'])['employeeNo'] as String),
                      trailing: Wrap(spacing: 6, children: [
                        TextButton(onPressed: () => _review(f['employeeId'] as String, false), child: const Text('Tolak')),
                        FilledButton(onPressed: () => _review(f['employeeId'] as String, true), child: const Text('Setujui')),
                      ]),
                    ),
                ]),
              ),
            );
          }),
        TextField(controller: _search, onSubmitted: (v) => setState(() { _q = v.trim(); _page = 1; }), textInputAction: TextInputAction.search, decoration: InputDecoration(prefixIcon: const Icon(Icons.search), labelText: 'Cari nama atau ID', suffixIcon: IconButton(tooltip: 'Cari', icon: const Icon(Icons.arrow_forward), onPressed: () => setState(() { _q = _search.text.trim(); _page = 1; })))),
        const Gap(),
        Fetch('/reference', lines: 1, builder: (_, d) => Wrap(spacing: 6, runSpacing: 6, children: [
              for (final l in asList(asJson(d)['levels'])) FilterChip(label: Text('${l['code']}'), selected: _level == l['id'], onSelected: (v) => setState(() { _level = v ? l['id'] as String : null; _page = 1; })),
            ])),
        const Gap(),
        Fetch('/employees?page=$_page${_q.isEmpty ? '' : '&q=${Uri.encodeQueryComponent(_q)}'}${_level == null ? '' : '&levelId=$_level'}', builder: (_, d) {
          final data = asJson(d), l = asList(data['items']), total = data['total'] as int;
          if (l.isEmpty) return const EmptyState('Belum ada karyawan.');
          return Column(children: [
            Panel(padding: EdgeInsets.zero, child: Column(children: [
              for (final e in l) ...[
                ListTile(
                  title: Text(e['fullName'] as String, style: const TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text('${e['employeeNo']}, ${asJson(e['position'])['name']}${e['className'] != null ? ' ${e['className']}' : ''}, ${asJson(e['level'])['code']}'),
                  trailing: e['active'] == true ? Pill(e['face'] == null ? 'Belum daftar wajah' : asJson(e['face'])['status'] == 'APPROVED' ? 'Wajah aktif' : 'Wajah belum disetujui', e['face'] != null && asJson(e['face'])['status'] == 'APPROVED' ? AppColors.success : AppColors.neutral) : const Pill('Nonaktif', AppColors.danger),
                  onTap: () => showForm<void>(context, e['fullName'] as String, _Actions(e)),
                ),
                const Divider(),
              ],
            ])),
            if (total > 50)
              Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                IconButton(tooltip: 'Sebelumnya', onPressed: _page > 1 ? () => setState(() => _page--) : null, icon: const Icon(Icons.chevron_left)),
                Text('Halaman $_page dari ${(total / 50).ceil()}'),
                IconButton(tooltip: 'Berikutnya', onPressed: _page * 50 < total ? () => setState(() => _page++) : null, icon: const Icon(Icons.chevron_right)),
              ]),
          ]);
        }),
      ],
    );
  }

  Future<void> _review(String id, bool ok) => run(context, ref, () => ref.read(apiProvider).post('/faces/$id/review', {'approve': ok}), ok: ok ? 'Wajah disetujui' : 'Wajah ditolak');
}

/// Kode yang dibagikan ke karyawan agar bisa mendaftar sendiri.
class _SchoolCode extends ConsumerWidget {
  const _SchoolCode();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final school = schoolId(ref);
    Future<void> set(bool on, String ok) => run(context, ref, () => ref.read(apiProvider).post('/schools/$school/registration-code', {'enabled': on}), ok: ok);
    return Fetch('/reference', lines: 1, builder: (_, d) {
      final code = asList(asJson(d)['schools']).where((s) => s['id'] == school).map((s) => s['registrationCode'] as String?).firstOrNull;
      return Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Panel(
          title: 'Kode pendaftaran sekolah',
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(code == null ? 'Pendaftaran sendiri sedang ditutup.' : 'Bagikan hanya ke karyawan. Mereka memilih "Daftar akun karyawan" di aplikasi lalu memasukkan kode ini.', style: const TextStyle(color: AppColors.muted)),
            const Gap(10),
            if (code != null) SelectableText(code, style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 4)),
            const Gap(10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (code == null) FilledButton(onPressed: () => set(true, 'Pendaftaran dibuka'), child: const Text('Buka pendaftaran')),
              if (code != null) ...[
                FilledButton.icon(onPressed: () { Clipboard.setData(ClipboardData(text: code)); toast(context, 'Kode disalin'); }, icon: const Icon(Icons.copy), label: const Text('Salin')),
                OutlinedButton(onPressed: () => set(true, 'Kode diganti, kode lama tidak berlaku'), child: const Text('Ganti kode')),
                OutlinedButton(onPressed: () => set(false, 'Pendaftaran ditutup'), child: const Text('Tutup')),
              ],
            ]),
          ]),
        ),
      );
    });
  }
}

class _Registrations extends ConsumerWidget {
  const _Registrations();
  @override
  Widget build(BuildContext context, WidgetRef ref) => Fetch('/registrations', lines: 1, builder: (_, d) {
        final l = asList(d);
        if (l.isEmpty) return const SizedBox.shrink();
        Future<void> decide(Json r, bool ok) => run(context, ref, () => ref.read(apiProvider).post('/registrations/${r['id']}/decide', {'approve': ok}), ok: ok ? 'Akun dan wajah aktif' : 'Pendaftaran ditolak');
        return Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: Panel(
            color: AppColors.light, title: 'Pendaftaran akun menunggu',
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Pastikan orangnya benar, misalnya dengan bertemu langsung, sebelum menyetujui.', style: TextStyle(color: AppColors.muted)),
              for (final r in l) ...[
                const Gap(14),
                Text('${r['fullName']} (${r['employeeNo']})', style: const TextStyle(fontWeight: FontWeight.w700)),
                Text('${asJson(r['position'])['name']}${r['className'] != null ? ' ${r['className']}' : ''}, ${asJson(r['level'])['code']}, ${r['phone'] ?? '-'}'),
                const Gap(8),
                Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  if (r['face'] != null) FilledButton(onPressed: () => decide(r, true), child: const Text('Setujui')) else const Pill('Belum rekam wajah', AppColors.neutral),
                  OutlinedButton(
                    onPressed: () async { if (await confirm(context, 'Tolak pendaftaran?', 'Akun dan data wajah ${r['fullName']} dihapus.', 'Tolak', danger: true)) await decide(r, false); },
                    child: const Text('Tolak'),
                  ),
                ]),
              ],
            ]),
          ),
        );
      });
}

class _Actions extends ConsumerWidget {
  const _Actions(this.e);
  final Json e;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final me = ref.watch(sessionProvider).valueOrNull!, api = ref.read(apiProvider), id = e['id'] as String;
    if (!me.can('employee.manage')) return Text('${e['employeeNo']}, ${asJson(e['position'])['name']}');
    Future<void> act(Future<void> Function() f, String ok) async {
      if (await run(context, ref, f, ok: ok) && context.mounted) Navigator.pop(context);
    }

    return Column(children: [
      ListTile(leading: const Icon(Icons.edit_outlined), title: const Text('Ubah data'), onTap: () { Navigator.pop(context); showForm<void>(context, 'Ubah karyawan', EmployeeForm(old: e)); }),
      if (me.can('payroll.manage')) ListTile(leading: const Icon(Icons.payments_outlined), title: const Text('Gaji'), onTap: () { Navigator.pop(context); showForm<void>(context, 'Gaji ${e['fullName']}', PaySettingForm(employeeId: id)); }),
      if (me.can('attendance.review')) ListTile(leading: const Icon(Icons.edit_calendar_outlined), title: const Text('Catat absensi manual'), subtitle: const Text('Untuk wajah yang gagal dikenali. Tetap perlu disetujui.'), onTap: () { Navigator.pop(context); showForm<void>(context, 'Absensi manual', CorrectionForm(employeeId: id)); }),
      ListTile(
        leading: const Icon(Icons.key_outlined), title: const Text('Atur ulang kata sandi'),
        onTap: () async {
          Json? r;
          if (await run(context, ref, () async => r = asJson(await api.post('/employees/$id/reset-password'))) && context.mounted) {
            await showCredentials(context, r!);
            if (context.mounted) Navigator.pop(context);
          }
        },
      ),
      if (e['face'] != null)
        ListTile(leading: const Icon(Icons.face_retouching_off), title: const Text('Atur ulang wajah'), onTap: () async {
          if (await confirm(context, 'Atur ulang wajah?', 'Karyawan harus mendaftar wajah lagi sebelum bisa absen.', 'Atur ulang') && context.mounted) await act(() => api.delete('/faces/$id'), 'Data wajah dihapus');
        }),
      ListTile(leading: Icon(e['active'] == true ? Icons.pause_circle_outline : Icons.play_circle_outline), title: Text(e['active'] == true ? 'Nonaktifkan' : 'Aktifkan'), onTap: () => act(() => api.patch('/employees/$id', {'active': e['active'] != true}), 'Tersimpan')),
      ListTile(leading: const Icon(Icons.delete_outline), title: const Text('Hapus karyawan'), onTap: () async {
        if (await confirm(context, 'Hapus ${e['fullName']}?', 'Akun ditutup dan data wajah dihapus. Riwayat absensi dan gaji tetap tersimpan.', 'Hapus', danger: true) && context.mounted) await act(() => api.delete('/employees/$id'), 'Karyawan dihapus');
      }),
    ]);
  }
}

class EmployeeForm extends ConsumerStatefulWidget {
  const EmployeeForm({super.key, this.old});
  final Json? old;
  @override
  ConsumerState<EmployeeForm> createState() => _EmployeeFormState();
}

class _EmployeeFormState extends ConsumerState<EmployeeForm> {
  final _form = GlobalKey<FormState>();
  late final _c = {for (final k in ['fullName', 'nip', 'className', 'phone', 'email']) k: TextEditingController(text: widget.old?[k] as String?)};
  late String? _level = widget.old?['levelId'] as String?, _position = widget.old?['positionId'] as String?;
  late String _status = widget.old?['employmentStatus'] as String? ?? 'TETAP';
  @override
  void dispose() {
    for (final c in _c.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget _field(String k, String label, {String? Function(String?)? check, bool enabled = true, TextInputType? type}) => Padding(padding: const EdgeInsets.only(bottom: 12), child: TextFormField(controller: _c[k], enabled: enabled, keyboardType: type, validator: check, decoration: InputDecoration(labelText: label)));

  @override
  Widget build(BuildContext context) {
    return Fetch('/reference', builder: (_, d) {
      final r = asJson(d);
      return Form(
        key: _form,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          DropdownButtonFormField<String>(initialValue: _level, isExpanded: true, decoration: const InputDecoration(labelText: 'Jenjang'), validator: (v) => v == null ? 'Pilih jenjang' : null, onChanged: (v) => _level = v, items: [for (final s in asList(r['levels'])) DropdownMenuItem(value: s['id'] as String, child: Text('${s['code']} - ${s['name']}'))]),
          const Gap(),
          Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(widget.old == null ? 'ID karyawan dibuat otomatis setelah disimpan.' : 'ID karyawan: ${widget.old!['employeeNo']}', style: const TextStyle(color: AppColors.muted))),
          _field('fullName', 'Nama lengkap', check: (v) => (v ?? '').trim().length < 3 ? 'Minimal 3 huruf' : null),
          DropdownButtonFormField<String>(initialValue: _position, isExpanded: true, decoration: const InputDecoration(labelText: 'Jabatan'), validator: (v) => v == null ? 'Pilih jabatan' : null, onChanged: (v) => _position = v, items: [for (final s in asList(r['positions'])) DropdownMenuItem(value: s['id'] as String, child: Text(s['name'] as String))]),
          const Gap(),
          _field('className', 'Kelas yang diampu (opsional)'),
          DropdownButtonFormField<String>(initialValue: _status, decoration: const InputDecoration(labelText: 'Status kepegawaian'), onChanged: (v) => _status = v!, items: const [DropdownMenuItem(value: 'TETAP', child: Text('Tetap')), DropdownMenuItem(value: 'KONTRAK', child: Text('Kontrak')), DropdownMenuItem(value: 'HONORER', child: Text('Honorer')), DropdownMenuItem(value: 'MAGANG', child: Text('Magang'))]),
          const Gap(),
          _field('nip', 'NIP (opsional)'),
          _field('phone', 'Telepon (opsional)', type: TextInputType.phone),
          _field('email', 'Email (opsional)', type: TextInputType.emailAddress),
          BusyButton(
            label: 'Simpan',
            onPressed: () async {
              if (!_form.currentState!.validate()) return;
              final body = <String, dynamic>{
                'levelId': _level, 'positionId': _position, 'employmentStatus': _status,
                for (final f in _c.entries) if (f.value.text.trim().isNotEmpty) f.key: f.value.text.trim(),
              };
              Json? made;
              final ok = await run(context, ref, () async {
                final api = ref.read(apiProvider);
                widget.old == null ? made = asJson(await api.post('/employees', body)) : await api.patch('/employees/${widget.old!['id']}', body);
              }, ok: 'Tersimpan');
              if (!ok || !context.mounted) return;
              if (made != null) await showCredentials(context, made!);
              if (context.mounted) Navigator.pop(context);
            },
          ),
        ]),
      );
    });
  }
}
