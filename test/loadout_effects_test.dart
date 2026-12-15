import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/data/echo_encyclopedia.dart';
import 'package:ww_echo_helper/domain/character_stats.dart';
import 'package:ww_echo_helper/domain/loadout_effects.dart';
import 'package:ww_echo_helper/domain/scoring.dart';
import 'package:ww_echo_helper/domain/weapon_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('额外面板分别列出四个来源，攻击百分比基于角色和武器的基础攻击', () {
    final equipped = [_firstEcho, _otherEcho];
    final panel = calculateCharacterPanel(_stats, equipped, weapon: _weapon);
    final owners = _effects.forLoadout(_role, _weapon, equipped, _encyclopedia);
    final trigger = owners.first.triggers.single;

    final defaultPreview = calculateCharacterBonuses(
      panel,
      _role.attr,
      owners,
      {},
    );
    expect(panel.total['攻击'], 1433);
    expect(defaultPreview.total['攻击'], 1838);
    expect(defaultPreview.byStat['攻击'], {
      EffectSource.weapon: 90,
      EffectSource.sonata: 180,
      EffectSource.echo: 135,
    });

    final preview = calculateCharacterBonuses(panel, _role.attr, owners, {
      trigger,
    });
    expect(preview.total['攻击'], 1883);
    expect(preview.byStat['攻击'], {
      EffectSource.inherent: 45,
      EffectSource.weapon: 90,
      EffectSource.sonata: 180,
      EffectSource.echo: 135,
    });
    expect(panel.total['攻击'], 1433);
  });

  test('已计入原面板的固有常驻加成不会累加第二次，全属性伤害计入当前元素', () {
    final panel = calculateCharacterPanel(_stats, [], weapon: _weapon);
    final owners = _effects.forLoadout(_role, _weapon, [], _encyclopedia);
    final preview = calculateCharacterBonuses(panel, _role.attr, owners, {});

    expect(panel.total['冷凝伤害加成'], 15);
    expect(preview.total['冷凝伤害加成'], 27);
    expect(preview.byStat['冷凝伤害加成'], {EffectSource.weapon: 12});
    expect(preview.total['全属性伤害加成'], isNull);
  });

  test('套装按不同种声骸计数，条件满足后只计入首位声骸的技能', () {
    const phantom = Echo(
      id: 'phantom-copy',
      name: '异相·样例首领',
      cost: 4,
      primary: '暴击',
      mainValue: 0,
      secondaryValue: 0,
      sub: [],
      catalogId: 'phantom',
    );

    CharacterBonusPreview previewFor(List<Echo?> equipped) =>
        calculateCharacterBonuses(
          calculateCharacterPanel(_stats, equipped),
          _role.attr,
          _effects.forLoadout(_role, null, equipped, _encyclopedia),
          {},
        );

    expect(previewFor([_firstEcho, phantom]).byStat['攻击%'], {
      EffectSource.echo: 15,
    });
    expect(previewFor([_firstEcho, _otherEcho]).byStat['攻击%'], {
      EffectSource.sonata: 20,
      EffectSource.echo: 15,
    });
    expect(previewFor([null, _firstEcho, _otherEcho]).byStat['攻击%'], {
      EffectSource.sonata: 20,
    });
  });

  group('图鉴声骸与合鸣同种判定', () {
    late EchoEncyclopedia encyclopedia;
    late LoadoutEffectsCatalog effects;

    setUpAll(() async {
      final [echoData, catalogData] = await Future.wait([
        _asset('loadout_echo_effects'),
        _asset('echo_catalog'),
      ]);
      encyclopedia = EchoEncyclopedia.fromJson(catalogData);
      effects = LoadoutEffectsCatalog.fromJson(
        characterData: {'characters': <String, Object?>{}},
        weaponData: {'weapons': <String, Object?>{}},
        echoData: echoData,
      );
    });

    Echo catalogEcho(String id, {String? setId}) {
      final species = encyclopedia.echoesById[id]!;
      return Echo(
        id: id,
        name: species.name,
        cost: species.cost,
        primary: '暴击',
        mainValue: 0,
        secondaryValue: 0,
        sub: [],
        catalogId: id,
        setId: setId,
      );
    }

    Iterable<LoadoutEffectOwner> sonatas(List<Echo?> equipped) => effects
        .forLoadout(_role, null, equipped, encyclopedia)
        .where((owner) => owner.source == EffectSource.sonata);

    test('无冠者与有无分隔符的异相仅计为沉日劫明一件', () {
      final original = catalogEcho('6000042');
      const oldPhantom = Echo(
        id: 'old-phantom',
        name: '异相无冠者',
        cost: 4,
        primary: '暴击',
        mainValue: 0,
        secondaryValue: 0,
        sub: [],
        setName: '沉日劫明',
      );

      for (final phantom in [catalogEcho('6010042'), oldPhantom]) {
        final equipped = [original, null, phantom];
        final sonata = sonatas(equipped).single;
        expect(sonata.name, '沉日劫明');
        expect(sonata.setCount, 1);
        expect(sonata.equippedSetCount, 2);
        expect(sonata.duplicateSpecies, ['无冠者']);
        expect(sonata.effects.where(sonata.applies), isEmpty);

        final conflicts = effects.sonataDuplicates(equipped, encyclopedia);
        expect(conflicts.keys, unorderedEquals([0, 2]));
        expect(conflicts[0]!.conflictingSlots, [2]);
        expect(conflicts[2]!.conflictingSlots, [0]);
        expect(conflicts[2]!.speciesKey, '无冠者');
      }
    });

    test('无冠者和梦魇·无冠者可同时计数，异相只匹配梦魇本体', () {
      final original = catalogEcho('6000042');
      final nightmare = catalogEcho('6000090');
      final phantom = catalogEcho('6010090');
      final equipped = [original, nightmare];
      final sonata = sonatas(equipped).single;

      expect(sonata.setCount, 2);
      expect(sonata.equippedSetCount, 2);
      expect(sonata.duplicateSpecies, isEmpty);
      expect(sonata.effects.where(sonata.applies).map((e) => e.pieces), [2]);
      expect(effects.sonataDuplicates(equipped, encyclopedia), isEmpty);
      expect(
        effects.sonataDuplicates([original, phantom], encyclopedia),
        isEmpty,
      );

      final conflict = effects.sonataConflictForCandidate(
        phantom,
        [...equipped, null],
        2,
        encyclopedia,
      )!;
      expect(conflict.set.name, '沉日劫明');
      expect(conflict.speciesKey, '梦魇·无冠者');
      expect(conflict.conflictingSlots, [1]);
      expect(
        effects.sonataConflictForCandidate(phantom, equipped, 1, encyclopedia),
        isNull,
      );
      expect(sonatas([nightmare, phantom]).single.duplicateSpecies, ['梦魇·无冠者']);
    });

    test('选槽排除当前槽，按顺序返回同套装的全部冲突槽位', () {
      final reference = catalogEcho('6000194', setId: '27');
      final phantom = catalogEcho('6010194', setId: '27');
      final otherSet = catalogEcho('6010194', setId: '28');
      final equipped = [reference, null, otherSet, phantom, reference];
      final check = effects.sonataConflictLookup(equipped, 3, encyclopedia);
      expect(check(phantom)?.conflictingSlots, [0, 4]);
      expect(check(reference)?.conflictingSlots, [0, 4]);
      expect(check(otherSet)?.conflictingSlots, [2]);
      expect(check(catalogEcho('6000194')), isNull);
      expect(check(catalogEcho('6000042')), isNull);
    });

    test('冠顶苍隼通过原型映射去重，分属不同合鸣时各计一件', () {
      final reference = catalogEcho('6000194', setId: '27');
      final sameSetPhantom = catalogEcho('6010194', setId: '27');
      final otherSetPhantom = catalogEcho('6010194', setId: '28');

      final duplicates = sonatas([reference, sameSetPhantom]).single;
      expect(duplicates.setCount, 1);
      expect(duplicates.equippedSetCount, 2);
      expect(duplicates.duplicateSpecies, ['共鸣回响·冠顶苍隼']);
      final phasedOnly = sonatas([sameSetPhantom]).single;
      expect(phasedOnly.equippedEchoIds, {'6010194', '6000194'});

      final equipped = [reference, otherSetPhantom];
      final counts = sonatas(equipped);
      expect(counts.map((owner) => (owner.id, owner.setCount)), [
        ('27', 1),
        ('28', 1),
      ]);
      expect(counts.expand((owner) => owner.duplicateSpecies), isEmpty);
      expect(effects.sonataDuplicates(equipped, encyclopedia), isEmpty);
      expect(
        effects.sonataConflictForCandidate(
          otherSetPhantom,
          [reference, null],
          1,
          encyclopedia,
        ),
        isNull,
      );
    });

    test('双极及小翼龙前缀在同类套装中保留完整名称', () {
      for (final (left, right, setId) in [
        ('6000179', '6000180', '26'),
        ('6000101', '6000102', '16'),
      ]) {
        final equipped = [
          catalogEcho(left, setId: setId),
          catalogEcho(right, setId: setId),
        ];
        final sonata = sonatas(equipped).single;
        expect(sonata.setCount, 2);
        expect(sonata.equippedSetCount, 2);
        expect(sonata.duplicateSpecies, isEmpty);
        expect(effects.sonataDuplicates(equipped, encyclopedia), isEmpty);
        for (final echo in equipped) {
          expect(effects.echoSpeciesKey(echo, encyclopedia), echo.name);
        }
      }
    });

    test('异相·双极·渊陨重锋在长路启航之星中与本体只计一件', () {
      final original = catalogEcho('6000180', setId: '27');
      final phantom = catalogEcho('6010180', setId: '27');
      final sonata = sonatas([original, phantom]).single;

      expect(encyclopedia.setOf(phantom)?.name, '长路启航之星');
      expect(sonata.setCount, 1);
      expect(sonata.equippedSetCount, 2);
      expect(sonata.duplicateSpecies, ['双极·渊陨重锋']);
    });

    test('全部 42 个图鉴异相均与已有原型使用相同的套装和物种键', () {
      final phantoms = encyclopedia.echoes.where(
        (species) => species.name.startsWith('异相'),
      );
      expect(phantoms, hasLength(42));
      for (final phantom in phantoms) {
        final baseId = effects.echoes[phantom.id]!.first.baseEchoId;
        final original = encyclopedia.echoesById[baseId];
        expect(original, isNotNull, reason: phantom.name);
        expect(phantom.setIds, original!.setIds, reason: phantom.name);
        expect(
          effects.echoSpeciesKey(catalogEcho(phantom.id), encyclopedia),
          original.name,
          reason: phantom.name,
        );
      }
    });
  });

  test('角色限定加成只对适用角色生效，并只提供其可用的条件选项', () {
    const otherRole = Character(
      id: 1302,
      name: '另一个角色',
      attr: '导电',
      presets: [],
    );
    List<LoadoutEffectOwner> ownersFor(Character role) =>
        _effects.forLoadout(role, null, [_firstEcho], _encyclopedia);

    final allowed = ownersFor(_role);
    final excluded = ownersFor(otherRole);
    final panel = calculateCharacterPanel(_stats, [_firstEcho]);
    final ownTrigger = allowed.last.triggers.single;
    expect(excluded.last.triggers, isEmpty);
    expect(
      calculateCharacterBonuses(panel, _role.attr, allowed, {}).byStat['暴击'],
      isNull,
    );
    expect(
      calculateCharacterBonuses(panel, _role.attr, allowed, {
        ownTrigger,
      }).byStat['暴击'],
      {EffectSource.echo: 4},
    );
    expect(
      calculateCharacterBonuses(panel, otherRole.attr, excluded, {
        ownTrigger,
      }).byStat['暴击'],
      isNull,
    );
  });

  test('共鸣链依序解锁，锁定节点的加成不生效，已替换的固有技能不叠加', () {
    final effects = LoadoutEffectsCatalog.fromJson(
      characterData: {
        'characters': {
          '1102': [
            _effect('固有技能', [
              {'stat': '暴击', 'value': 8, 'condition': '变奏后'},
            ]),
          ],
        },
        'resonanceChains': {
          '1102': [
            _effect('一链', [
              {'stat': '攻击%', 'value': 10},
            ]),
            {
              ..._effect('二链', [
                {'stat': '暴击', 'value': 8, 'condition': '入场后'},
              ]),
              'replacesInherentEffectIds': ['固有技能'],
            },
            _effect('三链', []),
            _effect('四链', []),
            _effect('五链', []),
            _effect('六链', [
              {'stat': '攻击%', 'value': 20},
            ]),
          ],
        },
      },
      weaponData: {'weapons': <String, Object?>{}},
      echoData: {'sets': <String, Object?>{}, 'echoes': <String, Object?>{}},
    );
    final owners = effects.forLoadout(_role, _weapon, [], _encyclopedia);
    final owner = owners.singleWhere(
      (owner) => owner.source == EffectSource.resonanceChain,
    );
    expect(owner.effects.map((effect) => effect.resonanceLevel), [
      1,
      2,
      3,
      4,
      5,
      6,
    ]);
    expect(owner.triggers, isEmpty);
    expect(owner.triggersAtResonanceLevel(1), isEmpty);
    final trigger = owner.triggersAtResonanceLevel(2).single;
    final inherentTrigger = owners.first.triggers.single;
    expect(loadoutEffectsAtResonanceLevel(owners, 2).first.triggers, isEmpty);

    final panel = calculateCharacterPanel(_stats, [], weapon: _weapon);
    CharacterBonusPreview preview(int level, Set<EffectTrigger> selected) =>
        calculateCharacterBonuses(
          panel,
          _role.attr,
          owners,
          selected,
          resonanceLevel: level,
        );

    expect(preview(0, {trigger}).byStat, isEmpty);
    expect(preview(1, {inherentTrigger}).byStat['暴击'], {
      EffectSource.inherent: 8,
    });
    expect(preview(1, {trigger}).byStat['暴击'], isNull);
    expect(preview(2, {}).byStat['暴击'], isNull);
    expect(preview(2, {trigger}).byStat['攻击'], {
      EffectSource.resonanceChain: 90,
    });
    expect(preview(2, {trigger, inherentTrigger}).total['暴击'], 13);
    expect(preview(6, {trigger}).byStat['攻击'], {
      EffectSource.resonanceChain: 270,
    });
  });

  test('内置技能说明和套装效果覆盖角色及武器、声骸图鉴', () async {
    final [
      characterData,
      weaponData,
      echoData,
      scoring,
      weapons,
      encyclopedia,
    ] = await Future.wait([
      _asset('loadout_character_effects'),
      _asset('loadout_weapon_effects'),
      _asset('loadout_echo_effects'),
      _asset('loping151_builtin_weights').then(EchoCatalog.fromJson),
      _asset('weapon_catalog').then(WeaponCatalog.fromJson),
      _asset('echo_catalog').then(EchoEncyclopedia.fromJson),
    ]);
    final effects = LoadoutEffectsCatalog.fromJson(
      characterData: characterData,
      weaponData: weaponData,
      echoData: echoData,
    );

    expect(
      effects.characters.keys,
      unorderedEquals(
        (scoring as EchoCatalog).characters.map((role) => '${role.id}'),
      ),
    );
    expect(
      effects.resonanceChains.keys,
      unorderedEquals(effects.characters.keys),
    );
    for (final entry in effects.resonanceChains.entries) {
      final inherentIds = effects.characters[entry.key]!.map(
        (effect) => effect.id,
      );
      for (final node in entry.value) {
        expect(inherentIds, containsAll(node.replacesInherentEffectIds));
      }
    }
    expect(
      effects.weapons.keys,
      unorderedEquals((weapons as WeaponCatalog).byId.keys),
    );
    final echoes = encyclopedia as EchoEncyclopedia;
    expect(effects.echoes.keys, unorderedEquals(echoes.echoesById.keys));
    expect(effects.sets.keys, unorderedEquals(echoes.sets.keys));
    expect(
      effects.characters['1603']!.map((effect) => effect.name),
      containsAll(['温床', '侵占']),
    );

    final signature = effects.weapons['21050116']!.single;
    expect(signature.description, contains('全属性伤害加成提升12%'));
    expect(
      signature.bonuses.map((bonus) => (bonus.stat, bonus.value)),
      contains(('全属性伤害加成', 12)),
    );
    expect(effects.echoes['6000052']!.single.description, contains('共鸣能量'));
    expect(
      effects.sets['8']!.map((effect) => effect.pieces),
      unorderedEquals([2, 5]),
    );
  });
}

