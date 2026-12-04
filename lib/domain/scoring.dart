import 'dart:math' as math;

import 'echo_rolls.dart';

enum StatWeightTier { none, b, a, s }

class StatValue {
  const StatValue(this.stat, this.value);

  final String stat;
  final double value;
}

class Echo {
  const Echo({
    required this.id,
    required this.name,
    required this.cost,
    required this.primary,
    required this.mainValue,
    required this.secondaryValue,
    required this.sub,
    this.catalogId,
    this.setId,
    this.setName,
  });

  final String id;
  final String name;
  final int cost;
  final String primary;
  final double mainValue;
  final double secondaryValue;
  final List<StatValue> sub;
  final String? catalogId;
  final String? setId;
  final String? setName;
}

class Character {
  const Character({
    required this.id,
    required this.name,
    required this.attr,
    required this.presets,
  });

  final int id;
  final String name;
  final String attr;
  final List<ScoringPreset> presets;
}

class ScoringPreset {
  const ScoringPreset({
    required this.name,
    required this.file,
    required this.mainProps,
    required this.effectiveSubProps,
    required this.maxScore,
    this.gradeThresholds = _defaultGrades,
  });

  final String name;
  final String file;
  final Map<int, Map<String, double>> mainProps;
  final Map<String, double> effectiveSubProps;
  final Map<int, double> maxScore;
  final List<MapEntry<String, double>> gradeThresholds;
}

class EchoScore {
  const EchoScore({
    required this.score,
    required this.grade,
    required this.raw,
    required this.ratio,
    required this.mainRaw,
    required this.subRaw,
    required this.maxScore,
  });

  final double score;
  final String grade;
  final double raw;
  final double ratio;
  final double mainRaw;
  final double subRaw;
  final double maxScore;
}

class LoadoutScore {
  const LoadoutScore({
    required this.score,
    required this.grade,
    required this.entries,
  });

  final double score;
  final String grade;
  final List<EchoScore?> entries;
}

class EchoCatalog {
  EchoCatalog._(this.characters);

  factory EchoCatalog.fromJson(Object? decoded) {
    final data = _object(decoded, '角色评分数据');
    final meta = _object(data['meta'], '评分元数据');
    final grades =
        _weights(meta['scoring_grades'], '评分等级阈值').entries
            .map((grade) => MapEntry(grade.key, grade.value / 250))
            .toList()
          ..sort((left, right) => right.value.compareTo(left.value));
    final gradeThresholds = List<MapEntry<String, double>>.unmodifiable(grades);

    return EchoCatalog._(
      List<Character>.unmodifiable(
        _list(data['characters'], '角色列表').map((value) {
          final character = _object(value, '角色');
          final id = character['id'];
          if (id is! int) throw const FormatException('角色编号无效');
          return Character(
            id: id,
            name: _text(character['name'], '角色名称'),
            attr: _text(character['attr'], '角色属性'),
            presets: List<ScoringPreset>.unmodifiable(
              _list(
                character['presets'],
                '评分预设',
              ).map((preset) => _scoringPreset(preset, id, gradeThresholds)),
            ),
          );
        }),
      ),
    );
  }

  final List<Character> characters;
}

const costs = <int>[1, 3, 4];

const _mainMax = <int, Map<String, double>>{
  1: {'攻击%': 18, '生命%': 22.8, '防御%': 18},
  3: {'属性伤害加成': 30, '攻击%': 30, '生命%': 30, '防御%': 38, '共鸣效率': 32},
  4: {'暴击': 22, '暴击伤害': 44, '攻击%': 33, '生命%': 33, '防御%': 41.8, '治疗效果加成': 26.4},
};

const _fixedMain = <int, StatValue>{
  1: StatValue('生命', 2280),
  3: StatValue('攻击', 100),
  4: StatValue('攻击', 150),
};

final mainStats = Map<int, List<String>>.unmodifiable({
  for (final entry in _mainMax.entries)
    entry.key: List<String>.unmodifiable(entry.value.keys),
});

// 补回本地预设快照中六组主词条权重的小数精度。
const _mainPrecision = <int, Map<int, Map<String, double>>>{
  1108: {
    1: {'攻击%': 0.528947},
    3: {'攻击': 0.020629, '攻击%': 0.248605, '属性伤害加成': 0.248605},
    4: {'攻击': 0.016186, '攻击%': 0.214945, '暴击': 0.241813, '暴击伤害': 0.161209},
  },
  1206: {
    3: {'共鸣效率': 0.25782},
  },
  1312: {
    1: {'攻击%': 0.570461},
    3: {'攻击': 0.025329, '攻击%': 0.257848, '属性伤害加成': 0.257848},
    4: {'攻击': 0.018712, '攻击%': 0.186541, '暴击': 0.339166, '暴击伤害': 0.169583},
  },
  1413: {
    1: {'攻击%': 0.490854},
    3: {'攻击': 0.026654, '攻击%': 0.205668, '属性伤害加成': 0.205668},
    4: {'攻击%': 0.16051, '暴击': 0.291836, '暴击伤害': 0.145918},
  },
  1512: {
    1: {'生命%': 0.147614},
    3: {'生命%': 0.179314, '共鸣效率': 0.168107, '属性伤害加成': 0.179314},
    4: {'生命%': 0.163013, '暴击': 0.203765, '暴击伤害': 0.12226, '治疗效果加成': 0.203766},
  },
  1610: {
    1: {'攻击%': 0.536727},
    3: {'攻击': 0.022382, '攻击%': 0.247431, '属性伤害加成': 0.247431},
    4: {'攻击%': 0.182354, '暴击': 0.265242, '暴击伤害': 0.165776},
  },
};

