import 'dart:convert';

import '../domain/echo_rolls.dart';
import '../domain/resource_preference.dart'
    show EchoTube, maxInventoryQuantity, resourceChoices, tubeExperience;
import '../domain/scoring.dart';

const maxLibraryBytes = 2 * 1024 * 1024;
const maxLoadoutCost = 12;

class LibraryChangedException extends FormatException {
  const LibraryChangedException(super.message);
}

class ResourceInventory {
  const ResourceInventory({required this.experience, required this.tuners})
    : tubes = const {};

  ResourceInventory.fromTubes({
    required Map<EchoTube, int> tubes,
    required this.tuners,
  }) : tubes = Map.unmodifiable(tubes),
       experience = tubeExperience(tubes) {
    if (tuners != null && (tuners! < 0 || tuners! > maxInventoryQuantity)) {
      throw const FormatException('背包调谐器数量超出范围');
    }
  }

  final int? experience;
  final int? tuners;
  final Map<EchoTube, int> tubes;

  Map<String, Object?> toJson() => {
    'experience': experience,
    'tuners': tuners,
    if (tubes.isNotEmpty)
      'tubes': {for (final entry in tubes.entries) entry.key.name: entry.value},
  };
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

List<Loadout> _snapshotLoadouts(Iterable<Loadout> loadouts) =>
    List.unmodifiable(
      loadouts.map(
        (loadout) => Loadout(
          characterId: loadout.characterId,
          presetFile: loadout.presetFile,
          slots: List.unmodifiable(loadout.slots),
          weaponId: loadout.weaponId,
        ),
      ),
    );

// 副词条列表也必须是快照，才能在只改配装或背包时安全复用声骸索引和 JSON。
class _EchoRecords {
  _EchoRecords(List<Echo> source, [_EchoRecords? previous])
    : items = List.unmodifiable([
        for (final echo in source)
          if (identical(previous?.byId[echo.id], echo))
            echo
          else
            Echo(
              id: echo.id,
              name: echo.name,
              cost: echo.cost,
              primary: echo.primary,
              mainValue: echo.mainValue,
              secondaryValue: echo.secondaryValue,
              sub: List.unmodifiable(echo.sub),
              catalogId: echo.catalogId,
              setId: echo.setId,
              setName: echo.setName,
            ),
      ]),
      _parsed = false;

  _EchoRecords.parsed(Map<String, Echo> index)
    : items = List.unmodifiable(index.values),
      _byId = index,
      _parsed = true;

  final List<Echo> items;
  final bool _parsed;
  Map<String, Echo>? _byId;
  Map<String, Echo> get byId =>
      _byId ??= {for (final echo in items) echo.id: echo};

  static Map<String, Object?> fields(Iterable<Echo> echoes) => {
    'format': Library.format,
    'version': Library.version,
    'echoes': echoes.map(_echoJson).toList(),
  };

  late final String validatedPrefix = _encodePrefix();
  late final int prefixBytes = utf8.encode(validatedPrefix).length;

  _EchoRecords checked() =>
      _parsed ? this : _EchoRecords.parsed(_parseEchoes(items.map(_echoJson)));

  String _encodePrefix() {
    final head = jsonEncode(fields(checked().items));
    // 与配装和资源字段拼成同一个对象。所有数据均交给 JSON 编码器转义。
    return '${head.substring(0, head.length - 1)},';
  }
}

class Library {
  Library({
    List<Echo> echoes = const [],
    List<Loadout> loadouts = const [],
    this.resourceMode,
    this.resourceInventory,
  }) : _records = _EchoRecords(echoes),
       loadouts = _snapshotLoadouts(loadouts);

  Library.empty() : this();

  Library._({
    required _EchoRecords records,
    required this.loadouts,
    required this.resourceMode,
    required this.resourceInventory,
  }) : _records = records;

  static const format = 'ww-echo-helper';
  static const version = 1;

  final _EchoRecords _records;
  List<Echo> get echoes => _records.items;
  final List<Loadout> loadouts;
  final String? resourceMode;
  final ResourceInventory? resourceInventory;

  Map<String, Echo> get _byId => _records.byId;

  Echo? echoById(String? id) => id == null || id.isEmpty ? null : _byId[id];

  // 重新载入后对象引用会变化，按档案里的完整字段判断能否继续编辑原件。
  bool containsUnchangedEcho(Echo original) {
    final current = echoById(original.id);
    if (identical(current, original)) return true;
    return current != null &&
        jsonEncode(_echoJson(current)) == jsonEncode(_echoJson(original));
  }

