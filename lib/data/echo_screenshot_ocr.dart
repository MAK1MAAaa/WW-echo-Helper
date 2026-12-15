import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import '../domain/echo_screenshot.dart';
import '../domain/echo_text.dart';
import 'echo_encyclopedia.dart';
import 'echo_ocr_session_native.dart'
    if (dart.library.js_interop) 'echo_ocr_session_web.dart';
import 'echo_screenshot_layout.dart';

part 'echo_screenshot_pixels.dart';

const _modelAsset = 'assets/ocr/ppocrv5-mobile-rec-ctc.onnx';
const _dictionaryAsset = 'assets/ocr/ppocrv5-dictionary.txt';
const _emptyText = (text: '', score: 0.0);
const _subCenters = [215, 238, 261, 285, 308];
const _sonataHeaderCenters = [450, 471, 491, 512, 532];

const _name = (left: 996, top: 96, right: 1182, bottom: 123);
const _level = (left: 1178, top: 98, right: 1215, bottom: 121);
const _cost = (left: 1001, top: 122, right: 1072, bottom: 146);
const _primary = (left: 1026, top: 156, right: 1154, bottom: 178);

/// Recognizes the selected Echo from the visible equipment detail panel.
Future<EchoScreenshotDraft> recognizeEchoScreenshot(
  Uint8List image,
  EchoEncyclopedia encyclopedia,
) async {
  final pixels = await normalizeEchoScreenshot(image);
  final recognizer = await _loadRecognizer();
  final crops = <_Crop>[
    _name,
    _level,
    _cost,
    _primary,
    for (final y in _subCenters) ...[
      (left: 1026, top: y - 10, right: 1155, bottom: y + 10),
      (left: 1171, top: y - 10, right: 1235, bottom: y + 10),
    ],
    for (final y in _sonataHeaderCenters)
      (left: 998, top: y - 10, right: 1069, bottom: y + 10),
  ];
  final result = await recognizer.read(pixels, [
    for (final crop in crops) (crop: crop, enhance: false),
  ]);
  const nameIndex = 0;
  const primaryIndex = 3;
  const subStart = 4;
  final sonataStart = subStart + 2 * _subCenters.length;

  // Skill text pushes the sonata section down. Read a set only below its
  // confirmed header; the inventory filter does not identify the selected Echo.
  final headers = [
    for (final (index, y) in _sonataHeaderCenters.indexed)
      if (result[sonataStart + index].text == '合鸣效果' &&
          result[sonataStart + index].score >= .80)
        y,
  ];
  final setIndex = result.length;
  final retries = <int, _LineRequest>{};
  if (result[nameIndex].text.isNotEmpty &&
      matchingEchoSpecies(encyclopedia, result[nameIndex]).isEmpty) {
    retries[nameIndex] = (
      crop: (left: 999, top: 96, right: 1184, bottom: 125),
      enhance: true,
    );
  }
  if (parseEchoPrimary(result[primaryIndex], null) == null) {
    retries[primaryIndex] = (
      crop: _adjustLabel(_primary, tight: false),
      enhance: true,
    );
  }
  for (var index = subStart; index < sonataStart; index++) {
    final raw = result[index];
    final value = index.isOdd;
    final cleaned = _stripColumnNoise(raw.text, value: value);
    if (!value &&
        parseEchoSubstat(raw, result[index + 1]).stat == null &&
        result[index + 1].text.isNotEmpty) {
      // 长词条紧贴字形采样，短词条则保留边缘、增强对比度。
      final tight = cleaned.length > 4;
      retries[index] = (
        crop: _adjustLabel(crops[index], tight: tight),
        enhance: !tight,
      );
    } else if (raw.text.isNotEmpty &&
        (raw.text != cleaned ||
            raw.score < (value ? .85 : .75) ||
            (value && _dottedInteger.hasMatch(raw.text)))) {
      final crop = value && !raw.text.startsWith('.')
          ? crops[index]
          : _adjustLabel(crops[index], tight: false);
      retries[index] = (crop: crop, enhance: true);
    }
  }

  EchoOcrText? set;
  EchoOcrText? setVerification;
  if (headers.length == 1) {
    retries[setIndex] = (
      crop: (
        left: 1019,
        top: headers.single + 13,
        right: 1115,
        bottom: headers.single + 32,
      ),
      enhance: false,
    );
  }
  if (retries.isNotEmpty) {
    final enhanced = await recognizer.read(pixels, retries.values.toList());
    final fallback = <int, _LineRequest>{};
    // 从右往左处理，词条名称只能使用同一行复核过的数字。
    for (final (position, index) in retries.keys.indexed.toList().reversed) {
      final next = enhanced[position];
      if (index == setIndex) {
        set = next;
        if (recognizedSonata(encyclopedia, next) == null) {
          final crop = retries[index]!.crop;
          // 四字套装右侧紧邻图标。短名称复读时单独裁出文字区域。
          final short =
              RegExp(r'[\u4e00-\u9fff]').allMatches(next.text).length == 4;
          fallback[index] = (
            crop: (
              left: crop.left + 2,
              top: short ? crop.top : crop.top + 1,
              right: short ? 1084 : crop.right - 1,
              bottom: short ? crop.bottom : crop.bottom - 1,
            ),
            enhance: false,
          );
        }
      } else if (index == nameIndex) {
        if (next.score >= .80 &&
            matchingEchoSpecies(encyclopedia, next).isNotEmpty) {
          result[index] = next;
        } else {
          fallback[index] = (
            crop: (left: 1001, top: 100, right: 1183, bottom: 121),
            enhance: false,
          );
        }
      } else if (index == primaryIndex) {
        if (next.score >= .80) result[index] = next;
      } else {
        final paired = index.isEven ? result[index + 1] : null;
        final raw = result[index];
        final verified = verifiedEchoReading(raw, next, pairedValue: paired);
        if (paired != null &&
            paired.text.isNotEmpty &&
            parseEchoSubstat(verified, paired).stat == null &&
            retries[index]!.enhance &&
            parseEchoSubstat(raw, paired).stat == null &&
            parseEchoSubstat(next, paired).stat == null) {
          // 只对同一行数值能验证的短词条收窄裁切，避免将长词条截成短词条。
          final crop = _adjustLabel(crops[index], tight: true);
          final cleaned = _stripColumnNoise(raw.text, value: false);
          final short =
              cleaned.length <= 3 &&
              parseEchoSubstat((text: cleaned, score: 1), paired).value != null;
          fallback[index] = (
            crop: short
                ? (
                    left: crop.left,
                    top: crop.top,
                    right: 1095,
                    bottom: crop.bottom,
                  )
                : crop,
            enhance: false,
          );
        } else {
          result[index] = verified;
        }
      }
    }
    if (fallback.isNotEmpty) {
      final tight = await recognizer.read(pixels, fallback.values.toList());
      for (final (position, index) in fallback.keys.indexed) {
        final next = tight[position];
        if (index == setIndex) {
          if (next.score >= .85 &&
              recognizedSonata(encyclopedia, next) != null) {
            set = next;
          } else {
            setVerification = next;
          }
        } else if (index == nameIndex) {
          if (next.score >= .85 &&
              matchingEchoSpecies(encyclopedia, next).isNotEmpty) {
            result[index] = next;
          }
        } else {
          result[index] = verifiedEchoReading(
            result[index],
            next,
            pairedValue: result[index + 1],
          );
        }
      }
    }
  }

  return parseEchoScreenshot(
    encyclopedia,
    name: result[nameIndex],
    level: result[1],
    cost: result[2],
    primary: result[primaryIndex],
    subs: [
      for (var index = subStart; index < sonataStart; index += 2)
        (label: result[index], value: result[index + 1]),
    ],
    set: set,
    setVerification: setVerification,
  );
}

