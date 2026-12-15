part of 'echo_screenshot_ocr.dart';

const _screenWidth = 1280;
const _screenHeight = 720;
const _channels = 3;
const _inputHeight = 48;
const _shortInputWidth = 192;
const _minimumInputWidth = 320;

typedef _Crop = ({int left, int top, int right, int bottom});
typedef _LineTensor = ({int width, Float32List data});
typedef _LineRequest = ({_Crop crop, bool enhance});

List<_LineTensor?> _prepareLines(
  ({Uint8List pixels, List<_LineRequest> lines}) request,
) => [
  for (final line in request.lines)
    _prepareLine(request.pixels, line.crop, line.enhance),
];

_LineTensor? _prepareLine(Uint8List rgba, _Crop area, bool enhance) {
  final width = area.right - area.left;
  final height = area.bottom - area.top;
  final crop = Uint8List(width * height * _channels);
  var min = 255;
  var max = 0;
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      final input = ((y + area.top) * _screenWidth + x + area.left) * 4;
      final output = (y * width + x) * _channels;
      for (var channel = 0; channel < _channels; channel++) {
        // PaddleOCR's OpenCV pipeline reads BGR, while Flutter returns RGBA.
        final value = rgba[input + 2 - channel];
        crop[output + channel] = value;
        min = math.min(min, value);
        max = math.max(max, value);
      }
    }
  }
  if (max - min < 10) return null;
  if (enhance) _sharpen(crop, width, height);

  final scaled = _upscale(crop, width, height);
  final resizedWidth = (_inputHeight * width / height).ceil();
  // 数字、等级和短标题无需填充到长中文词条的宽度。
  final tensorWidth = resizedWidth <= _shortInputWidth
      ? _shortInputWidth
      : math.max(_minimumInputWidth, resizedWidth);
  final plane = tensorWidth * _inputHeight;
  final tensor = Float32List(plane * _channels);
  for (var y = 0; y < _inputHeight; y++) {
    final sourceY = (y + .5) * (height * 3) / _inputHeight - .5;
    final top = sourceY.floor().clamp(0, height * 3 - 1);
    final bottom = math.min(top + 1, height * 3 - 1);
    final yFraction = math.max(0.0, sourceY - top);
    for (var x = 0; x < resizedWidth; x++) {
      final sourceX = (x + .5) * (width * 3) / resizedWidth - .5;
      final left = sourceX.floor().clamp(0, width * 3 - 1);
      final right = math.min(left + 1, width * 3 - 1);
      final xFraction = math.max(0.0, sourceX - left);
      for (var channel = 0; channel < _channels; channel++) {
        final a = scaled[(top * width * 3 + left) * _channels + channel];
        final b = scaled[(top * width * 3 + right) * _channels + channel];
        final c = scaled[(bottom * width * 3 + left) * _channels + channel];
        final d = scaled[(bottom * width * 3 + right) * _channels + channel];
        final upper = a + (b - a) * xFraction;
        final lower = c + (d - c) * xFraction;
        final value = (upper + (lower - upper) * yFraction).round();
        tensor[channel * plane + y * tensorWidth + x] = value / 127.5 - 1;
      }
    }
  }
  return (width: tensorWidth, data: tensor);
}

// The tested preprocessing enlarges the small screenshot glyphs before feeding
// the recognizer's 48-pixel-high input.
Uint8List _upscale(Uint8List input, int width, int height) {
  final outputWidth = width * 3;
  final outputHeight = height * 3;
  final horizontal = Float64List(outputWidth * height * _channels);
  final result = Uint8List(outputWidth * outputHeight * _channels);
  final xSamples = _cubicSamples(width);
  final ySamples = _cubicSamples(height);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < outputWidth; x++) {
      final samples = xSamples[x];
      for (var channel = 0; channel < _channels; channel++) {
        var value = 0.0;
        for (final (position, weight) in samples) {
          value += input[(y * width + position) * _channels + channel] * weight;
        }
        horizontal[(y * outputWidth + x) * _channels + channel] = value;
      }
    }
  }
  for (var y = 0; y < outputHeight; y++) {
    final samples = ySamples[y];
    for (var x = 0; x < outputWidth; x++) {
      for (var channel = 0; channel < _channels; channel++) {
        var value = 0.0;
        for (final (position, weight) in samples) {
          value +=
              horizontal[(position * outputWidth + x) * _channels + channel] *
              weight;
        }
        result[(y * outputWidth + x) * _channels + channel] = value
            .round()
            .clamp(0, 255);
      }
    }
  }
  return result;
}

// 所有行来自固定尺寸的裁剪框，重复行共用同一组插值位置和权重。
final _sampleCache = <int, List<List<(int, double)>>>{};
List<List<(int, double)>> _cubicSamples(int size) =>
    _sampleCache[size] ??= List.generate(size * 3, (index) {
      final source = (index + .5) / 3 - .5;
      final unit = source.floor();
      return [
        for (var sample = unit - 1; sample <= unit + 2; sample++)
          (sample.clamp(0, size - 1), _cubicWeight((source - sample).abs())),
      ];
    });

double _cubicWeight(double x) {
  const a = -.75;
  if (x <= 1) return ((a + 2) * x - (a + 3)) * x * x + 1;
  return ((a * x - 5 * a) * x + 8 * a) * x - 4 * a;
}

const _blurRadius = 12;
final _blurWeights = [
  for (var i = -_blurRadius; i <= _blurRadius; i++) math.exp(-i * i / 32),
];
final _blurWeightSum = _blurWeights.reduce((a, b) => a + b);

void _sharpen(Uint8List bgr, int width, int height) {
  final gray = Uint8List(width * height);
  for (var i = 0; i < gray.length; i++) {
    final offset = i * _channels;
    gray[i] =
        (bgr[offset] * .114 + bgr[offset + 1] * .587 + bgr[offset + 2] * .299)
            .round();
  }
  final horizontal = Float64List(gray.length);
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var value = 0.0;
      for (var i = -_blurRadius; i <= _blurRadius; i++) {
        value +=
            gray[y * width + _reflect(x + i, width)] *
            _blurWeights[i + _blurRadius];
      }
      horizontal[y * width + x] = value / _blurWeightSum;
    }
  }
  for (var y = 0; y < height; y++) {
    for (var x = 0; x < width; x++) {
      var value = 0.0;
      for (var i = -_blurRadius; i <= _blurRadius; i++) {
        value +=
            horizontal[_reflect(y + i, height) * width + x] *
            _blurWeights[i + _blurRadius];
      }
      final index = y * width + x;
      final blurred = (value / _blurWeightSum).round();
      final enhanced = (gray[index] * 1.8 - blurred * .8).round().clamp(0, 255);
      bgr.fillRange(index * _channels, (index + 1) * _channels, enhanced);
    }
  }
}

int _reflect(int index, int size) => index < 0
    ? -index
    : index >= size
    ? 2 * size - index - 2
    : index;
