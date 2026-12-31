import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../providers/providers.dart';
import '../themes/app_theme.dart';

bool reduceMotion(BuildContext context) => MediaQuery.disableAnimationsOf(context);

const jenjang = ['TK', 'SD', 'SMP', 'SMA', 'SMK'];
const statusLabel = {
  'PRESENT': 'Hadir', 'LATE': 'Terlambat', 'LEAVE': 'Izin', 'SICK': 'Sakit', 'ABSENT': 'Tanpa keterangan', 'PENDING': 'Belum absen', 'OFF': 'Libur',
};
Color statusColor(String? s) => switch (s) {
      'PRESENT' || 'APPROVED' || 'PAID' => AppColors.success,
      'LATE' || 'NEEDS_FIX' || 'NEEDS_REVIEW' || 'PENDING_APPROVAL' || 'WAITING' => AppColors.warning,
      'LEAVE' => AppColors.primary,
      'SICK' || 'REJECTED' => AppColors.danger,
      'ABSENT' => AppColors.absent,
      _ => AppColors.neutral,
    };
const requestLabel = {'PENDING': 'Menunggu', 'APPROVED': 'Disetujui', 'REJECTED': 'Ditolak', 'NEEDS_FIX': 'Perlu perbaikan'};
const payrollLabel = {'DRAFT': 'Draf', 'PENDING_APPROVAL': 'Menunggu persetujuan', 'APPROVED': 'Disetujui', 'PAID': 'Sudah dibayarkan'};

class Pill extends StatelessWidget {
  const Pill(this.label, this.color, {super.key});
  factory Pill.status(String s) => Pill(statusLabel[s] ?? s, statusColor(s));
  factory Pill.request(String s) => Pill(requestLabel[s] ?? s, statusColor(s == 'PENDING' ? 'WAITING' : s));
  final String label;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: color.withValues(alpha: .14), borderRadius: BorderRadius.circular(99)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 7, height: 7, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 6),
          Text(label, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: AppColors.text)),
        ]),
      );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.title, this.action, this.color = Colors.white, this.padding = const EdgeInsets.all(16)});
  final Widget child;
  final String? title;
  final Widget? action;
  final Color color;
  final EdgeInsets padding;
  @override
  Widget build(BuildContext context) => Material(
        color: color,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: const BorderSide(color: AppColors.line)),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: padding,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
            if (title != null) ...[
              Row(children: [Expanded(child: Text(title!, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))), ?action]),
              const SizedBox(height: 12),
            ],
            child,
          ]),
        ),
      );
}

/// Baris baru didorong masuk dari atas, seperti kertas diselipkan ke tumpukan. Hanya untuk data yang benar-benar baru.
class SlipIn extends StatelessWidget {
  const SlipIn({super.key, required this.child, this.fresh = true});
  final Widget child;
  final bool fresh;
  @override
  Widget build(BuildContext context) {
    if (!fresh || reduceMotion(context)) return child;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutQuart,
      builder: (_, v, c) => ClipRect(child: Align(alignment: Alignment.bottomCenter, heightFactor: v, child: ColoredBox(color: Color.lerp(AppColors.sky, Colors.white, v)!, child: c))),
      child: child,
    );
  }
}

class CountUp extends StatelessWidget {
  const CountUp(this.value, {super.key, this.suffix = '', this.style});
  final num value;
  final String suffix;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: value.toDouble()),
        duration: reduceMotion(context) ? Duration.zero : const Duration(milliseconds: 600),
        curve: Curves.easeOutCubic,
        builder: (_, v, _) => Text('${value is int ? v.round() : v.toStringAsFixed(1)}$suffix', style: style),
      );
}

class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.lines = 4});
  final int lines;
  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1200));
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    reduceMotion(context) ? _c.stop() : _c.repeat();
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
        label: 'Memuat',
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, _) => Column(children: [
            for (var i = 0; i < widget.lines; i++)
              Container(
                height: 56,
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    begin: Alignment(-3 + 4 * _c.value, 0), end: Alignment(-1 + 4 * _c.value, 0),
                    colors: const [AppColors.light, Colors.white, AppColors.light],
                  ),
                ),
              ),
          ]),
        ),
      );
}

