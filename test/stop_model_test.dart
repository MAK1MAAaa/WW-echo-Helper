import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/domain/echo_rolls.dart';
import 'package:ww_echo_helper/domain/scoring.dart';
import 'package:ww_echo_helper/domain/stop_model.dart';

const neutral = [
  StatValue('攻击', 30),
  StatValue('生命', 320),
  StatValue('防御', 40),
  StatValue('共鸣效率', 6.8),
];
const critWeights = {'暴击': 1.0};
final catalog = EchoCatalog.fromJson(
  jsonDecode(File('data/loping151_builtin_weights.json').readAsStringSync()),
);

StopResult analyzeCrit({
  double mainRaw = 0,
  double maxScore = 100,
  Map<String, double> weights = critWeights,
  List<StatValue> opened = const [],
  double target = 3,
  bool strictTarget = false,
  double experienceWeight = 1,
  double tunerWeight = 1200,
  double replacementCost = 0,
  int? enhancedStage,
}) => analyzeStop(
  StopInput(
    mainRaw: mainRaw,
    maxScore: maxScore,
    weights: weights,
    opened: opened,
    target: target,
    strictTarget: strictTarget,
    experienceWeight: experienceWeight,
    tunerWeight: tunerWeight,
    replacementCost: replacementCost,
    enhancedStage: enhancedStage,
  ),
);