_Crop _adjustLabel(_Crop crop, {required bool tight}) => (
  left: crop.left - 1,
  top: crop.top + (tight ? 2 : -2),
  right: crop.right - (tight ? 2 : 0),
  bottom: crop.bottom + (tight ? -2 : 2),
);

/// Only recover an unreadable label if its second pass and the value on that
/// same row form a legal roll. A number always needs two agreeing readings.
@visibleForTesting
EchoOcrText verifiedEchoReading(
  EchoOcrText raw,
  EchoOcrText next, {
  EchoOcrText? pairedValue,
}) {
  final value = pairedValue == null;
  final cleaned = _stripColumnNoise(raw.text, value: value);
  if (value &&
      raw.score >= .80 &&
      next.score >= .95 &&
      _dottedInteger.hasMatch(raw.text) &&
      raw.text == '.${next.text}') {
    return next;
  }
  if (cleaned.isNotEmpty &&
      cleaned == _stripColumnNoise(next.text, value: value) &&
      next.score >= (value ? .75 : .70)) {
    return (
      text: cleaned,
      score: math.max(value ? .0 : .75, math.max(raw.score, next.score)),
    );
  }
  if (pairedValue != null &&
      next.score >= .80 &&
      parseEchoSubstat((text: cleaned, score: 1), pairedValue).stat == null &&
      parseEchoSubstat(next, pairedValue).value != null) {
    return next;
  }
  return _emptyText;
}

final _dottedInteger = RegExp(r'^\.\d{2,3}$');
final _labelNoise = RegExp(r"""^[.,，·。+\[\]”“’‘'"-]+|[.,，·。+\[\]”“’‘'"-]+$""");
final _valueNoise = RegExp(r"""^['"”“\[\]]+|['"”“\[\]]+$""");

