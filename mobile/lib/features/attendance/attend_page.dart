import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/providers.dart';
import '../../themes/app_theme.dart';
import '../../widgets/ui.dart';
import '../face_verification/face_capture.dart';
import '../gps/location_service.dart';
import '../qr_scan/scan_view.dart';

/// Alur absen: lokasi dan/atau QR, lalu wajah, lalu hasil. Semua keputusan dibuat server.
class AttendPage extends ConsumerStatefulWidget {
  const AttendPage({super.key, required this.type, required this.method});
  final String type; // CHECK_IN / CHECK_OUT
  final String method; // GPS / QR / BOTH
  @override
  ConsumerState<AttendPage> createState() => _AttendPageState();
}

class _AttendPageState extends ConsumerState<AttendPage> {
  String? _error;
  Json? _session, _result;
  String _status = 'Memeriksa lokasi Anda';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _begin());
  }

  Future<void> _begin() async {
    setState(() { _error = null; _session = null; });
    try {
      final body = <String, dynamic>{'type': widget.type};
      if (widget.method != 'QR') {
        setState(() => _status = 'Memeriksa lokasi Anda');
        final p = await readLocation();
        body.addAll({'latitude': p.latitude, 'longitude': p.longitude, 'accuracyM': p.accuracy, 'isMocked': p.isMocked});
      }
      if (widget.method != 'GPS') {
        if (!mounted) return;
        final qr = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const ScanPage()));
        if (qr == null) {
          if (mounted) context.go('/home');
          return;
        }
        body['qrToken'] = qr;
      }
      if (!mounted) return;
      setState(() => _status = 'Menghubungi server');
      final r = asJson(await ref.read(apiProvider).post('/attendance/start', body));
      if (mounted) setState(() => _session = r);
    } catch (e) {
      if (mounted) setState(() => _error = '$e');
    }
  }

  Future<void> _finish(List<dynamic> frames) async {
    try {
      final r = asJson(await ref.read(apiProvider).upload('/attendance/sessions/${_session!['sessionId']}/complete', 'frames', frames.cast()));
      ref.invalidate(fetchProvider);
      if (mounted) setState(() => _result = r);
    } catch (e) {
      if (!mounted) return;
      final text = '$e';
      text.contains('Mulai lagi') ? setState(() { _error = text; _session = null; }) : toast(context, text, error: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.type == 'CHECK_IN' ? 'Absen masuk' : 'Absen pulang';
    final Widget body;
    if (_result != null) {
      body = _Done(_result!);
    } else if (_error != null) {
      body = Center(child: EmptyState(_error!, icon: Icons.error_outline, action: Wrap(spacing: 10, children: [OutlinedButton(onPressed: () => context.go('/home'), child: const Text('Kembali')), FilledButton(onPressed: _begin, child: const Text('Coba lagi'))])));
    } else if (_session != null) {
      body = FaceCapture(steps: ['FRONT', ...(_session!['challenges'] as List).cast<String>()], onDone: _finish);
    } else {
      body = Center(child: Column(mainAxisSize: MainAxisSize.min, children: [const _Pulse(), const Gap(24), Text(_status, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w600))]));
    }
    return Scaffold(appBar: AppBar(title: Text(title), leading: IconButton(tooltip: 'Tutup', icon: const Icon(Icons.close), onPressed: () => context.go('/home'))), body: body);
  }
}

class _Pulse extends StatefulWidget {
  const _Pulse();
  @override
  State<_Pulse> createState() => _PulseState();
}

class _PulseState extends State<_Pulse> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600));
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
  Widget build(BuildContext context) => SizedBox.square(
        dimension: 150,
        child: AnimatedBuilder(
          animation: _c,
          builder: (_, child) => Stack(alignment: Alignment.center, children: [
            for (final o in [0.0, .5])
              Opacity(opacity: 1 - (_c.value + o) % 1, child: Container(width: 60 + 90 * ((_c.value + o) % 1), height: 60 + 90 * ((_c.value + o) % 1), decoration: const BoxDecoration(color: AppColors.sky, shape: BoxShape.circle))),
            child!,
          ]),
          child: const CircleAvatar(radius: 30, backgroundColor: AppColors.deep, child: Icon(Icons.my_location, color: Colors.white)),
        ),
      );
}

class _Done extends StatelessWidget {
  const _Done(this.r);
  final Json r;
  @override
  Widget build(BuildContext context) {
    final late = r['type'] == 'CHECK_IN' && r['status'] == 'LATE', review = r['review'] == 'NEEDS_REVIEW';
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: reduceMotion(context) ? 1 : .4, end: 1),
            duration: const Duration(milliseconds: 420),
            curve: Curves.easeOutBack,
            builder: (_, v, c) => Transform.scale(scale: v, child: c),
            child: CircleAvatar(radius: 48, backgroundColor: review || late ? AppColors.warning : AppColors.success, child: const Icon(Icons.check, color: Colors.white, size: 54)),
          ),
          const Gap(20),
          Text('${r['time']}', style: const TextStyle(fontSize: 44, fontWeight: FontWeight.w800)),
          Text(r['type'] == 'CHECK_OUT' ? 'Absen pulang tercatat' : late ? 'Tercatat terlambat ${r['lateMin']} menit' : 'Absen masuk tercatat', style: const TextStyle(fontSize: 17)),
          if (review) const Padding(padding: EdgeInsets.only(top: 12), child: Text('Admin akan memeriksa absensi ini karena ada data yang perlu dipastikan.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted))),
          const Gap(28),
          FilledButton(onPressed: () => context.go('/home'), child: const Text('Selesai')),
        ]),
      ),
    );
  }
}
