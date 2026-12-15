import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/data/echo_screenshot_layout.dart';
import 'package:ww_echo_helper/data/echo_screenshot_ocr.dart';

void main() {
  for (final (description, width, height, expected) in [
    ('16:9 原始截图', 1280, 720, const Rect.fromLTWH(0, 0, 1280, 720)),
    ('16:10 右对齐', 1152, 720, const Rect.fromLTWH(-128, 0, 1280, 720)),
    ('4:3 右对齐', 960, 720, const Rect.fromLTWH(-320, 0, 1280, 720)),
    ('21:9 右对齐', 1680, 720, const Rect.fromLTWH(400, 0, 1280, 720)),
    ('宽屏左右黑边', 1720, 720, const Rect.fromLTWH(220, 0, 1280, 720)),
    ('上下留黑', 960, 720, const Rect.fromLTWH(0, 90, 960, 540)),
    ('横向压缩到 4:3', 960, 720, const Rect.fromLTWH(0, 0, 960, 720)),
    ('横向拉伸到超宽屏', 1680, 720, const Rect.fromLTWH(0, 0, 1680, 720)),
    ('裁切到详情栏', 250, 270, const Rect.fromLTWH(-994, -85, 1280, 720)),
    ('界面缩放与右上偏移', 1600, 720, const Rect.fromLTWH(504, 57, 1024, 576)),
  ]) {
    test(description, () {
      final pixels = _drawPanel(width, height, expected);
      final actual = locateEchoScreenshot(pixels, width, height);
      _expectSameFields(actual, expected);
    });
  }

  for (var omitted = 0; omitted < 7; omitted++) {
    test('局部截图缺少第 ${omitted + 1} 行数值且行间有噪点时，其余行仍保持原位', () {
      const expected = Rect.fromLTWH(-972, -70, 1280, 720);
      final pixels = _drawPanel(300, 360, expected, omitted: omitted);
      for (var y = 155; y <= 158; y++) {
        final offset = (y * 300 + 250) * 4;
        pixels.fillRange(offset, offset + 8, 200);
      }
      _expectSameFields(locateEchoScreenshot(pixels, 300, 360), expected);
    });
  }

  for (final (description, offset, height) in [
    ('第一主词条', -179.0, 152),
    ('末行副词条', -85.0, 211),
  ]) {
    test('详情栏连同${description}整行裁掉时不挪动其他行', () {
      final expected = Rect.fromLTWH(-972, offset, 1280, 720);
      final pixels = _drawPanel(300, height, expected);
      _expectSameFields(locateEchoScreenshot(pixels, 300, height), expected);
    });
  }

  for (final omitted in [0, 6]) {
    test('缩小的详情栏缺少第 ${omitted + 1} 行数值时，忽略前两行之间的亮点', () {
      const expected = Rect.fromLTWH(-780, -53, 1024, 576);
      final pixels = _drawPanel(250, 300, expected, omitted: omitted);
      final y = omitted == 0 ? 109 : 90;
      for (var line = y - 1; line <= y + 1; line++) {
        final offset = (line * 250 + 196) * 4;
        pixels.fillRange(offset, offset + 8, 200);
      }
      _expectSameFields(locateEchoScreenshot(pixels, 250, 300), expected);
    });
  }

  test('可见行不足时按游戏画面定位，忽略底部单侧黑边', () {
    final pixels = Uint8List(960 * 720 * 4);
    pixels.fillRange(0, 960 * 540 * 4, 32);
    expect(
      locateEchoScreenshot(pixels, 960, 720),
      const Rect.fromLTWH(0, 0, 960, 540),
    );
  });

  test('解码局部 PNG 并将副词条像素放回模板，裁掉的部分保持透明', () async {
    const width = 290;
    const height = 430;
    const layout = Rect.fromLTWH(-980, -75, 1280, 720);
    final source = _drawPanel(width, height, layout);
    final normalized = await _normalizePng(source, width, height);
    expect(normalized.length, 1280 * 720 * 4);
    expect(normalized[(285 * 1280 + 1224) * 4 + 3], 200);
    expect(normalized[(285 * 1280 + 1226) * 4 + 3], 0);
    expect(normalized[(512 * 1280 + 1050) * 4 + 3], 0);
  });

  for (final (label, layout) in [
    ('全屏', const Rect.fromLTWH(0, 0, 2560, 1440)),
    ('四周黑边', const Rect.fromLTWH(640, 360, 1280, 720)),
  ]) {
    test('高分辨率 PNG $label 保留末行数值的细笔画', () async {
      const width = 2560;
      const height = 1440;
      final source = _drawPanel(width, height, layout);
      final normalized = await _normalizePng(source, width, height);
      int alpha(int x) => normalized[(308 * 1280 + x) * 4 + 3];
      expect(alpha(1224), greaterThan(150));
      expect(alpha(1226), lessThan(40));
      expect(alpha(1221), lessThan(40));
    });
  }

  test('图片内容损坏时返回可理解的读取错误', () async {
    await expectLater(
      normalizeEchoScreenshot(Uint8List.fromList([1, 2, 3, 4])),
      throwsA(
        isA<FormatException>().having(
          (e) => e.message,
          '图片格式',
          contains('PNG'),
        ),
      ),
    );
  });

  test('未定位到面板时默认按右侧对齐，标准截图保持原坐标', () {
    final empty = Uint8List(1680 * 720 * 4);
    expect(
      locateEchoScreenshot(empty, 1680, 720),
      const Rect.fromLTWH(400, 0, 1280, 720),
    );
    expect(
      locateEchoScreenshot(empty, 1280, 720),
      const Rect.fromLTWH(0, 0, 1280, 720),
    );
  });
}

