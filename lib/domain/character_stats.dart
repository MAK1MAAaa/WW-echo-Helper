import 'loadout_effects.dart';
import 'scoring.dart';
import 'weapon_catalog.dart';

class CharacterStats {
  CharacterStats._(this.base, this.nodes, this.includedInherent);

  final Map<String, double> base;
  final Map<String, double> nodes;
  final Map<String, double> includedInherent;
}

class CharacterStatsCatalog {
  CharacterStatsCatalog._(this.byId);

  factory CharacterStatsCatalog.fromJson(Object? raw) {
    if (raw is! Map<String, Object?> ||
        raw['characters'] is! Map<String, Object?>) {
      throw const FormatException('角色属性数据格式无效');
    }

    final source = raw['source'];
    final included = source is Map<String, Object?>
        ? source['inherentBonuses']
        : null;
    final characters = <int, CharacterStats>{};
    final records = raw['characters'] as Map<String, Object?>;
    for (final entry in records.entries) {
      final id = int.tryParse(entry.key);
      final record = entry.value;
      if (id == null ||
          id <= 0 ||
          characters.containsKey(id) ||
          record is! Map<String, Object?>) {
        throw FormatException('角色属性条目「${entry.key}」无效');
      }

      final base = _statMap(record['base'], '角色 $id 基础属性');
      if (!_requiredBaseStats.every(base.containsKey)) {
        throw FormatException('角色 $id 缺少基础属性');
      }
      characters[id] = CharacterStats._(
        base,
        _statMap(record['nodes'], '角色 $id 技能节点'),
        included is Map<String, Object?> && included.containsKey(entry.key)
            ? _statMap(included[entry.key], '角色 $id 已计入的固有技能')
            : const {},
      );
    }
    return CharacterStatsCatalog._(Map.unmodifiable(characters));
  }

  final Map<int, CharacterStats> byId;
}

class CharacterPanel {
  CharacterPanel._({
    required this.base,
    required this.weapon,
    required this.nodes,
    required this.echoes,
    required this.total,
    required this.includedInherent,
    required Map<String, double> scalingBase,
  }) : _scalingBase = scalingBase;

  final Map<String, double> base;
  final Map<String, double> weapon;
  final Map<String, double> nodes;
  final Map<String, double> echoes;
  final Map<String, double> total;
  final Map<String, double> includedInherent;
  final Map<String, double> _scalingBase;
}

class CharacterBonusPreview {
  const CharacterBonusPreview._(this.total, this.byStat);

  final Map<String, double> total;
  final Map<String, Map<EffectSource, double>> byStat;
}

const _requiredBaseStats = {'生命', '攻击', '防御', '暴击', '暴击伤害', '共鸣效率'};
const _scalingStats = {'生命': '生命%', '攻击': '攻击%', '防御': '防御%'};

Map<String, double> _statMap(Object? raw, String label) {
  if (raw is! Map<String, Object?>) {
    throw FormatException('$label格式无效');
  }
  final stats = <String, double>{};
  for (final entry in raw.entries) {
    final value = entry.value;
    if (entry.key.trim().isEmpty || value is! num || !value.isFinite) {
      throw FormatException('$label的「${entry.key}」无效');
    }
    stats[entry.key] = value.toDouble();
  }
  return Map.unmodifiable(stats);
}

