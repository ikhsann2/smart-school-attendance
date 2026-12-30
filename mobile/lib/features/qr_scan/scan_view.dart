import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../widgets/ui.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  MobileScannerController? _scanner = _make();
  bool _done = false;

  static MobileScannerController _make() => MobileScannerController(formats: const [BarcodeFormat.qrCode], facing: CameraFacing.back);

  /// Pemindai mematikan SEMUA kamera aplikasi saat berhenti. Karena itu ditunggu sampai benar-benar selesai
  /// sebelum halaman ditutup; kalau tidak, kamera wajah yang baru dibuka ikut mati dan layarnya putih.
  Future<void> _release() async {
    final s = _scanner;
    if (s == null) return;
    setState(() => _scanner = null);
    await s.dispose().catchError((Object _) {});
  }

  Future<void> _leave([String? value]) async {
    if (_done) return;
    _done = true;
    await _release();
    if (mounted) Navigator.pop(context, value);
  }

  Future<void> _retry() async {
    await _release();
    if (mounted) setState(() => _scanner = _make());
  }

  @override
  void dispose() {
    _scanner?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: false,
        onPopInvokedWithResult: (popped, _) { if (!popped) _leave(); },
        child: Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(title: const Text('Pindai QR Code'), leading: BackButton(onPressed: _leave)),
          body: Stack(alignment: Alignment.center, children: [
            if (_scanner case final s?)
              MobileScanner(
                key: ObjectKey(s),
                controller: s,
                placeholderBuilder: (_) => const Center(child: CircularProgressIndicator(color: Colors.white)),
                errorBuilder: (_, e) => ColoredBox(
                  color: Colors.white,
                  child: Center(child: EmptyState(
                    e.errorCode == MobileScannerErrorCode.permissionDenied ? 'Izin kamera ditolak. Aktifkan lewat pengaturan ponsel.' : 'Kamera belakang tidak dapat dibuka.',
                    icon: Icons.no_photography_outlined, action: FilledButton(onPressed: _retry, child: const Text('Coba lagi')),
                  )),
                ),
                onDetect: (capture) {
                  final value = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
                  if (value != null) _leave(value);
                },
              )
            else
              const Center(child: CircularProgressIndicator(color: Colors.white)),
            IgnorePointer(child: Container(width: 250, height: 250, decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 4), borderRadius: BorderRadius.circular(24)))),
            const Positioned(bottom: 48, left: 24, right: 24, child: Text('Arahkan ke QR Code di layar sekolah', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 16))),
          ]),
        ),
      );
}
