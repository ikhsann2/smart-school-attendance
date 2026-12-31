import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../providers/providers.dart';
import '../widgets/ui.dart';

const _native = MethodChannel('nexa/berkas');

/// Mengunduh dari API ke folder Download, lalu menawarkan buka atau bagikan.
/// Browser mengunduh seperti biasa. Android 9 ke bawah memakai menu bagikan.
Future<void> saveFile(BuildContext context, WidgetRef ref, String path, String name, String mime) async {
  try {
    final bytes = await ref.read(apiProvider).download(path);
    if (kIsWeb) {
      await XFile.fromData(bytes, mimeType: mime, name: name).saveTo(name);
      if (context.mounted) toast(context, 'Terunduh: $name');
      return;
    }
    final uri = await _toDownloads(bytes, name, mime);
    if (uri == null) return await _share(bytes, name, mime);
    if (!context.mounted) return;
    final next = await showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        icon: const Icon(Icons.download_done),
        title: const Text('Tersimpan di folder Download'),
        content: Text(name, textAlign: TextAlign.center),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Tutup')),
          TextButton(onPressed: () => Navigator.pop(c, 'bagikan'), child: const Text('Bagikan')),
          FilledButton(onPressed: () => Navigator.pop(c, 'buka'), child: const Text('Buka')),
        ],
      ),
    );
    if (next == 'bagikan') await _share(bytes, name, mime);
    if (next == 'buka') {
      try {
        await _native.invokeMethod<void>('buka', {'uri': uri, 'jenis': mime});
      } on PlatformException {
        if (context.mounted) toast(context, 'Belum ada aplikasi untuk membuka berkas ini. Pasang Microsoft Excel atau Google Sheets', error: true);
      }
    }
  } catch (e) {
    if (context.mounted) toast(context, '$e', error: true);
  }
}

Future<String?> _toDownloads(Uint8List bytes, String name, String mime) async {
  try {
    return await _native.invokeMethod<String>('simpan', {'nama': name, 'jenis': mime, 'isi': bytes});
  } on MissingPluginException {
    return null;
  } on PlatformException {
    return null;
  }
}

Future<void> _share(Uint8List bytes, String name, String mime) => SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: mime, name: name)], fileNameOverrides: [name]));

const mimePdf = 'application/pdf';
const mimeXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