CharacterPanel calculateCharacterPanel(
  CharacterStats stats,
  Iterable<Echo?> equipped, {
  Weapon? weapon,
}) {
  final echoes = <String, double>{};
  for (final echo in equipped.whereType<Echo>()) {
    final mains = getMainStats(
      echo.cost,
      echo.primary,
      echo.mainValue,
      echo.secondaryValue,
    );
    for (final value in [...mains, ...echo.sub]) {
      echoes.update(
        value.stat,
        (current) => current + value.value,
        ifAbsent: () => value.value,
      );
    }
  }

  final weaponStats = <String, double>{if (weapon != null) '攻击': weapon.attack};
  if (weapon?.secondary case final secondary?) {
    weaponStats.update(
      secondary.stat,
      (value) => value + secondary.value,
      ifAbsent: () => secondary.value,
    );
  }
  final keys = {
    ...stats.base.keys,
    ...stats.nodes.keys,
    ...echoes.keys,
    ...weaponStats.keys,
  };
  final total = <String, double>{
    for (final stat in keys)
      stat:
          (stats.base[stat] ?? 0) +
          (weaponStats[stat] ?? 0) +
          (stats.nodes[stat] ?? 0) +
          (echoes[stat] ?? 0),
  };
  final scalingBase = {
    for (final stat in _scalingStats.keys)
      stat: stats.base[stat]! + (stat == '攻击' ? weapon?.attack ?? 0 : 0),
  };
  // 武器基础攻击与角色基础攻击一起乘攻击百分比，固定词条随后相加。
  for (final entry in _scalingStats.entries) {
    total[entry.key] =
        total[entry.key]! +
        scalingBase[entry.key]! * (total[entry.value] ?? 0) / 100;
  }

  return CharacterPanel._(
    base: stats.base,
    weapon: Map.unmodifiable(weaponStats),
    nodes: stats.nodes,
    echoes: Map.unmodifiable(echoes),
    total: Map.unmodifiable(total),
    includedInherent: stats.includedInherent,
    scalingBase: scalingBase,
  );
}

CharacterBonusPreview calculateCharacterBonuses(
  CharacterPanel panel,
  String element,
  Iterable<LoadoutEffectOwner> owners,
  Set<EffectTrigger> selected, {
  int resonanceLevel = 0,
}) {
  final bySource = <EffectSource, Map<String, double>>{};
  final conditionalInherent = <String, double>{};
  for (final owner in loadoutEffectsAtResonanceLevel(owners, resonanceLevel)) {
    for (final effect in owner.effects) {
      if (!owner.applies(effect, resonanceLevel: resonanceLevel)) continue;
      for (final bonus in owner.bonuses(effect)) {
        final conditional = bonus.condition != null;
        if (conditional && !selected.contains(owner.trigger(effect, bonus)))
          continue;
        final stat = bonus.stat == '全属性伤害加成' && element.isNotEmpty
            ? '${element}伤害加成'
            : bonus.stat;
        final values = owner.source == EffectSource.inherent && conditional
            ? conditionalInherent
            : bySource.putIfAbsent(owner.source, () => {});
        _add(values, stat, bonus.value);
      }
    }
  }

  final inherent = bySource.putIfAbsent(EffectSource.inherent, () => {});
  for (final entry in panel.includedInherent.entries) {
    // 旧面板已含这批常驻值，仅去除重复录入的同向常驻增益。
    final value = inherent[entry.key] ?? 0;
    if (value.sign == entry.value.sign && value != 0) {
      final overlap = value.abs() < entry.value.abs() ? value : entry.value;
      _add(inherent, entry.key, -overlap);
    }
  }
  for (final entry in conditionalInherent.entries) {
    _add(inherent, entry.key, entry.value);
  }

  final byStat = <String, Map<EffectSource, double>>{};
  final total = Map<String, double>.of(panel.total);
  for (final MapEntry(key: source, value: values) in bySource.entries) {
    for (final MapEntry(key: stat, value: percentStat)
        in _scalingStats.entries) {
      final value = values[percentStat] ?? 0;
      if (value != 0)
        _add(values, stat, panel._scalingBase[stat]! * value / 100);
    }
    for (final entry in values.entries) {
      if (entry.value.abs() < 1e-9) continue;
      (byStat[entry.key] ??= {})[source] = entry.value;
      _add(total, entry.key, entry.value);
    }
  }
  return CharacterBonusPreview._(total, byStat);
}

void _add(Map<String, double> values, String stat, double value) =>
    values.update(stat, (current) => current + value, ifAbsent: () => value);
