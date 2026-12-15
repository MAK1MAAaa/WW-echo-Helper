import 'dart:math' as math;
import 'dart:typed_data';

import 'echo_rolls.dart';
import 'scoring.dart';

const experienceLevels = [0, 4400, 16500, 39600, 79100, 142600];
const _slots = 5;
const _tunersPerSlot = 10;
const _experienceRefund = 0.75;
const _tunerRefund = 0.30;
const _doubleEpsilon = 2.220446049250313e-16;
final _stats = substatRolls.keys.toList(growable: false);
final _maskCount = 1 << _stats.length;

class StopInput {
  const StopInput({
    required this.mainRaw,
    required this.maxScore,
    required this.weights,
    this.opened = const [],
    required this.target,
    this.strictTarget = false,
    this.experienceWeight = 1,
    this.tunerWeight = 1200,
    this.replacementCost = 0,
    this.enhancedStage,
  });

  final double mainRaw;
  final double maxScore;
  final Map<String, double> weights;
  final List<StatValue> opened;
  final double target;
  final bool strictTarget;
  final double experienceWeight;
  final double tunerWeight;
  final double replacementCost;
  final int? enhancedStage;
}

class StopResult {
  const StopResult({
    required this.probability,
    required this.bestPossibleScore,
    required this.nextExperience,
    required this.nextTuners,
    required this.recoverExperience,
    required this.recoverTuners,
    this.restartCost,
    this.continueCost,
    this.stopCost,
    required this.action,
    required this.reason,
  });

  final double probability;
  final double bestPossibleScore;
  final int nextExperience;
  final int nextTuners;
  final double recoverExperience;
  final double recoverTuners;
  final double? restartCost;
  final double? continueCost;
  final double? stopCost;
  final String action;
  final String reason;
}

typedef _WeightedRoll = ({double raw, double probability});
typedef _TaggedRoll = ({int bit, double raw, double probability});
typedef _Tail = ({Float64List raw, Float64List mass});
typedef _DrawState = ({
  int count,
  List<int> remaining,
  double low,
  double high,
  List<double> max,
  _Tail? tail,
});
typedef _Passes = bool Function(double raw);
typedef _PolicyOutcome = ({double net, double success});
typedef _Policy = _PolicyOutcome Function(int mask, double raw);
typedef _Traversal = ({
  double Function(int mask, double raw) probability,
  _Policy Function(double benefit, List<double> netCosts) policy,
});
typedef _Draw = ({
  int mask,
  double raw,
  double Function(double raw) score,
  _DrawTree tree,
});
typedef _RestartParameters = (
  double mainRaw,
  double maxScore,
  double target,
  bool strictTarget,
  double experienceWeight,
  double tunerWeight,
  double replacementCost,
);
typedef _Restart = ({
  double probability,
  double? benefit,
  _PolicyOutcome? fresh,
});

// The fresh attempt depends on the target and setup, not the opened substats.
// Retain only the latest setup so an ongoing refinement can reuse that work.
({_RestartParameters parameters, List<double> weights, _Restart result})?
_lastRestart;

void _checkNumber(double value, String label) {
  if (!value.isFinite || value < 0) {
    throw RangeError('${label}必须是非负有限数值');
  }
}

double _contribution(double weight, double value) {
  final raw = weight * value;
  if (!raw.isFinite || raw > double.maxFinite / _slots) {
    throw RangeError('副词条分值超出计算范围');
  }
  return raw;
}

List<_WeightedRoll> _distribution(String stat, double weight) {
  final byScore = <double, double>{};
  double total = 0;
  for (final roll in substatRolls[stat]!) {
    if (roll.probability == 0) continue;
    final raw = _contribution(weight, roll.value);
    byScore[raw] = (byScore[raw] ?? 0) + roll.probability;
    total += roll.probability;
  }

  final entries = byScore.entries.toList()
    ..sort((a, b) => a.key.compareTo(b.key));
  return [
    for (final entry in entries)
      (raw: entry.key, probability: entry.value / total),
  ];
}

List<_TaggedRoll> _sortRolls(List<List<_WeightedRoll>> sets) {
  final rolls = [
    for (final (index, set) in sets.indexed)
      for (final roll in set)
        (bit: 1 << index, raw: roll.raw, probability: roll.probability),
  ];
  // Equal contributions keep their original order for probability accumulation.
  final indices = List.generate(rolls.length, (index) => index)
    ..sort((a, b) {
      final order = rolls[a].raw.compareTo(rolls[b].raw);
      return order != 0 ? order : a.compareTo(b);
    });
  return [for (final index in indices) rolls[index]];
}

