import 'dart:convert';

import '../domain/echo_rolls.dart';
import '../domain/resource_preference.dart' show resourceChoices;
import '../domain/scoring.dart';

const maxLibraryBytes = 2 * 1024 * 1024;
const _maxSafeInteger = 9007199254740991;

class ResourceInventory {
  const ResourceInventory({required this.experience, required this.tuners});

  final int? experience;
  final int? tuners;

  Map<String, Object?> toJson() => {'experience': experience, 'tuners': tuners};
}

class Loadout {
  const Loadout({
    required this.characterId,
    required this.presetFile,
    required this.slots,
    this.weaponId,
  });

  final int characterId;
  final String presetFile;
  final List<String?> slots;
  final String? weaponId;

  (int, String) get _key => (characterId, presetFile);

  Map<String, Object?> toJson() => {
    'characterId': characterId,
    'presetFile': presetFile,
    'slots': slots,
    if (weaponId != null) 'weaponId': weaponId,
  };
}

class Library {
  Library({
    List<Echo> echoes = const [],
    List<Loadout> loadouts = const [],
    this.resourceMode,
    this.resourceInventory,
  }) : echoes = List.unmodifiable(echoes),
       loadouts = List.unmodifiable(loadouts);

  Library.empty() : this();

  static const format = 'ww-echo-helper';
  static const version = 1;

  final List<Echo> echoes;
  final List<Loadout> loadouts;
  final String? resourceMode;
  final ResourceInventory? resourceInventory;

  factory Library.parse(String text, EchoCatalog catalog) {
    _checkSize(text);
    final Object? raw;
    try {
      raw = jsonDecode(text.startsWith('\uFEFF') ? text.substring(1) : text);
    } on FormatException {
      throw const FormatException('文件内容不是有效的 JSON');
    }
    return _parseLibrary(raw, catalog);
  }

  Library copyWith({
    List<Echo>? echoes,
    List<Loadout>? loadouts,
    String? resourceMode,
    ResourceInventory? resourceInventory,
  }) => Library(
    echoes: echoes ?? this.echoes,
    loadouts: loadouts ?? this.loadouts,
    resourceMode: resourceMode ?? this.resourceMode,
    resourceInventory: resourceInventory ?? this.resourceInventory,
  );

  Map<String, Object?> toJson() => {
    'format': format,
    'version': version,
    'echoes': echoes.map(_echoJson).toList(),
    'loadouts': loadouts.map((loadout) => loadout.toJson()).toList(),
    if (resourceInventory != null)
      'resourceInventory': resourceInventory!.toJson(),
    if (resourceMode != null) 'resourceMode': resourceMode,
  };

  String serialize() {
    final text = jsonEncode(toJson());
    _checkSize(text);
    return text;
  }

  Library merge(Library incoming, EchoCatalog catalog) {
    final base = _parseLibrary(toJson(), catalog);
    final added = _parseLibrary(incoming.toJson(), catalog);
    final echoesById = {
      for (final echo in [...base.echoes, ...added.echoes]) echo.id: echo,
    };
    final loadoutsByKey = {
      for (final loadout in [...base.loadouts, ...added.loadouts])
        loadout._key: loadout,
    };
    final merged = Library(
      echoes: echoesById.values.toList(),
      loadouts: loadoutsByKey.values.toList(),
      resourceMode: added.resourceMode ?? base.resourceMode,
      resourceInventory: added.resourceInventory ?? base.resourceInventory,
    );
    return Library.parse(merged.serialize(), catalog);
  }
}

void _checkSize(String text) {
  if (text.length > maxLibraryBytes ||
      utf8.encode(text).length > maxLibraryBytes) {
    throw const FormatException('声骸库 JSON 超过 2 MiB');
  }
}

