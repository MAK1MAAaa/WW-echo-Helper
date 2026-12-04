import '../data/echo_encyclopedia.dart';
import 'scoring.dart';
import 'weapon_catalog.dart';

enum EffectSource { inherent, weapon, sonata, echo, resonanceChain }

typedef EffectTrigger = ({
  EffectSource source,
  String ownerId,
  String effectId,
  String condition,
  String? exclusiveGroup,
});

class EffectBonus {
  const EffectBonus(
    this.stat,
    this.value, {
    this.condition,
    this.exclusiveGroup,
    this.characterIds = const [],
    this.excludedCharacterIds = const [],
    this.requiresEchoIds = const [],
    this.excludedEchoIds = const [],
  });

  final String stat;
  final double value;
  final String? condition;
  final String? exclusiveGroup;
  final List<int> characterIds;
  final List<int> excludedCharacterIds;
  final List<String> requiresEchoIds;
  final List<String> excludedEchoIds;

  bool appliesTo(int characterId, Set<String> equippedEchoIds) =>
      (characterIds.isEmpty || characterIds.contains(characterId)) &&
      !excludedCharacterIds.contains(characterId) &&
      (requiresEchoIds.isEmpty ||
          requiresEchoIds.any(equippedEchoIds.contains)) &&
      !excludedEchoIds.any(equippedEchoIds.contains);
}

class LoadoutEffect {
  const LoadoutEffect({
    required this.id,
    required this.name,
    required this.description,
    this.pieces,
    this.baseEchoId,
    this.resonanceLevel,
    this.replacesInherentEffectIds = const [],
    this.bonuses = const [],
  });

  final String id;
  final String name;
  final String description;
  final int? pieces;
  final String? baseEchoId;
  final int? resonanceLevel;
  final List<String> replacesInherentEffectIds;
  final List<EffectBonus> bonuses;
}

class LoadoutEffectOwner {
  const LoadoutEffectOwner({
    required this.source,
    required this.id,
    required this.name,
    required this.effects,
    required this.characterId,
    this.equippedEchoIds = const {},
    this.setCount = 0,
    this.slot,
  });

  final EffectSource source;
  final String id;
  final String name;
  final List<LoadoutEffect> effects;
  final int characterId;
  final Set<String> equippedEchoIds;
  final int setCount;
  final int? slot;

  bool applies(LoadoutEffect effect, {int resonanceLevel = 0}) =>
      switch (source) {
        EffectSource.sonata => setCount >= effect.pieces!,
        EffectSource.echo => slot == 0,
        EffectSource.resonanceChain =>
          effect.resonanceLevel != null &&
              resonanceLevel >= effect.resonanceLevel!,
        _ => true,
      };

  Iterable<EffectBonus> bonuses(LoadoutEffect effect) => effect.bonuses.where(
    (bonus) => bonus.appliesTo(characterId, equippedEchoIds),
  );

  EffectTrigger trigger(LoadoutEffect effect, EffectBonus bonus) => (
    source: source,
    ownerId: id,
    effectId: effect.id,
    condition: bonus.condition!,
    exclusiveGroup: bonus.exclusiveGroup,
  );

  Set<EffectTrigger> get triggers => triggersAtResonanceLevel(0);

  Set<EffectTrigger> triggersAtResonanceLevel(int resonanceLevel) => {
    for (final effect in effects)
      if (applies(effect, resonanceLevel: resonanceLevel))
        for (final bonus in bonuses(effect))
          if (bonus.condition != null) trigger(effect, bonus),
  };
}

Iterable<LoadoutEffectOwner> loadoutEffectsAtResonanceLevel(
  Iterable<LoadoutEffectOwner> owners,
  int resonanceLevel,
) sync* {
  final replaced = <int, Set<String>>{};
  for (final owner in owners) {
    if (owner.source != EffectSource.resonanceChain) continue;
    for (final effect in owner.effects) {
      if (owner.applies(effect, resonanceLevel: resonanceLevel) &&
          effect.replacesInherentEffectIds.isNotEmpty) {
        (replaced[owner.characterId] ??= {}).addAll(
          effect.replacesInherentEffectIds,
        );
      }
    }
  }
  for (final owner in owners) {
    final ids = replaced[owner.characterId];
    if (owner.source == EffectSource.inherent && ids != null) {
      yield LoadoutEffectOwner(
        source: owner.source,
        id: owner.id,
        name: owner.name,
        effects: [
          for (final effect in owner.effects)
            if (!ids.contains(effect.id)) effect,
        ],
        characterId: owner.characterId,
        equippedEchoIds: owner.equippedEchoIds,
      );
    } else {
      yield owner;
    }
  }
}