_Tail _addTailMass(List<_TaggedRoll> sortedRolls, int mask, int remaining) {
  final included = [
    for (final roll in sortedRolls)
      if (mask & roll.bit == 0) roll,
  ];
  final raw = Float64List(included.length);
  // 第一项和最后一个哨兵分别表示所有档位达标、全部未达标。
  final mass = Float64List(included.length + 1);
  var tail = 0.0;
  for (var index = included.length - 1; index >= 0; index--) {
    final roll = included[index];
    tail += roll.probability / remaining;
    raw[index] = roll.raw;
    mass[index] = math.min(1.0, tail);
  }
  mass.first = 1;
  return (raw: raw, mass: mass);
}

_Passes _rawTarget(double maxScore, double target, {required bool strict}) {
  bool passes(double score) => strict ? score > target : score >= target;
  if (passes(0)) return (_) => true;
  if (!passes(50)) return (_) => false;

  // Find the first display bucket that qualifies, including the jump to 50.
  var first = 1;
  var last = 4996;
  while (first < last) {
    final middle = (first + last) ~/ 2;
    if (passes(middle / 100)) {
      last = middle;
    } else {
      first = middle + 1;
    }
  }
  final edge = (first / 5000) * maxScore;
  // Around the edge, evaluate the display calculation in its original order.
  final margin = edge * (_doubleEpsilon * 8) + double.minPositive * 8;
  final lower = edge - margin;
  final upper = edge + margin;
  return (raw) =>
      raw < lower ? false : raw > upper || passes(displayScore(raw, maxScore));
}

int _tailStart(_Tail options, double raw, _Passes passes) {
  final raws = options.raw;
  final last = raws.length - 1;
  if (!passes(raw + raws[last])) return raws.length;
  if (passes(raw + raws.first)) return 0;
  var low = 1;
  var high = last;
  while (low < high) {
    final middle = (low + high) ~/ 2;
    if (passes(raw + raws[middle])) {
      high = middle;
    } else {
      low = middle + 1;
    }
  }
  return low;
}

typedef _FourthRoll = ({double raw, double probability, _Tail tail});

typedef _FinalPair = ({
  List<_FourthRoll> options,
  Uint8List indices,
  double probability,
});

class _DrawTree {
  _DrawTree(Map<String, double> weights)
    : _rolls = _stats
          .map((stat) => _distribution(stat, weights[stat] ?? 0))
          .toList(growable: false);

  final List<List<_WeightedRoll>> _rolls;
  late final _sortedRolls = _sortRolls(_rolls);
  // A draw mask can index these small tables directly. Many masks share low
  // bits, which makes a hash map much slower for the repeated traversals.
  final _states = List<_DrawState?>.filled(_maskCount, null);

  _DrawState getState(int mask) {
    final existing = _states[mask];
    if (existing != null) return existing;
    final remaining = [
      for (var index = 0; index < _stats.length; index++)
        if ((mask & (1 << index)) == 0) index,
    ];
    final count = _stats.length - remaining.length;
    final needed = _slots - count;
    final minimum = remaining.map((index) => _rolls[index].first.raw).toList()
      ..sort();
    final maximum = remaining.map((index) => _rolls[index].last.raw).toList()
      ..sort((a, b) => b.compareTo(a));
    final max = maximum.take(needed).toList(growable: false);
    return _states[mask] = (
      count: count,
      remaining: remaining,
      low: minimum.take(needed).fold(0.0, (sum, raw) => sum + raw),
      high: max.fold(0.0, (sum, raw) => sum + raw),
      max: max,
      tail: needed == 1
          ? _addTailMass(_sortedRolls, mask, remaining.length)
          : null,
    );
  }

