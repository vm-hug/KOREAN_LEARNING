import 'dart:js_interop';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:web/web.dart' as web;

Future<void> saveVocabularyPdf(Uint8List bytes, Rect? origin) async {
  final body = web.Blob(
    <JSAny>[bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'application/pdf'),
  );
  final url = web.URL.createObjectURL(body);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = 'tu-vung-tieng-han.pdf';
  web.document.body?.appendChild(link);
  link.click();
  link.remove();
  await Future<void>.delayed(const Duration(seconds: 1));
  web.URL.revokeObjectURL(url);
}
