import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import 'auth_pages.dart';

/// Daftar mandiri: kode sekolah, data diri, lalu rekam wajah di halaman berikutnya.
class RegisterPage extends ConsumerStatefulWidget {
  const RegisterPage({super.key});
  @override
  ConsumerState<RegisterPage> createState() => _RegisterPageState();
}

class _RegisterPageState extends ConsumerState<RegisterPage> {
  final _codeForm = GlobalKey<FormState>(), _form = GlobalKey<FormState>();
  final _code = TextEditingController(), _name = TextEditingController(), _class = TextEditingController(), _phone = TextEditingController(), _pass = TextEditingController(), _again = TextEditingController();
  Json? _info;
  String? _position, _level;
  bool _hide = true;

  @override
  void dispose() {
    for (final c in [_code, _name, _class, _phone, _pass, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _check() async {
    if (!_codeForm.currentState!.validate()) return;
    try {
      final r = await ref.read(apiProvider).registerInfo(_code.text.trim());
      if (mounted) setState(() => _info = r);
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    try {
      final id = await ref.read(apiProvider).register({
        'code': _code.text.trim(), 'fullName': _name.text.trim(), 'levelId': _level, 'positionId': _position, 'phone': _phone.text.trim(), 'password': _pass.text,
        if (_class.text.trim().isNotEmpty) 'className': _class.text.trim(),
      });
      if (!mounted) return;
      await showDialog<void>(
        context: context, barrierDismissible: false,
        builder: (c) => AlertDialog(
          title: const Text('ID karyawan Anda'),
          content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            SelectableText(id, style: const TextStyle(fontSize: 34, fontWeight: FontWeight.w800)),
            const Gap(8),
            const Text('Catat ID ini. Anda memakainya bersama kata sandi untuk masuk.'),
          ]),
          actions: [
            TextButton(onPressed: () => Clipboard.setData(ClipboardData(text: id)), child: const Text('Salin')),
            FilledButton(onPressed: () => Navigator.pop(c), child: const Text('Lanjut')),
          ],
        ),
      );
      await ref.read(sessionProvider.notifier).reload();
    } catch (e) {
      if (mounted) toast(context, '$e', error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final info = _info;
    return AuthFrame(
      title: 'Daftar akun', step: info == null ? 1 : 2,
      subtitle: info == null ? 'Minta kode sekolah ke admin.' : 'Setelah ini wajah Anda direkam. Wajah itu dipakai setiap kali absen.',
      child: info == null
          ? Form(
              key: _codeForm,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                TextFormField(
                  controller: _code, autofocus: true, autocorrect: false, textCapitalization: TextCapitalization.characters, inputFormatters: [LengthLimitingTextInputFormatter(12)],
                  style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700, letterSpacing: 3), decoration: const InputDecoration(labelText: 'Kode sekolah'), validator: wajib, onFieldSubmitted: (_) => _check(),
                ),
                const Gap(18),
                BusyButton(label: 'Lanjut', onPressed: _check),
                TextButton(onPressed: () => context.go('/login'), child: const Text('Sudah punya akun? Masuk')),
              ]),
            )
          : Form(
              key: _form,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [const Icon(Icons.school_outlined, color: AppColors.deep), const Gap(10), Expanded(child: Text(info['school'] as String, style: const TextStyle(fontWeight: FontWeight.w700))), TextButton(onPressed: () => setState(() => _info = null), child: const Text('Ganti'))]),
                const Gap(),
                TextFormField(controller: _name, textCapitalization: TextCapitalization.words, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Nama lengkap'), validator: (v) => (v ?? '').trim().length < 3 ? 'Minimal 3 huruf' : null),
                const Gap(),
                DropdownButtonFormField<String>(
                  initialValue: _level, isExpanded: true, decoration: const InputDecoration(labelText: 'Jenjang'), validator: (v) => v == null ? 'Pilih jenjang' : null, onChanged: (v) => _level = v,
                  items: [for (final l in asList(info['levels'])) DropdownMenuItem(value: l['id'] as String, child: Text('${l['code']} - ${l['name']}'))],
                ),
                const Gap(),
                DropdownButtonFormField<String>(
                  initialValue: _position, isExpanded: true, decoration: const InputDecoration(labelText: 'Jabatan'), validator: (v) => v == null ? 'Pilih jabatan' : null, onChanged: (v) => _position = v,
                  items: [for (final p in asList(info['positions'])) DropdownMenuItem(value: p['id'] as String, child: Text(p['name'] as String))],
                ),
                const Gap(),
                TextFormField(controller: _class, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Kelas yang diampu (opsional)')),
                const Gap(),
                TextFormField(controller: _phone, keyboardType: TextInputType.phone, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'Nomor telepon'), validator: (v) => RegExp(r'^\+?[0-9 -]{8,20}$').hasMatch((v ?? '').trim()) ? null : 'Nomor telepon tidak valid'),
                const Gap(),
                TextFormField(
                  controller: _pass, obscureText: _hide, textInputAction: TextInputAction.next, validator: (v) => (v ?? '').length < 10 ? 'Minimal 10 karakter' : null,
                  decoration: InputDecoration(labelText: 'Buat kata sandi', suffixIcon: IconButton(tooltip: _hide ? 'Tampilkan' : 'Sembunyikan', onPressed: () => setState(() => _hide = !_hide), icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined))),
                ),
                const Gap(),
                TextFormField(controller: _again, obscureText: _hide, decoration: const InputDecoration(labelText: 'Ulangi kata sandi'), validator: (v) => v != _pass.text ? 'Tidak sama' : null),
                const Gap(18),
                BusyButton(icon: Icons.face, label: 'Lanjut rekam wajah', onPressed: _submit),
                TextButton(onPressed: () => context.go('/login'), child: const Text('Batal')),
              ]),
            ),
    );
  }
}
