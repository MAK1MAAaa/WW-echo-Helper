import 'dart:typed_data';

import 'package:pasteboard/pasteboard.dart';

export 'screenshot_clipboard_native.dart'
    if (dart.library.js_interop) 'screenshot_clipboard_web.dart'
    show listenForScreenshotPaste;

Future<Uint8List?> readScreenshotClipboard() => Pasteboard.image;