const _skillStats = ['普攻伤害加成', '重击伤害加成', '共鸣技能伤害加成', '共鸣解放伤害加成'];

const _elementStats = {
  '冷凝伤害加成',
  '热熔伤害加成',
  '导电伤害加成',
  '气动伤害加成',
  '衍射伤害加成',
  '湮灭伤害加成',
};

const _defaultGrades = [
  MapEntry('SSS', 210 / 250),
  MapEntry('SS', 195 / 250),
  MapEntry('S', 175 / 250),
  MapEntry('A', 150 / 250),
  MapEntry('B', 120 / 250),
  MapEntry('C', 0.0),
];

Map<String, Object?> _object(Object? value, String label) {
  if (value is Map<String, Object?>) return value;
  throw FormatException('$label格式无效');
}

List<Object?> _list(Object? value, String label) {
  if (value is List<Object?>) return value;
  throw FormatException('$label格式无效');
}

String _text(Object? value, String label) {
  if (value is String) return value;
  throw FormatException('$label格式无效');
}

double _number(Object? value, String label) {
  if (value is num && value.isFinite) return value.toDouble();
  throw FormatException('$label数值无效');
}

Map<String, double> _weights(Object? value, String label) {
  return _object(
    value,
    label,
  ).map((stat, weight) => MapEntry(stat, _number(weight, label)));
}

ScoringPreset _scoringPreset(
  Object? value,
  int characterId,
  List<MapEntry<String, double>> gradeThresholds,
) {
  final preset = _object(value, '评分预设');
  final file = _text(preset['file'], '预设文件名');
  final rawMainProps = _object(preset['main_props'], '主词条权重');
  final overrides = file == 'calc.json' ? _mainPrecision[characterId] : null;
  final subProps = _weights(preset['sub_props'], '副词条权重');
  final effectiveProps = _weights(preset['effective_sub_props'], '有效副词条权重');
  final skillWeight = _list(preset['skill_weight'], '伤害类型权重');
  final skillBase = subProps['技能伤害加成'] ?? 0.0;
  for (var index = 0; index < _skillStats.length; index++) {
    final weight = index < skillWeight.length ? skillWeight[index] : null;
    effectiveProps[_skillStats[index]] =
        skillBase * (weight == null ? 0.0 : _number(weight, '伤害类型权重'));
  }

  final rawMaxScore = _object(preset['max_score'], '评分基准');
  return ScoringPreset(
    name: _text(preset['name'], '预设名称'),
    file: file,
    mainProps: Map<int, Map<String, double>>.unmodifiable({
      for (final cost in costs)
        cost: Map<String, double>.unmodifiable({
          ..._weights(rawMainProps['$cost'], '主词条权重'),
          ...?overrides?[cost],
        }),
    }),
    effectiveSubProps: Map<String, double>.unmodifiable(effectiveProps),
    maxScore: Map<int, double>.unmodifiable({
      for (final cost in costs) cost: _number(rawMaxScore['${cost}c'], '评分基准'),
    }),
    gradeThresholds: gradeThresholds,
  );
}

double? getMainMax(int cost, String stat) {
  final key = _elementStats.contains(stat) ? '属性伤害加成' : stat;
  return _mainMax[cost]?[key];
}

List<StatValue> getMainStats(
  int cost,
  String stat, [
  double? value,
  double? secondaryValue,
]) {
  final max = getMainMax(cost, stat);
  final fixed = _fixedMain[cost];
  if (max == null || fixed == null) {
    throw RangeError('此 COST 没有该主词条');
  }
  return [
    StatValue(stat, value ?? max),
    StatValue(fixed.stat, secondaryValue ?? fixed.value),
  ];
}

double mainStatWeight(
  ScoringPreset preset,
  int cost,
  String stat, {
  String attr = '',
}) {
  final key =
      _elementStats.contains(stat) && (attr.isEmpty || stat == '${attr}伤害加成')
      ? '属性伤害加成'
      : stat;
  return preset.mainProps[cost]?[key] ?? 0.0;
}

double subStatWeight(ScoringPreset preset, String stat) =>
    preset.effectiveSubProps[stat] ?? 0.0;

StatWeightTier statWeightTierForRatio(double ratio) {
  if (ratio >= 0.5) return StatWeightTier.s;
  if (ratio >= 0.2) return StatWeightTier.a;
  if (ratio > 0) return StatWeightTier.b;
  return StatWeightTier.none;
}

