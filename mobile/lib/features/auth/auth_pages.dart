import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../config/app_config.dart';
import '../../providers/providers.dart';
import '../../services/api.dart';
import '../../themes/app_theme.dart';
import '../../widgets/scene.dart';
import '../../widgets/stamp.dart';
import '../../widgets/ui.dart';

class LoadingPage extends ConsumerWidget {
  const LoadingPage({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = ref.watch(sessionProvider);
    return Scaffold(
      body: Center(
        child: s.hasError
            ? EmptyState('${s.error}', icon: Icons.cloud_off_outlined, action: Wrap(spacing: 10, runSpacing: 10, alignment: WrapAlignment.center, children: [
                FilledButton(onPressed: () => ref.invalidate(sessionProvider), child: const Text('Coba lagi')),
                OutlinedButton(onPressed: () => ref.read(sessionProvider.notifier).logout(), child: const Text('Keluar')),
              ]))
            : const CircularProgressIndicator(),
      ),
    );
  }
}

class AuthFrame extends StatelessWidget {
  const AuthFrame({super.key, required this.title, required this.subtitle, required this.child, this.step});
  final String title, subtitle;
  final int? step;
  final Widget child;
  @override
  Widget build(BuildContext context) => Scaffold(
        body: SingleChildScrollView(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SchoolScene(
              time: DateTime.now(), height: 220 + MediaQuery.paddingOf(context).top,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 0),
                  child: Text('Smart School\nAttendance', style: TextStyle(fontSize: 23, height: 1.15, fontWeight: FontWeight.w800, color: skyIsDark(DateTime.now()) ? Colors.white : AppColors.text)),
                ),
              ),
            ),
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    if (step != null) ...[StepPath(step!), const Gap(18)],
                    Text(title, style: const TextStyle(fontSize: 27, fontWeight: FontWeight.w800)),
                    const Gap(4),
                    Text(subtitle, style: const TextStyle(color: AppColors.muted)),
                    const Gap(20),
                    child,
                  ]),
                ),
              ),
            ),
          ]),
        ),
      );
}

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key});
  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _user = TextEditingController(), _pass = TextEditingController(), _code = TextEditingController();
  late final _server = TextEditingController(text: ref.read(apiProvider).server);
  late bool _editServer = _server.text.isEmpty;
  bool _hide = true, _mfa = false;

  @override
  void dispose() {
    for (final c in [_user, _pass, _code, _server]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    try {
      await ref.read(apiProvider).setServer(AppConfig.normalizeServer(_server.text)!);
      final ok = await ref.read(sessionProvider.notifier).login(_user.text.trim(), _pass.text, _mfa ? _code.text.trim() : null);
      if (!ok && mounted) setState(() => _mfa = true);
    } on ApiException catch (e) {
      if (mounted) toast(context, e.message, error: true);
    }
  }

  @override
  Widget build(BuildContext context) => AuthFrame(
        title: 'Masuk',
        subtitle: 'Gunakan ID karyawan atau ID admin dari sekolah Anda.',
        child: Form(
          key: _form,
          child: AutofillGroup(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (_editServer) ...[
                TextFormField(
                  controller: _server, keyboardType: TextInputType.url, autocorrect: false,
                  decoration: const InputDecoration(labelText: 'Alamat server', hintText: 'https://absensi.sekolah.id'),
                  validator: (v) => AppConfig.normalizeServer(v ?? '') == null ? 'Isi alamat yang diawali https://' : null,
                ),
                const Gap(),
              ],
              TextFormField(controller: _user, autofillHints: const [AutofillHints.username], autocorrect: false, textInputAction: TextInputAction.next, decoration: const InputDecoration(labelText: 'ID pengguna', prefixIcon: Icon(Icons.badge_outlined)), validator: wajib),
              const Gap(),
              TextFormField(
                controller: _pass, obscureText: _hide, autofillHints: const [AutofillHints.password], validator: wajib, onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'Kata sandi', prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(tooltip: _hide ? 'Tampilkan' : 'Sembunyikan', onPressed: () => setState(() => _hide = !_hide), icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined)),
                ),
              ),
              if (_mfa) ...[
                const Gap(),
                TextFormField(
                  controller: _code, autofocus: true, keyboardType: TextInputType.number, inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(6)],
                  decoration: const InputDecoration(labelText: 'Kode dari aplikasi autentikator'), validator: (v) => v?.length == 6 ? null : 'Isi 6 angka',
                ),
              ],
              const Gap(18),
              BusyButton(label: 'Masuk', onPressed: _submit),
              const Gap(10),
              OutlinedButton.icon(
                onPressed: () async {
                  final server = AppConfig.normalizeServer(_server.text);
                  if (server == null) return toast(context, 'Isi alamat server dulu', error: true);
                  await ref.read(apiProvider).setServer(server);
                  if (context.mounted) context.go('/register');
                },
                icon: const Icon(Icons.person_add_alt), label: const Text('Daftar akun karyawan'),
              ),
              if (!_editServer) TextButton(onPressed: () => setState(() => _editServer = true), child: const Text('Ganti alamat server')),
            ]),
          ),
        ),
      );
}

class ChangePasswordPage extends ConsumerStatefulWidget {
  const ChangePasswordPage({super.key});
  @override
  ConsumerState<ChangePasswordPage> createState() => _ChangePasswordPageState();
}

class _ChangePasswordPageState extends ConsumerState<ChangePasswordPage> {
  final _form = GlobalKey<FormState>();
  final _old = TextEditingController(), _new = TextEditingController(), _again = TextEditingController();
  @override
  void dispose() {
    for (final c in [_old, _new, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate()) return;
    final forced = ref.read(sessionProvider).valueOrNull?.mustChangePassword ?? false;
    final ok = await run(context, ref, () => ref.read(apiProvider).post('/auth/password', {'currentPassword': _old.text, 'newPassword': _new.text}), ok: 'Kata sandi diganti');
    if (!ok) return;
    await ref.read(sessionProvider.notifier).reload();
    if (mounted) forced ? context.go('/') : context.pop();
  }

  @override
  Widget build(BuildContext context) => AuthFrame(
        title: 'Ganti kata sandi',
        subtitle: 'Buat kata sandi baru, minimal 10 karakter.',
        child: Form(
          key: _form,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextFormField(controller: _old, obscureText: true, decoration: const InputDecoration(labelText: 'Kata sandi saat ini'), validator: wajib),
            const Gap(),
            TextFormField(controller: _new, obscureText: true, decoration: const InputDecoration(labelText: 'Kata sandi baru'), validator: (v) => (v ?? '').length < 10 ? 'Minimal 10 karakter' : null),
            const Gap(),
            TextFormField(controller: _again, obscureText: true, decoration: const InputDecoration(labelText: 'Ulangi kata sandi baru'), validator: (v) => v != _new.text ? 'Tidak sama' : null),
            const Gap(18),
            BusyButton(label: 'Simpan', onPressed: _save),
            TextButton(
              onPressed: () => (ref.read(sessionProvider).valueOrNull?.mustChangePassword ?? false) ? ref.read(sessionProvider.notifier).logout() : context.pop(),
              child: const Text('Batal'),
            ),
          ]),
        ),
      );
}
