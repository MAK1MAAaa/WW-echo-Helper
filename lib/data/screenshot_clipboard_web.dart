import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

const _imageTypes = {'image/png', 'image/jpeg'};

Future<Uint8List?> readScreenshotClipboard() async {
  // 权限错误交由编辑器提示，只有成功读取但没有可用图片时才返回 null。
  final items = await web.window.navigator.clipboard.read().toDart;
  for (final item in items.toDart) {
    for (final type in item.types.toDart) {
      if (!_imageTypes.contains(type.toDart)) continue;
      final blob = await item.getType(type.toDart).toDart;
      if (blob.size > 0) return _readBlob(blob);
    }
  }
  return null;
}

void Function() listenForScreenshotPaste({
  required bool Function() isActive,
  required void Function(Future<Uint8List> image) onImage,
  Object? Function()? draftKey,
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
      onImage(_readBlob(file));
      return;
    }
  }.toJS;

  web.document.addEventListener(eventType, listener, capture);
  return () => web.document.removeEventListener(eventType, listener, capture);
}

Future<Uint8List> _readBlob(web.Blob blob) async =>
    (await blob.arrayBuffer().toDart).toDart.asUint8List();