  _Traversal newTraversal(_Passes passes, {bool reusePairs = true}) {
    final probabilityCache = List<Map<double, double>?>.filled(
      _maskCount,
      null,
    );

    // 同一门槛下，第四条每个档位对应的末槽达标区间与材料价格无关。
    final fourthOptions = <int, List<_FourthRoll>>{};
    final pairs = <int, Map<double, _FinalPair>>{};
    _FinalPair finalPair(int mask, double raw, _DrawState state) {
      final cache = pairs[mask] ??= <double, _FinalPair>{};
      final known = cache[raw];
      if (known != null) return known;
      final options = fourthOptions[mask] ??= [
        for (final index in state.remaining)
          for (final roll in _rolls[index])
            (
              raw: roll.raw,
              probability: roll.probability,
              tail: getState(mask | (1 << index)).tail!,
            ),
      ];
      // 末槽最多 9 类 × 8 档，末位额外表示全部不达标。
      final indices = Uint8List(options.length);
      double mass = 0;
      for (var i = 0; i < options.length; i++) {
        final option = options[i];
        indices[i] = _tailStart(option.tail, raw + option.raw, passes);
        mass += option.probability * option.tail.mass[indices[i]];
      }
      return cache[raw] = (
        options: options,
        indices: indices,
        probability: math.min(1.0, mass / state.remaining.length),
      );
    }

    int getOutcome(_DrawState state, double raw) {
      if (state.count == _slots) return passes(raw) ? 1 : -1;

      // Close calls use the original draw order and the current score rounding.
      final high = raw + state.high;
      final margin = high * _doubleEpsilon * (_slots + 2);
      if (!passes(high + margin)) return -1;
      // 所有贡献非负，已经达到的显示分不会因剩余词条而降低。
      if (passes(math.max(raw, raw + state.low - margin))) return 1;
      return 0;
    }

    double probability(int mask, double raw) {
      final state = getState(mask);
      final tail = state.tail;
      if (tail != null) return tail.mass[_tailStart(tail, raw, passes)];
      final outcome = getOutcome(state, raw);
      if (outcome != 0) return outcome > 0 ? 1 : 0;

      if (reusePairs && state.count == _slots - 2)
        return finalPair(mask, raw, state).probability;
      final cache = probabilityCache[mask] ??= <double, double>{};
      final known = cache[raw];
      if (known != null) return known;

      double mass = 0;
      for (final index in state.remaining) {
        final nextMask = mask | (1 << index);
        for (final option in _rolls[index]) {
          mass += option.probability * probability(nextMask, raw + option.raw);
        }
      }
      final result = math.min(1.0, mass / state.remaining.length);
      cache[raw] = result;
      return result;
    }

    _Policy policy(double benefit, List<double> netCosts) {
      final cacheByMask = List<Map<double, _PolicyOutcome>?>.filled(
        _maskCount,
        null,
      );
      const abandon = (net: 0.0, success: 0.0);
      final lastCost = netCosts[_slots] - netCosts[_slots - 1];
      late final _Policy decide;

      _PolicyOutcome keepOpening(
        int mask,
        double raw, [
        _DrawState? knownState,
        int? knownOutcome,
      ]) {
        final state = knownState ?? getState(mask);
        final tail = state.tail;
        if (tail != null) {
          return (
            net: lastCost,
            success: tail.mass[_tailStart(tail, raw, passes)],
          );
        }
        final outcome = knownOutcome ?? getOutcome(state, raw);
        final nextCost = netCosts[state.count + 1] - netCosts[state.count];
        if (outcome > 0) {
          return (net: netCosts[_slots] - netCosts[state.count], success: 1);
        }
        if (outcome < 0) return (net: nextCost, success: 0);

        double net = 0;
        double success = 0;
        if (state.count == _slots - 2) {
          final pair = finalPair(mask, raw, state);
          final options = pair.options;
          final indices = pair.indices;
          for (var i = 0; i < options.length; i++) {
            final option = options[i];
            final lastSuccess = option.tail.mass[indices[i]];
            if (lastCost < benefit * lastSuccess) {
              net += lastCost * option.probability;
              success += lastSuccess * option.probability;
            }
          }
        } else {
          for (final index in state.remaining) {
            final nextMask = mask | (1 << index);
            for (final option in _rolls[index]) {
              final next = decide(nextMask, raw + option.raw);
              net += next.net * option.probability;
              success += next.success * option.probability;
            }
          }
        }
        return (
          net: nextCost + net / state.remaining.length,
          success: math.min(1.0, success / state.remaining.length),
        );
      }

      decide = (mask, raw) {
        final state = getState(mask);
        final outcome = getOutcome(state, raw);
        if (outcome < 0) return abandon;

        if (outcome > 0) {
          final continuation = keepOpening(mask, raw, state, outcome);
          return continuation.net < benefit * continuation.success
              ? continuation
              : abandon;
        }

        final cache = cacheByMask[mask] ??= <double, _PolicyOutcome>{};
        final known = cache[raw];
        if (known != null) return known;
        final continuation = keepOpening(mask, raw, state, outcome);
        final optimal = continuation.net < benefit * continuation.success
            ? continuation
            : abandon;
        cache[raw] = optimal;
        return optimal;
      };

      return keepOpening;
    }

    return (probability: probability, policy: policy);
  }
}