class LoadoutEffectsCatalog {
  const LoadoutEffectsCatalog.empty()
    : characters = const {},
      resonanceChains = const {},
      weapons = const {},
      sets = const {},
      echoes = const {};

  const LoadoutEffectsCatalog._(
    this.characters,
    this.resonanceChains,
    this.weapons,
    this.sets,
    this.echoes,
  );

  factory LoadoutEffectsCatalog.fromJson({
    required Object? characterData,
    required Object? weaponData,
    required Object? echoData,
  }) => LoadoutEffectsCatalog._(
    _readEffects(characterData, 'characters'),
    _readResonanceChains(characterData),
    _readEffects(weaponData, 'weapons'),
    _readEffects(echoData, 'sets'),
    _readEffects(echoData, 'echoes'),
  );

  final Map<String, List<LoadoutEffect>> characters;
  final Map<String, List<LoadoutEffect>> resonanceChains;
  final Map<String, List<LoadoutEffect>> weapons;
  final Map<String, List<LoadoutEffect>> sets;
  final Map<String, List<LoadoutEffect>> echoes;

  List<LoadoutEffectOwner> forLoadout(
    Character character,
    Weapon? weapon,
    List<Echo?> equipped,
    EchoEncyclopedia encyclopedia,
  ) {
    final setMembers = <SonataSet, Set<String>>{};
    final skills = <LoadoutEffectOwner>[];
    final speciesBySlot = [
      for (final echo in equipped)
        if (echo == null) null else encyclopedia.speciesOf(echo),
    ];
    final equippedEchoIds = {
      for (final species in speciesBySlot)
        if (species != null) species.id,
    };
    for (final (slot, echo) in equipped.indexed) {
      if (echo == null) continue;
      final species = speciesBySlot[slot];
      final sonata = encyclopedia.setOf(echo);
      final name = species?.name ?? echo.name.trim();
      final effects = echoes[species?.id] ?? const <LoadoutEffect>[];
      if (sonata != null && name.isNotEmpty) {
        // 异相是同种声骸的外观，合鸣件数按种类计算。
        final baseId = effects.firstOrNull?.baseEchoId;
        final baseName = encyclopedia.echoesById[baseId]?.name ?? name;
        (setMembers[sonata] ??= {}).add(
          baseName.replaceFirst(_phantomPrefix, ''),
        );
      }
      skills.add(
        LoadoutEffectOwner(
          source: EffectSource.echo,
          id: echo.id,
          name: name.isEmpty ? '${echo.cost}C 声骸' : name,
          effects: effects,
          characterId: character.id,
          equippedEchoIds: equippedEchoIds,
          slot: slot,
        ),
      );
    }

    return [
      LoadoutEffectOwner(
        source: EffectSource.inherent,
        id: '${character.id}',
        name: character.name,
        effects: characters['${character.id}'] ?? const [],
        characterId: character.id,
        equippedEchoIds: equippedEchoIds,
      ),
      if (weapon != null)
        LoadoutEffectOwner(
          source: EffectSource.weapon,
          id: weapon.id,
          name: weapon.name,
          effects: weapons[weapon.id] ?? const [],
          characterId: character.id,
          equippedEchoIds: equippedEchoIds,
        ),
      for (final MapEntry(key: set, value: members) in setMembers.entries)
        LoadoutEffectOwner(
          source: EffectSource.sonata,
          id: set.id,
          name: set.name,
          setCount: members.length,
          effects: sets[set.id] ?? const [],
          characterId: character.id,
          equippedEchoIds: equippedEchoIds,
        ),
      ...skills,
      if (resonanceChains['${character.id}'] case final effects?)
        LoadoutEffectOwner(
          source: EffectSource.resonanceChain,
          id: '${character.id}',
          name: character.name,
          effects: effects,
          characterId: character.id,
          equippedEchoIds: equippedEchoIds,
        ),
    ];
  }
}

final _phantomPrefix = RegExp(r'^异相\s*[·・：:]\s*');

Map<String, List<LoadoutEffect>> _readResonanceChains(Object? raw) =>
    raw is Map<String, Object?> && !raw.containsKey('resonanceChains')
    ? const {}
    : _readEffects(raw, 'resonanceChains');

