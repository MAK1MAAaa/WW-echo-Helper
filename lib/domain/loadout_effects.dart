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

class SonataSlotConflict {
  const SonataSlotConflict({
    required this.set,
    required this.speciesKey,
    required this.conflictingSlots,
  });

  final SonataSet set;
  final String speciesKey;
  final List<int> conflictingSlots;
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
    int? equippedSetCount,
    this.duplicateSpecies = const [],
    this.slot,
  }) : equippedSetCount = equippedSetCount ?? setCount;

  final EffectSource source;
  final String id;
  final String name;
  final List<LoadoutEffect> effects;
  final int characterId;
  final Set<String> equippedEchoIds;
  final int setCount;
  final int equippedSetCount;
  final List<String> duplicateSpecies;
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

  String? echoSpeciesKey(Echo echo, EchoEncyclopedia encyclopedia) {
    final species = encyclopedia.speciesOf(echo);
    final baseId = species == null
        ? null
        : echoes[species.id]?.firstOrNull?.baseEchoId;
    final rawName =
        encyclopedia.echoesById[baseId]?.name ??
        species?.name ??
        echo.name.trim();
    final canonical = canonicalEchoSpeciesName(rawName);
    return canonical.isEmpty ? null : canonical;
  }

  Map<(SonataSet, String), List<int>> _sonataGroups(
    List<Echo?> equipped,
    EchoEncyclopedia encyclopedia, {
    int? excludeSlot,
  }) {
    final groups = <(SonataSet, String), List<int>>{};
    for (final (slot, echo) in equipped.indexed) {
      if (slot == excludeSlot || echo == null) continue;
      final set = encyclopedia.setOf(echo);
      if (set == null) continue;
      final key = echoSpeciesKey(echo, encyclopedia);
      if (key != null) (groups[(set, key)] ??= []).add(slot);
    }
    return groups;
  }

  Map<int, SonataSlotConflict> sonataDuplicates(
    List<Echo?> equipped,
    EchoEncyclopedia encyclopedia,
  ) {
    final conflicts = <int, SonataSlotConflict>{};
    final groups = _sonataGroups(equipped, encyclopedia);
    for (final MapEntry(key: (set, speciesKey), value: slots)
        in groups.entries) {
      if (slots.length < 2) continue;
      for (final slot in slots) {
        conflicts[slot] = SonataSlotConflict(
          set: set,
          speciesKey: speciesKey,
          conflictingSlots: List<int>.unmodifiable([
            for (final other in slots)
              if (other != slot) other,
          ]),
        );
      }
    }
    return Map<int, SonataSlotConflict>.unmodifiable(conflicts);
  }

  // 同一次选槽只解析一次其余装备，所有候选共用不可变的冲突信息。
  SonataSlotConflict? Function(Echo) sonataConflictLookup(
    List<Echo?> equipped,
    int targetSlot,
    EchoEncyclopedia encyclopedia,
  ) {
    final groups = _sonataGroups(
      equipped,
      encyclopedia,
      excludeSlot: targetSlot,
    );
    if (groups.isEmpty) return (_) => null;
    final bySet = <SonataSet, Map<String, SonataSlotConflict>>{};
    for (final MapEntry(key: (set, speciesKey), value: slots)
        in groups.entries) {
      (bySet[set] ??= {})[speciesKey] = SonataSlotConflict(
        set: set,
        speciesKey: speciesKey,
        conflictingSlots: List.unmodifiable(slots),
      );
    }
    return (candidate) {
      final conflicts = bySet[encyclopedia.setOf(candidate)];
      return conflicts?[echoSpeciesKey(candidate, encyclopedia)];
    };
  }

  SonataSlotConflict? sonataConflictForCandidate(
    Echo candidate,
    List<Echo?> equipped,
    int targetSlot,
    EchoEncyclopedia encyclopedia,
  ) => sonataConflictLookup(equipped, targetSlot, encyclopedia)(candidate);

  List<LoadoutEffectOwner> forLoadout(
    Character character,
    Weapon? weapon,
    List<Echo?> equipped,
    EchoEncyclopedia encyclopedia,
  ) {
    final setSpeciesCounts = <SonataSet, Map<String, int>>{};
    final skills = <LoadoutEffectOwner>[];
    final speciesBySlot = [
      for (final echo in equipped)
        if (echo == null) null else encyclopedia.speciesOf(echo),
    ];
    final equippedEchoIds = <String>{
      for (final species in speciesBySlot)
        if (species != null) ...[
          species.id,
          if (echoes[species.id]?.firstOrNull?.baseEchoId case final baseId?)
            baseId,
        ],
    };
    for (final (slot, echo) in equipped.indexed) {
      if (echo == null) continue;
      final species = speciesBySlot[slot];
      final sonata = encyclopedia.setOf(echo);
      final name = species?.name ?? echo.name.trim();
      final effects = echoes[species?.id] ?? const <LoadoutEffect>[];
      final speciesKey = echoSpeciesKey(echo, encyclopedia);
      if (sonata != null && speciesKey != null) {
        // 异相是同种声骸的外观，合鸣件数按种类去重计数；其他前缀视为不同声骸。
        final counts = setSpeciesCounts.putIfAbsent(sonata, () => {});
        counts[speciesKey] = (counts[speciesKey] ?? 0) + 1;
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
      for (final MapEntry(key: set, value: counts) in setSpeciesCounts.entries)
        LoadoutEffectOwner(
          source: EffectSource.sonata,
          id: set.id,
          name: set.name,
          setCount: counts.length,
          equippedSetCount: counts.values.fold<int>(
            0,
            (sum, count) => sum + count,
          ),
          duplicateSpecies: List<String>.unmodifiable([
            for (final item in counts.entries)
              if (item.value > 1) item.key,
          ]),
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

final _phantomPrefix = RegExp(r'^异相(?:\s*[·・：:_-]\s*|\s*)');

String canonicalEchoSpeciesName(String name) {
  final trimmed = name.trim();
  if (trimmed.isEmpty) return '';
  final stripped = trimmed.replaceFirst(_phantomPrefix, '').trim();
  return stripped.isEmpty ? trimmed : stripped;
}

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
