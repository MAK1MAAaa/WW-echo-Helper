import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/data/echo_encyclopedia.dart';
import 'package:ww_echo_helper/domain/echo_screenshot.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late EchoEncyclopedia encyclopedia;

  setUpAll(() async {
    final json = await rootBundle.loadString('data/echo_catalog.json');
    encyclopedia = EchoEncyclopedia.fromJson(jsonDecode(json));
  });

  test('异相双极声骸识别名称、主词条类型、固定副词条及同本体套装', () {
    final result = parseEchoScreenshot(
      encyclopedia,
      name: _text('昇相 ・ 双极 ・ 渊陨重锋 +25'),
      cost: _text('ＣＯＳＴ　３'),
      level: _text(''),
      primary: _text('攻击 30.0%'),
      set: _text('长路启航之星'),
      subs: [
        _row('暴击 ·', '7.5％'),
        _row('攻击', '40'),
        _row('暴击伤害', '13.8%'),
        _row('共鸣解放伤害加成', '11.6%'),
        _row('生命。', '7.1%'),
      ],
    );

    expect(result.name, '异相·双极·渊陨重锋');
    expect(result.catalogId, '6010180');
    expect(result.cost, 3);
    expect(result.level, 25);
    expect(result.primary, '攻击%');
    expect(result.setId, '27');
    expect(_pairs(result), [
      ('暴击', 7.5),
      ('攻击', 40),
      ('暴击伤害', 13.8),
      ('共鸣解放伤害加成', 11.6),
      ('生命%', 7.1),
    ]);
  });

  test('图鉴名称可补足缺失 COST，名称和 COST 矛盾时保留待确认', () {
    final missingCost = parseEchoScreenshot(
      encyclopedia,
      name: _text('异相 格洛玛图'),
      cost: _text('COST'),
      level: _text('+25'),
      primary: _text('冷凝伤害加成'),
      subs: [],
    );

    expect(missingCost.name, '异相·格洛犸图');
    expect(missingCost.cost, 3);
    expect(missingCost.level, 25);
    expect(missingCost.primary, '冷凝伤害加成');
    expect(missingCost.setId, isNull);

    final costConflict = parseEchoScreenshot(
      encyclopedia,
      name: _text('冰盈舞者'),
      cost: _text('4'),
      level: _text('27'),
      primary: _text('攻击'),
      subs: [],
    );

    expect(costConflict.name, '冰盈舞者');
    expect(costConflict.cost, isNull);
    expect(costConflict.catalogId, isNull);
    expect(costConflict.level, isNull);
    expect(costConflict.primary, '攻击%');
  });

  test('单位缺失或超出档位时不推测副词条数值', () {
    final result = parseEchoScreenshot(
      encyclopedia,
      name: _text('看不清的名称'),
      cost: _text('COST1'),
      level: _text('+25'),
      primary: _text('冷凝伤害加成'),
      subs: [
        _row('防御', '12.8'),
        _row('暴击', '6.3'),
        _row('攻击', '40', score: .6),
        _row('共鸣效率', '10.9%'),
        _row('生命%', ''),
      ],
    );

    expect(result.name, isNull);
    expect(result.primary, isNull);
    expect(_pairs(result), [
      (null, null),
      ('暴击', null),
      (null, null),
      ('共鸣效率', null),
      ('生命%', null),
    ]);
  });

  test('每种副词条只预填一次，后续行保留原位置', () {
    final result = parseEchoScreenshot(
      encyclopedia,
      name: _text('', score: 0),
      cost: _text('4'),
      level: _text('+25'),
      primary: _text('暴击伤害', score: .6),
      subs: [_row('暴击', '6.3%'), _row('暴击', '6.9%'), _row('攻击', '40')],
    );

    expect(result.primary, isNull);
    expect(_pairs(result), [('暴击', 6.3), (null, null), ('攻击', 40)]);
  });

  test('单套装声骸可预填套装，但识别到冲突套装时留空', () {
    EchoScreenshotDraft read(String? set) => parseEchoScreenshot(
      encyclopedia,
      name: _text('異相·辛吉勒姆'),
      cost: _text('4'),
      level: _text('25'),
      primary: _text('暴击伤害'),
      set: set == null ? null : _text(set),
      subs: [],
    );

    expect(read(null).setId, '27');
    expect(read('雪落无声之愿').setId, isNull);
  });
}

EchoOcrText _text(String text, {double score = 1}) =>
    (text: text, score: score);

({EchoOcrText label, EchoOcrText value}) _row(
  String label,
  String value, {
  double score = 1,
}) => (label: _text(label), value: _text(value, score: score));

List<(String?, double?)> _pairs(EchoScreenshotDraft draft) =>
    draft.subs.map((row) => (row.stat, row.value)).toList();