double subStatWeightRatio(ScoringPreset preset, String stat) {
  final weight = subStatWeight(preset, stat);
  if (!(weight > 0)) return 0.0;
  final rolls = substatRolls[stat];
  if (rolls == null || rolls.isEmpty) return 0.0;
  final critDamageMax = substatRolls['暴击伤害']!.last.value;
  return (weight * rolls.last.value) / critDamageMax;
}

StatWeightTier subStatWeightTier(ScoringPreset preset, String stat) =>
    statWeightTierForRatio(subStatWeightRatio(preset, stat));

double? _mainStatMaxValue(int cost, String stat) {
  final primaryMax = getMainMax(cost, stat);
  if (primaryMax != null) return primaryMax;
  final fixed = _fixedMain[cost];
  return fixed != null && fixed.stat == stat ? fixed.value : null;
}

double mainStatWeightRatio(
  ScoringPreset preset,
  int cost,
  String stat, {
  String attr = '',
}) {
  final weight = mainStatWeight(preset, cost, stat, attr: attr);
  if (!(weight > 0)) return 0.0;
  final maxValue = _mainStatMaxValue(cost, stat);
  if (maxValue == null || !(maxValue > 0)) return 0.0;
  final raw = weight * maxValue;
  var baseline = 0.0;
  for (final entry in (_mainMax[cost] ?? const <String, double>{}).entries) {
    final candidateWeight = mainStatWeight(preset, cost, entry.key, attr: attr);
    baseline = math.max(baseline, candidateWeight * entry.value);
  }
  if (!(baseline > 0)) {
    final fixed = _fixedMain[cost];
    if (fixed != null) {
      baseline =
          mainStatWeight(preset, cost, fixed.stat, attr: attr) * fixed.value;
    }
  }
  return baseline > 0 ? raw / baseline : 0.0;
}

StatWeightTier mainStatWeightTier(
  ScoringPreset preset,
  int cost,
  String stat, {
  String attr = '',
}) =>
    statWeightTierForRatio(mainStatWeightRatio(preset, cost, stat, attr: attr));

double characterStatWeightRatio(
  ScoringPreset preset,
  String stat, {
  String attr = '',
}) {
  final related = [
    stat,
    if (stat == '生命' || stat == '攻击' || stat == '防御') '$stat%',
  ];
  var best = 0.0;
  for (final key in related) {
    best = math.max(best, subStatWeightRatio(preset, key));
    for (final cost in costs) {
      if (getMainMax(cost, key) != null) {
        best = math.max(
          best,
          mainStatWeightRatio(preset, cost, key, attr: attr),
        );
      }
    }
  }
  return best;
}

StatWeightTier characterStatWeightTier(
  ScoringPreset preset,
  String stat, {
  String attr = '',
}) =>
    statWeightTierForRatio(characterStatWeightRatio(preset, stat, attr: attr));

String _rate(ScoringPreset preset, double ratio) {
  for (final threshold in preset.gradeThresholds) {
    if (ratio >= threshold.value) return threshold.key;
  }
  return 'C';
}

double displayScore(double raw, double maxScore) {
  final truncated = ((raw / maxScore) * 50 * 100).floorToDouble() / 100;
  return truncated > 49.95 ? 50 : truncated;
}

EchoScore scoreEcho(
  ScoringPreset preset, {
  required int cost,
  List<StatValue> main = const [],
  List<StatValue> sub = const [],
  String attr = '',
}) {
  final maxScore = preset.maxScore[cost];
  if (maxScore == null || !(maxScore > 0)) {
    throw RangeError('该预设没有这个 COST 的评分基准');
  }
  final mainRaw = main.fold<double>(
    0,
    (total, stat) =>
        total +
        mainStatWeight(preset, cost, stat.stat, attr: attr) * stat.value,
  );
  var raw = mainRaw;
  var subRaw = 0.0;
  for (final stat in sub) {
    final contribution = subStatWeight(preset, stat.stat) * stat.value;
    raw += contribution;
    subRaw += contribution;
  }
  final ratio = raw / maxScore;
  return EchoScore(
    score: displayScore(raw, maxScore),
    grade: _rate(preset, ratio),
    raw: raw,
    ratio: ratio,
    mainRaw: mainRaw,
    subRaw: subRaw,
    maxScore: maxScore,
  );
}

EchoScore scoreSavedEcho(ScoringPreset preset, Echo echo, String attr) {
  return scoreEcho(
    preset,
    cost: echo.cost,
    main: getMainStats(
      echo.cost,
      echo.primary,
      echo.mainValue,
      echo.secondaryValue,
    ),
    sub: echo.sub,
    attr: attr,
  );
}

LoadoutScore scoreLoadout(
  ScoringPreset preset,
  List<Echo?> echoes,
  String attr,
) {
  final entries = <EchoScore?>[
    for (final echo in echoes)
      if (echo != null) scoreSavedEcho(preset, echo, attr) else null,
  ];
  final total = entries.fold<double>(
    0,
    (sum, entry) => sum + (entry?.score ?? 0.0),
  );
  final score = math.min(250.0, (total * 100).roundToDouble() / 100);
  return LoadoutScore(
    score: score,
    grade: _rate(preset, score / 250),
    entries: entries,
  );
}
