@TestOn('vm')
library;

import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_onnxruntime/flutter_onnxruntime.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/data/echo_screenshot_ocr.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('flutter_onnxruntime');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final session = OrtSession.fromMap({'sessionId': 'test'});
  late List<String> released;
  late int runs;
  late int collisions;
  late List<Object> indices;
  late List<Object> scores;

  setUp(() {
    released = [];
    runs = 0;
    collisions = 0;
    indices = [1, 1, 0, 1, 0, 2];
    scores = [.9, .9, .99, .9, .99, .8];
    messenger.setMockMethodCallHandler(channel, (call) async {
      final args = call.arguments as Map;
      switch (call.method) {
        case 'createOrtValue':
          return {
            'valueId': 'input$runs',
            'dataType': 'float32',
            'shape': args['shape'],
          };
        case 'runInference':
          runs++;
          return {
            'ctc_indices': [
              runs <= collisions ? 'score$runs' : 'index$runs',
              'int32',
              [2, 3],
            ],
            'ctc_scores': [
              'score$runs',
              'float32',
              [2, 3],
            ],
          };
        case 'getOrtValueData':
          return {'data': args['valueId'] == 'index$runs' ? indices : scores};
        case 'releaseOrtValue':
          released.add(args['valueId'] as String);
          return null;
        default:
          throw StateError(call.method);
      }
    });
  });
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  Future<List<({String text, double score})>> predict() => predictEchoBatch(
    session: session,
    dictionary: const ['', '攻', '击'],
    width: 32,
    rows: [Float32List(3 * 48 * 32), Float32List(3 * 48 * 32)],
  );

  test('字符和置信度共用句柄时只重试一次，每个句柄释放一次', () async {
    collisions = 1;
    final result = await predict();
    expect(result.map((line) => line.text), ['攻', '攻击']);
    expect(result.last.score, closeTo(.85, 1e-6));
    expect(runs, 2);
    expect(
      released,
      unorderedEquals(['input0', 'score1', 'input1', 'index2', 'score2']),
    );
  });

  test('重复冲突时终止批次，不无限重试', () async {
    collisions = 2;
    await expectLater(predict(), throwsFormatException);
    expect(runs, 2);
    expect(released, unorderedEquals(['input0', 'score1', 'input1', 'score2']));
  });

  test('单行无效编号或置信度只影响该行，不吞掉同批其他词条', () async {
    for (final invalid in [-1, 3, .89]) {
      indices[1] = invalid;
      final result = await predict();
      expect(result.first, (text: '', score: 0.0));
      expect(result.last.text, '攻击');
    }
    indices[1] = 1;
    scores[3] = double.nan;
    final result = await predict();
    expect(result.first.text, '攻');
    expect(result.last, (text: '', score: 0.0));
  });

  test('输出长度与声明形状不一致时仍释放整个批次', () async {
    scores.removeLast();
    await expectLater(predict(), throwsFormatException);
    expect(runs, 1);
    expect(released, unorderedEquals(['input0', 'index1', 'score1']));
  });
}
