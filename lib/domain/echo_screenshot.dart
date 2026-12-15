import '../data/echo_encyclopedia.dart';
import 'echo_rolls.dart';
import 'echo_text.dart';
import 'scoring.dart';

typedef EchoOcrText = ({String text, double score});

class EchoScreenshotDraft {
  const EchoScreenshotDraft({
    this.name,
    this.catalogId,
    this.primary,
    this.setId,
    this.cost,
    this.level,
    this.subs = const [],
  });

  final String? name;
  final String? catalogId;
  final String? primary;
  final String? setId;
  final int? cost;
  final int? level;
  final List<EchoScreenshotSub> subs;
}

class EchoScreenshotSub {
  const EchoScreenshotSub({this.stat, this.value});

  final String? stat;
  final double? value;
}

const _minimumScore = 0.75;
const _flatStats = {'攻击', '生命', '防御'};
const _statAliases = {'暴击率': '暴击', '攻击力': '攻击', '生命值': '生命', '防御力': '防御'};
final _labelEdge = RegExp(
  r'''^[.,，·。+—\[\]"'“”‘’\-]+|[.,，·。+—\[\]"'“”‘’\-]+$''',
);
final _valueEdge = RegExp(r'''^[\["'“”‘’]+|[\]"'“”‘’\-]+$''');
final _costReading = RegExp(r'^(?:CO[SR]T|C0ST)?([134])$');
final _levelReading = RegExp(r'^\+?(\d{1,2})$');
final _dashSeparator = RegExp(r'[-—–]');
final _levelSuffix = RegExp(r'\+(\d{1,2})$');
final _percentReading = RegExp(r'^\d+(?:\.\d+)?%$');
final _integerReading = RegExp(r'^\d+$');
final _primaryValueSuffix = RegExp(r'\d+(?:\.\d+)?%$');

List<EchoSpecies> matchingEchoSpecies(
  EchoEncyclopedia encyclopedia,
  EchoOcrText name,
) {
  final readName = _reading(name).replaceAll(_labelEdge, '');
  if (readName.isEmpty) return const [];
  final title = readName
      .replaceFirst(_levelSuffix, '')
      .replaceAll(_dashSeparator, '·');
  final nameKey = echoNameKey(title)
      .replaceFirst(RegExp(r'^(?:異相|昇相)'), '异相')
      .replaceFirst(RegExp(r'^共[鸣呜]回[响晌]'), '共鸣回响')
      .replaceFirst(RegExp(r'^共鸣回响呜式'), '共鸣回响鸣式')
      .replaceFirstMapped(
        RegExp(r'^(异相|共鸣回响)?梦[魔履厦]'),
        (match) => (match[1] ?? '') + '梦魇',
      )
      .replaceFirst('万四牢朽躯', '万囮牢朽躯')
      .replaceFirst('格洛玛图', '格洛犸图');
  return encyclopedia.echoes
      .where((species) => echoNameKey(species.name) == nameKey)
      .toList(growable: false);
}

EchoScreenshotDraft parseEchoScreenshot(
  EchoEncyclopedia encyclopedia, {
  required EchoOcrText name,
  required EchoOcrText cost,
  required EchoOcrText level,
  required EchoOcrText primary,
  required List<({EchoOcrText label, EchoOcrText value})> subs,
  EchoOcrText? set,
  EchoOcrText? setVerification,
}) {
  final readName = _reading(name).replaceAll(_labelEdge, '');
  final nameMatches = matchingEchoSpecies(encyclopedia, name);
  final readCost = int.tryParse(
    _costReading.firstMatch(_reading(cost).toUpperCase())?.group(1) ?? '',
  );
  final costMatches = nameMatches.where(
    (species) => readCost == null || species.cost == readCost,
  );
  final species = costMatches.singleOrNull;
  final hasCostConflict = nameMatches.isNotEmpty && costMatches.isEmpty;
  final resolvedCost = hasCostConflict ? null : readCost ?? species?.cost;
  final primaryType = parseEchoPrimary(primary, resolvedCost);
  final levelText = _reading(level).replaceAll(_valueEdge, '');
  final readLevel = _parseLevel(levelText);
  final titleLevel = _parseLevel(
    _levelSuffix.firstMatch(readName)?.group(1) ?? '',
  );

  final positions = <String, int>{};
  final parsedSubs = <EchoScreenshotSub>[];
  for (final row in subs.take(5)) {
    final parsed = parseEchoSubstat(row.label, row.value);
    final stat = parsed.stat;
    final previous = positions[stat];
    if (previous != null) {
      // 保留原行号，重复识别时优先保留具有合法数值的那一行。
      if (parsed.value == null || parsedSubs[previous].value != null) {
        parsedSubs.add(const EchoScreenshotSub());
        continue;
      }
      parsedSubs[previous] = const EchoScreenshotSub();
    }
    if (stat != null) positions[stat] = parsedSubs.length;
    parsedSubs.add(parsed);
  }

  return EchoScreenshotDraft(
    name:
        species?.name ??
        nameMatches.map((entry) => entry.name).toSet().singleOrNull,
    catalogId: species?.id,
    primary: primaryType,
    setId: _parseSet(encyclopedia, species, set, setVerification),
    cost: resolvedCost,
    level: readLevel ?? titleLevel,
    subs: List.unmodifiable(parsedSubs),
  );
}