Map<String, List<LoadoutEffect>> _readEffects(Object? raw, String group) {
  if (raw is! Map<String, Object?> || raw[group] is! Map<String, Object?>) {
    throw FormatException('$group 技能资料格式无效');
  }
  final output = <String, List<LoadoutEffect>>{};
  final resonance = group == 'resonanceChains';
  for (final entry in (raw[group] as Map<String, Object?>).entries) {
    final context = '$group/${entry.key}';
    final items = entry.value;
    if (items is! List<Object?>) throw FormatException('$context 技能列表无效');
    if (resonance && items.length != 6) {
      throw FormatException('$context 应包含 6 个共鸣链节点');
    }
    final ids = <String>{};
    output[entry.key] = List.unmodifiable([
      for (final (index, item) in items.indexed)
        _readEffect(
          item,
          context,
          group == 'sets',
          ids,
          resonanceLevel: resonance ? index + 1 : null,
        ),
    ]);
  }
  return Map.unmodifiable(output);
}

LoadoutEffect _readEffect(
  Object? raw,
  String context,
  bool sonata,
  Set<String> ids, {
  int? resonanceLevel,
}) {
  if (raw is! Map<String, Object?> ||
      raw['id'] is! String ||
      raw['name'] is! String ||
      raw['description'] is! String) {
    throw FormatException('$context 技能内容无效');
  }
  final id = raw['id'] as String;
  final name = raw['name'] as String;
  final description = raw['description'] as String;
  final pieces = raw['pieces'];
  final baseId = raw['baseEchoId'];
  final replaced = raw['replacesInherentEffectIds'];
  final bonuses = raw['bonuses'] ?? const <Object?>[];
  if (!ids.add(id) ||
      id.isEmpty ||
      name.isEmpty ||
      description.isEmpty ||
      (sonata && (pieces is! int || pieces < 1 || pieces > 5)) ||
      (!sonata && pieces != null) ||
      (baseId != null && baseId is! String) ||
      (resonanceLevel == null && replaced != null) ||
      bonuses is! List<Object?>) {
    throw FormatException('$context/$id 技能资料无效');
  }
  return LoadoutEffect(
    id: id,
    name: name,
    description: description,
    pieces: pieces as int?,
    baseEchoId: baseId as String?,
    resonanceLevel: resonanceLevel,
    replacesInherentEffectIds: _stringIds(replaced, '$context/$id', '替换固有技能'),
    bonuses: List.unmodifiable([
      for (final bonus in bonuses) _readBonus(bonus, '$context/$id'),
    ]),
  );
}

EffectBonus _readBonus(Object? raw, String context) {
  if (raw case {'stat': final String stat, 'value': final num value}
      when stat.isNotEmpty && value.isFinite) {
    final attributes = raw as Map<String, Object?>;
    final condition = attributes['condition'];
    final group = attributes['exclusiveGroup'];
    if ((condition == null ||
            (condition is String && condition.trim().isNotEmpty)) &&
        (group == null ||
            (condition != null &&
                group is String &&
                group.trim().isNotEmpty))) {
      return EffectBonus(
        stat,
        value.toDouble(),
        condition: condition as String?,
        exclusiveGroup: group as String?,
        characterIds: _roleIds(attributes['characterIds'], context),
        excludedCharacterIds: _roleIds(
          attributes['excludedCharacterIds'],
          context,
        ),
        requiresEchoIds: _stringIds(
          attributes['requiresEchoIds'],
          context,
          '适用声骸',
        ),
        excludedEchoIds: _stringIds(
          attributes['excludedEchoIds'],
          context,
          '适用声骸',
        ),
      );
    }
  }
  throw FormatException('$context 属性加成无效');
}

List<String> _stringIds(Object? raw, String context, String label) {
  if (raw == null) return const [];
  if (raw is List<Object?> &&
      raw.every((id) => id is String && id.isNotEmpty)) {
    return List.unmodifiable(raw.cast<String>());
  }
  throw FormatException('$context $label无效');
}

List<int> _roleIds(Object? raw, String context) {
  if (raw == null) return const [];
  if (raw is List<Object?> && raw.every((id) => id is int && id > 0)) {
    return List.unmodifiable(raw.cast<int>());
  }
  throw FormatException('$context 适用角色无效');
}
