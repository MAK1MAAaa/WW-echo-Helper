@TestOn('browser')
library;

import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;
import 'package:ww_echo_helper/data/screenshot_clipboard.dart';

import 'support/clipboard_web.dart';

@JS('Promise.reject')
external JSPromise<web.ClipboardItems> _reject(JSAny reason);

web.ClipboardItem _item(String type, Uint8List bytes) {
  final blob = web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: type));
  return web.ClipboardItem(JSObject()..[type] = blob);
}

void main() {
  final png = Uint8List.fromList([137, 80, 78, 71]);
  final jpeg = Uint8List.fromList([255, 216, 255, 217]);

  test('按钮读取剪贴板被拒绝时保留浏览器错误', () async {
    final denied = web.DOMException('denied', 'NotAllowedError');
    mockWebClipboard(() => _reject(denied));
    await expectLater(readScreenshotClipboard(), throwsA(same(denied)));
  });

  test('空剪贴板、纯文本和空图片均返回空值', () async {
    final items = <web.ClipboardItem>[];
    mockWebClipboard(() => Future.value(items.toJS).toJS);
    expect(await readScreenshotClipboard(), isNull);
    items.add(_item('text/plain', Uint8List.fromList([65])));
    expect(await readScreenshotClipboard(), isNull);
    items.add(_item('image/png', Uint8List(0)));
    expect(await readScreenshotClipboard(), isNull);
  });

  for (final (type, bytes) in [('image/png', png), ('image/jpeg', jpeg)]) {
    test('按钮跳过文本和空图片，逐字节读取 $type', () async {
      final items = [
        _item('text/plain', Uint8List.fromList([65])),
        _item('image/png', Uint8List(0)),
        _item(type, bytes),
      ];
      mockWebClipboard(() => Future.value(items.toJS).toJS);
      expect(await readScreenshotClipboard(), bytes);
    });
  }

  test('仅活动表单拦截图片粘贴，保留文本粘贴并支持解绑', () async {
    var active = false;
    final received = <Future<Uint8List>>[];
    final stop = listenForScreenshotPaste(
      isActive: () => active,
      onImage: received.add,
    );
    addTearDown(stop);
    final data = web.DataTransfer()..setData('text/plain', 'text');
    bool paste() {
      final event = web.ClipboardEvent(
        'paste',
        web.ClipboardEventInit(clipboardData: data, cancelable: true),
      );
      web.document.dispatchEvent(event);
      return event.defaultPrevented;
    }

    active = true;
    expect(paste(), isFalse);
    data.items.add(
      web.File(
        [png.toJS].toJS,
        'test.png',
        web.FilePropertyBag(type: 'image/png'),
      ),
    );
    active = false;
    expect(paste(), isFalse);
    active = true;
    expect(paste(), isTrue);
    stop();
    expect(paste(), isFalse);
    expect(await received.single, png);
  });
}
