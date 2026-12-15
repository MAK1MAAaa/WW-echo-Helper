import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;

@JS('Object.defineProperty')
external void _defineProperty(
  JSObject object,
  String name,
  JSObject descriptor,
);

void mockWebClipboard(JSPromise<web.ClipboardItems> Function() read) {
  // 仅在测试页实例上覆盖只读属性，避免访问系统剪贴板。
  final navigator = web.window.navigator;
  final fake = JSObject()..['read'] = read.toJS;
  _defineProperty(
    navigator,
    'clipboard',
    JSObject()
      ..['configurable'] = true.toJS
      ..['value'] = fake,
  );
  addTearDown(() => navigator.delete('clipboard'.toJS));
}

void mockEmptyClipboard(Future<void> Function() onRead) {
  mockWebClipboard(() => onRead().then((_) => <web.ClipboardItem>[].toJS).toJS);
}
