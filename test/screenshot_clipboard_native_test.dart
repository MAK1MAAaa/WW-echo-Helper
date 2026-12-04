import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/data/screenshot_clipboard_native.dart';

const _channel = MethodChannel('pasteboard');
const _v = LogicalKeyboardKey.keyV;

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  tearDown(() {
    messenger.setMockMethodCallHandler(_channel, null);
    debugDefaultTargetPlatformOverride = null;
  });

  for (final (platform, modifier) in [
    (TargetPlatform.macOS, LogicalKeyboardKey.metaLeft),
    (TargetPlatform.windows, LogicalKeyboardKey.controlLeft),
  ]) {
    test('${platform.name} 图片粘贴只读取一次且保留默认快捷键', () async {
      debugDefaultTargetPlatformOverride = platform;

      final image = Uint8List.fromList([137, 80, 78, 71]);
      final received = <Uint8List>[];
      final delivered = Completer<void>();
      var reads = 0;
      var active = false;
      messenger.setMockMethodCallHandler(_channel, (call) async {
        expect(call.method, 'image');
        return ++reads == 1 ? _platformImage(image) : null;
      });
      final stop = listenForScreenshotPaste(
        isActive: () => active,
        onImage: (image) async {
          received.add(await image);
          delivered.complete();
        },
      );
      addTearDown(stop);

      await simulateKeyDownEvent(modifier);
      await _pressV();
      expect(reads, 0);

      active = true;
      await simulateKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await _pressV();
      await simulateKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(reads, 0);

      expect(await simulateKeyDownEvent(_v), isFalse);
      await simulateKeyRepeatEvent(_v);
      await simulateKeyUpEvent(_v);
      await delivered.future.timeout(const Duration(seconds: 2));
      expect(reads, 1);
      expect(received, [image]);

      expect(await _pressV(), isFalse);
      expect(reads, 2);
      expect(received, [image]);
      await simulateKeyUpEvent(modifier);
    });
  }

  test('表单关闭后丢弃正在读取的剪贴板图片', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.macOS;

    final image = Completer<Object>();
    var reads = 0;
    var received = false;
    messenger.setMockMethodCallHandler(_channel, (_) {
      reads++;
      return image.future;
    });
    final stop = listenForScreenshotPaste(
      isActive: () => true,
      onImage: (_) => received = true,
    );
    addTearDown(stop);

    await simulateKeyDownEvent(LogicalKeyboardKey.metaLeft);
    await _pressV();
    await _pressV();
    expect(reads, 1);
    stop();
    image.complete(_platformImage(Uint8List.fromList([137, 80, 78, 71])));
    await Future<void>.delayed(Duration.zero);
    expect(received, isFalse);

    await _pressV();
    expect(reads, 1);
    await simulateKeyUpEvent(LogicalKeyboardKey.metaLeft);
  });
}

Future<bool> _pressV() async {
  final handled = await simulateKeyDownEvent(_v);
  await simulateKeyUpEvent(_v);
  return handled;
}

Object _platformImage(Uint8List bytes) {
  if (!Platform.isWindows) return bytes;
  final directory = Directory.systemTemp.createTempSync('echo_clipboard_');
  addTearDown(() => directory.deleteSync(recursive: true));
  final file = File('${directory.path}${Platform.pathSeparator}image.png');
  file.writeAsBytesSync(bytes);
  return file.path;
}
