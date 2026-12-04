import '../data/echo_encyclopedia.dart';
import 'echo_rolls.dart';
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
final _space = RegExp(r'[\s\u3000]+');
final _nameSeparators = RegExp(r'[\s\u3000·・･•∙:]+');
final _labelEdge = RegExp(
  r'''^[.,，·。+—\[\]"'“”‘’\-]+|[.,，·。+—\[\]"'“”‘’\-]+$''',
);
final _valueEdge = RegExp(r'''^[\["'“”‘’]+|[\]"'“”‘’\-]+$''');
final _costReading = RegExp(r'^(?:CO[SR]T|C0ST)?([134])$');
final _levelReading = RegExp(r'^\+?(\d{1,2})$');
final _levelSuffix = RegExp(r'\+(\d{1,2})$');
final _percentReading = RegExp(r'^\d+(?:\.\d+)?%$');
final _integerReading = RegExp(r'^\d+$');
final _primaryValueSuffix = RegExp(r'\d+(?:\.\d+)?%$');

EchoScreenshotDraft parseEchoScreenshot(
  EchoEncyclopedia encyclopedia, {
  required EchoOcrText name,
  required EchoOcrText cost,
  required EchoOcrText level,
  required EchoOcrText primary,
  required List<({EchoOcrText label, EchoOcrText value})> subs,
  EchoOcrText? set,
}) {
  final readName = _reading(name).replaceAll(_labelEdge, '');
  final nameKey = _identityKey(readName.replaceFirst(_levelSuffix, ''))
      .replaceFirst(RegExp(r'^(?:異相|昇相)'), '异相')
      .replaceFirst('格洛玛图', '格洛犸图');
  final nameMatches = encyclopedia.echoes
      .where((species) => _identityKey(species.name) == nameKey)
      .toList(growable: false);
  final readCost = int.tryParse(
    _costReading.firstMatch(_reading(cost).toUpperCase())?.group(1) ?? '',
  );
  final costMatches = nameMatches.where(
    (species) => readCost == null || species.cost == readCost,
  );
  final species = costMatches.singleOrNull;
  final hasCostConflict = nameMatches.isNotEmpty && costMatches.isEmpty;
  final resolvedCost = hasCostConflict ? null : readCost ?? species?.cost;
  final primaryType = _parsePrimary(primary, resolvedCost);
  final levelText = _reading(level).replaceAll(_valueEdge, '');
  final readLevel = _parseLevel(levelText);
  final titleLevel = _parseLevel(
    _levelSuffix.firstMatch(readName)?.group(1) ?? '',
  );

  final seenStats = <String>{};
  final parsedSubs = <EchoScreenshotSub>[];
  for (final row in subs.take(5)) {
    final parsed = _parseSub(row.label, row.value);
    final stat = parsed.stat;
    parsedSubs.add(
      stat != null && !seenStats.add(stat) ? const EchoScreenshotSub() : parsed,
    );
  }

  return EchoScreenshotDraft(
    name:
        species?.name ??
        nameMatches.map((entry) => entry.name).toSet().singleOrNull,
    catalogId: species?.id,
    primary: primaryType,
    setId: _parseSet(encyclopedia, species, set),
    cost: resolvedCost,
    level: readLevel ?? titleLevel,
    subs: List.unmodifiable(parsedSubs),
  );
}

String _reading(EchoOcrText reading) {
  if (!reading.score.isFinite || reading.score < _minimumScore) return '';
  // 截图 OCR 可能混用全角数字、百分号和空格。
  return String.fromCharCodes(
    reading.text.runes.map(
      (rune) => rune >= 0xff01 && rune <= 0xff5e ? rune - 0xfee0 : rune,
    ),
  ).replaceAll(_space, '');
}

String _identityKey(String value) =>
    value.replaceAll(_nameSeparators, '').toLowerCase();

String _label(EchoOcrText reading) {
  final label = _reading(reading).replaceAll(_labelEdge, '');
  return _statAliases[label] ?? label;
}

String? _parsePrimary(EchoOcrText reading, int? cost) {
  final type = _label(reading).replaceFirst(_primaryValueSuffix, '');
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

EchoScreenshotSub _parseSub(EchoOcrText label, EchoOcrText value) {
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

String? _parseSet(
  EchoEncyclopedia encyclopedia,
  EchoSpecies? species,
  EchoOcrText? reading,
) {
  final name = reading == null ? '' : _identityKey(_label(reading));
  final candidates = encyclopedia.sets.values.where(
    (set) => _identityKey(set.name) == name,
  );
  final candidate = candidates.singleOrNull;
  if (candidate == null) {
    return name.isEmpty || name == '全部' ? species?.setIds.singleOrNull : null;
  }
  return species == null || species.setIds.contains(candidate.id)
      ? candidate.id
      : null;
}
