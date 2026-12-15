export 'screenshot_clipboard_native.dart'
    if (dart.library.js_interop) 'screenshot_clipboard_web.dart'
    show listenForScreenshotPaste, readScreenshotClipboard;