double _getBestRaw(double raw, List<double> remaining) {
  // Test all addition orders so the maximum matches display rounding at ties.
  if (remaining.isEmpty) return raw;
  var best = raw;
  for (var index = 0; index < remaining.length; index++) {
    final next = remaining.toList();
    final value = next.removeAt(index);
    best = math.max(best, _getBestRaw(raw + value, next));
  }
  return best;
}

_Restart _findRestart(
  _Traversal traversal,
  List<double> netCosts,
  StopInput input,
) {
  final parameters = (
    input.mainRaw,
    input.maxScore,
    input.target,
    input.strictTarget,
    input.experienceWeight,
    input.tunerWeight,
    input.replacementCost,
  );
  final weights = [for (final stat in _stats) input.weights[stat] ?? 0.0];
  final previous = _lastRestart;
  if (previous != null &&
      previous.parameters == parameters &&
      weights.indexed.every((item) => item.$2 == previous.weights[item.$1])) {
    return previous.result;
  }
  final result = _solveRestart(traversal, netCosts, input);
  _lastRestart = (parameters: parameters, weights: weights, result: result);
  return result;
}

_Restart _solveRestart(
  _Traversal traversal,
  List<double> netCosts,
  StopInput input,
) {
  final probability = traversal.probability(0, input.mainRaw);
  if (probability == 0) return (probability: 0.0, benefit: null, fresh: null);
  // Failed attempts recover resources. A successful attempt forfeits its refund,
  // adding the same constant to each policy's cost per success. Updating the
  // benefit to the chosen Bellman policy's net / success solves the renewal cost.
  var benefit = (input.replacementCost + netCosts[_slots]) / probability;
  for (var iteration = 0; iteration < 64; iteration++) {
    if (!benefit.isFinite) throw RangeError('新胚子的期望成本超出计算范围');
    final fresh = traversal.policy(benefit, netCosts)(0, input.mainRaw);
    final next = (input.replacementCost + fresh.net) / fresh.success;
    if ((benefit - next).abs() <= math.max(1.0, benefit) * 1e-11) {
      // 只在精确收敛时复用本轮策略，容差内的差异也可能改变临界决策。
      return (
        probability: probability,
        benefit: next,
        fresh: benefit == next ? fresh : null,
      );
    }
    benefit = next;
  }
  throw StateError('止损模型未能收敛');
}

_Draw _prepareDraw(
  double mainRaw,
  double maxScore,
  Map<String, double> weights,
  List<StatValue> opened,
) {
  _checkNumber(mainRaw, '满级主词条分');
  _checkNumber(maxScore, '归一化基准');
  if (maxScore == 0) throw RangeError('归一化基准须大于 0');
  if (opened.length > _slots) throw RangeError('声骸最多有五条副词条');

  for (final stat in _stats) {
    _checkNumber(weights[stat] ?? 0, '${stat}权重');
  }
  var mask = 0;
  var raw = mainRaw;
  for (final prop in opened) {
    final index = _stats.indexOf(prop.stat);
    if (index < 0) throw RangeError('未知副词条 ${prop.stat}');
    final bit = 1 << index;
    if ((mask & bit) != 0) throw RangeError('重复副词条 ${prop.stat}');
    _checkNumber(prop.value, '${prop.stat}数值');
    if (!substatRolls[prop.stat]!.any((tier) => tier.value == prop.value)) {
      throw RangeError('${prop.stat}数值不在有效档位内');
    }
    mask |= bit;
    raw += _contribution(weights[prop.stat] ?? 0, prop.value);
  }
  return (
    mask: mask,
    raw: raw,
    score: (value) => displayScore(value, maxScore),
    tree: _DrawTree(weights),
  );
}

List<double> compareCompletion({
  required double mainRaw,
  required double maxScore,
  required Map<String, double> weights,
  List<StatValue> opened = const [],
  required List<double> benchmarkScores,
}) {
  if (benchmarkScores.isEmpty || benchmarkScores.length > 2) {
    throw RangeError('请选择一到两件声骸作为对比');
  }
  for (final benchmark in benchmarkScores) {
    _checkNumber(benchmark, '对比分数');
    if (benchmark > 50) throw RangeError('对比分数须为 0 到 50');
  }
  final draw = _prepareDraw(mainRaw, maxScore, weights, opened);
  return [
    for (final benchmark in benchmarkScores)
      draw.tree
          .newTraversal(
            _rawTarget(maxScore, benchmark, strict: true),
            reusePairs: false,
          )
          .probability(draw.mask, draw.raw),
  ];
}