Map<String, Object?> _echoJson(Echo echo) => {
  'id': echo.id,
  'name': echo.name,
  'cost': echo.cost,
  'primary': echo.primary,
  'mainValue': echo.mainValue,
  'secondaryValue': echo.secondaryValue,
  'sub': echo.sub
      .map((prop) => {'stat': prop.stat, 'value': prop.value})
      .toList(),
  if (echo.catalogId != null) 'catalogId': echo.catalogId,
  if (echo.setId != null) 'setId': echo.setId,
  if (echo.setName != null) 'setName': echo.setName,
};

Library _parseLibrary(Object? raw, EchoCatalog catalog) {
  if (raw is! Map<String, Object?> ||
      raw['format'] != Library.format ||
      raw['version'] != Library.version) {
    throw const FormatException('文件格式或版本与声骸库不兼容');
  }
  final echoValues = raw['echoes'];
  final loadoutValues = raw['loadouts'];
  if (echoValues is! List<Object?> || loadoutValues is! List<Object?>) {
    throw const FormatException('声骸库必须包含声骸和角色配装列表');
  }

  final echoesById = <String, Echo>{};
  for (final value in echoValues) {
    final echo = _parseEcho(value);
    if (echoesById.containsKey(echo.id)) {
      throw FormatException('声骸 ID「${echo.id}」重复');
    }
    echoesById[echo.id] = echo;
  }

  final charactersById = {
    for (final character in catalog.characters) character.id: character,
  };
  final loadouts = <Loadout>[];
  final seen = <(int, String)>{};
  for (final value in loadoutValues) {
    final loadout = _parseLoadout(value, echoesById, charactersById);
    if (!seen.add(loadout._key)) throw const FormatException('同一个角色预设有多份配装');
    loadouts.add(loadout);
  }

  String? mode;
  if (raw.containsKey('resourceMode')) {
    final value = raw['resourceMode'];
    if (value is! String ||
        (value != 'auto' &&
            !resourceChoices.any((choice) => choice.id == value))) {
      throw const FormatException('资源倾向档位无效');
    }
    mode = value;
  }

  return Library(
    echoes: echoesById.values.toList(),
    loadouts: loadouts,
    resourceMode: mode,
    resourceInventory: raw.containsKey('resourceInventory')
        ? _parseInventory(raw['resourceInventory'])
        : null,
  );
}

ResourceInventory _parseInventory(Object? raw) {
  if (raw is! Map<String, Object?> ||
      !raw.containsKey('experience') ||
      !raw.containsKey('tuners')) {
    throw const FormatException('背包资源库存必须包含经验和调谐器数量');
  }

  int? parseCount(Object? count) {
    if (count == null) return null;
    if (count is! num ||
        !count.isFinite ||
        count < 0 ||
        count > _maxSafeInteger ||
        count != count.truncate()) {
      throw const FormatException('背包经验和调谐器数量必须为非负安全整数或空值');
    }
    return count.toInt();
  }

  return ResourceInventory(
    experience: parseCount(raw['experience']),
    tuners: parseCount(raw['tuners']),
  );
}

