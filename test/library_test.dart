import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/data/library.dart';
import 'package:ww_echo_helper/domain/resource_preference.dart';
import 'package:ww_echo_helper/domain/scoring.dart';

Map<String, Object?> echo(
  String id, {
  int cost = 3,
  Map<String, Object?> overrides = const {},
}) => {
  'id': id,
  'name': id,
  'cost': cost,
  'primary': cost == 4 ? '暴击' : '攻击%',
  'mainValue': cost == 4 ? 22 : 30,
  'secondaryValue': cost == 4 ? 150 : 100,
  'sub': [
    {'stat': '暴击', 'value': 8.1},
  ],
  ...overrides,
};

Map<String, Object?> backup({
  List<Object?> echoes = const [],
  List<Object?> loadouts = const [],
  Map<String, Object?> settings = const {},
}) => {
  'format': Library.format,
  'version': Library.version,
  'echoes': echoes,
  'loadouts': loadouts,
  ...settings,
};

Map<String, Object?> loadout(List<Object?> slots) => {
  'characterId': 1102,
  'presetFile': 'calc.json',
  'slots': slots,
};

Matcher formatError(String text) => isA<FormatException>().having(
  (error) => error.message,
  '错误原因',
  contains(text),
);

void main() {
  late EchoCatalog catalog;
  setUpAll(() {
    final text = File('data/loping151_builtin_weights.json').readAsStringSync();
    catalog = EchoCatalog.fromJson(jsonDecode(text));
  });

  Library parse(Object? document) =>
      Library.parse(jsonEncode(document), catalog);

  test('损坏档案的超长名称和 ID 只显示单行前缀，保留具体错误原因', () {
    final long = '冰盈\n舞者 ' * 1000;
    for (final (entries, reason) in [
      (
        [
          echo('a', overrides: {'name': long, 'primary': '未知'}),
        ],
        '主词条无效',
      ),
      ([echo(long), echo(long)], '重复'),
    ]) {
      expect(
        () => parse(backup(echoes: entries)),
        throwsA(
          isA<FormatException>().having(
            (error) => error.message,
            '简短错误原因',
            allOf(
              contains('冰盈'),
              contains('…'),
              contains(reason),
              isNot(contains('\n')),
              hasLength(lessThan(100)),
            ),
          ),
        ),
      );
    }
  });

  test('读取带 BOM 的 Electron 备份，保留五个槽位及中文声骸', () {
    final source = backup(
      echoes: [
        echo(
          'a',
          overrides: {'primary': '冷凝伤害加成', 'name': ' 散华样例 ', 'ignored': 1},
        ),
      ],
      loadouts: [
        loadout([null, 'a', null, null, null]),
      ],
    );
    final parsed = Library.parse('\uFEFF${jsonEncode(source)}', catalog);
    expect(parsed.echoes.single.name, '散华样例');
    expect(parsed.echoes.single.primary, '冷凝伤害加成');
    expect(parsed.loadouts.single.slots, [null, 'a', null, null, null]);
    expect(parsed.loadouts.single.weaponId, isNull);
    expect(
      parsed.toJson(),
      backup(
        echoes: [
          echo('a', overrides: {'primary': '冷凝伤害加成', 'name': '散华样例'}),
        ],
        loadouts: [
          loadout([null, 'a', null, null, null]),
        ],
      ),
    );
  });

  test('仅有武器的配装可往返保存其他版本的武器 ID', () {
    final emptySlots = loadout([null, null, null, null, null]);
    const unknownWeapon = 'future-atlas-weapon';
    final parsed = parse(
      backup(
        loadouts: [
          {...emptySlots, 'weaponId': ' $unknownWeapon '},
        ],
      ),
    );

    expect(parsed.loadouts.single.weaponId, unknownWeapon);
    final restored = Library.parse(parsed.serialize(), catalog);
    expect(
      restored.toJson(),
      backup(
        loadouts: [
          {...emptySlots, 'weaponId': unknownWeapon},
        ],
      ),
    );
    expect(
      parse(
        backup(
          loadouts: [
            {...emptySlots, 'weaponId': null},
          ],
        ),
      ).toJson(),
      backup(loadouts: [emptySlots]),
    );
    for (final invalid in [42, ' \t', {}]) {
      expect(
        () => parse(
          backup(
            loadouts: [
              {...emptySlots, 'weaponId': invalid},
            ],
          ),
        ),
        throwsA(formatError('武器 ID')),
      );
    }
  });

  test('合并时仅覆盖对应角色预设的武器选择', () {
    final emptySlots = loadout([null, null, null, null, null]);
    final first = {...emptySlots, 'characterId': 1109};
    final second = {...first, 'presetFile': 'calc-phantom.json'};
    final base = parse(
      backup(
        loadouts: [
          {...first, 'weaponId': 'weapon-a'},
          {...second, 'weaponId': 'weapon-b'},
        ],
      ),
    );
    final imported = parse(
      backup(
        loadouts: [
          {...first, 'weaponId': 'weapon-c'},
        ],
      ),
    );
    final merged = base.merge(imported, catalog);
    expect(merged.loadouts.map((item) => item.weaponId), [
      'weapon-c',
      'weapon-b',
    ]);

    final legacy = parse(backup(loadouts: [first]));
    expect(
      merged.merge(legacy, catalog).loadouts.map((item) => item.weaponId),
      [null, 'weapon-b'],
    );
  });

  test('导入和合并可保留其他图鉴版本的声骸与套装', () {
    final older = parse(backup(echoes: [echo('a')]));
    final incomingDocument = backup(
      echoes: [
        echo(
          'a',
          overrides: {
            'catalogId': 'another-version-echo',
            'setId': 'another-version-set',
            'setName': '新套装',
          },
        ),
      ],
    );
    final merged = older.merge(parse(incomingDocument), catalog);
    expect(parse(jsonDecode(merged.serialize())).toJson(), incomingDocument);
  });

  test('声骸校验主词条范围、副词条档位与重复词条', () {
    final critical = {'stat': '暴击', 'value': 8.1};
    expect(
      () => parse(
        backup(
          echoes: [
            echo('a', cost: 4, overrides: {'primary': '属性伤害加成'}),
          ],
        ),
      ),
      throwsA(formatError('主词条无效')),
    );
    expect(
      () => parse(
        backup(
          echoes: [
            echo('a', overrides: {'secondaryValue': -1}),
          ],
        ),
      ),
      throwsA(formatError('非负有限数')),
    );
    expect(
      () => parse(
        backup(
          echoes: [
            echo('a', overrides: {'mainValue': 40}),
          ],
        ),
      ),
      throwsA(formatError('超过该 COST 的满级值')),
    );
    expect(
      () => parse(
        backup(
          echoes: [
            echo(
              'a',
              overrides: {
                'sub': [
                  {'stat': '暴击', 'value': 9},
                ],
              },
            ),
          ],
        ),
      ),
      throwsA(formatError('有效档位')),
    );
    expect(
      () => parse(
        backup(
          echoes: [
            echo(
              'a',
              overrides: {
                'sub': [critical, critical],
              },
            ),
          ],
        ),
      ),
      throwsA(formatError('重复')),
    );
  });

  test('拒绝无效 JSON、未知格式与 UTF-8 字节数超限', () {
    expect(
      () => Library.parse('broken', catalog),
      throwsA(formatError('有效的 JSON')),
    );
    expect(
      () => parse({...backup(), 'version': 2}),
      throwsA(formatError('版本')),
    );
    final tooBig = '声' * 700000;
    expect(
      () => parse(
        backup(
          echoes: [
            echo('a', overrides: {'name': tooBig}),
          ],
        ),
      ),
      throwsA(formatError('2 MiB')),
    );
    final oversized = Library(
      echoes: [
        Echo(
          id: 'a',
          name: tooBig,
          cost: 4,
          primary: '暴击',
          mainValue: 22,
          secondaryValue: 150,
          sub: const [],
        ),
      ],
    );
    expect(oversized.serialize, throwsA(formatError('2 MiB')));
    expect(
      () => oversized.validatedJson(catalog),
      throwsA(formatError('2 MiB')),
    );
  });

  test('恰好 2 MiB 的中文档案可写入，追加资源字段越界时保留原快照', () {
    Library makeLibrary(String name) => parse(
      backup(
        echoes: [
          echo('a', overrides: {'name': name}),
        ],
      ),
    );
    final overhead =
        utf8.encode(makeLibrary('A').validatedJson(catalog)).length - 1;
    final available = maxLibraryBytes - overhead;
    final library = makeLibrary('雪' * (available ~/ 3) + 'A' * (available % 3));
    final saved = library.validatedJson(catalog);
    expect(utf8.encode(saved), hasLength(maxLibraryBytes));
    expect(
      () => library.copyWith(resourceMode: 'auto').validatedJson(catalog),
      throwsA(formatError('2 MiB')),
    );
    expect(library.validatedJson(catalog), saved);
  });

  test('配装校验角色预设、槽位数及缺失或重复的声骸引用', () {
    final echoes = [echo('a')];
    expect(
      () => parse(
        backup(
          echoes: echoes,
          loadouts: [
            loadout(['a']),
          ],
        ),
      ),
      throwsA(formatError('五个槽位')),
    );
    expect(
      () => parse(
        backup(
          echoes: echoes,
          loadouts: [
            loadout(['missing', null, null, null, null]),
          ],
        ),
      ),
      throwsA(formatError('不存在的声骸')),
    );
    expect(
      () => parse(
        backup(
          echoes: echoes,
          loadouts: [
            loadout(['a', 'a', null, null, null]),
          ],
        ),
      ),
      throwsA(formatError('重复装备')),
    );
    expect(
      () => parse(
        backup(
          echoes: echoes,
          loadouts: [
            {
              ...loadout(['a', null, null, null, null]),
              'presetFile': 'missing.json',
            },
          ],
        ),
      ),
      throwsA(formatError('未知角色或预设')),
    );
    expect(
      () => parse(backup(echoes: [echo('a'), echo('a')])),
      throwsA(formatError('重复')),
    );
  });

  test('只改库存时仍按档案格式保存，副词条快照不受原列表变化影响', () {
    final sub = [const StatValue('暴击', 8.1)];
    Echo item(String name) => Echo(
      id: 'a',
      name: name,
      cost: 3,
      primary: '攻击%',
      mainValue: 30,
      secondaryValue: 100,
      sub: sub,
    );
    final original = Library(echoes: [item('  测试"}],{声骸  ')]);
    final first = original.validatedJson(catalog);
    expect(first, Library.parse(original.serialize(), catalog).serialize());
    sub[0] = const StatValue('暴击', 9.9);
    expect(original.echoes.single.sub.single.value, 8.1);
    expect(() => original.echoes.single.sub.clear(), throwsUnsupportedError);
    final next = original.copyWith(
      resourceMode: 'auto',
      resourceInventory: const ResourceInventory(experience: 123, tuners: 40),
    );
    expect(
      next.validatedJson(catalog),
      Library.parse(next.serialize(), catalog).serialize(),
    );
    final updated = next.copyWith(echoes: [item('改名')]);
    final reloaded = Library.parse(updated.validatedJson(catalog), catalog);
    expect(reloaded.echoes.single.name, '改名');
    expect(reloaded.echoes.single.sub.single.value, 9.9);
    expect(original.validatedJson(catalog), first);
  });

  test('复用声骸列表时仍逐次验证配装、资源和替换后的同 ID 声骸', () {
    final library = parse(
      backup(
        echoes: ['a', 'b', 'c', 'd'].map(echo).toList(),
        loadouts: [
          loadout(['a', 'b', 'c', 'd', null]),
        ],
      ),
    );
    final before = library.validatedJson(catalog);
    final invalid = library.copyWith(
      loadouts: [
        const Loadout(
          characterId: 1102,
          presetFile: 'calc.json',
          slots: ['a', 'a', null, null, null],
        ),
      ],
    );
    expect(() => invalid.validatedJson(catalog), throwsA(formatError('重复装备')));
    expect(
      () => library.copyWith(resourceMode: 'unknown').validatedJson(catalog),
      throwsFormatException,
    );
    final more = parse(backup(echoes: [echo('d', cost: 4)])).echoes.single;
    final edited = library.copyWith(echoes: [...library.echoes.take(3), more]);
    expect(
      () => edited.validatedJson(catalog),
      throwsA(formatError('超过上限 12')),
    );
    final duplicate = library.copyWith(echoes: [...library.echoes, more]);
    expect(() => duplicate.validatedJson(catalog), throwsA(formatError('重复')));
    expect(library.validatedJson(catalog), before);
  });

  test('保存前后与合并产生的配装都不会被调用方修改槽位列表', () {
    final slots = <String?>['a', null, null, null, null];
    final equipped = Loadout(
      characterId: 1102,
      presetFile: 'calc.json',
      slots: slots,
    );
    final echoList = parse(backup(echoes: [echo('a')])).echoes;
    final first = Library(echoes: echoList, loadouts: [equipped]);
    final next = first.copyWith(loadouts: [equipped]);
    final saved = next.validatedJson(catalog);
    slots[0] = 'missing';
    for (final snapshot in [first, next]) {
      expect(snapshot.loadouts.single.slots.first, 'a');
      expect(
        () => snapshot.loadouts.single.slots.clear(),
        throwsUnsupportedError,
      );
      expect(snapshot.validatedJson(catalog), saved);
    }
    final combined = next.merge(Library.empty(), catalog);
    expect(
      () => combined.loadouts.single.slots.clear(),
      throwsUnsupportedError,
    );
    expect(combined.validatedJson(catalog), saved);
  });

  test('合并前检查双方独立的档案，不能用覆盖同 ID 的方式掩盖损坏数据', () {
    final valid = parse(backup(echoes: [echo('a')]));
    final duplicate = Library(echoes: [...valid.echoes, ...valid.echoes]);
    expect(() => valid.merge(duplicate, catalog), throwsA(formatError('重复')));
    expect(() => duplicate.merge(valid, catalog), throwsA(formatError('重复')));
  });

  test('合并时按 ID 和角色预设覆盖，超出 12 COST 时保留原备份', () {
    final base = parse(
      backup(
        echoes: [echo('a'), echo('b')],
        loadouts: [
          loadout(['a', null, null, null, null]),
        ],
      ),
    );
    final added = parse(
      backup(
        echoes: [echo('b', cost: 4), echo('c')],
        loadouts: [
          loadout(['b', 'c', null, null, null]),
        ],
      ),
    );
    final merged = base.merge(added, catalog);
    expect(merged.echoes.map((item) => item.id), ['a', 'b', 'c']);
    expect(merged.echoes[1].cost, 4);
    expect(merged.loadouts.single.slots, ['b', 'c', null, null, null]);

    final full = parse(
      backup(
        echoes: ['a', 'b', 'c', 'd'].map(echo).toList(),
        loadouts: [
          loadout(['a', 'b', 'c', 'd', null]),
        ],
      ),
    );
    final original = full.serialize();
    final tooCostly = parse(backup(echoes: [echo('a', cost: 4)]));
    expect(
      () => full.merge(tooCostly, catalog),
      throwsA(formatError('超过上限 12')),
    );
    expect(full.serialize(), original);
  });

  test('库存和档位单独合并，旧档可省略两者', () {
    final old = parse(backup());
    expect(old.toJson().containsKey('resourceInventory'), isFalse);
    expect(old.toJson().containsKey('resourceMode'), isFalse);
    final current = old.copyWith(
      resourceMode: 'auto',
      resourceInventory: const ResourceInventory(experience: 12000, tuners: 5),
    );
    expect(current.merge(old, catalog).toJson(), current.toJson());

    final inventoryOnly = parse(
      backup(
        settings: {
          'resourceInventory': {'experience': null, 'tuners': 0},
        },
      ),
    );
    final withInventory = current.merge(inventoryOnly, catalog);
    expect(withInventory.resourceMode, 'auto');
    expect(withInventory.resourceInventory?.toJson(), {
      'experience': null,
      'tuners': 0,
    });

    for (final mode in ['auto', 'experience', 'balanced', 'tuners']) {
      final modeOnly = old.copyWith(resourceMode: mode);
      final withMode = current.merge(modeOnly, catalog);
      expect(withMode.resourceMode, mode);
      expect(
        withMode.resourceInventory?.toJson(),
        current.resourceInventory?.toJson(),
      );
      expect(
        Library.parse(withMode.serialize(), catalog).toJson(),
        withMode.toJson(),
      );
    }
  });

  test('密音筒库存保留稀疏明细、零值和供旧版读取的经验总量', () {
    final tubes = {EchoTube.advanced: 3, EchoTube.basic: 0};
    final inventory = ResourceInventory.fromTubes(tubes: tubes, tuners: 5);
    tubes.clear();
    expect(() => inventory.tubes.clear(), throwsUnsupportedError);
    final library = Library(resourceInventory: inventory);
    final saved = Library.parse(library.validatedJson(catalog), catalog);
    expect(saved.resourceInventory?.toJson(), {
      'experience': 6000,
      'tuners': 5,
      'tubes': {'advanced': 3, 'basic': 0},
    });
    expect(saved.resourceInventory?.tubes, inventory.tubes);
    expect(ResourceInventory.fromTubes(tubes: {}, tuners: 0).toJson(), {
      'experience': null,
      'tuners': 0,
    });
  });

  test('旧库存不反推密音筒，合并时整份替换，缺失库存则保留', () {
    final old = parse(
      backup(
        settings: {
          'resourceInventory': {'experience': 12345, 'tuners': 10},
        },
      ),
    );
    final current = Library(
      resourceInventory: ResourceInventory.fromTubes(
        tubes: {EchoTube.premium: 2},
        tuners: null,
      ),
    );
    expect(old.resourceInventory?.tubes, isEmpty);
    expect(current.merge(old, catalog).resourceInventory?.toJson(), {
      'experience': 12345,
      'tuners': 10,
    });
    expect(old.merge(current, catalog).toJson(), current.toJson());
    expect(current.merge(Library(), catalog).toJson(), current.toJson());
  });

  test('拒绝密音筒明细损坏、合计溢出或与经验不一致的备份', () {
    for (final tubes in [
      null,
      [],
      {'other': 1},
      {'premium': null},
      {'premium': -1},
      {'premium': '1'},
      {'premium': 1.5},
      {'premium': maxInventoryQuantity},
      {'basic': 1},
    ]) {
      expect(
        () => parse(
          backup(
            settings: {
              'resourceInventory': {
                'experience': 5000,
                'tuners': 0,
                'tubes': tubes,
              },
            },
          ),
        ),
        throwsA(formatError('背包')),
      );
    }
  });

  test('校验库存双字段、安全整数边界以及四个资源档位', () {
    for (final inventory in [
      null,
      [],
      {'experience': 1},
      {'tuners': 1},
      {'experience': '1', 'tuners': 0},
      {'experience': -1, 'tuners': 0},
      {'experience': 0, 'tuners': 0.5},
      {'experience': 0, 'tuners': 9007199254740992},
    ]) {
      expect(
        () => parse(backup(settings: {'resourceInventory': inventory})),
        throwsA(formatError('背包')),
      );
    }
    final largest = parse(
      backup(
        settings: {
          'resourceInventory': {'experience': 9007199254740991, 'tuners': 0.0},
        },
      ),
    );
    expect(largest.resourceInventory?.toJson(), {
      'experience': 9007199254740991,
      'tuners': 0,
    });

    for (final mode in [null, 1200, '', 'manual', 'AUTO', {}]) {
      expect(
        () => parse(backup(settings: {'resourceMode': mode})),
        throwsA(formatError('资源倾向')),
      );
    }
  });
}
