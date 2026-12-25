import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:share_plus/share_plus.dart';

Future<void> saveVocabularyPdf(Uint8List bytes, Rect? origin) async {
  await SharePlus.instance.share(
    ShareParams(
      files: [XFile.fromData(bytes, mimeType: 'application/pdf')],
      fileNameOverrides: const ['tu-vung-tieng-han.pdf'],
      sharePositionOrigin: origin,
    ),
  );
}