  // 同一件声骸可被多个角色或预设引用，改费后必须仍满足每一份配装。
  int maxCostForEcho(String id) {
    var limit = costs.last;
    for (final loadout in loadouts) {
      if (!loadout.slots.contains(id)) continue;
      var remaining = maxLoadoutCost;
      for (final slot in loadout.slots) {
        if (slot != null && slot != id) remaining -= _byId[slot]!.cost;
      }
      if (remaining < limit) limit = remaining;
      if (limit == costs.first) break;
    }
    return limit;
  }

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
  }) => Library._(
    records: echoes == null ? _records : _EchoRecords(echoes, _records),
    loadouts: loadouts == null ? this.loadouts : _snapshotLoadouts(loadouts),
    resourceMode: resourceMode ?? this.resourceMode,
    resourceInventory: resourceInventory ?? this.resourceInventory,
  );

  Map<String, Object?> toJson() => {
    ..._EchoRecords.fields(echoes),
    ..._otherFields(),
  };

  Map<String, Object?> _otherFields() => {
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

  String validatedJson(EchoCatalog catalog) {
    final prefix = _records.validatedPrefix;
    final checked = _parseDetails(_otherFields(), _records, catalog);
    final tail = jsonEncode(checked._otherFields()).substring(1);
    if (prefix.length + tail.length > maxLibraryBytes ~/ 3) {
      _checkSize(tail, bytesBefore: _records.prefixBytes);
    }
    return '$prefix$tail';
  }

  Library merge(Library incoming, EchoCatalog catalog) {
    final base = _parseDetails(_otherFields(), _records.checked(), catalog);
    final added = _parseDetails(
      incoming._otherFields(),
      incoming._records.checked(),
      catalog,
    );
    final loadoutsByKey = {
      for (final loadout in base.loadouts) loadout._key: loadout,
      for (final loadout in added.loadouts) loadout._key: loadout,
    };
    final merged = Library._(
      records: _EchoRecords.parsed({...base._byId, ...added._byId}),
      loadouts: List.unmodifiable(loadoutsByKey.values),
      resourceMode: added.resourceMode ?? base.resourceMode,
      resourceInventory: added.resourceInventory ?? base.resourceInventory,
    );
    // 同 ID 换件可能使原配装超出 COST，合并后的总大小也可能超限。
    merged.validatedJson(catalog);
    return merged;
  }
}

void _checkSize(String text, {int bytesBefore = 0}) {
  // UTF-16 的每个码元最多对应 3 个 UTF-8 字节，小档案无需分配字节副本。
  final remaining = maxLibraryBytes - bytesBefore;
  if (text.length <= remaining ~/ 3) return;
  if (text.length > remaining || utf8.encode(text).length > remaining) {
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
  if (echoValues is! List<Object?>) {
    throw const FormatException('声骸库必须包含声骸和角色配装列表');
  }
  final records = _EchoRecords.parsed(_parseEchoes(echoValues));
  return _parseDetails(raw, records, catalog);
}

Map<String, Echo> _parseEchoes(Iterable<Object?> echoValues) {
  final echoesById = <String, Echo>{};
  for (final value in echoValues) {
    final echo = _parseEcho(value);
    if (echoesById.containsKey(echo.id)) {
      throw FormatException('声骸 ID「${_errorLabel(echo.id)}」重复');
    }
    echoesById[echo.id] = echo;
  }
  return echoesById;
}

Library _parseDetails(
  Map<String, Object?> raw,
  _EchoRecords records,
  EchoCatalog catalog,
) {
  final loadoutValues = raw['loadouts'];
  if (loadoutValues is! List<Object?>) {
    throw const FormatException('声骸库必须包含声骸和角色配装列表');
  }
  final charactersById = {
    for (final character in catalog.characters) character.id: character,
  };
  final loadouts = <Loadout>[];
  final seen = <(int, String)>{};
  for (final value in loadoutValues) {
    final loadout = _parseLoadout(value, records.byId, charactersById);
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

  return Library._(
    records: records,
    loadouts: List.unmodifiable(loadouts),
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
        count > maxInventoryQuantity ||
        count != count.truncate()) {
      throw const FormatException('背包资源数量必须为非负安全整数或空值');
    }
    return count.toInt();
  }

  final experience = parseCount(raw['experience']);
  final tuners = parseCount(raw['tuners']);
  if (!raw.containsKey('tubes')) {
    return ResourceInventory(experience: experience, tuners: tuners);
  }
  final counts = raw['tubes'];
  if (counts is! Map<String, Object?>) {
    throw const FormatException('背包密音筒明细格式无效');
  }
  final tubes = <EchoTube, int>{};
  final byName = EchoTube.values.asNameMap();
  for (final entry in counts.entries) {
    final tube = byName[entry.key];
    final count = parseCount(entry.value);
    if (tube == null || count == null) {
      throw const FormatException('背包密音筒类型或数量无效');
    }
    tubes[tube] = count;
  }
  final inventory = ResourceInventory.fromTubes(tubes: tubes, tuners: tuners);
  if (inventory.experience != experience) {
    throw const FormatException('背包经验与密音筒数量不一致');
  }
  return inventory;
}

// 备份内的名称与 ID 可能包含换行或长文本，错误提示只显示可辨认的前缀。
String _errorLabel(String value) {
  final prefix = String.fromCharCodes(value.runes.take(32));
  final label = prefix.replaceAll(RegExp(r'\s+'), ' ');
  return prefix.length < value.length ? '$label…' : label;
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
  final nameOrId = trimmedName.isEmpty ? id : trimmedName;
  late final label = _errorLabel(nameOrId);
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
  String metadataError() => '声骸「$label」的图鉴信息无效';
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

String? _optionalMetadata(
  Map<String, Object?> raw,
  String key,
  String Function() error,
) {
  final value = raw[key];
  if (value == null) return null;
  if (value is! String || value.trim().isEmpty) {
    throw FormatException(error());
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
  if (totalCost > maxLoadoutCost) {
    throw FormatException(
      '${character.name}的配装合计 COST $totalCost，超过上限 $maxLoadoutCost',
    );
  }
  return Loadout(
    characterId: character.id,
    presetFile: presetFile,
    slots: List.unmodifiable(validatedSlots),
    weaponId: _optionalMetadata(
      raw,
      'weaponId',
      () => '${character.name}的配装包含无效的武器 ID',
    ),
  );
}
