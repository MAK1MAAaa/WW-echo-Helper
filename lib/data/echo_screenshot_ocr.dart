import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';

import '../domain/echo_screenshot.dart';
import 'echo_encyclopedia.dart';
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
  final result = await recognizer.read(pixels, crops);
  const subStart = 4;
  final sonataStart = subStart + 2 * _subCenters.length;

  final retries = <int>[];
  for (var index = subStart; index < sonataStart; index++) {
    final raw = result[index];
    final value = index.isOdd;
    if (raw.text.isNotEmpty &&
        (raw.text != _stripColumnNoise(raw.text, value: value) ||
            raw.score < (value ? .85 : .75))) {
      retries.add(index);
    }
  }

  if (retries.isNotEmpty) {
    final enhanced = await recognizer.read(pixels, [
      for (final index in retries) crops[index],
    ], enhance: true);
    for (final (position, index) in retries.indexed) {
      final raw = result[index];
      final next = enhanced[position];
      final value = index.isOdd;
      final cleaned = _stripColumnNoise(raw.text, value: value);
      if (cleaned.isNotEmpty &&
          cleaned == _stripColumnNoise(next.text, value: value) &&
          next.score >= (value ? .75 : .70)) {
        result[index] = (
          text: cleaned,
          score: math.max(value ? .0 : .75, math.max(raw.score, next.score)),
        );
      } else {
        result[index] = _emptyText;
      }
    }
  }

  // Skill text pushes the sonata section down. Read a set only below its
  // confirmed header; the inventory filter does not identify the selected Echo.
  final headers = [
    for (final (index, y) in _sonataHeaderCenters.indexed)
      if (result[sonataStart + index].text == '合鸣效果' &&
          result[sonataStart + index].score >= .80)
        y,
  ];
  final set = headers.length == 1
      ? (await recognizer.read(pixels, [
          (
            left: 1019,
            top: headers.single + 13,
            right: 1115,
            bottom: headers.single + 32,
          ),
        ])).single
      : null;

  return parseEchoScreenshot(
    encyclopedia,
    name: result[0],
    level: result[1],
    cost: result[2],
    primary: result[3],
    subs: [
      for (var index = subStart; index < sonataStart; index += 2)
        (label: result[index], value: result[index + 1]),
    ],
    set: set,
  );
}

final _labelNoise = RegExp(r"""^[.,，·。+\[\]”“’‘'"-]+|[.,，·。+\[\]”“’‘'"-]+$""");
final _valueNoise = RegExp(r"""^['"”“\[\]]+|['"”“\[\]]+$""");

String _stripColumnNoise(String text, {required bool value}) {
  if (!value) return text.replaceAll(_labelNoise, '');
  final stripped = text.replaceAll(_valueNoise, '');
  return stripped.endsWith('-')
      ? stripped.substring(0, stripped.length - 1)
      : stripped;
}

/// Maps an encoded screenshot to the fixed row crops used by the recognizer.
@visibleForTesting
Future<Uint8List> normalizeEchoScreenshot(Uint8List bytes) async {
  final ui.Codec codec;
  try {
    // Encoded ImageDescriptor dimensions are unavailable on Flutter Web.
    codec = await ui.instantiateImageCodec(bytes);
  } catch (_) {
    throw const FormatException('无法读取图片，请选择 PNG 或 JPEG 截图。');
  }
  final ui.Image image;
  try {
    image = (await codec.getNextFrame()).image;
  } catch (_) {
    throw const FormatException('无法读取图片，请选择 PNG 或 JPEG 截图。');
  } finally {
    codec.dispose();
  }
  try {
    // Search a bounded preview, then sample the original only once for OCR.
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
    final runtime = OnnxRuntime();
    final options = OrtSessionOptions(
      intraOpNumThreads: 2,
      interOpNumThreads: 1,
    );
    final session = kIsWeb
        ? await runtime.createSession('assets/$_modelAsset')
        : await runtime.createSessionFromAsset(_modelAsset, options: options);
    return _Recognizer(session, dictionary);
  }

  Future<List<EchoOcrText>> read(
    Uint8List pixels,
    List<_Crop> crops, {
    bool enhance = false,
  }) async {
    final tensors = await compute(_prepareLines, (
      pixels: pixels,
      lines: [for (final crop in crops) (crop: crop, enhance: enhance)],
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
        final predictions = await _predict(entry.key, [
          for (final row in batch) row.tensor.data,
        ]);
        for (final (index, row) in batch.indexed) {
          result[row.index] = predictions[index];
        }
        await Future<void>.delayed(Duration.zero);
      }
    }
    return result;
  }

  Future<List<EchoOcrText>> _predict(int width, List<Float32List> rows) async {
    final lineSize = _channels * _inputHeight * width;
    final input = Float32List(lineSize * rows.length);
    for (final (index, row) in rows.indexed) {
      input.setAll(index * lineSize, row);
    }
    final value = await OrtValue.fromList(input, [
      rows.length,
      _channels,
      _inputHeight,
      width,
    ]);
    Map<String, OrtValue> outputs = const {};
    try {
      outputs = await session.run({'x': value});
      final tokens = outputs['ctc_indices'];
      final confidence = outputs['ctc_scores'];
      if (tokens == null ||
          confidence == null ||
          tokens.shape.length != 2 ||
          tokens.shape.first != rows.length ||
          !listEquals(tokens.shape, confidence.shape)) {
        throw const FormatException('截图识别模型输出格式无效。');
      }
      final steps = tokens.shape[1];
      final indices = await tokens.asFlattenedList();
      final scores = await confidence.asFlattenedList();
      return [
        for (var index = 0; index < rows.length; index++)
          _decodeLine(indices, scores, index * steps, steps),
      ];
    } finally {
      for (final output in outputs.values) {
        await output.dispose();
      }
      await value.dispose();
    }
  }

  EchoOcrText _decodeLine(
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
      final token = indices[index] as int;
      if (token != 0 && token != previous) {
        text.write(dictionary[token]);
        total += (scores[index] as num).toDouble();
        count++;
      }
      previous = token;
    }

    return count == 0
        ? _emptyText
        : (text: _compactText(text.toString()), score: total / count);
  }
}

String _compactText(String text) => String.fromCharCodes([
  for (final code in text.runes)
    if (code != 0x3000) code >= 0xff01 && code <= 0xff5e ? code - 0xfee0 : code,
]).replaceAll(RegExp(r'\s+'), '');
