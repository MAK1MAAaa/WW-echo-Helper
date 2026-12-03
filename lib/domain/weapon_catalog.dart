import 'scoring.dart';

const _weaponTypes = {'长刃', '迅刀', '佩枪', '臂铠', '音感仪'};

class Weapon {
  const Weapon({
    required this.id,
    required this.name,
    required this.type,
    required this.rarity,
    required this.attack,
    this.secondary,
    this.signatureCharacterId,
  });

  final String id;
  final String name;
  final String type;
  final int rarity;
  final double attack;
  final StatValue? secondary;
  final int? signatureCharacterId;
}

class WeaponCatalog {
  WeaponCatalog._(this.characterTypes, this.byId, this._byType);

  factory WeaponCatalog.fromJson(Object? raw) {
    if (raw is! Map<String, Object?> ||
        raw['characterTypes'] is! Map<String, Object?> ||
        raw['weapons'] is! List<Object?>) {
      throw const FormatException('武器图鉴格式无效');
    }

    final characterTypes = <int, String>{};
    for (final entry
        in (raw['characterTypes'] as Map<String, Object?>).entries) {
      final characterId = int.tryParse(entry.key);
      final type = entry.value;
      if (characterId == null ||
          characterId <= 0 ||
          type is! String ||
          !_weaponTypes.contains(type) ||
          characterTypes.containsKey(characterId)) {
        throw FormatException('角色 ${entry.key} 的武器类型无效');
      }
      characterTypes[characterId] = type;
    }

    final weapons = <String, Weapon>{};
    for (final entry in raw['weapons'] as List<Object?>) {
      if (entry
          case {
            'id': final String id,
            'name': final String name,
            'type': final String type,
            'rarity': final int rarity,
            'attack': final num attack,
          }
          when id.trim().isNotEmpty &&
              name.trim().isNotEmpty &&
              _weaponTypes.contains(type) &&
              (rarity == 4 || rarity == 5) &&
              attack.isFinite &&
              attack > 0 &&
              !weapons.containsKey(id)) {
        final fields = entry as Map<String, Object?>;
        final signature = fields['signatureCharacterId'];
        if (signature != null &&
            (signature is! int || characterTypes[signature] != type)) {
          throw FormatException('武器 $name 的专武角色无效');
        }
        weapons[id] = Weapon(
          id: id,
          name: name,
          type: type,
          rarity: rarity,
          attack: attack.toDouble(),
          secondary: _secondary(fields['secondary']),
          signatureCharacterId: signature as int?,
        );
      } else {
        throw const FormatException('武器图鉴含有无效或重复的武器');
      }
    }
    if (characterTypes.isEmpty || weapons.isEmpty) {
      throw const FormatException('武器图鉴为空');
    }

    final sorted = weapons.values.toList()
      ..sort((a, b) {
        final byRarity = b.rarity.compareTo(a.rarity);
        return byRarity != 0 ? byRarity : a.name.compareTo(b.name);
      });
    return WeaponCatalog._(
      Map.unmodifiable(characterTypes),
      Map.unmodifiable(weapons),
      Map.unmodifiable({
        for (final type in _weaponTypes)
          type: List<Weapon>.unmodifiable(
            sorted.where((weapon) => weapon.type == type),
          ),
      }),
    );
  }

  final Map<int, String> characterTypes;
  final Map<String, Weapon> byId;
  final Map<String, List<Weapon>> _byType;

  List<Weapon> forCharacter(int characterId) =>
      _byType[characterTypes[characterId]] ?? const [];
}

StatValue? _secondary(Object? raw) {
  if (raw == null) return null;
  if (raw case {'stat': final String stat, 'value': final num value}
      when stat.trim().isNotEmpty && value.isFinite && value >= 0) {
    return StatValue(stat, value.toDouble());
  }
  throw const FormatException('武器副属性无效');
}