Future<Object?> _asset(String name) async =>
    jsonDecode(await rootBundle.loadString('data/$name.json'));

const _role = Character(id: 1102, name: '散华', attr: '冷凝', presets: []);
const _weapon = Weapon(
  id: 'sword',
  name: '样例迅刀',
  type: '迅刀',
  rarity: 5,
  attack: 500,
  secondary: StatValue('攻击%', 20),
);
const _firstEcho = Echo(
  id: 'first-echo',
  name: '样例首领',
  cost: 4,
  primary: '暴击',
  mainValue: 0,
  secondaryValue: 150,
  sub: [],
);
const _otherEcho = Echo(
  id: 'other-echo',
  name: '第二种声骸',
  cost: 4,
  primary: '暴击',
  mainValue: 0,
  secondaryValue: 75,
  sub: [],
  catalogId: 'other',
  setId: 'sonata',
);

final _stats = CharacterStatsCatalog.fromJson({
  'source': {
    'inherentBonuses': {
      '1102': {'冷凝伤害加成': 15},
    },
  },
  'characters': {
    '1102': {
      'base': {
        '生命': 10000,
        '攻击': 400,
        '防御': 1000,
        '暴击': 5,
        '暴击伤害': 150,
        '共鸣效率': 100,
      },
      'nodes': {'攻击': 20, '攻击%': 12, '冷凝伤害加成': 15},
    },
  },
}).byId[_role.id]!;

