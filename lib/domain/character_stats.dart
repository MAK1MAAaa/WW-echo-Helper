import 'scoring.dart';
import 'weapon_catalog.dart';

class CharacterStats {
  CharacterStats._(this.base, this.nodes);

  final Map<String, double> base;
  final Map<String, double> nodes;
}

class CharacterStatsCatalog {
  CharacterStatsCatalog._(this.byId);

  factory CharacterStatsCatalog.fromJson(Object? raw) {
    if (raw is! Map<String, Object?> ||
        raw['characters'] is! Map<String, Object?>) {
      throw const FormatException('角色属性数据格式无效');
    }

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
  });

  final Map<String, double> base;
  final Map<String, double> weapon;
  final Map<String, double> nodes;
  final Map<String, double> echoes;
  final Map<String, double> total;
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
  // 武器基础攻击与角色基础攻击一起乘攻击百分比，固定词条随后相加。
  for (final entry in _scalingStats.entries) {
    final base =
        stats.base[entry.key]! + (entry.key == '攻击' ? weapon?.attack ?? 0 : 0);
    total[entry.key] =
        total[entry.key]! + base * (total[entry.value] ?? 0) / 100;
  }

  return CharacterPanel._(
    base: stats.base,
    weapon: Map.unmodifiable(weaponStats),
    nodes: stats.nodes,
    echoes: Map.unmodifiable(echoes),
    total: Map.unmodifiable(total),
  );
}