String _stripColumnNoise(String text, {required bool value}) {
  if (!value) return text.replaceAll(_labelNoise, '');
  final stripped = text.replaceAll(_valueNoise, '');
  return stripped.endsWith('-')
      ? stripped.substring(0, stripped.length - 1)
      : stripped;
}

Future<ui.Image> _decodeScreenshot(
  Uint8List bytes, {
  ui.TargetImageSizeCallback? getTargetSize,
}) async {
  ui.Codec? codec;
  try {
    codec = getTargetSize == null
        ? await ui.instantiateImageCodec(bytes)
        : await ui.instantiateImageCodecWithSize(
            await ui.ImmutableBuffer.fromUint8List(bytes),
            getTargetSize: getTargetSize,
          );
    return (await codec.getNextFrame()).image;
  } catch (_) {
    throw const FormatException('无法读取图片，请选择 PNG 或 JPEG 截图。');
  } finally {
    codec?.dispose();
  }
}

/// Maps an encoded screenshot to the fixed row crops used by the recognizer.
@visibleForTesting
Future<Uint8List> normalizeEchoScreenshot(Uint8List bytes) async {
  var reduced = false;
  ui.TargetImageSize target(int width, int height) {
    if (height < 2 * _screenHeight && width <= 4096) {
      return const ui.TargetImageSize();
    }
    // 超宽图仍为右侧词条保留一份完整模板的高度。
    final scale = math.min(4096 / width, _screenHeight / height);
    reduced = true;
    return ui.TargetImageSize(
      width: math.max(1, (width * scale).round()),
      height: math.max(1, (height * scale).round()),
    );
  }

  // Web 上查询目标尺寸会先解出完整首帧，保留单次解码。
  var image = await _decodeScreenshot(
    bytes,
    getTargetSize: kIsWeb ? null : target,
  );
  try {
    final factor = math.min(
      1.0,
      math.min(2048 / image.width, _screenHeight / image.height),
    );
    final width = math.max(1, (image.width * factor).round());
    final height = math.max(1, (image.height * factor).round());
    final bounds = ui.Rect.fromLTWH(
      0,
      0,
      image.width.toDouble(),
      image.height.toDouble(),
    );
    final preview = await _renderScreenshot(image, bounds, width, height);
    final layout = locateEchoScreenshot(preview, width, height);
    if (width == _screenWidth &&
        height == _screenHeight &&
        layout ==
            const ui.Rect.fromLTWH(
              0,
              0,
              _screenWidth * 1.0,
              _screenHeight * 1.0,
            )) {
      return preview;
    }
    // 黑边或缩放的游戏窗口可能使面板低于模板分辨率，此时从原图取样。
    if (reduced && layout.height * image.height / height < _screenHeight - 1) {
      final original = await _decodeScreenshot(bytes);
      image.dispose();
      image = original;
    }
    final source = ui.Rect.fromLTWH(
      layout.left * image.width / width,
      layout.top * image.height / height,
      layout.width * image.width / width,
      layout.height * image.height / height,
    );
    return await _renderScreenshot(image, source, _screenWidth, _screenHeight);
  } finally {
    image.dispose();
  }
}

Future<Uint8List> _renderScreenshot(
  ui.Image image,
  ui.Rect source,
  int width,
  int height,
) async {
  ui.Image? resized;
  try {
    if (source.left != 0 ||
        source.top != 0 ||
        image.width != width ||
        image.height != height ||
        source.width != width ||
        source.height != height) {
      // A cropped screenshot can cover only part of the template. Map the
      // supplied pixels to that part and leave all unseen fields transparent.
      final recorder = ui.PictureRecorder();
      final canvas = ui.Canvas(recorder);
      canvas.scale(width / source.width, height / source.height);
      canvas.translate(-source.left, -source.top);
      canvas.drawImage(
        image,
        ui.Offset.zero,
        ui.Paint()..filterQuality = ui.FilterQuality.medium,
      );
      final picture = recorder.endRecording();
      try {
        resized = await picture.toImage(width, height);
      } finally {
        picture.dispose();
      }
    }
    final rgba = await (resized ?? image).toByteData(
      format: ui.ImageByteFormat.rawRgba,
    );
    if (rgba == null) throw const FormatException('无法读取截图像素。');
    return rgba.buffer.asUint8List(rgba.offsetInBytes, rgba.lengthInBytes);
  } finally {
    resized?.dispose();
  }
}

Future<_Recognizer>? _recognizer;

Future<_Recognizer> _loadRecognizer() async {
  final pending = _recognizer ??= _Recognizer.load();
  try {
    return await pending;
  } catch (_) {
    if (identical(_recognizer, pending)) _recognizer = null;
    rethrow;
  }
}

