import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void mockEmptyClipboard(Future<void> Function() onRead) {
  const channel = MethodChannel('pasteboard');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(channel, (call) async {
    expect(call.method, 'image');
    await onRead();
    return null;
  });
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}
