import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

// نوع octet-stream يجعل Safari ينزّل الملف بدل أن يعرضه.
Future<void> downloadFile(Uint8List bytes, String fileName) async {
  final blob = web.Blob(
    [bytes.toJS].toJS,
    web.BlobPropertyBag(type: 'application/octet-stream'),
  );
  final url = web.URL.createObjectURL(blob);
  final link = web.HTMLAnchorElement()
    ..href = url
    ..download = fileName;
  web.document.body!.appendChild(link);
  link.click();
  link.remove();
  Future.delayed(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
}