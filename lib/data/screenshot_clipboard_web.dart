import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

const _imageTypes = {'image/png', 'image/jpeg'};

void Function() listenForScreenshotPaste({
  required bool Function() isActive,
  required void Function(Future<Uint8List> image) onImage,
}) {
  const eventType = 'paste';
  final capture = true.toJS;
  final listener = (web.Event event) {
    if (!isActive()) return;
    final items = (event as web.ClipboardEvent).clipboardData?.items;
    if (items == null) return;
    for (var index = 0; index < items.length; index++) {
      final item = items[index];
      if (item.kind != 'file' || !_imageTypes.contains(item.type)) continue;
      final file = item.getAsFile();
      if (file == null || file.size == 0) continue;

      // The browser only exposes the clipboard file during the paste event.
      event.preventDefault();
      event.stopPropagation();
      onImage(_readFile(file));
      return;
    }
  }.toJS;

  web.document.addEventListener(eventType, listener, capture);
  return () => web.document.removeEventListener(eventType, listener, capture);
}

Future<Uint8List> _readFile(web.File file) async =>
    (await file.arrayBuffer().toDart).toDart.asUint8List();
