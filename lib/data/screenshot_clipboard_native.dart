import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:pasteboard/pasteboard.dart';

void Function() listenForScreenshotPaste({
  required bool Function() isActive,
  required void Function(Future<Uint8List> image) onImage,
}) {
  final platform = defaultTargetPlatform;
  if (platform != TargetPlatform.macOS && platform != TargetPlatform.windows) {
    return () {};
  }

  final keyboard = HardwareKeyboard.instance;
  final usesCommand = platform == TargetPlatform.macOS;
  var attached = true;
  var reading = false;

  Future<void> readImage() async {
    final Uint8List? image;
    try {
      image = await Pasteboard.image;
    } catch (_) {
      // Reading an image is optional during the normal text paste shortcut.
      return;
    } finally {
      reading = false;
    }
    if (attached && image != null && image.isNotEmpty && isActive()) {
      onImage(Future.value(image));
    }
  }

  bool handleKey(KeyEvent event) {
    if (attached &&
        event is KeyDownEvent &&
        !event.synthesized &&
        event.logicalKey == LogicalKeyboardKey.keyV &&
        (usesCommand
            ? keyboard.isMetaPressed && !keyboard.isControlPressed
            : keyboard.isControlPressed && !keyboard.isMetaPressed) &&
        !keyboard.isAltPressed &&
        !keyboard.isShiftPressed &&
        !reading &&
        isActive()) {
      reading = true;
      unawaited(readImage());
    }
    return false;
  }

  keyboard.addHandler(handleKey);
  return () {
    attached = false;
    keyboard.removeHandler(handleKey);
  };
}