class EmptyState extends StatelessWidget {
  const EmptyState(this.text, {super.key, this.icon = Icons.inbox_outlined, this.action});
  final String text;
  final IconData icon;
  final Widget? action;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 40, color: AppColors.sky),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
          if (action != null) ...[const SizedBox(height: 14), action!],
        ]),
      );
}

/// Pemberitahuan di atas halaman selama server tidak terjangkau.
class OfflineBar extends ConsumerWidget {
  const OfflineBar({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final api = ref.watch(apiProvider);
    return ValueListenableBuilder(
      valueListenable: api.offline,
      child: child,
      builder: (context, off, child) {
        final at = api.cachedAt;
        String two(int n) => n.toString().padLeft(2, '0');
        return Column(children: [
          if (off)
            Material(
              color: AppColors.text,
              child: SafeArea(
                bottom: false,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
                  child: Row(children: [
                    const Icon(Icons.cloud_off_outlined, color: Colors.white, size: 20), const Gap(10),
                    Expanded(child: Text('Offline${at == null ? '' : ', data terakhir ${at.day}/${at.month} ${two(at.hour)}:${two(at.minute)}'}. Absen memerlukan internet.', style: const TextStyle(color: Colors.white, fontSize: 13.5))),
                  ]),
                ),
              ),
            ),
          Expanded(child: off ? MediaQuery.removePadding(context: context, removeTop: true, child: child!) : child!),
        ]);
      },
    );
  }
}

/// Keluar, dengan pilihan mengingat akun di ponsel ini.
Future<void> signOut(BuildContext context, WidgetRef ref) async {
  final admin = ref.read(sessionProvider).valueOrNull?.isAdmin ?? true;
  var remember = true;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, set) => AlertDialog(
        title: const Text('Keluar dari aplikasi?'),
        content: CheckboxListTile(
          contentPadding: EdgeInsets.zero, controlAffinity: ListTileControlAffinity.leading, value: remember, onChanged: (v) => set(() => remember = v!),
          title: Text(admin ? 'Ingat ID saya di HP ini' : 'Ingat akun saya di HP ini'),
          subtitle: Text(admin ? 'Kata sandi admin tetap diminta.' : 'Masuk lagi tanpa kata sandi. Matikan bila HP ini dipakai bersama.'),
        ),
        actions: [TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')), FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Keluar'))],
      ),
    ),
  );
  if (ok == true) await ref.read(sessionProvider.notifier).logout(remember: remember);
}

/// Memuat satu alamat API dan menangani keadaan memuat, gagal, dan berhasil.
class Fetch extends ConsumerWidget {
  const Fetch(this.path, {super.key, required this.builder, this.lines = 4});
  final String path;
  final int lines;
  final Widget Function(BuildContext context, dynamic data) builder;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final v = ref.watch(fetchProvider(path));
    if (v.hasValue && !v.hasError) return builder(context, v.value);
    if (v.hasError && !v.isLoading) {
      return EmptyState('${v.error}', icon: Icons.cloud_off_outlined, action: OutlinedButton(onPressed: () => ref.invalidate(fetchProvider(path)), child: const Text('Coba lagi')));
    }
    return Skeleton(lines: lines);
  }
}

void toast(BuildContext context, String text, {bool error = false}) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: error ? const Color(0xFFB4232A) : AppColors.text));
}

/// Menjalankan aksi dan menampilkan hasilnya. Mengembalikan true bila berhasil.
Future<bool> run(BuildContext context, WidgetRef ref, Future<void> Function() action, {String? ok}) async {
  try {
    await action();
    ref.invalidate(fetchProvider);
    if (context.mounted && ok != null) toast(context, ok);
    return true;
  } catch (e) {
    if (context.mounted) toast(context, '$e', error: true);
    return false;
  }
}

class BusyButton extends StatefulWidget {
  const BusyButton({super.key, required this.label, required this.onPressed, this.icon, this.outlined = false});
  final String label;
  final IconData? icon;
  final bool outlined;
  final Future<void> Function()? onPressed;
  @override
  State<BusyButton> createState() => _BusyButtonState();
}