void _expectSameFields(Rect actual, Rect expected) {
  for (final x in [1004, 1029, 1183, 1225]) {
    expect(
      actual.left + x * actual.width / 1280,
      closeTo(expected.left + x * expected.width / 1280, 2),
    );
  }
  for (final y in [109, 167, 215, 238, 261, 285, 308, 512]) {
    expect(
      actual.top + y * actual.height / 720,
      closeTo(expected.top + y * expected.height / 720, 2),
    );
  }
}

// Draw the repeated strokes directly so that the test is independent of fonts,
// the platform's ONNX runtime and the availability of user screenshots.
Uint8List _drawPanel(int width, int height, Rect layout, {int? omitted}) {
  final pixels = Uint8List(width * height * 4);
  void stroke(int x, int y, int w, int h) {
    final left = (layout.left + x * layout.width / 1280).round().clamp(
      0,
      width,
    );
    final right = (layout.left + (x + w) * layout.width / 1280).round().clamp(
      0,
      width,
    );
    final top = (layout.top + y * layout.height / 720).round().clamp(0, height);
    final bottom = (layout.top + (y + h) * layout.height / 720).round().clamp(
      0,
      height,
    );
    for (var row = top; row < bottom; row++) {
      pixels.fillRange(
        (row * width + left) * 4,
        (row * width + right) * 4,
        200,
      );
    }
  }

  for (final (index, y) in [167, 191, 215, 238, 261, 285, 308].indexed) {
    stroke(1013, y - 1, 8, 2);
    stroke(1016, y - 4, 2, 8);
    for (var glyph = 0; glyph < 2 + index % 5; glyph++) {
      final x = 1029 + glyph * 14;
      stroke(x, y - 5, 12, 2);
      stroke(x + 4, y - 6, 2, 12);
      stroke(x, y + 4, 12, 2);
    }
    if (index == omitted) continue;
    final right = index < 2 ? 1229 : 1225;
    for (var glyph = 0; glyph < 2 + index % 4; glyph++) {
      final x = right - glyph * 9;
      stroke(x - 2, y - 6, 2, 12);
      stroke(x - 7, y - 5, 6, 2);
      stroke(x - 7, y + 3, 6, 2);
    }
  }
  return pixels;
}

Future<Uint8List> _normalizePng(Uint8List source, int width, int height) async {
  final buffer = await ImmutableBuffer.fromUint8List(source);
  final descriptor = ImageDescriptor.raw(
    buffer,
    width: width,
    height: height,
    pixelFormat: PixelFormat.rgba8888,
  );
  final codec = await descriptor.instantiateCodec();
  final image = (await codec.getNextFrame()).image;
  final png = await image.toByteData(format: ImageByteFormat.png);
  image.dispose();
  codec.dispose();
  descriptor.dispose();
  buffer.dispose();
  return normalizeEchoScreenshot(png!.buffer.asUint8List());
}
