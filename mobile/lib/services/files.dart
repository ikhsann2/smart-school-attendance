import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:share_plus/share_plus.dart';

import '../providers/providers.dart';
import '../widgets/ui.dart';

/// Mengunduh dari API lalu membuka menu simpan, bagikan, atau cetak milik perangkat.
Future<void> saveFile(BuildContext context, WidgetRef ref, String path, String name, String mime) async {
  try {
    final bytes = await ref.read(apiProvider).download(path);
    await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, mimeType: mime, name: name)], fileNameOverrides: [name]));
  } catch (e) {
    if (context.mounted) toast(context, '$e', error: true);
  }
}

const mimePdf = 'application/pdf';
const mimeXlsx = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';