Echo _parseEcho(Object? raw) {
  if (raw is! Map<String, Object?>) {
    throw const FormatException('声骸必须含有有效 ID 和名称字段');
  }
  final id = raw['id'];
  final name = raw['name'];
  if (id is! String || id.trim().isEmpty || name is! String) {
    throw const FormatException('声骸必须含有有效 ID 和名称字段');
  }
  final trimmedName = name.trim();
  final label = trimmedName.isEmpty ? id : trimmedName;
  final cost = raw['cost'];
  final primary = raw['primary'];
  if (cost is! num ||
      !costs.contains(cost) ||
      primary is! String ||
      getMainMax(cost.toInt(), primary) == null) {
    throw FormatException('声骸「$label」的 COST 或主词条无效');
  }
  final mainValue = raw['mainValue'];
  final secondaryValue = raw['secondaryValue'];
  if (mainValue is! num ||
      !mainValue.isFinite ||
      mainValue < 0 ||
      secondaryValue is! num ||
      !secondaryValue.isFinite ||
      secondaryValue < 0) {
    throw FormatException('声骸「$label」的主词条数值必须为非负有限数');
  }
  final mainStats = getMainStats(cost.toInt(), primary);
  if (mainValue > mainStats[0].value || secondaryValue > mainStats[1].value) {
    throw FormatException('声骸「$label」的主词条数值超过该 COST 的满级值');
  }

  final sub = raw['sub'];
  if (sub is! List<Object?> || sub.length > 5) {
    throw FormatException('声骸「$label」的副词条必须为 0 至 5 条');
  }
  final used = <String>{};
  final substats = <StatValue>[];
  for (final prop in sub) {
    final stat = prop is Map<String, Object?> ? prop['stat'] : null;
    final tiers = stat is String ? substatRolls[stat] : null;
    if (prop is! Map<String, Object?> || stat is! String || tiers == null) {
      throw FormatException('声骸「$label」含有未知副词条');
    }
    if (!used.add(stat)) throw FormatException('声骸「$label」的副词条「$stat」重复');
    final value = prop['value'];
    if (value is! num || !tiers.any((tier) => tier.value == value)) {
      throw FormatException('声骸「$label」的副词条「$stat」数值不在有效档位内');
    }
    substats.add(StatValue(stat, value.toDouble()));
  }
  final metadataError = '声骸「$label」的图鉴信息无效';
  return Echo(
    id: id,
    name: trimmedName,
    cost: cost.toInt(),
    primary: primary,
    mainValue: mainValue.toDouble(),
    secondaryValue: secondaryValue.toDouble(),
    sub: List.unmodifiable(substats),
    catalogId: _optionalMetadata(raw, 'catalogId', metadataError),
    setId: _optionalMetadata(raw, 'setId', metadataError),
    setName: _optionalMetadata(raw, 'setName', metadataError),
  );
}

String? _optionalMetadata(Map<String, Object?> raw, String key, String error) {
  final value = raw[key];
  if (value == null) return null;
  if (value is! String || value.trim().isEmpty) {
    throw FormatException(error);
  }
  // 保留其他版本图鉴中可能尚未收录的条目，确保备份可导入。
  return value.trim();
}

Loadout _parseLoadout(
  Object? raw,
  Map<String, Echo> echoesById,
  Map<int, Character> charactersById,
) {
  final slots = raw is Map<String, Object?> ? raw['slots'] : null;
  if (raw is! Map<String, Object?> ||
      slots is! List<Object?> ||
      slots.length != 5) {
    throw const FormatException('角色配装必须包含五个槽位，空槽用 null 表示');
  }
  final id = raw['characterId'];
  final presetFile = raw['presetFile'];
  final character = id is num ? charactersById[id] : null;
  if (character == null ||
      presetFile is! String ||
      !character.presets.any((preset) => preset.file == presetFile)) {
    throw const FormatException('角色配装包含未知角色或预设');
  }

  final used = <String>{};
  final validatedSlots = <String?>[];
  var totalCost = 0;
  for (final slot in slots) {
    if (slot == null) {
      validatedSlots.add(null);
      continue;
    }
    final echo = slot is String ? echoesById[slot] : null;
    if (slot is! String || echo == null) {
      throw FormatException('${character.name}的配装引用了不存在的声骸');
    }
    if (!used.add(slot)) throw FormatException('${character.name}的配装重复装备同一个声骸');
    totalCost += echo.cost;
    validatedSlots.add(slot);
  }
  if (totalCost > 12)
    throw FormatException('${character.name}的配装合计 COST $totalCost，超过上限 12');
  return Loadout(
    characterId: character.id,
    presetFile: presetFile,
    slots: List.unmodifiable(validatedSlots),
    weaponId: _optionalMetadata(
      raw,
      'weaponId',
      '${character.name}的配装包含无效的武器 ID',
    ),
  );
}