class _Recognizer {
  const _Recognizer(this.session, this.dictionary);

  final OrtSession session;
  final List<String> dictionary;

  static Future<_Recognizer> load() async {
    final dictionary = [
      '', // CTC blank
      ...const LineSplitter().convert(
        await rootBundle.loadString(_dictionaryAsset),
      ),
      ' ', // The upstream decoder appends an ASCII space class.
    ];
    if (dictionary.length != 18385) {
      throw const FormatException('截图识别模型字典与权重不匹配。');
    }
    final session = await createEchoOcrSession(_modelAsset);
    return _Recognizer(session, dictionary);
  }

  Future<List<EchoOcrText>> read(
    Uint8List pixels,
    List<_LineRequest> lines,
  ) async {
    final tensors = await compute(_prepareLines, (
      pixels: pixels,
      lines: lines,
    ));
    final result = List<EchoOcrText>.filled(tensors.length, _emptyText);
    final byWidth = <int, List<({int index, _LineTensor tensor})>>{};
    for (final (index, tensor) in tensors.indexed) {
      if (tensor != null) {
        (byWidth[tensor.width] ??= []).add((index: index, tensor: tensor));
      }
    }
    // Small batches preserve each line's padded dimensions and yield between
    // model calls on platforms with a synchronous native inference handler.
    const batchSize = 4;
    for (final entry in byWidth.entries) {
      final rows = entry.value;
      for (var start = 0; start < rows.length; start += batchSize) {
        final batch = rows.sublist(
          start,
          math.min(start + batchSize, rows.length),
        );
        final predictions = await predictEchoBatch(
          session: session,
          dictionary: dictionary,
          width: entry.key,
          rows: [for (final row in batch) row.tensor.data],
        );
        for (final (index, row) in batch.indexed) {
          result[row.index] = predictions[index];
        }
        await Future<void>.delayed(Duration.zero);
      }
    }
    return result;
  }
}

@visibleForTesting
Future<List<EchoOcrText>> predictEchoBatch({
  required OrtSession session,
  required List<String> dictionary,
  required int width,
  required List<Float32List> rows,
}) async {
  final lineSize = _channels * _inputHeight * width;
  final input = Float32List(lineSize * rows.length);
  for (final (index, row) in rows.indexed) {
    input.setAll(index * lineSize, row);
  }
  for (var attempt = 0; attempt < 2; attempt++) {
    final value = await OrtValue.fromList(input, [
      rows.length,
      _channels,
      _inputHeight,
      width,
    ]);
    final tensors = {value.id: value};
    try {
      final outputs = await session.run({'x': value});
      for (final output in outputs.values) {
        tensors[output.id] = output;
      }
      // Web 插件通过句柄读取张量。同一个编号对应多个输出时需重新推理，
      // 否则字符编号可能读成置信度。重试时输入张量也要重新创建。
      if (tensors.length != outputs.length + 1) continue;
      final tokens = outputs['ctc_indices'];
      final confidence = outputs['ctc_scores'];
      if (tokens == null ||
          confidence == null ||
          tokens.shape.length != 2 ||
          tokens.shape.first != rows.length ||
          tokens.shape.last <= 0 ||
          !listEquals(tokens.shape, confidence.shape)) {
        throw const FormatException('截图识别模型输出格式无效。');
      }
      final steps = tokens.shape[1];
      final indices = await tokens.asFlattenedList();
      final scores = await confidence.asFlattenedList();
      if (indices.length != rows.length * steps ||
          scores.length != indices.length) {
        throw const FormatException('截图识别模型输出长度无效。');
      }
      return [
        for (var index = 0; index < rows.length; index++)
          _decodeLine(dictionary, indices, scores, index * steps, steps),
      ];
    } finally {
      await Future.wait(tensors.values.map((tensor) => tensor.dispose()));
    }
  }
  throw const FormatException('截图识别模型输出冲突，请重试。');
}

EchoOcrText _decodeLine(
  List<String> dictionary,
  List<Object?> indices,
  List<Object?> scores,
  int offset,
  int steps,
) {
  final text = StringBuffer();
  var previous = 0;
  var total = 0.0;
  var count = 0;
  final end = offset + steps;
  for (var index = offset; index < end; index++) {
    final token = indices[index];
    final confidence = scores[index];
    if (token is! int ||
        token < 0 ||
        token >= dictionary.length ||
        confidence is! num ||
        !confidence.isFinite ||
        confidence < 0 ||
        confidence > 1) {
      return _emptyText;
    }
    if (token != 0 && token != previous) {
      text.write(dictionary[token]);
      total += confidence;
      count++;
    }
    previous = token;
  }

  return count == 0
      ? _emptyText
      : (text: compactEchoText(text.toString()), score: total / count);
}
