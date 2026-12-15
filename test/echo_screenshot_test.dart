import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/data/echo_encyclopedia.dart';
import 'package:ww_echo_helper/data/echo_screenshot_ocr.dart';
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

  test('压缩截图中固定前缀的同形字仅在与图鉴完整匹配时纠正', () {
    EchoScreenshotDraft read(String name, String main) => parseEchoScreenshot(
      encyclopedia,
      name: _text(name),
      cost: _text('4'),
      level: _text('25'),
      primary: _text(main),
      subs: [],
    );
    final result = read('共呜回晌·呜式·虚造神型', '暴击率 22.0%');
    expect(result.name, '共鸣回响·鸣式·虚造神型');
    expect(result.primary, '暴击');
    expect(read('共鸣回响-鸣式-虚造神型', '暴击').catalogId, result.catalogId);
    expect(read('共鸣回响—鸣式-虚造神型+25', '暴击').name, result.name);
    expect(read('共鸣回响-鸣式-未知神型', '暴击').name, isNull);
    expect(read('共呜回响·芙露德莉斯', '暴击').catalogId, '6000106');
    expect(read('共鸣回晌·梦魔亚当·重锤', '暴击').catalogId, '6000201');
    expect(read('共呜回晌·梦魔亚当·未知', '暴击').name, isNull);
    expect(read('共呜回晌·呜式·未知神型', '攻击力 33.0％').name, isNull);
    expect(read('异相·梦魔·无冠者', '暴击').name, '异相·梦魇·无冠者');
    expect(read('异相·梦履·燎照之骑', '暴击').name, '异相·梦魇·燎照之骑');
    expect(read('异相·万四牢·朽躯', '暴击').name, '异相·万囮牢·朽躯');
    expect(read('梦魔·未知声骸', '暴击').name, isNull);
    expect(read('', '攻击力 33.0％').primary, '攻击%');
    expect(read('', '生命值 33%').primary, '生命%');
    expect(read('', '防御力 41.8%').primary, '防御%');
  });

  test('合鸣同形字纠正须同时满足两次高置信读数、图鉴名称和可用套装', () {
    String? recover(
      String name,
      String first,
      String second, {
      double score = .96,
    }) {
      return parseEchoScreenshot(
        encyclopedia,
        name: _text(name),
        cost: _text('4'),
        level: _text('25'),
        primary: _text('暴击'),
        set: _text(first),
        setVerification: (text: second, score: score),
        subs: [],
      ).setId;
    }

    const echo = '共鸣回响·鸣式·利维亚坦';
    const wrong = '焚羽猪魔之影';
    expect(recover(echo, wrong, wrong), '22');
    expect(recover(echo, wrong, wrong, score: .6), isNull);
    expect(recover(echo, wrong, '焚羽猪魔之夜'), isNull);
    expect(recover(echo, wrong, '碎梦亡鬼之魔'), isNull);
    expect(recover('未知', wrong, wrong), isNull);
    expect(recover('无妄者', wrong, wrong), isNull);
    expect(recover('共呜回响·梦厦亚当·重锤', '碎梦亡鬼之院', '碎梦亡鬼之魔'), '32');
  });

  test('同一副词条先遇到模糊数值后遇到合法档位时保留完整行', () {
    final result = parseEchoScreenshot(
      encyclopedia,
      name: _text(''),
      cost: _text('3'),
      level: _text('25'),
      primary: _text('攻击力'),
      subs: [
        _row('暴击', '9.8%'),
        _row('攻击', '40'),
        _row('暴击率', '6.9%'),
        _row('攻击', '10.1%'),
        _row('暴击', '7.5%'),
      ],
    );
    expect(_pairs(result), [
      (null, null),
      ('攻击', 40.0),
      ('暴击', 6.9),
      ('攻击%', 10.1),
      (null, null),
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

  test('局部重读只采用同一行数值可验证的高置信度词条，不覆盖冲突或猜测数字', () {
    EchoOcrText retry(
      String first,
      String second,
      String value, {
      double score = .95,
    }) => verifiedEchoReading(
      _text(first),
      _text(second, score: score),
      pairedValue: _text(value),
    );
    expect(retry('共鸥解放伤害加成', '共鸣解放伤害加成', '8.6%').text, '共鸣解放伤害加成');
    expect(retry('最击', '暴击', '6.3%').text, '暴击');
    expect(retry('最击', '暴击', '6.3').text, isEmpty);
    expect(retry('最击', '暴击', '6.4%').text, isEmpty);
    expect(retry('最击', '暴击', '6.3%', score: .6).text, isEmpty);
    expect(retry('生命', '攻击', '7.1%').text, isEmpty);
    final consistent = verifiedEchoReading(
      _text('生命', score: .69),
      _text('生命.', score: .73),
      pairedValue: _text('320'),
    );
    expect(parseEchoSubstat(consistent, _text('320')).value, 320);
    expect(retry('暴击,', '暴击,', '8.1%', score: .73).text, '暴击');
    expect(verifiedEchoReading(_text('6.3%'), _text('6.9%')).text, isEmpty);
    expect(
      verifiedEchoReading(_text('6.3%'), _text('6.3%', score: .5)).text,
      isEmpty,
    );
    expect(verifiedEchoReading(_text('6.3%-'), _text('6.3%')).text, '6.3%');
    expect(verifiedEchoReading(_text('.60'), _text('60')).text, '60');
    expect(verifiedEchoReading(_text('.60'), _text('50')).text, isEmpty);
    expect(verifiedEchoReading(_text('-60'), _text('60')).text, isEmpty);
    expect(
      verifiedEchoReading(_text('.60'), _text('60', score: .8)).text,
      isEmpty,
    );
    expect(verifiedEchoReading(_text('.60%'), _text('60%')).text, isEmpty);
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
