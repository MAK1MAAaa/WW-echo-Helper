import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/domain/scoring.dart';

const _criticalStats = [
  StatValue('暴击', 8.1),
  StatValue('暴击伤害', 16.2),
  StatValue('攻击%', 9.4),
  StatValue('攻击', 40),
  StatValue('共鸣技能伤害加成', 9.4),
];

Echo _echo(int cost, String stat, List<StatValue> sub) {
  final main = getMainStats(cost, stat);
  return Echo(
    id: '$cost-$stat',
    name: stat,
    cost: cost,
    primary: stat,
    mainValue: main.first.value,
    secondaryValue: main.last.value,
    sub: sub,
  );
}

void main() {
  late EchoCatalog catalog;
  late Character sanhua;
  late ScoringPreset preset;

  setUpAll(() async {
    final text = await File('data/loping151_builtin_weights.json')
        .readAsString();
    catalog = EchoCatalog.fromJson(jsonDecode(text));
    sanhua = catalog.characters.firstWhere((character) => character.id == 1102);
    preset = sanhua.presets.first;
  });

  test('单件评分复算散华 4C 样例，使用固定值与百分点', () {
    final echo = _echo(4, '暴击', _criticalStats);
    final result = scoreSavedEcho(preset, echo, sanhua.attr);
    expect(result.score, 40.67);
    expect(result.grade, 'SS');
    expect(result.mainRaw, 14.75);
    expect(result.raw, closeTo(66.143, 1e-10));

    final untuned = scoreSavedEcho(preset, _echo(4, '暴击', []), sanhua.attr);
    expect(untuned.score, 9.06);
    expect(untuned.grade, 'C');
  });

  test('五件装配使用各件显示分相加，空槽计零', () {
    const idealSub = [
      StatValue('暴击', 10.5),
      StatValue('暴击伤害', 21),
      StatValue('攻击%', 11.6),
      StatValue('攻击', 60),
      StatValue('共鸣解放伤害加成', 11.6),
    ];
    final critical = _echo(4, '暴击', _criticalStats);
    final ideal3 = _echo(3, '冷凝伤害加成', idealSub);
    final ideal1 = _echo(1, '攻击%', idealSub);
    final full = scoreLoadout(preset, [
      critical,
      ideal3,
      ideal3,
      ideal1,
      ideal1,
    ], sanhua.attr);
    expect(full.entries.map((entry) => entry?.score), [40.67, 50, 50, 50, 50]);
    expect(full.score, 240.67);
    expect(full.grade, 'SSS');

    final partial = scoreLoadout(preset, [null, critical], sanhua.attr);
    expect(partial.entries.first, isNull);
    expect(partial.score, 40.67);
    expect(partial.grade, 'C');
  });

  test('元素伤害仅在匹配时套用角色的属性伤害权重', () {
    final main = getMainStats(3, '冷凝伤害加成', 20, 50);
    expect(getMainMax(3, '冷凝伤害加成'), 30);
    expect(scoreEcho(preset, cost: 3, main: main, attr: '冷凝').mainRaw, 6.75);
    expect(scoreEcho(preset, cost: 3, main: main, attr: '热熔').mainRaw, 1.25);
    expect(() => getMainStats(1, '冷凝伤害加成'), throwsRangeError);
  });

  test('保留公开预设精度与网页分数舍入边界', () {
    final feixue = catalog.characters.firstWhere(
      (character) => character.id == 1108,
    );
    expect(feixue.presets.first.mainProps[1]?['攻击%'], 0.528947);
    expect(displayScore(49.95, 50), 49.95);
    expect(displayScore(49.96, 50), 50);
    expect(displayScore(83, 50), 50);
  });
}