final _encyclopedia = EchoEncyclopedia.fromJson({
  'sets': [
    {'id': 'sonata', 'name': '套装样例'},
    {'id': 'different', 'name': '其他套装'},
  ],
  'echoes': [
    {
      'id': 'first',
      'name': '样例首领',
      'cost': 4,
      'setIds': ['sonata'],
    },
    {
      'id': 'phantom',
      'name': '异相·样例首领',
      'cost': 4,
      'setIds': ['sonata'],
    },
    {
      'id': 'other',
      'name': '第二种声骸',
      'cost': 4,
      'setIds': ['sonata', 'different'],
    },
  ],
});

final _effects = LoadoutEffectsCatalog.fromJson(
  characterData: {
    'characters': {
      '1102': [
        _effect('固有', [
          {'stat': '冷凝伤害加成', 'value': 15},
          {'stat': '攻击%', 'value': 5, 'condition': '施放变奏后'},
        ]),
      ],
    },
  },
  weaponData: {
    'weapons': {
      'sword': [
        _effect('武器', [
          {'stat': '攻击%', 'value': 10},
          {'stat': '全属性伤害加成', 'value': 12},
        ]),
      ],
    },
  },
  echoData: {
    'sets': {
      'sonata': [
        _effect('两件套', [
          {'stat': '攻击%', 'value': 20},
        ], pieces: 2),
      ],
    },
    'echoes': {
      'first': [
        _effect('首位技能', [
          {'stat': '攻击%', 'value': 15},
          {
            'stat': '暴击',
            'value': 4,
            'condition': '声骸命中后',
            'characterIds': [1102],
          },
        ]),
      ],
    },
  },
);

Map<String, Object?> _effect(
  String name,
  List<Map<String, Object?>> bonuses, {
  int? pieces,
}) => {
  'id': name,
  'name': name,
  'description': '$name技能说明',
  if (pieces != null) 'pieces': pieces,
  'bonuses': bonuses,
};