String _reading(EchoOcrText reading) {
  if (!reading.score.isFinite || reading.score < _minimumScore) return '';
  return compactEchoText(reading.text);
}

String _label(EchoOcrText reading) {
  final label = _reading(reading).replaceAll(_labelEdge, '');
  return _statAliases[label] ?? label;
}

String? parseEchoPrimary(EchoOcrText reading, int? cost) {
  final label = _label(reading).replaceFirst(_primaryValueSuffix, '');
  final type = _statAliases[label] ?? label;
  final stat = _flatStats.contains(type) ? '$type%' : type;
  if (stat == '属性伤害加成') return null;
  final legal = cost == null
      ? costs.any((candidate) => getMainMax(candidate, stat) != null)
      : getMainMax(cost, stat) != null;
  return legal ? stat : null;
}

int? _parseLevel(String value) {
  final level = int.tryParse(_levelReading.firstMatch(value)?.group(1) ?? '');
  return level != null && level <= 25 ? level : null;
}

EchoScreenshotSub parseEchoSubstat(EchoOcrText label, EchoOcrText value) {
  final labelText = _label(label);
  final valueText = _reading(value).replaceAll(_valueEdge, '');
  final isPercent = _percentReading.hasMatch(valueText);
  final isInteger = _integerReading.hasMatch(valueText);
  final number = double.tryParse(valueText.replaceFirst(RegExp(r'%$'), ''));
  final stat = switch (labelText) {
    '固定攻击' => '攻击',
    '固定生命' => '生命',
    '固定防御' => '防御',
    _ when _flatStats.contains(labelText) =>
      isPercent
          ? '$labelText%'
          : isInteger &&
                substatRolls[labelText]!.any((tier) => tier.value == number)
          ? labelText
          : null,
    _ => labelText,
  };
  final tiers = substatRolls[stat];
  if (tiers == null) return const EchoScreenshotSub();
  final validUnit = _flatStats.contains(stat) ? isInteger : isPercent;
  return EchoScreenshotSub(
    stat: stat,
    value: validUnit && tiers.any((tier) => tier.value == number)
        ? number
        : null,
  );
}

SonataSet? recognizedSonata(
  EchoEncyclopedia encyclopedia,
  EchoOcrText reading,
) {
  final name = echoNameKey(_label(reading));
  return encyclopedia.sets.values
      .where((set) => echoNameKey(set.name) == name)
      .singleOrNull;
}

String? _parseSet(
  EchoEncyclopedia encyclopedia,
  EchoSpecies? species,
  EchoOcrText? reading,
  EchoOcrText? verification,
) {
  if (reading == null || const {'', '全部'}.contains(_label(reading))) {
    return species?.setIds.singleOrNull;
  }
  var candidate = recognizedSonata(encyclopedia, reading);
  if (candidate == null &&
      species != null &&
      verification != null &&
      verification.score >= .85 &&
      reading.score >= .85) {
    // 只接受复读一致的已知整词误识，不对其他名称按编辑距离猜测。
    String? corrected(EchoOcrText text) => switch (_label(text)) {
      '碎梦亡鬼之魔' || '碎梦亡鬼之院' => '碎梦亡鬼之魇',
      '焚羽猪魔之影' => '焚羽猎魔之影',
      _ => null,
    };
    final name = corrected(reading);
    if (name != null && name == corrected(verification)) {
      candidate = encyclopedia.sets.values
          .where((set) => set.name == name)
          .singleOrNull;
    }
  }
  if (candidate == null) return null;
  return species == null || species.setIds.contains(candidate.id)
      ? candidate.id
      : null;
}
