import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

class ScanPage extends StatefulWidget {
  const ScanPage({super.key});
  @override
  State<ScanPage> createState() => _ScanPageState();
}

class _ScanPageState extends State<ScanPage> {
  bool _done = false;
  @override
  Widget build(BuildContext context) => Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(title: const Text('Pindai QR Code')),
        body: Stack(alignment: Alignment.center, children: [
          MobileScanner(
            onDetect: (capture) {
              final value = capture.barcodes.isEmpty ? null : capture.barcodes.first.rawValue;
              if (_done || value == null) return;
              _done = true;
              Navigator.pop(context, value);
            },
          ),
          IgnorePointer(child: Container(width: 250, height: 250, decoration: BoxDecoration(border: Border.all(color: Colors.white, width: 4), borderRadius: BorderRadius.circular(24)))),
          const Positioned(bottom: 48, left: 24, right: 24, child: Text('Arahkan ke QR Code di layar sekolah', textAlign: TextAlign.center, style: TextStyle(color: Colors.white, fontSize: 16))),
        ]),
      );
}