StopResult analyzeStop(StopInput input) {
  final target = input.target;
  final experienceWeight = input.experienceWeight;
  final tunerWeight = input.tunerWeight;
  final replacementCost = input.replacementCost;
  _checkNumber(target, '目标分数');
  _checkNumber(experienceWeight, '经验权重');
  _checkNumber(tunerWeight, '调谐器权重');
  _checkNumber(replacementCost, '胚子成本');
  if (target > 50) throw RangeError('目标分数须为 0 到 50');
  if (experienceWeight == 0 && tunerWeight == 0) {
    throw RangeError('至少有一种材料权重须大于 0');
  }
  final draw = _prepareDraw(
    input.mainRaw,
    input.maxScore,
    input.weights,
    input.opened,
  );
  final stage = input.opened.length;
  final enhancedStage = input.enhancedStage ?? stage;
  if (enhancedStage < stage || enhancedStage > _slots) {
    throw RangeError('强化阶段须为已调谐条数到 5 之间的整数');
  }

  final state = draw.tree.getState(draw.mask);
  final bestPossibleScore = draw.score(_getBestRaw(draw.raw, state.max));
  bool meetsTarget(double value) =>
      input.strictTarget ? value > target : value >= target;
  StopResult result(
    String action,
    String reason, {
    double probability = 0,
    double? restartCost,
    double? continueCost,
    double? stopCost,
  }) {
    return StopResult(
      probability: probability,
      bestPossibleScore: bestPossibleScore,
      nextExperience: stage < _slots
          ? math.max(
              0,
              experienceLevels[stage + 1] - experienceLevels[enhancedStage],
            )
          : 0,
      nextTuners: stage < _slots ? _tunersPerSlot : 0,
      recoverExperience: experienceLevels[enhancedStage] * _experienceRefund,
      recoverTuners: stage * _tunersPerSlot * _tunerRefund,
      restartCost: restartCost,
      continueCost: continueCost,
      stopCost: stopCost,
      action: action,
      reason: reason,
    );
  }

  if (!meetsTarget(bestPossibleScore))
    return result('stop', 'target-impossible');
  if (stage == _slots) return result('complete', 'fully-tuned', probability: 1);

  final traversal = draw.tree.newTraversal(
    _rawTarget(input.maxScore, target, strict: input.strictTarget),
  );

  double refund(int experience, int count) =>
      experience * _experienceRefund * experienceWeight +
      count * _tunersPerSlot * _tunerRefund * tunerWeight;

  // Experience follows the enhancement level, while tuners follow revealed substats.
  List<double> netCostsAt(int minLevel) => List.generate(
    experienceLevels.length,
    (count) {
      // 先减去预强化已经投入的经验，避免极大权重吞掉同级的调谐成本。
      final experience = math.max(
        0,
        experienceLevels[count] - experienceLevels[minLevel],
      );
      final cost =
          experience * experienceWeight + count * _tunersPerSlot * tunerWeight;
      return cost - refund(experience, count);
    },
    growable: false,
  );

  final freshNetCosts = netCostsAt(0);
  final restart = _findRestart(traversal, freshNetCosts, input);
  final probability = stage == 0
      ? restart.probability
      : traversal.probability(draw.mask, draw.raw);
  final benefit = restart.benefit;
  if (benefit == null) {
    return result('continue', 'no-replacement-path', probability: probability);
  }
  final currentNetCosts = enhancedStage == stage
      ? freshNetCosts
      : netCostsAt(enhancedStage);
  final continuation =
      (enhancedStage == 0 ? restart.fresh : null) ??
      traversal.policy(benefit, currentNetCosts)(draw.mask, draw.raw);
  final fullRefund = refund(experienceLevels.last, _slots);
  final remainingRefund = refund(
    experienceLevels.last - experienceLevels[enhancedStage],
    _slots - stage,
  );
  // Charge the restart benefit only on failure. Subtracting two full costs
  // loses the remaining material cost when replacement is very expensive.
  final continueCost =
      continuation.net + (1 - continuation.success) * benefit + remainingRefund;
  final starting = stage == 0 && enhancedStage == 0 && replacementCost == 0;
  final shouldContinue =
      starting || continuation.net < benefit * continuation.success;
  return result(
    shouldContinue ? 'continue' : 'stop',
    starting
        ? 'start-tuning'
        : shouldContinue
        ? 'continue-cheaper'
        : 'replace-cheaper',
    probability: probability,
    restartCost: benefit + fullRefund,
    continueCost: continueCost,
    stopCost: benefit + remainingRefund,
  );
}
