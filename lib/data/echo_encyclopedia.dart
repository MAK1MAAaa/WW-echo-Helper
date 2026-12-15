import 'dart:collection';

import '../domain/scoring.dart' show Echo, costs;

class SonataSet {
  const SonataSet({required this.id, required this.name});

  final String id;
  final String name;
}

class EchoSpecies {
  const EchoSpecies({
    required this.id,
    required this.name,
    required this.cost,
    required this.setIds,
  });

  final String id;
  final String name;
  final int cost;
  final List<String> setIds;
}

class EchoEncyclopedia {
  EchoEncyclopedia._({
    required this.sets,
    required this.echoesById,
    required Map<String, SonataSet?> setsByName,
    required Map<(String, int), EchoSpecies?> echoesByNameAndCost,
  }) : echoes = List.unmodifiable(echoesById.values),
       _setsByName = setsByName,
       _echoesByNameAndCost = echoesByNameAndCost;

  factory EchoEncyclopedia.fromJson(Object? raw) {
    if (raw is! Map<String, Object?> ||
        raw['sets'] is! List<Object?> ||
        raw['echoes'] is! List<Object?>) {
      throw const FormatException('声骸图鉴格式无效');
    }

    final sets = <String, SonataSet>{};
    final setsByName = <String, SonataSet?>{};
    for (final item in raw['sets'] as List<Object?>) {
      if (item case {'id': final String id, 'name': final String name}
          when id.isNotEmpty && name.isNotEmpty && !sets.containsKey(id)) {
        final set = SonataSet(id: id, name: name);
        sets[id] = set;
        setsByName.update(name, (_) => null, ifAbsent: () => set);
      } else {
        throw const FormatException('合鸣套装图鉴含有无效或重复的条目');
      }
    }

    final echoes = <String, EchoSpecies>{};
    final echoesByNameAndCost = <(String, int), EchoSpecies?>{};
    for (final item in raw['echoes'] as List<Object?>) {
      if (item
          case {
            'id': final String id,
            'name': final String name,
            'cost': final int cost,
            'setIds': final List<Object?> setIds,
          }
          when id.isNotEmpty &&
              name.isNotEmpty &&
              costs.contains(cost) &&
              !echoes.containsKey(id) &&
              setIds.every((id) => id is String && sets.containsKey(id)) &&
              setIds.toSet().length == setIds.length) {
        final species = EchoSpecies(
          id: id,
          name: name,
          cost: cost,
          setIds: List.unmodifiable(setIds.cast<String>()),
        );
        echoes[id] = species;
        // 同名同 COST 可能指向多个物种，保留 null 表示无法识别旧档。
        echoesByNameAndCost.update(
          (name, cost),
          (_) => null,
          ifAbsent: () => species,
        );
      } else {
        throw const FormatException('声骸图鉴含有无效或重复的条目');
      }
    }
    if (sets.isEmpty || echoes.isEmpty) {
      throw const FormatException('声骸图鉴为空');
    }
    return EchoEncyclopedia._(
      sets: Map.unmodifiable(sets),
      setsByName: Map.unmodifiable(setsByName),
      echoesById: Map.unmodifiable(echoes),
      echoesByNameAndCost: Map.unmodifiable(echoesByNameAndCost),
    );
  }

  final Map<String, SonataSet> sets;
  final Map<String, SonataSet?> _setsByName;
  final Map<String, EchoSpecies> echoesById;
  final List<EchoSpecies> echoes;
  final Map<(String, int), EchoSpecies?> _echoesByNameAndCost;

  EchoSpecies? speciesOf(Echo echo) {
    final species = echo.catalogId == null
        ? _echoesByNameAndCost[(echo.name.trim(), echo.cost)]
        : echoesById[echo.catalogId];
    return species?.cost == echo.cost ? species : null;
  }

  String? defaultSetName(Echo echo) =>
      sets[speciesOf(echo)?.setIds.singleOrNull]?.name;

  // 展示可保留旧档中的未知套装名，效果计算仍只接受 setOf 校验过的套装。
  String? displaySetName(Echo echo) =>
      sets[echo.setId]?.name ??
      echo.setName ??
      (echo.setId == null ? defaultSetName(echo) : null);

  SonataSet? setOf(Echo echo) {
    final species = speciesOf(echo);
    if (echo.setId == null && echo.setName == null) {
      return sets[species?.setIds.singleOrNull];
    }
    final set = echo.setId != null
        ? sets[echo.setId]
        : _setsByName[echo.setName];
    if (species != null && !species.setIds.contains(set?.id)) return null;
    return set;
  }
}