class _BusyButtonState extends State<BusyButton> {
  bool _busy = false;
  Future<void> _go() async {
    setState(() => _busy = true);
    try {
      await widget.onPressed!();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final child = Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
      if (_busy) const SizedBox.square(dimension: 18, child: CircularProgressIndicator(strokeWidth: 2.4)) else if (widget.icon != null) Icon(widget.icon, size: 20),
      if (_busy || widget.icon != null) const SizedBox(width: 8),
      Flexible(child: Text(widget.label)),
    ]);
    final cb = _busy || widget.onPressed == null ? null : _go;
    return widget.outlined ? OutlinedButton(onPressed: cb, child: child) : FilledButton(onPressed: cb, child: child);
  }
}

Future<bool> confirm(BuildContext context, String title, String body, String action, {bool danger = false}) async =>
    await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(title: Text(title), content: Text(body), actions: [
        TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Batal')),
        FilledButton(style: danger ? FilledButton.styleFrom(backgroundColor: const Color(0xFFB4232A)) : null, onPressed: () => Navigator.pop(c, true), child: Text(action)),
      ]),
    ) ??
    false;

/// Meminta satu isian teks. null berarti dibatalkan.
Future<String?> askText(BuildContext context, String title, String label, {bool required = false, String action = 'Simpan', TextInputType? type}) {
  final c = TextEditingController(), key = GlobalKey<FormState>();
  return showDialog<String>(
    context: context,
    builder: (d) => AlertDialog(
      title: Text(title),
      content: Form(key: key, child: TextFormField(controller: c, autofocus: true, keyboardType: type, maxLines: type == null ? 3 : 1, minLines: 1, decoration: InputDecoration(labelText: label), validator: (v) => required && (v ?? '').trim().isEmpty ? 'Wajib diisi' : null)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(d), child: const Text('Batal')),
        FilledButton(onPressed: () { if (key.currentState!.validate()) Navigator.pop(d, c.text.trim()); }, child: Text(action)),
      ],
    ),
  );
}

/// Formulir dalam lembar bawah (ponsel) atau dialog (layar lebar).
Future<T?> showForm<T>(BuildContext context, String title, Widget child) {
  final body = Builder(
    builder: (c) => SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(20, 20, 20, 20 + MediaQuery.viewInsetsOf(c).bottom),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
        Row(children: [Expanded(child: Text(title, style: const TextStyle(fontSize: 19, fontWeight: FontWeight.w700))), IconButton(tooltip: 'Tutup', onPressed: () => Navigator.pop(c), icon: const Icon(Icons.close))]),
        const SizedBox(height: 12),
        child,
      ]),
    ),
  );
  if (MediaQuery.sizeOf(context).width < 700) return showModalBottomSheet<T>(context: context, isScrollControlled: true, useSafeArea: true, builder: (_) => body);
  return showDialog<T>(context: context, builder: (_) => Dialog(child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 560), child: body)));
}

class MonthPicker extends StatelessWidget {
  const MonthPicker({super.key, required this.value, required this.onChanged});
  final DateTime value;
  final ValueChanged<DateTime> onChanged;
  @override
  Widget build(BuildContext context) {
    const names = ['Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'];
    final next = DateTime(value.year, value.month + 1);
    return Row(mainAxisSize: MainAxisSize.min, children: [
      IconButton(tooltip: 'Bulan sebelumnya', onPressed: () => onChanged(DateTime(value.year, value.month - 1)), icon: const Icon(Icons.chevron_left)),
      SizedBox(width: 84, child: Text('${names[value.month - 1]} ${value.year}', textAlign: TextAlign.center, style: const TextStyle(fontWeight: FontWeight.w600))),
      IconButton(tooltip: 'Bulan berikutnya', onPressed: next.isAfter(DateTime.now()) ? null : () => onChanged(next), icon: const Icon(Icons.chevron_right)),
    ]);
  }
}

String? wajib(String? v) => (v ?? '').trim().isEmpty ? 'Wajib diisi' : null;

class Gap extends SizedBox {
  const Gap([double s = 12, Key? key]) : super(key: key, width: s, height: s);
}