void main() {
  test('止损和参考对比都拒绝不在对应档位内的副词条', () {
    for (final invalid in const [
      StatValue('暴击', 999),
      StatValue('暴击', 6.4),
      StatValue('攻击', 6.4),
    ]) {
      expect(() => analyzeCrit(opened: [invalid]), throwsRangeError);
      expect(
        () => compareCompletion(
          mainRaw: 0,
          maxScore: 100,
          weights: critWeights,
          opened: [invalid],
          benchmarkScores: [3],
        ),
        throwsRangeError,
      );
    }
  });

  test('指定一种副词条在五个无放回槽位出现的概率为 5/13', () {
    final result = analyzeCrit();
    expect(result.probability, closeTo(5 / 13, 1e-10));
    expect(result.action, 'continue');
    expect(result.reason, 'start-tuning');
    expect(result.nextExperience, 4400);
    expect(result.nextTuners, 10);
  });

  test('目标要求同时出现两种指定词条时按无放回概率计算', () {
    final result = analyzeCrit(
      maxScore: 20,
      weights: const {'暴击': 1, '暴击伤害': 0.5},
      target: 31,
    );
    expect(result.probability, closeTo(5 * 4 / (13 * 12), 1e-10));
  });

  test('最后一槽同时考虑剩余种类和所需的数值档位', () {
    final result = analyzeCrit(opened: neutral, target: 4);
    final critRolls = substatRolls['暴击']!;
    final highMass = critRolls
        .where((roll) => roll.value >= 8.1)
        .fold(0.0, (sum, roll) => sum + roll.probability);
    final critMass = critRolls.fold(0.0, (sum, roll) => sum + roll.probability);
    expect(result.probability, closeTo(highMass / critMass / 9, 1e-10));
    expect(result.bestPossibleScore, 5.25);
    expect(result.recoverExperience, 59325);
    expect(result.recoverTuners, 12);
  });

  test('最后两槽的达标概率与续开成本符合逐档穷举，含临界分和预强化', () {
    const weights = {'暴击': 1.0, '暴击伤害': .5, '攻击%': .4};
    final opened = neutral.take(3).toList();
    final remaining = substatRolls.keys
        .where((stat) => !opened.any((prop) => prop.stat == stat))
        .toList();
    const target = 4.05;
    for (final strict in [false, true]) {
      for (final enhanced in [3, 5]) {
        final result = analyzeCrit(
          weights: weights,
          opened: opened,
          enhancedStage: enhanced,
          target: target,
          strictTarget: strict,
        );
        final afterFourth = enhanced == 5 ? 142600 : 79100;
        final stopAtFour =
            result.restartCost! - afterFourth * .75 - 40 * .30 * 1200;
        final retryAtFive =
            result.restartCost! - 142600 * .75 - 50 * .30 * 1200;
        double probability = 0;
        double cost = afterFourth - experienceLevels[enhanced] + 12000.0;
        for (final fourth in remaining) {
          for (final roll in substatRolls[fourth]!) {
            final raw = roll.value * (weights[fourth] ?? 0);
            double conditional = 0;
            for (final fifth in remaining) {
              if (fifth == fourth) continue;
              for (final last in substatRolls[fifth]!) {
                final score = displayScore(
                  raw + last.value * (weights[fifth] ?? 0),
                  100,
                );
                if (strict ? score > target : score >= target) {
                  conditional += last.probability / (remaining.length - 1);
                }
              }
            }
            final chance = roll.probability / remaining.length;
            probability += chance * conditional;
            final continueAtFour =
                142600 - afterFourth + 12000 + (1 - conditional) * retryAtFive;
            cost +=
                chance *
                (stopAtFour < continueAtFour ? stopAtFour : continueAtFour);
          }
        }
        expect(result.probability, closeTo(probability, 1e-12));
        expect(result.continueCost, closeTo(cost, 1e-7));
      }
    }
  });

  test('重开成本随已开词条保持一致，权重改变后重新计算', () {
    final weights = {'暴击': 1.0};
    final fresh = analyzeCrit(weights: weights);
    final partial = analyzeCrit(weights: weights, opened: neutral);
    expect(partial.restartCost, fresh.restartCost);
    expect(fresh.probability, closeTo(5 / 13, 1e-10));
    expect(partial.probability, closeTo(1 / 9, 1e-10));

    weights['暴击'] = 0.8;
    final updated = analyzeCrit(weights: weights, opened: neutral);
    expect(updated.probability, lessThan(partial.probability));
    expect(updated.restartCost, greaterThan(partial.restartCost!));
  });

  test('同一条件下，偏重经验和偏重调谐器可得到不同建议', () {
    final experience = analyzeCrit(
      opened: neutral,
      experienceWeight: 1,
      tunerWeight: 0,
    );
    final tuners = analyzeCrit(
      opened: neutral,
      experienceWeight: 0,
      tunerWeight: 1,
    );
    expect(experience.probability, closeTo(1 / 9, 1e-10));
    expect(tuners.probability, closeTo(experience.probability, 1e-10));
    expect(experience.action, 'stop');
    expect(experience.stopCost, lessThan(experience.continueCost!));
    expect(tuners.action, 'continue');
    expect(tuners.continueCost, lessThan(tuners.stopCost!));
  });

  test('未开词条时只有零强化与新胚子共用续开成本，预强化按实际投入计算', () {
    const price = 3000.0;
    final fresh = analyzeCrit(replacementCost: price, target: 0);
    final enhanced = analyzeCrit(
      replacementCost: price,
      target: 0,
      enhancedStage: 5,
    );
    final again = analyzeCrit(replacementCost: price, target: 0);
    expect(fresh.continueCost, 142600 + 50 * 1200);
    expect(fresh.restartCost, fresh.continueCost! + price);
    expect(enhanced.restartCost, fresh.restartCost);
    expect(enhanced.continueCost, 50 * 1200);
    expect(again.continueCost, fresh.continueCost);
  });

  test('当前必定达标时，续开只需支付尚未投入的资源', () {
    const replacementCost = 8000.0;
    final result = analyzeCrit(
      mainRaw: 10,
      opened: neutral,
      replacementCost: replacementCost,
    );
    expect(result.probability, closeTo(1, 1e-10));
    expect(result.action, 'continue');
    expect(
      result.restartCost,
      closeTo(142600 + 50 * 1200 + replacementCost, 1e-10),
    );
    expect(result.continueCost, closeTo(63500 + 10 * 1200, 1e-10));
  });

  test('必达时极高的新胚子估价不影响剩余经验和调谐器成本', () {
    final fresh = analyzeCrit(target: 0, replacementCost: 1e30);
    final enhanced = analyzeCrit(
      opened: neutral,
      enhancedStage: 5,
      target: 0,
      replacementCost: 1e30,
    );
    expect(fresh.continueCost, 142600 + 50 * 1200);
    expect(enhanced.continueCost, 10 * 1200);
  });

  test('刚好达到显示分时，剩余非负词条不引入失败概率和重试成本', () {
    final result = analyzeCrit(
      mainRaw: 10,
      weights: const {'共鸣技能伤害加成': .5},
      opened: neutral.take(3).toList(),
      target: 5,
      replacementCost: 1e30,
    );
    expect(result.probability, 1);
    expect(result.continueCost, 142600 - 39600 + 20 * 1200);
    final strict = analyzeCrit(
      mainRaw: 10,
      weights: const {'共鸣技能伤害加成': .5},
      opened: neutral.take(3).toList(),
      target: 5,
      strictTarget: true,
    );
    expect(strict.probability, closeTo(2 / 10, 1e-12));
  });

  test('极高经验权重不吞掉已经满级声骸的剩余调谐器成本', () {
    final result = analyzeCrit(
      opened: neutral,
      enhancedStage: 5,
      target: 0,
      experienceWeight: 1e30,
    );
    expect(result.continueCost, 10 * 1200);
    expect(result.nextExperience, 0);
  });

  test('先强化到 +25 时保留实际经验回收并且只需补调谐器', () {
    final result = analyzeCrit(mainRaw: 10, opened: neutral, enhancedStage: 5);
    expect(result.action, 'continue');
    expect(result.nextExperience, 0);
    expect(result.nextTuners, 10);
    expect(result.recoverExperience, 106950);
    expect(result.recoverTuners, 12);
    expect(result.restartCost, closeTo(142600 + 50 * 1200, 1e-10));
    expect(result.continueCost, closeTo(10 * 1200, 1e-10));
    expect(
      () => analyzeCrit(opened: neutral, enhancedStage: 3),
      throwsA(
        isA<RangeError>().having(
          (error) => error.message,
          '错误信息',
          contains('强化阶段'),
        ),
      ),
    );
  });

  test('昂贵的新胚子可以把经验型止损切换为继续', () {
    expect(analyzeCrit(opened: neutral, tunerWeight: 0).action, 'stop');
    expect(
      analyzeCrit(
        opened: neutral,
        tunerWeight: 0,
        replacementCost: 200000,
      ).action,
      'continue',
    );
  });

  test('已出现的低档有效词条无法再次抽中以弥补缺口', () {
    final result = analyzeCrit(opened: const [StatValue('暴击', 6.3)], target: 4);
    expect(result.probability, 0);
    expect(result.action, 'stop');
    expect(result.reason, 'target-impossible');
  });

  test('已开完的声骸只有达标或止损两种结果', () {
    const opened = [...neutral, StatValue('暴击', 8.1)];
    final success = analyzeCrit(opened: opened, target: 4);
    expect(success.probability, 1);
    expect(success.action, 'complete');
    expect(success.nextExperience, 0);
    expect(success.nextTuners, 0);
    final failure = analyzeCrit(opened: opened, target: 5);
    expect(failure.probability, 0);
    expect(failure.action, 'stop');
  });

  test('尾槽概率和已满结果与当前评分使用相同的分值截断', () {
    final character = catalog.characters.firstWhere(
      (character) => character.name == '洛瑟菈',
    );
    final preset = character.presets.firstWhere(
      (preset) => preset.name == '洛瑟菈-声骸-羽落',
    );
    final main = getMainStats(3, '属性伤害加成');
    const sub = [
      StatValue('生命%', 10.9),
      StatValue('防御%', 13.8),
      StatValue('暴击', 8.7),
      StatValue('攻击%', 6.4),
      StatValue('攻击', 40),
    ];
    final score = scoreEcho(
      preset,
      cost: 3,
      main: main,
      sub: sub,
      attr: character.attr,
    );
    const target = 26.5;
    StopResult analyze(List<StatValue> opened) => analyzeStop(
      StopInput(
        mainRaw: score.mainRaw,
        maxScore: score.maxScore,
        weights: preset.effectiveSubProps,
        opened: opened,
        target: target,
      ),
    );
    expect(score.score, 26.49);
    final completed = analyze(sub);
    expect(completed.probability, 0);
    expect(completed.bestPossibleScore, score.score);

    final opened = sub.take(4).toList();
    final remaining = substatRolls.entries
        .where((entry) => !opened.any((prop) => prop.stat == entry.key))
        .toList();
    double exact = 0;
    for (final entry in remaining) {
      for (final tier in entry.value) {
        final echo = scoreEcho(
          preset,
          cost: 3,
          main: main,
          sub: [...opened, StatValue(entry.key, tier.value)],
          attr: character.attr,
        );
        if (echo.score >= target) exact += tier.probability / remaining.length;
      }
    }
    expect(analyze(opened).probability, closeTo(exact, 1e-10));
  });

  test('显示 49.95 分时尚未达到 50 分，下一显示档直接为 50 分', () {
    expect(
      analyzeCrit(
        mainRaw: 49.95,
        maxScore: 50,
        weights: const {},
        target: 50,
      ).probability,
      0,
    );
    final capped = analyzeCrit(
      mainRaw: 49.96,
      maxScore: 50,
      weights: const {},
      target: 50,
    );
    expect(capped.bestPossibleScore, 50);
    expect(capped.probability, 1);
  });

  test('比较两个基准时按选择顺序返回严格超分概率', () {
    final probabilities = compareCompletion(
      mainRaw: 0,
      maxScore: 100,
      weights: critWeights,
      opened: neutral,
      benchmarkScores: [4.05, 3.15],
    );
    for (final (index, minimum) in const [8.7, 6.9].indexed) {
      final tierProbability = substatRolls['暴击']!
          .where((roll) => roll.value >= minimum)
          .fold(0.0, (sum, roll) => sum + roll.probability);
      expect(probabilities[index], closeTo(tierProbability / 9, 1e-10));
    }
    expect(probabilities[0], greaterThan(0));
    expect(probabilities[0], lessThan(probabilities[1]));
  });

  test('未调谐时按全池无放回计算超分概率', () {
    final probability = compareCompletion(
      mainRaw: 0,
      maxScore: 100,
      weights: critWeights,
      benchmarkScores: [0],
    ).single;
    expect(probability, closeTo(5 / 13, 1e-10));
  });

  test('已开完时同分不算超越，显示封顶后无法超越 50 分', () {
    const opened = [...neutral, StatValue('暴击', 8.1)];
    expect(
      compareCompletion(
        mainRaw: 0,
        maxScore: 100,
        weights: critWeights,
        opened: opened,
        benchmarkScores: [4.05, 4.04],
      ),
      [0, 1],
    );
    expect(
      compareCompletion(
        mainRaw: 49.96,
        maxScore: 50,
        weights: {},
        benchmarkScores: [49.95, 50],
      ),
      [1, 0],
    );
  });

  test('严格目标下，最高可达分或已开完分数与目标同分时止损', () {
    const opened = [...neutral, StatValue('暴击', 8.1)];
    expect(analyzeCrit(opened: opened, target: 4.05).action, 'complete');
    final tied = analyzeCrit(opened: opened, target: 4.05, strictTarget: true);
    expect(tied.action, 'stop');
    expect(tied.reason, 'target-impossible');
    expect(tied.probability, 0);
    final maximum = analyzeCrit(
      opened: neutral,
      target: 5.25,
      strictTarget: true,
    );
    expect(maximum.bestPossibleScore, 5.25);
    expect(maximum.reason, 'target-impossible');
  });

  test('严格超分达标率与声骸对比一致，并正确处理 50 分封顶', () {
    final expected = compareCompletion(
      mainRaw: 0,
      maxScore: 100,
      weights: critWeights,
      opened: neutral,
      benchmarkScores: [4.05],
    ).single;
    expect(expected, greaterThan(0));
    expect(
      expected,
      lessThan(analyzeCrit(opened: neutral, target: 4.05).probability),
    );
    expect(
      analyzeCrit(
        opened: neutral,
        target: 4.05,
        strictTarget: true,
      ).probability,
      closeTo(expected, 1e-10),
    );

    StopResult capped(double mainRaw, double target) => analyzeCrit(
      mainRaw: mainRaw,
      maxScore: 50,
      weights: const {},
      opened: neutral,
      target: target,
      strictTarget: true,
    );
    expect(capped(49.95, 49.95).probability, 0);
    expect(capped(49.96, 49.95).probability, 1);
    expect(capped(49.96, 50).reason, 'target-impossible');
  });

  test('同一实际声骸严格超分目标下，资源权重可改变止损建议', () {
    final character = catalog.characters.firstWhere(
      (character) => character.id == 1102,
    );
    final preset = character.presets.first;
    const cost = 4;
    final main = getMainStats(cost, '暴击');
    const reference = [
      StatValue('重击伤害加成', 10.9),
      StatValue('普攻伤害加成', 9.4),
      StatValue('暴击', 9.3),
      StatValue('共鸣解放伤害加成', 10.9),
      StatValue('防御%', 10),
    ];
    final score = scoreEcho(
      preset,
      cost: cost,
      main: main,
      sub: reference,
      attr: character.attr,
    );
    const opened = [
      StatValue('暴击', 6.9),
      StatValue('普攻伤害加成', 9.4),
      StatValue('防御%', 10.9),
      StatValue('生命', 360),
    ];
    StopResult analyze(double tunerWeight) => analyzeStop(
      StopInput(
        mainRaw: score.mainRaw,
        maxScore: score.maxScore,
        opened: opened,
        weights: preset.effectiveSubProps,
        target: score.score,
        strictTarget: true,
        tunerWeight: tunerWeight,
      ),
    );
    final experience = analyze(600);
    final tuners = analyze(2400);
    expect(experience.probability, closeTo(0.11434733980579075, 1e-10));
    expect(experience.probability, closeTo(tuners.probability, 1e-10));
    expect(experience.action, 'stop');
    expect(tuners.action, 'continue');
  });
}
