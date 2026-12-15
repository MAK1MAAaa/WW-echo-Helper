import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show AppExitResponse;

import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ww_echo_helper/data/echo_encyclopedia.dart';
import 'package:ww_echo_helper/data/library.dart';
import 'package:ww_echo_helper/data/library_store.dart';
import 'package:ww_echo_helper/data/library_write_queue.dart';
import 'package:ww_echo_helper/domain/character_stats.dart';
import 'package:ww_echo_helper/domain/loadout_effects.dart';
import 'package:ww_echo_helper/domain/resource_preference.dart';
import 'package:ww_echo_helper/domain/scoring.dart';
import 'package:ww_echo_helper/domain/weapon_catalog.dart';
import 'package:ww_echo_helper/main.dart';
import 'package:ww_echo_helper/ui/components.dart';
import 'package:ww_echo_helper/ui/echo_catalog_picker.dart';
import 'package:ww_echo_helper/ui/echo_preview.dart';
import 'package:ww_echo_helper/ui/loadout_effects.dart';

double _contrastRatio(Color foreground, Color background) {
  final l1 = foreground.computeLuminance();
  final l2 = background.computeLuminance();
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

class _TestStore extends LibraryStore {
  _TestStore(super.catalog, this.saved);

  Library saved;
  Library? exported;
  String? incoming;
  Completer<String?>? pendingImport;
  bool darkMode = false;
  Future<void> Function()? beforeSave;
  Future<void> Function()? beforeLoad;

  @override
  Future<void> saveDarkMode(bool dark) async {
    darkMode = dark;
  }

  @override
  Future<bool> loadDarkMode() async => darkMode;

  @override
  Future<Library> load() async {
    if (beforeLoad case final check?) await check();
    return saved;
  }

  @override
  Future<void> save(Library library) async {
    if (beforeSave case final check?) await check();
    saved = Library.parse(library.serialize(), catalog);
  }

  @override
  Future<String?> importJson() async {
    if (pendingImport case final reader?) return reader.future;
    return incoming;
  }

  @override
  Future<bool> exportJson(Library library) async {
    exported = library;
    return true;
  }
}

class _QueuedStore extends _TestStore {
  _QueuedStore(super.catalog, super.saved);
  final _queue = LibraryWriteQueue();

  @override
  Future<void> save(Library library) =>
      _queue.enqueue(() => super.save(library));

  @override
  Future<void> flush() => _queue.flush();
}

void main() {
  const colors = EchoPalette.light;
  final catalog = EchoCatalog.fromJson(
    jsonDecode(File('data/loping151_builtin_weights.json').readAsStringSync()),
  );
  final characterStats = CharacterStatsCatalog.fromJson({
    'characters': {
      '1102': {
        'base': {
          '生命': 10062.5,
          '攻击': 275,
          '防御': 941.1094,
          '暴击': 5,
          '暴击伤害': 150,
          '共鸣效率': 100,
        },
        'nodes': {'攻击%': 12, '冷凝伤害加成': 12},
      },
      '1302': {
        'base': {
          '生命': 11000,
          '攻击': 400,
          '防御': 1283.331,
          '暴击': 5,
          '暴击伤害': 150,
          '共鸣效率': 100,
        },
        'nodes': {'暴击': 8},
      },
    },
  });
  final weapons = WeaponCatalog.fromJson({
    'characterTypes': {'1102': '迅刀', '1302': '音感仪'},
    'weapons': [
      {
        'id': 'test-sword',
        'name': '测试五星迅刀',
        'type': '迅刀',
        'rarity': 5,
        'attack': 500,
        'signatureCharacterId': 1102,
        'secondary': {'stat': '暴击', 'value': 20},
      },
      {
        'id': 'test-four-star',
        'name': '测试四星迅刀',
        'type': '迅刀',
        'rarity': 4,
        'attack': 400,
        'secondary': {'stat': '攻击%', 'value': 20},
      },
      {
        'id': 'test-rectifier',
        'name': '玉阙玄华',
        'type': '音感仪',
        'rarity': 5,
        'attack': 587.5,
        'secondary': {'stat': '暴击', 'value': 24.3},
      },
    ],
  });
  final encyclopedia = EchoEncyclopedia.fromJson({
    'sets': [
      {'id': 'light', 'name': '此间永驻之光'},
      {'id': 'veil', 'name': '幽夜隐匿之帷'},
      {'id': 'healing', 'name': '隐世回光'},
      {'id': 'energy', 'name': '轻云出月'},
      {'id': 'havoc', 'name': '沉日劫明'},
    ],
    'echoes': [
      {
        'id': 'turtle',
        'name': '鸣钟之龟',
        'cost': 4,
        'setIds': ['healing', 'energy'],
      },
      {
        'id': 'wolf',
        'name': '霜鬃狼',
        'cost': 1,
        'setIds': ['light', 'veil'],
      },
      {
        'id': 'dreamless',
        'name': '无妄者',
        'cost': 4,
        'setIds': ['havoc'],
      },
    ],
  });

  const echo = Echo(
    id: 'sanhua-sample',
    name: '散华样例',
    cost: 4,
    primary: '暴击',
    mainValue: 22,
    secondaryValue: 150,
    sub: [
      StatValue('暴击', 8.1),
      StatValue('暴击伤害', 16.2),
      StatValue('攻击%', 9.4),
      StatValue('攻击', 40),
      StatValue('共鸣技能伤害加成', 9.4),
    ],
  );

  testWidgets('切换主题保留输入和仓库筛选，弹窗与重新启动沿用本机选择', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = Library(echoes: [echo]);
    final store = _TestStore(catalog, library);
    Future<void> open() async {
      await tester.pumpWidget(
        EchoHelperApp(
          key: UniqueKey(),
          catalog: catalog,
          encyclopedia: encyclopedia,
          characterStats: characterStats,
          weapons: weapons,
          store: store,
          initialLibrary: library,
          initialDarkMode: await store.loadDarkMode(),
        ),
      );
      await tester.pumpAndSettle();
    }

    final toggle = find.byKey(const ValueKey('theme-toggle'));
    EchoPalette current() => tester.element(toggle).colors;
    Future<void> switchTheme() async {
      await tester.tap(toggle);
      await tester.pumpAndSettle();
    }

    await open();
    expect(current(), EchoPalette.light);
    await tester.tap(find.text('添加副词条'));
    await tester.pumpAndSettle();
    await switchTheme();
    expect(current(), EchoPalette.dark);
    expect(find.byKey(const ValueKey('echo-sub-stat-0')), findsOneWidget);
    await switchTheme();
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('warehouse-search'));
    await tester.enterText(search, '散华');
    await tester.pumpAndSettle();
    await switchTheme();
    expect(current(), EchoPalette.dark);
    expect(store.darkMode, isTrue);
    expect(tester.widget<TextField>(search).controller!.text, '散华');
    expect(
      find.byKey(const ValueKey('warehouse-echo-sanhua-sample')),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(FilledButton, '新建声骸'));
    await tester.pumpAndSettle();
    expect(tester.element(find.byType(AlertDialog)).colors, EchoPalette.dark);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();

    await open();
    expect(current(), EchoPalette.dark);
    await tester.binding.setSurfaceSize(const Size(360, 800));
    await tester.pumpAndSettle();
    await switchTheme();
    expect(current(), EchoPalette.light);
    expect(store.darkMode, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  Future<void> openWithStore(WidgetTester tester, _TestStore store) async {
    await tester.binding.setSurfaceSize(const Size(1080, 850));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: store,
        initialLibrary: store.saved,
      ),
    );
  }

  testWidgets('大字体窄屏能切换三页并在短窗口处理保存失败', (tester) async {
    final store = _TestStore(catalog, Library(echoes: [echo]));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await openWithStore(tester, store);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(null);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    for (final page in ['角色配装', '声骸仓库']) {
      await tester.tap(find.widgetWithText(TextButton, page));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    }
    final edit = find.widgetWithText(OutlinedButton, '编辑');
    await tester.dragUntilVisible(
      edit,
      find.byType(CustomScrollView),
      const Offset(0, -250),
    );
    await tester.pumpAndSettle();
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(568, 245);
    await tester.pumpAndSettle();
    store.beforeSave = () async =>
        throw FileSystemException('无法写入', '较长的档案路径/' * 20);
    final save = find.widgetWithText(FilledButton, '保存声骸');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('保存失败').hitTestable(), findsOneWidget);
    expect(save.hitTestable(), findsOneWidget);
    tester.view.physicalSize = const Size(320, 245);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(save.hitTestable(), findsOneWidget);
    final body = find.descendant(
      of: find.byType(AlertDialog),
      matching: find.byType(SingleChildScrollView),
    );
    expect(tester.getSize(body.first).height, greaterThanOrEqualTo(44));
    store.beforeSave = null;
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
  });

  testWidgets('小屏弹出键盘后仍能看见角色关键词并点选首个结果', (tester) async {
    final store = _TestStore(catalog, Library.empty());
    await openWithStore(tester, store);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(null);
    await tester.pumpAndSettle();
    final fixed = find.byKey(const ValueKey('echo-fixed-main-stat'));
    final character = find.byKey(const ValueKey('stop-character'));
    await tester.tap(character);
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 315);
    final search = find.byKey(const ValueKey('character-search'));
    await tester.enterText(search, '吟霖 导电');
    await tester.pumpAndSettle();
    final editable = find.descendant(
      of: search,
      matching: find.byType(EditableText),
    );
    expect(tester.getSize(editable).width, greaterThanOrEqualTo(76));
    final item = find.widgetWithText(ListTile, '吟霖');
    expect(item.hitTestable(), findsOneWidget);
    await tester.tap(item);
    tester.view.resetViewInsets();
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: character, matching: find.textContaining('吟霖')),
      findsOneWidget,
    );
    expect(tester.getSize(fixed).width, greaterThanOrEqualTo(140));
    expect(tester.takeException(), isNull);
  });

  testWidgets('小横屏可以清空专武搜索、重新筛选并装备', (tester) async {
    final store = _TestStore(catalog, Library.empty());
    await openWithStore(tester, store);
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('loadout-weapon-picker')));
    await tester.pumpAndSettle();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(568, 245);
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(null);
    await tester.pumpAndSettle();
    final search = find.byKey(const ValueKey('loadout-weapon-search'));
    await tester.enterText(search, '散华');
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('清除搜索'));
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(search).controller!.text, isEmpty);
    await tester.enterText(search, '散华　专武');
    await tester.pumpAndSettle();
    final weapon = find.byKey(const ValueKey('loadout-weapon-test-sword'));
    expect(weapon.hitTestable(), findsOneWidget);
    await tester.tap(weapon);
    await tester.pumpAndSettle();
    expect(store.saved.loadouts.single.weaponId, 'test-sword');
    expect(tester.takeException(), isNull);
  });

  testWidgets('档案损坏时窄横屏仓库仍能用备份替换恢复', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(568, 280);
    addTearDown(tester.view.reset);
    final store = _TestStore(catalog, Library.empty());
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: store,
        initialLibrary: store.saved,
        loadError: '异常的长路径和错误信息' * 80,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.textContaining('本地档案读取失败'), findsOneWidget);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, '导出 JSON'),
          )
          .onPressed,
      isNull,
    );
    store.incoming = Library(echoes: [echo]).serialize();
    await tester.tap(find.widgetWithText(OutlinedButton, '导入 JSON'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<FilledButton>(find.widgetWithText(FilledButton, '合并导入'))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('替换本地'));
    await tester.pumpAndSettle();
    expect(find.textContaining('本地档案读取失败'), findsNothing);
    expect(store.saved.echoes.single.id, echo.id);
    expect(
      tester
          .widget<OutlinedButton>(
            find.widgetWithText(OutlinedButton, '导出 JSON'),
          )
          .onPressed,
      isNotNull,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('等待导入时禁止再次导入或编辑旧档，取消和替换后恢复操作', (tester) async {
    final store = _TestStore(catalog, Library(echoes: [echo]));
    await openWithStore(tester, store);
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pumpAndSettle();
    final importButton = find.widgetWithText(OutlinedButton, '导入 JSON');
    final edit = find.widgetWithText(OutlinedButton, '编辑');
    final create = find.widgetWithText(FilledButton, '新建声骸');
    for (final replace in [false, true]) {
      final read = store.pendingImport = Completer<String?>();
      await tester.tap(importButton);
      await tester.pumpAndSettle();
      expect(tester.widget<OutlinedButton>(importButton).onPressed, isNull);
      expect(tester.widget<FilledButton>(create).onPressed, isNull);
      expect(edit, findsNothing);
      read.complete(
        replace
            ? store.saved.serialize().replaceFirst(echo.name, '更新的声骸')
            : null,
      );
      await tester.pumpAndSettle();
      if (replace) {
        await tester.tap(find.text('替换本地'));
        await tester.pumpAndSettle();
      }
      expect(tester.widget<OutlinedButton>(importButton).onPressed, isNotNull);
      expect(tester.widget<FilledButton>(create).onPressed, isNotNull);
      expect(edit, findsOneWidget);
    }
    await tester.tap(edit);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '更新的声骸'), findsOneWidget);
  });

  testWidgets('横屏小窗口导入可查看资源预览并合并，无效备份不覆盖档案', (tester) async {
    final store = _TestStore(catalog, Library(echoes: [echo]));
    await openWithStore(tester, store);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(568, 280);
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(null);
    await tester.pumpAndSettle();
    final importButton = find.widgetWithText(OutlinedButton, '导入 JSON');
    store.incoming = Library(
      resourceInventory: const ResourceInventory(
        experience: 120000,
        tuners: 80,
      ),
      resourceMode: 'auto',
    ).serialize();
    await tester.tap(importButton);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.textContaining('背包余量 120000'));
    await tester.pumpAndSettle();
    expect(find.textContaining('背包余量 120000').hitTestable(), findsOneWidget);
    await tester.tap(find.text('合并导入'));
    await tester.pumpAndSettle();
    expect(store.saved.echoes.single.name, echo.name);
    expect(store.saved.resourceInventory?.tuners, 80);
    final previous = store.saved;
    store.incoming = '{';
    await tester.tap(importButton);
    await tester.pumpAndSettle();
    expect(find.text('导入失败。文件内容不是有效的 JSON'), findsOneWidget);
    expect(store.saved, same(previous));
  });

  testWidgets('写入失败保留声骸编辑草稿，重试期间禁止重复保存和关闭弹窗', (tester) async {
    final store = _TestStore(catalog, Library(echoes: [echo]));
    await openWithStore(tester, store);
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '编辑'));
    await tester.pumpAndSettle();
    const name = '保留我的修改';
    await tester.enterText(find.widgetWithText(TextField, echo.name), name);
    final save = find.widgetWithText(FilledButton, '保存声骸');
    store.beforeSave = () async => throw const FormatException('模拟存储空间不足');
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, name), findsOneWidget);
    expect(find.textContaining('模拟存储空间不足'), findsOneWidget);
    expect(store.saved.echoes.single.name, echo.name);
    final pending = Completer<void>();
    var attempts = 0;
    store.beforeSave = () {
      attempts++;
      return pending.future;
    };
    await tester.tap(save);
    await tester.pump();
    await tester.tapAt(
      tester.getCenter(find.byType(AlertDialog)).translate(0, 360),
    );
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(find.byType(AlertDialog), findsOneWidget);
    expect(attempts, 1);
    pending.complete();
    await tester.pumpAndSettle();
    expect(store.saved.echoes.single.name, name);
    expect(find.byType(AlertDialog), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('退出等待的保存失败时留在编辑器，成功重试后允许退出', (tester) async {
    final store = _QueuedStore(catalog, Library(echoes: [echo]));
    await openWithStore(tester, store);
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '编辑'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, echo.name), '退出前的草稿');
    final save = find.widgetWithText(FilledButton, '保存声骸');
    for (final succeeds in [false, true]) {
      final write = Completer<void>();
      store.beforeSave = () => write.future;
      await tester.tap(save);
      await tester.pump();
      final exit = tester.binding.handleRequestAppExit();
      await tester.pump();
      if (succeeds) {
        write.complete();
      } else {
        write.completeError(const FormatException('写入失败'));
      }
      await tester.pumpAndSettle();
      if (succeeds) {
        expect(await exit, AppExitResponse.exit);
        expect(store.saved.echoes.single.name, '退出前的草稿');
      } else {
        expect(await exit, AppExitResponse.cancel);
        expect(find.widgetWithText(TextField, '退出前的草稿'), findsOneWidget);
        expect(store.saved.echoes.single.name, echo.name);
      }
    }
  });

  Future<void> editFromOldWindow(WidgetTester tester, _TestStore store) async {
    await openWithStore(tester, store);
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '编辑'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, echo.name), '当前草稿');
    store.beforeSave = () async => throw const LibraryChangedException('档案已更改');
    await tester.tap(find.widgetWithText(FilledButton, '保存声骸'));
    await tester.pumpAndSettle();
    store.beforeSave = null;
    expect(find.text('载入最新档案'), findsOneWidget);
    expect(find.text('删除声骸'), findsNothing);
  }

  testWidgets('编辑冲突时载入最新档案，保留草稿与另一窗口保存的背包', (tester) async {
    final store = _TestStore(catalog, Library(echoes: [echo]));
    await editFromOldWindow(tester, store);
    final latest = store.saved = Library.parse(
      store.saved
          .copyWith(
            resourceInventory: const ResourceInventory(
              experience: 2000,
              tuners: 30,
            ),
          )
          .serialize(),
      catalog,
    );
    store.beforeLoad = () async => throw const FormatException('无法读取最新档案');
    await tester.tap(find.text('载入最新档案'));
    await tester.pumpAndSettle();
    expect(find.text('载入失败。无法读取最新档案'), findsOneWidget);
    expect(find.widgetWithText(TextField, '当前草稿'), findsOneWidget);
    store.beforeLoad = null;
    await tester.tap(find.text('载入最新档案'));
    await tester.pumpAndSettle();
    expect(store.saved, same(latest));
    expect(find.widgetWithText(TextField, '当前草稿'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '保存声骸'));
    await tester.pumpAndSettle();
    expect(store.saved.echoes.single.id, echo.id);
    expect(store.saved.echoes.single.name, '当前草稿');
    expect(store.saved.resourceInventory?.tuners, 30);
  });

  for (final removed in [false, true]) {
    testWidgets('另一窗口${removed ? '删除' : '修改'}了同一件声骸，旧表单只能另存', (tester) async {
      final store = _TestStore(catalog, Library(echoes: [echo]));
      await editFromOldWindow(tester, store);
      final latest = store.saved = removed
          ? Library.empty()
          : Library.parse(
              store.saved.serialize().replaceFirst('8.1', '6.3'),
              catalog,
            );
      await tester.tap(find.text('载入最新档案'));
      await tester.pumpAndSettle();
      expect(store.saved, same(latest));
      expect(find.text('删除声骸'), findsNothing);
      expect(find.text('保存声骸'), findsNothing);
      await tester.tap(find.widgetWithText(FilledButton, '另存为新声骸'));
      await tester.pumpAndSettle();
      expect(store.saved.echoes, hasLength(removed ? 1 : 2));
      final draft = store.saved.echoes.first;
      expect(draft.id, isNot(echo.id));
      expect(draft.name, '当前草稿');
      expect(draft.sub.first.value, 8.1);
      expect(
        store.saved.echoById(echo.id)?.sub.first.value,
        removed ? null : 6.3,
      );
    });
  }

  Library equippedSample() {
    const target = Echo(
      id: 'target',
      name: '装备中的一费',
      cost: 1,
      primary: '攻击%',
      mainValue: 18,
      secondaryValue: 2280,
      sub: [],
    );
    const other = Echo(
      id: 'other',
      name: '另一个四费',
      cost: 4,
      primary: '暴击',
      mainValue: 22,
      secondaryValue: 150,
      sub: [],
    );
    const three = Echo(
      id: 'three',
      name: '三费',
      cost: 3,
      primary: '攻击%',
      mainValue: 30,
      secondaryValue: 100,
      sub: [],
    );
    return Library(
      echoes: [target, echo, other, three],
      loadouts: const [
        Loadout(
          characterId: 1102,
          presetFile: 'calc.json',
          slots: ['target', null, null, null, null],
        ),
        Loadout(
          characterId: 1302,
          presetFile: 'calc.json',
          slots: ['other', 'three', 'sanhua-sample', null, 'target'],
        ),
      ],
    );
  }

  testWidgets('载入最新配装后按新 COST 上限校验原草稿', (tester) async {
    final latest = equippedSample();
    final original = latest.echoes.first;
    final store = _TestStore(catalog, Library(echoes: [original]));
    await openWithStore(tester, store);
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, '4C'));
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, '保存声骸');
    store.beforeSave = () async => throw const LibraryChangedException('配装已更新');
    await tester.tap(save);
    await tester.pumpAndSettle();
    store.beforeSave = null;
    store.saved = latest;
    await tester.tap(find.text('载入最新档案'));
    await tester.pumpAndSettle();
    expect(tester.widget<FilledButton>(save).onPressed, isNull);
    expect(find.textContaining('最多可用 1 COST'), findsOneWidget);
    await tester.tap(find.widgetWithText(ChoiceChip, '1C'));
    await tester.pumpAndSettle();
    expect(find.textContaining('最多可用'), findsNothing);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(store.saved.echoById(original.id)?.cost, 1);
    expect(store.saved.loadouts.last.slots.last, original.id);
  });

  testWidgets('编辑已装备声骸时所有配装共同限制可选 COST 和图鉴', (tester) async {
    final library = equippedSample();
    final store = _TestStore(
      catalog,
      Library.parse(library.serialize(), catalog),
    );
    await openWithStore(tester, store);
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('warehouse-echo-target')),
        matching: find.text('编辑'),
      ),
    );
    await tester.pumpAndSettle();
    for (final label in ['3C', '4C']) {
      expect(
        tester
            .widget<ChoiceChip>(find.widgetWithText(ChoiceChip, label))
            .onSelected,
        isNull,
      );
    }
    await tester.tap(find.text('从图鉴选择'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('echo-catalog-dreamless')), findsNothing);
    expect(find.byKey(const ValueKey('echo-catalog-wolf')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('echo-catalog-wolf')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '保存声骸'));
    await tester.pumpAndSettle();
    expect(store.saved.echoes.first.name, '霜鬃狼');
    expect(store.saved.loadouts.last.slots.last, library.echoes.first.id);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  Finder stockField(String label) => find.descendant(
    of: find.widgetWithText(FieldLabel, label),
    matching: find.byType(TextField),
  );

  testWidgets('密音筒按数量合计，切换页面、导出和重启后保留各档数量', (tester) async {
    final store = _TestStore(catalog, Library(resourceMode: 'auto'));
    await openWithStore(tester, store);
    expect(find.text('剩余声骸经验'), findsNothing);
    const inputs = {
      '特级密音筒': '2',
      '高级密音筒': '3',
      '中级密音筒': '1',
      '初级密音筒': '2',
      '剩余调谐器': '15',
    };
    for (final entry in inputs.entries) {
      await tester.enterText(stockField(entry.key), entry.value);
      await tester.pump();
    }
    await tester.pumpAndSettle();
    expect(find.text('18,000'), findsOneWidget);
    expect(store.saved.resourceInventory?.experience, 18000);
    final automatic = find.widgetWithText(FieldLabel, '自动判断');
    expect(
      find.descendant(of: automatic, matching: find.text('均衡')),
      findsOneWidget,
    );
    await tester.enterText(stockField('初级密音筒'), '1');
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: automatic, matching: find.text('偏缺经验')),
      findsOneWidget,
    );
    await tester.enterText(stockField('初级密音筒'), '2');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '导出 JSON'));
    await tester.pumpAndSettle();
    store.saved = Library.parse(store.exported!.serialize(), catalog);
    await tester.pumpWidget(const SizedBox.shrink());
    await openWithStore(tester, store);
    for (final entry in inputs.entries) {
      expect(
        tester.widget<TextField>(stockField(entry.key)).controller!.text,
        entry.value,
      );
    }
    expect(find.text('18,000'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('部分录入密音筒即可计算材料缺口，空白、零和无效数量分开处理', (tester) async {
    final store = _TestStore(catalog, Library(resourceMode: 'auto'));
    await openWithStore(tester, store);
    final advanced = stockField('高级密音筒');
    final apply = find.byKey(const ValueKey('apply-stop-calculation'));
    await tester.enterText(stockField('剩余调谐器'), '10');
    await tester.pumpAndSettle();
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(find.text('请填写密音筒数量'), findsOneWidget);
    await tester.enterText(advanced, '2');
    await tester.pumpAndSettle();
    expect(store.saved.resourceInventory?.experience, 4000);
    for (final bad in ['-1', '1.5', '9999999999999999']) {
      await tester.enterText(advanced, bad);
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(advanced).controller!.text, '2');
    }
    await tester.ensureVisible(apply);
    await tester.runAsync(() => tester.tap(apply));
    final missing = find.textContaining('下一条还缺 400 经验');
    for (var i = 0; i < 100 && missing.evaluate().isEmpty; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 10)),
      );
      await tester.pump();
    }
    expect(missing, findsOneWidget);
    await tester.enterText(advanced, '0');
    await tester.pumpAndSettle();
    expect(missing, findsNothing);
    expect(store.saved.resourceInventory?.experience, 0);
    await tester.enterText(advanced, '');
    await tester.pumpAndSettle();
    expect(store.saved.resourceInventory?.experience, isNull);
    expect(store.saved.resourceInventory?.tuners, 10);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('导入相同总经验的另一组密音筒后，窄屏仍能核对和修改各档数量', (tester) async {
    final store = _TestStore(
      catalog,
      Library(
        resourceMode: 'auto',
        resourceInventory: ResourceInventory.fromTubes(
          tubes: {EchoTube.premium: 1},
          tuners: 10,
        ),
      ),
    );
    await openWithStore(tester, store);
    store.incoming = Library(
      resourceInventory: ResourceInventory.fromTubes(
        tubes: {EchoTube.advanced: 2, EchoTube.medium: 1},
        tuners: 10,
      ),
    ).serialize();
    await tester.tap(find.widgetWithText(OutlinedButton, '导入 JSON'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('合并导入'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextField>(stockField('特级密音筒')).controller!.text,
      isEmpty,
    );
    expect(tester.widget<TextField>(stockField('高级密音筒')).controller!.text, '2');
    expect(find.text('5,000'), findsOneWidget);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.binding.setSurfaceSize(const Size(320, 640));
    await tester.pumpAndSettle();
    final last = stockField('初级密音筒');
    await tester.ensureVisible(last);
    await tester.enterText(last, '1');
    await tester.pumpAndSettle();
    expect(find.text('5,500'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('背包余量立即写入失败时恢复输入和自动判断，之后仍可保存', (tester) async {
    final store = _TestStore(
      catalog,
      Library(
        resourceMode: 'auto',
        resourceInventory: const ResourceInventory(
          experience: 120000,
          tuners: 80,
        ),
      ),
    );
    await openWithStore(tester, store);
    store.beforeSave = () async => throw const FormatException('模拟写入失败');
    final basic = stockField('初级密音筒');
    await tester.enterText(basic, '9');
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(basic).controller!.text, isEmpty);
    expect(find.text('120,000'), findsOneWidget);
    expect(find.textContaining('模拟写入失败'), findsOneWidget);
    expect(store.saved.resourceInventory?.experience, 120000);
    store.beforeSave = null;
    await tester.enterText(find.widgetWithText(TextField, '80'), '101');
    await tester.pumpAndSettle();
    expect(store.saved.resourceInventory?.experience, 120000);
    expect(store.saved.resourceInventory?.tuners, 101);
    await tester.enterText(basic, '9');
    await tester.pumpAndSettle();
    expect(store.saved.resourceInventory?.experience, 4500);
    expect(store.saved.resourceInventory?.tuners, 101);
    expect(find.text('原有经验'), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('自动余量、手动档恢复和 JSON 导出贯通桌面界面', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = Library(
      echoes: [echo],
      resourceMode: 'auto',
      resourceInventory: const ResourceInventory(
        experience: 120000,
        tuners: 80,
      ),
    );
    final store = _TestStore(catalog, library);
    Future<void> open(Library initial) => tester.pumpWidget(
      EchoHelperApp(
        key: UniqueKey(),
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: store,
        initialLibrary: initial,
      ),
    );

    await open(library);
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '自动')).selected,
      isTrue,
    );
    expect(find.text('120,000'), findsOneWidget);
    expect(find.text('80'), findsOneWidget);
    expect(find.text('自动判断'), findsOneWidget);

    for (final tab in ['角色配装', '声骸仓库', '止损计算']) {
      await tester.tap(find.widgetWithText(TextButton, tab));
      await tester.pumpAndSettle();
    }
    await tester.enterText(find.widgetWithText(TextField, '80'), '95');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '导出 JSON'));
    await tester.pump();
    expect(store.exported?.resourceInventory?.tuners, 95);

    final manual = find.widgetWithText(ChoiceChip, '偏缺经验');
    await tester.ensureVisible(manual);
    await tester.tap(manual);
    await tester.pump();
    expect(store.saved.resourceMode, 'experience');
    await open(store.saved);
    expect(tester.widget<ChoiceChip>(manual).selected, isTrue);
    expect(find.text('自动判断'), findsNothing);

    await tester.tap(find.widgetWithText(OutlinedButton, '导出 JSON'));
    await tester.pump();
    expect(store.exported?.resourceMode, 'experience');
    expect(store.exported?.resourceInventory?.tuners, 95);
    expect(store.exported?.echoes.single.id, echo.id);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('角色配装从本地档案显示 4C 散华样例评分', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = Library(
      echoes: [echo],
      loadouts: const [
        Loadout(
          characterId: 1102,
          presetFile: 'calc.json',
          slots: ['sanhua-sample', null, null, null, null],
        ),
      ],
    );
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );
    expect(find.text('止损计算'), findsOneWidget);
    expect(find.text('声骸止损'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pump();

    expect(find.text('角色配装'), findsOneWidget);
    expect(find.text('角色面板'), findsNothing);
    expect(find.text('已装备声骸'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('character-panel')),
        matching: find.text('散华 · 冷凝'),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('满技能'), findsNothing);
    expect(find.widgetWithText(OutlinedButton, '技能、套装、共鸣链'), findsOneWidget);
    final characterColumn = find.byKey(
      const ValueKey('loadout-character-column'),
    );
    final echoColumn = find.byKey(const ValueKey('loadout-echo-column'));
    expect(tester.getSize(characterColumn).width, greaterThan(350));
    expect(
      tester.getRect(characterColumn).top,
      closeTo(tester.getRect(echoColumn).top, 0.5),
    );
    expect(
      tester.getRect(characterColumn).bottom,
      closeTo(tester.getRect(echoColumn).bottom, 0.5),
    );

    final summary = find.byKey(const ValueKey('loadout-summary-card'));
    final slots = [
      for (var index = 0; index < 5; index++)
        find.byKey(ValueKey('loadout-slot-card-$index')),
    ];
    final summaryRect = tester.getRect(summary);
    expect(summaryRect.width, lessThan(200));
    expect(summaryRect.height, greaterThan(285));
    final slotRects = slots.map(tester.getRect).toList();
    for (final rect in slotRects) {
      expect(rect.width, closeTo(summaryRect.width, 0.01));
      expect(rect.height, closeTo(summaryRect.height, 0.01));
    }
    expect(slotRects[0].top, summaryRect.top);
    expect(slotRects[1].top, summaryRect.top);
    expect(slotRects[0].left, greaterThan(summaryRect.right));
    expect(slotRects[1].left, greaterThan(slotRects[0].right));
    expect(slotRects[2].top, greaterThan(summaryRect.bottom));
    expect(slotRects[3].top, slotRects[2].top);
    expect(slotRects[4].top, slotRects[2].top);
    expect(slotRects[2].left, summaryRect.left);
    expect(slotRects[3].left, slotRects[0].left);
    expect(slotRects[4].left, slotRects[1].left);
    expect(
      find.descendant(of: summary, matching: find.text('4 / 12')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summary, matching: find.text('40.67')),
      findsNWidgets(2),
    );
    final bars = [
      for (var index = 0; index < 5; index++)
        find.byKey(ValueKey('loadout-slot-bar-$index')),
    ];
    final firstBar = bars.first;
    final firstBarRect = tester.getRect(firstBar);
    for (final bar in bars) {
      expect(tester.getSize(bar).height, greaterThanOrEqualTo(72));
      expect(tester.getRect(bar).top, firstBarRect.top);
      expect(tester.getRect(bar).bottom, firstBarRect.bottom);
    }
    final barScore = find.descendant(
      of: firstBar,
      matching: find.text('40.67'),
    );
    final barGrade = find.descendant(of: firstBar, matching: find.text('SS'));
    expect(tester.getCenter(barScore).dx, closeTo(firstBarRect.center.dx, 0.5));
    expect(tester.getCenter(barGrade).dx, closeTo(firstBarRect.center.dx, 0.5));
    final scoreRect = tester.getRect(barScore);
    final gradeRect = tester.getRect(barGrade);
    expect(scoreRect.top, greaterThan(firstBarRect.center.dy));
    expect(scoreRect.bottom, lessThanOrEqualTo(gradeRect.top));
    expect(firstBarRect.bottom - gradeRect.bottom, inInclusiveRange(3, 5));
    final fill = tester.widget<FractionallySizedBox>(
      find.descendant(
        of: firstBar,
        matching: find.byType(FractionallySizedBox),
      ),
    );
    expect(fill.heightFactor, closeTo(40.67 / 50, 0.0001));
    final fillDecoration =
        (fill.child! as DecoratedBox).decoration as BoxDecoration;
    final fillColor = colors.gradePalette('SS').fg;
    expect((fillDecoration.gradient! as LinearGradient).colors, [
      fillColor.withValues(alpha: 0.26),
      fillColor.withValues(alpha: 0.14),
    ]);
    expect(
      fillDecoration.border,
      Border(top: BorderSide(color: fillColor, width: 2)),
    );
    for (final (index, bar) in bars.indexed.skip(1)) {
      final emptyLabel = find.descendant(of: bar, matching: find.text('—'));
      final centerOffset =
          tester.getCenter(emptyLabel) - tester.getRect(bar).center;
      expect(centerOffset.distance, lessThan(0.5));
      expect(find.byTooltip('槽位 ${index + 1} · 未装备'), findsOneWidget);
    }
    expect(find.byTooltip('槽位 1 · 40.67 分 (SS)'), findsOneWidget);
    expect(
      find.descendant(of: slots.first, matching: find.text('40.67')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: slots.first, matching: find.text('固定攻击')),
      findsNWidgets(2),
    );
    expect(
      find.descendant(of: slots.first, matching: find.text('8.1%')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: slots.first, matching: find.byType(Scrollable)),
      findsNothing,
    );
    final lastSubStat = find.byKey(
      const ValueKey('echo-stat-sanhua-sample-sub-共鸣技能伤害加成'),
    );
    final selector = find.byKey(const ValueKey('loadout-slot-picker-0'));
    expect(
      tester.getRect(lastSubStat).bottom,
      lessThan(tester.getRect(selector).top),
    );
    expect(tester.getRect(selector).bottom, lessThan(slotRects.first.bottom));
    expect(
      find.descendant(of: summary, matching: find.text('槽位构成')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: summary, matching: find.textContaining('均分')),
      findsOneWidget,
    );
    expect(find.widgetWithText(OutlinedButton, '声骸预览'), findsNothing);
    final crit = find.byKey(const ValueKey('character-panel-total-暴击'));
    expect(tester.widget<Text>(crit).data, '35.1%');

    await tester.tap(find.byKey(const ValueKey('character-panel-details')));
    await tester.pumpAndSettle();
    expect(find.text('90级基础'), findsOneWidget);
    expect(find.text('12%'), findsAtLeastNWidgets(2));
    await tester.tap(find.widgetWithText(TextButton, '关闭'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('preview-echo-slot-0')));
    await tester.pumpAndSettle();
    expect(find.text('散华 · 声骸预览'), findsOneWidget);
    final preview = find.widgetWithText(AlertDialog, '散华 · 声骸预览');
    expect(
      find.descendant(of: preview, matching: find.text('副词条 · 5 / 5')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: preview, matching: find.text('8.1%')),
      findsOneWidget,
    );
    await tester.tap(find.widgetWithText(TextButton, '关闭'));
    await tester.pumpAndSettle();

    final picker = find.byKey(const ValueKey('select-loadout-character'));
    final search = find.byKey(const ValueKey('character-search'));
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.enterText(search, '没有这位角色');
    await tester.pump();
    expect(find.text('未找到匹配的角色'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(find.text('40.67'), findsNWidgets(3));

    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.enterText(search, '吟霖 导电');
    await tester.pump();
    await tester.tap(find.widgetWithText(ListTile, '吟霖'));
    await tester.pumpAndSettle();
    expect(
      find.descendant(of: picker, matching: find.text('吟霖 · 导电')),
      findsOneWidget,
    );
    expect(find.text('0 / 12'), findsOneWidget);
    expect(tester.widget<Text>(crit).data, '13%');

    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pump();
    expect(find.text('声骸仓库'), findsOneWidget);
    expect(find.textContaining('评分 · 吟霖'), findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pump();
    expect(tester.widget<Text>(crit).data, '13%');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('窄窗口的配装卡片为长套装名统一增高，无需在卡片内滚动', (tester) async {
    await tester.binding.setSurfaceSize(const Size(520, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final longSetName = List.filled(10, '长名称换行时仍要显示完整词条的合鸣套装').join(' · ');
    final library = Library(
      echoes: [
        Echo(
          id: echo.id,
          name: echo.name,
          cost: echo.cost,
          primary: echo.primary,
          mainValue: echo.mainValue,
          secondaryValue: echo.secondaryValue,
          sub: echo.sub,
          setName: longSetName,
        ),
      ],
      loadouts: const [
        Loadout(
          characterId: 1102,
          presetFile: 'calc.json',
          slots: ['sanhua-sample', null, null, null, null],
        ),
      ],
    );
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pump();

    final equippedCard = find.byKey(const ValueKey('loadout-slot-card-0'));
    final summary = find.byKey(const ValueKey('loadout-summary-card'));
    final lastCard = find.byKey(const ValueKey('loadout-slot-card-4'));
    final setLabel = find.descendant(
      of: equippedCard,
      matching: find.text(longSetName),
    );
    final selector = find.byKey(const ValueKey('loadout-slot-picker-0'));
    final finalStat = find.byKey(
      const ValueKey('echo-stat-sanhua-sample-sub-共鸣技能伤害加成'),
    );
    final equippedRect = tester.getRect(equippedCard);
    expect(equippedRect.height, greaterThan(304));
    expect(tester.getSize(summary), equippedRect.size);
    expect(tester.getSize(lastCard), equippedRect.size);
    final bar = find.byKey(const ValueKey('loadout-slot-bar-0'));
    final barRect = tester.getRect(bar);
    expect(barRect.height, greaterThan(72));
    expect(tester.getRect(summary).contains(barRect.center), isTrue);
    final fittedLabels = find.descendant(
      of: bar,
      matching: find.byType(FittedBox),
    );
    final fittedRect = tester.getRect(fittedLabels);
    expect(fittedRect.left, greaterThanOrEqualTo(barRect.left));
    expect(fittedRect.right, lessThanOrEqualTo(barRect.right));
    expect(fittedRect.top, greaterThan(barRect.top));
    expect(barRect.bottom - fittedRect.bottom, inInclusiveRange(3, 5));
    expect(tester.getRect(setLabel).height, greaterThan(22));
    expect(
      tester.getRect(setLabel).bottom,
      lessThan(tester.getRect(finalStat).top),
    );
    expect(
      tester.getRect(finalStat).bottom,
      lessThan(tester.getRect(selector).top),
    );
    expect(tester.getRect(selector).bottom, lessThan(equippedRect.bottom));
    expect(
      find.descendant(of: equippedCard, matching: find.byType(Scrollable)),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('配装卡片为旧档显示唯一套装，多套装声骸保留未选择状态', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = Library(
      echoes: const [
        Echo(
          id: 'old-dreamless',
          name: '无妄者',
          cost: 4,
          primary: '暴击',
          mainValue: 22,
          secondaryValue: 150,
          sub: [],
        ),
        Echo(
          id: 'old-wolf',
          name: '霜鬃狼',
          cost: 1,
          primary: '攻击%',
          mainValue: 18,
          secondaryValue: 2280,
          sub: [],
          catalogId: 'wolf',
        ),
      ],
      loadouts: const [
        Loadout(
          characterId: 1102,
          presetFile: 'calc.json',
          slots: ['old-dreamless', 'old-wolf', null, null, null],
        ),
      ],
    );
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pump();

    final dreamlessCard = find.byKey(const ValueKey('loadout-slot-card-0'));
    expect(
      find.descendant(of: dreamlessCard, matching: find.text('沉日劫明')),
      findsOneWidget,
    );
    final wolfCard = find.byKey(const ValueKey('loadout-slot-card-1'));
    expect(
      find.descendant(of: wolfCard, matching: find.text('此间永驻之光')),
      findsNothing,
    );
    expect(
      find.descendant(of: wolfCard, matching: find.text('幽夜隐匿之帷')),
      findsNothing,
    );
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('窄屏可从空仓库新建声骸，选图和粘贴入口均可直接点击', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 800);
    addTearDown(tester.view.reset);
    final library = Library.empty();
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '新建声骸'));
    await tester.pumpAndSettle();
    expect(find.text('截图识别').hitTestable(), findsOneWidget);
    expect(find.text('粘贴截图').hitTestable(), findsOneWidget);
    expect(find.text('保存声骸').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('顶部独立声骸仓库编辑后可在角色配装装备', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = Library(echoes: [echo]);
    final store = _TestStore(catalog, library);
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: store,
        initialLibrary: library,
      ),
    );

    final loadoutTab = find.widgetWithText(TextButton, '角色配装');
    final warehouseTab = find.widgetWithText(TextButton, '声骸仓库');
    final addEcho = find.widgetWithText(FilledButton, '新建声骸');
    final editEcho = find.widgetWithText(OutlinedButton, '编辑');
    await tester.tap(loadoutTab);
    await tester.pump();
    expect(addEcho, findsNothing);
    expect(editEcho, findsNothing);
    expect(warehouseTab, findsOneWidget);

    await tester.tap(warehouseTab);
    await tester.pump();
    expect(addEcho, findsOneWidget);
    expect(find.text('40.67'), findsOneWidget);
    expect(find.text('已装备声骸'), findsNothing);
    await tester.tap(editEcho);
    await tester.pumpAndSettle();
    const updatedName = '已改名声骸';
    await tester.enterText(
      find.widgetWithText(TextField, echo.name),
      updatedName,
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存声骸'));
    await tester.pumpAndSettle();
    expect(find.text(updatedName), findsOneWidget);
    expect(store.saved.echoes.single.name, updatedName);

    await tester.tap(loadoutTab);
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('loadout-slot-picker-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('warehouse-echo-${echo.id}')));
    await tester.pumpAndSettle();
    expect(store.saved.loadouts.single.slots.first, echo.id);
    expect(find.text(updatedName), findsOneWidget);
    expect(find.text('4 / 12'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('旧档按图鉴还原套装，仓库、参考和编辑器使用一致的名称', (tester) async {
    Echo saved(String id, String name, {String? setId, String? setName}) =>
        Echo(
          id: id,
          name: name,
          cost: 4,
          primary: '暴击',
          mainValue: 22,
          secondaryValue: 150,
          sub: const [],
          setId: setId,
          setName: setName,
        );
    final store = _TestStore(
      catalog,
      Library(
        echoes: [
          saved('legacy-id', '仅有 ID', setId: 'healing'),
          saved('legacy-name', '仅有名称', setName: '轻云出月'),
          saved('legacy-implicit', '无妄者'),
        ],
      ),
    );
    await openWithStore(tester, store);
    String? cardSet(String key) => tester
        .widget<EchoSummaryCard>(find.byKey(ValueKey(key)))
        .setNameOverride;
    await tester.tap(find.byKey(const ValueKey('stop-reference-picker-0')));
    await tester.pumpAndSettle();
    expect(cardSet('warehouse-echo-legacy-id'), '隐世回光');
    await tester.tap(
      find.byKey(const ValueKey('warehouse-echo-legacy-implicit')),
    );
    await tester.pumpAndSettle();
    expect(cardSet('stop-reference-echo-0'), '沉日劫明');
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pumpAndSettle();
    expect(cardSet('warehouse-echo-legacy-id'), '隐世回光');
    await tester.tap(find.byKey(const ValueKey('warehouse-set')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('沉日劫明').last);
    await tester.pumpAndSettle();
    expect(find.text('无妄者'), findsOneWidget);
    expect(find.text('仅有 ID'), findsNothing);
    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('warehouse-echo-legacy-name')),
        matching: find.text('编辑'),
      ),
    );
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<CompactSelect<String>>(
            find.byKey(const ValueKey('echo-editor-set')),
          )
          .value,
      'energy',
    );
    await tester.tap(find.widgetWithText(FilledButton, '保存声骸'));
    await tester.pumpAndSettle();
    expect(store.saved.echoes[1].setName, '轻云出月');
    expect(store.saved.echoes[1].setId, 'energy');

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('warehouse-echo-legacy-implicit')),
        matching: find.text('编辑'),
      ),
    );
    await tester.pumpAndSettle();
    String? shownSet() => tester
        .widget<CompactSelect<String>>(
          find.byKey(const ValueKey('echo-editor-set')),
        )
        .value;
    expect(shownSet(), 'havoc');
    await tester.enterText(find.widgetWithText(TextField, '无妄者'), '鸣钟之龟');
    await tester.pumpAndSettle();
    expect(shownSet(), isEmpty);
    await tester.tap(find.widgetWithText(FilledButton, '保存声骸'));
    await tester.pumpAndSettle();
    expect(store.saved.echoes.last.name, '鸣钟之龟');
    expect(store.saved.echoes.last.setName, isNull);
    expect(store.saved.echoes.last.setId, isNull);
    expect(cardSet('warehouse-echo-legacy-implicit'), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('小屏弹出键盘后图鉴仍可滚动选择，搜索兼容分隔符与全角字母', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 640);
    addTearDown(tester.view.reset);
    final book = EchoEncyclopedia.fromJson({
      'sets': [
        {'id': 'snow', 'name': '雪落无声之愿'},
      ],
      'echoes': [
        for (final (id, name) in [('one', '异相·双极·渊陨重锋'), ('two', '岩蛛S4型')])
          {
            'id': id,
            'name': name,
            'cost': 3,
            'setIds': ['snow'],
          },
      ],
    });
    await tester.pumpWidget(const MaterialApp(home: Scaffold()));
    final choice = showEchoCatalogPicker(
      tester.element(find.byType(Scaffold)),
      encyclopedia: book,
      maxCost: 4,
    );
    await tester.pumpAndSettle();
    tester.view.viewInsets = const FakeViewPadding(bottom: 300);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final input = find.byKey(const Key('echo-catalog-search'));
    await tester.enterText(input, '异相 双极渊陨');
    await tester.pumpAndSettle();
    expect(find.text('没有符合条件的声骸'), findsNothing);
    await tester.enterText(input, '岩蛛ｓ４');
    await tester.pumpAndSettle();
    final tile = find.byKey(const Key('echo-catalog-two'));
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect((await choice)?.species.name, '岩蛛S4型');
  });

  testWidgets('大仓库与选槽弹窗按需构建卡片，仍可搜索和装备列表末尾的声骸', (tester) async {
    final library = Library(
      echoes: [
        for (var i = 0; i < 300; i++)
          Echo(
            id: 'bulk-$i',
            name: '库存编号$i',
            catalogId: i == 299 ? 'wolf' : null,
            cost: 1,
            primary: '攻击%',
            mainValue: 18,
            secondaryValue: 2280,
            sub: const [],
          ),
      ],
    );
    final store = _TestStore(catalog, library);
    await openWithStore(tester, store);
    final cards = find.byType(EchoSummaryCard);
    expect(
      find.byType(EchoSummaryCard, skipOffstage: false).evaluate().length,
      0,
    );
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pumpAndSettle();
    expect(cards.evaluate().length, inInclusiveRange(1, 60));
    expect(find.text('已存声骸 · 300'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('warehouse-sort')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('评分从高到低').last);
    await tester.pumpAndSettle();
    final ranked = tester.widgetList<EchoSummaryCard>(cards).toList();
    expect(ranked.length, inInclusiveRange(2, 60));
    expect(
      ranked.map((card) => card.echo.id),
      library.echoes.take(ranked.length).map((echo) => echo.id),
      reason: '同分时保留入库顺序',
    );
    final search = find.byKey(const ValueKey('warehouse-search'));
    await tester.enterText(search, '编号299');
    await tester.pumpAndSettle();
    expect(find.text('库存编号299'), findsOneWidget);
    expect(cards, findsOneWidget);
    await tester.tap(find.text('清除筛选'));
    await tester.pumpAndSettle();
    await tester.drag(cards.first, const Offset(0, -620));
    await tester.pumpAndSettle();
    expect(find.text('库存编号0').hitTestable(), findsNothing);
    await tester.tap(find.byTooltip('返回顶部'));
    await tester.pumpAndSettle();
    expect(search.hitTestable(), findsOneWidget);
    expect(find.byTooltip('返回顶部'), findsNothing);
    await tester.enterText(search, '霜鬃狼');
    await tester.pumpAndSettle();
    expect(find.text('库存编号299'), findsOneWidget);
    expect(cards, findsOneWidget);
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('loadout-slot-picker-0')));
    await tester.pumpAndSettle();
    expect(cards.evaluate().length, inInclusiveRange(1, 60));
    final searchPosition = tester.getCenter(search);
    await tester.enterText(search, '查无此物');
    await tester.pumpAndSettle();
    expect(find.text('没有符合条件的声骸'), findsOneWidget);
    expect(tester.getCenter(search), searchPosition);
    await tester.enterText(search, '编号299');
    await tester.pumpAndSettle();
    expect(tester.getCenter(search), searchPosition);
    await tester.tap(find.byKey(const ValueKey('warehouse-echo-bulk-299')));
    await tester.pumpAndSettle();
    expect(store.saved.loadouts.single.slots.first, 'bulk-299');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('仓库合并名称、套装、COST 和主词条筛选，并可按当前角色评分降序', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const low = Echo(
      id: 'low',
      name: '测试·低分',
      cost: 4,
      primary: '暴击',
      mainValue: 6,
      secondaryValue: 0,
      sub: [],
      setName: '隐世回光',
    );
    const high = Echo(
      id: 'high',
      name: '测试·高分',
      cost: 4,
      primary: '暴击',
      mainValue: 22,
      secondaryValue: 150,
      sub: [StatValue('暴击', 8.1)],
      setId: 'healing',
      setName: '隐世回光',
    );
    const oneCost = Echo(
      id: 'one-cost',
      name: '测试·一费',
      cost: 1,
      primary: '攻击%',
      mainValue: 18,
      secondaryValue: 2280,
      sub: [],
      setId: 'healing',
      setName: '隐世回光',
    );
    const attack = Echo(
      id: 'attack',
      name: '测试·攻击',
      cost: 4,
      primary: '攻击%',
      mainValue: 33,
      secondaryValue: 150,
      sub: [],
      setId: 'healing',
      setName: '隐世回光',
    );
    final library = Library(echoes: [low, high, oneCost, attack, echo]);
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pump();

    Future<void> select(String key, String value) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(value).last);
      await tester.pumpAndSettle();
    }

    final lowRow = find.byKey(const ValueKey('warehouse-echo-low'));
    final highRow = find.byKey(const ValueKey('warehouse-echo-high'));
    expect(tester.getTopLeft(lowRow).dy, tester.getTopLeft(highRow).dy);
    expect(
      tester.getTopLeft(lowRow).dx,
      lessThan(tester.getTopLeft(highRow).dx),
    );
    await select('warehouse-sort', '评分从高到低');
    final order = tester
        .widgetList<EchoSummaryCard>(find.byType(EchoSummaryCard))
        .map((card) => card.echo.id)
        .toList();
    expect(order.indexOf(high.id), lessThan(order.indexOf(low.id)));

    await select('warehouse-set', '隐世回光');
    expect(find.text(echo.name), findsNothing);
    expect(lowRow, findsOneWidget);
    await select('warehouse-cost', '4C');
    expect(find.text(oneCost.name), findsNothing);
    await select('warehouse-main', '暴击率');
    expect(find.text(attack.name), findsNothing);
    expect(lowRow, findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('warehouse-search')),
      '测试 高分',
    );
    await tester.pump();
    expect(lowRow, findsNothing);
    expect(highRow, findsOneWidget);
    await tester.tap(find.byTooltip('清除搜索'));
    await tester.pump();
    expect(lowRow, findsOneWidget);
    expect(highRow, findsOneWidget);
    expect(find.text(attack.name), findsNothing);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('仓库按名称和属性筛选角色，评分预设与配装同步', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = Library(echoes: [echo]);
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pump();

    final picker = find.byKey(const ValueKey('warehouse-character'));
    final search = find.byKey(const ValueKey('character-search'));

    Future<void> select(String key, String value) async {
      await tester.tap(find.byKey(ValueKey(key)));
      await tester.pumpAndSettle();
      await tester.tap(find.text(value).last);
      await tester.pumpAndSettle();
    }

    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(find.text('全部属性'), findsOneWidget);
    await tester.enterText(search, '白芷');
    await tester.pump();
    await select('character-attribute-filter', '热熔');
    expect(find.text('未找到匹配的角色'), findsOneWidget);
    await select('character-attribute-filter', '冷凝');
    await tester.tap(find.widgetWithText(ListTile, '白芷'));
    await tester.pumpAndSettle();

    expect(find.textContaining('评分 · 白芷'), findsOneWidget);
    final card = find.byKey(const ValueKey('warehouse-echo-sanhua-sample'));
    expect(tester.widget<EchoSummaryCard>(card).score.score, 0);

    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.enterText(search, '洛瑟菈');
    await tester.pump();
    await tester.tap(find.widgetWithText(ListTile, '洛瑟菈'));
    await tester.pumpAndSettle();
    await select('warehouse-preset', '洛瑟菈-声骸');

    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.enterText(search, '散华');
    await tester.pump();
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EchoSummaryCard>(card).preset.file,
      'calc-phantom.json',
    );

    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pump();
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('select-loadout-character')),
        matching: find.text('洛瑟菈 · 冷凝'),
      ),
      findsOneWidget,
    );
    expect(find.text('洛瑟菈-声骸'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('仓库从图鉴按套装筛选后直接保存默认套装', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = Library.empty();
    final store = _TestStore(catalog, library);
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: store,
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '新建声骸'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '从图鉴选择'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('echo-catalog-set')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('幽夜隐匿之帷').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('echo-catalog-wolf')));
    await tester.pumpAndSettle();
    expect(find.text('幽夜隐匿之帷'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '保存声骸'));
    await tester.pumpAndSettle();
    expect(store.saved.echoes.single.setId, 'veil');
    expect(store.saved.echoes.single.setName, '幽夜隐匿之帷');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('编辑窗口只选主词条，副词条的类型和数值区域均支持滚轮', (tester) async {
    await tester.binding.setSurfaceSize(const Size(900, 600));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final legacy = Echo(
      id: 'legacy-partial',
      name: '旧档样例',
      cost: 4,
      primary: '暴击',
      mainValue: 15.7,
      secondaryValue: 128,
      sub: echo.sub,
    );
    final library = Library(echoes: [legacy]);
    final store = _TestStore(catalog, library);
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: store,
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, '编辑'));
    await tester.pumpAndSettle();
    final first = find.byKey(const ValueKey('echo-sub-value-0'));
    final last = find.byKey(const ValueKey('echo-sub-value-4'));
    expect(find.byKey(const ValueKey('echo-main-stat')), findsOneWidget);
    expect(find.text('第一条当前数值'), findsNothing);
    expect(last.hitTestable(), findsOneWidget);
    expect(first.hitTestable(), findsOneWidget);
    Future<void> wheel(Finder field, double delta) async {
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: tester.getCenter(field),
          scrollDelta: Offset(0, delta),
          kind: PointerDeviceKind.mouse,
        ),
      );
      await tester.pump();
    }

    await wheel(find.byKey(const ValueKey('echo-sub-stat-0')), -120);
    expect(
      find.descendant(of: first, matching: find.text('8.7%')),
      findsOneWidget,
    );
    await wheel(first, 120);
    expect(
      find.descendant(of: first, matching: find.text('8.1%')),
      findsOneWidget,
    );
    await tester.tap(first);
    await tester.pumpAndSettle();
    expect(find.text('6.3%').last.hitTestable(), findsOneWidget);
    final topTier = find.text('10.5%').last;
    expect(topTier.hitTestable(), findsOneWidget);
    await tester.tap(topTier);
    await tester.pumpAndSettle();
    await wheel(first, -120);
    await tester.tap(find.widgetWithText(FilledButton, '保存声骸'));
    await tester.pumpAndSettle();
    expect(store.saved.echoes.single.sub.first.value, 10.5);
    expect(store.saved.echoes.single.mainValue, 15.7);
    expect(store.saved.echoes.single.secondaryValue, 128);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('止损按名称和属性选角色，修改词条后须再次应用计算', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = Library.empty();
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );

    final apply = find.byKey(const ValueKey('apply-stop-calculation'));
    final probability = find.byWidgetPredicate(
      (widget) =>
          widget is Column &&
          widget.children.any(
            (child) => child is Text && child.data == '拉满达标率',
          ),
    );
    Finder result(String value) =>
        find.descendant(of: probability, matching: find.text(value));

    await tester.pump(const Duration(milliseconds: 250));
    expect(find.text('应用计算'), findsOneWidget);
    expect(result('—'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('stop-character')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('character-search')),
      '白芷',
    );
    await tester.pump();

    Future<void> selectAttribute(String attribute) async {
      await tester.tap(
        find.byKey(const ValueKey('character-attribute-filter')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(attribute).last);
      await tester.pumpAndSettle();
    }

    await selectAttribute('热熔');
    expect(find.text('未找到匹配的角色'), findsOneWidget);
    await selectAttribute('冷凝');
    await tester.tap(find.widgetWithText(ListTile, '白芷'));
    await tester.pumpAndSettle();
    expect(find.text('白芷 · 冷凝'), findsOneWidget);

    final target = find.descendant(
      of: find.widgetWithText(FieldLabel, '目标分数'),
      matching: find.byType(TextField),
    );
    await tester.enterText(target, '0');
    await tester.pump(const Duration(milliseconds: 250));
    expect(result('—'), findsOneWidget);

    Future<void> applyAndExpect(String value) async {
      await tester.ensureVisible(apply);
      await tester.runAsync(() => tester.tap(apply));
      // The desktop calculation completes on a real isolate while the widget
      // test controls the clock that renders its result.
      for (var attempt = 0; attempt < 100; attempt++) {
        await tester.pump();
        if (result(value).evaluate().isNotEmpty) break;
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
      }
      expect(result(value), findsOneWidget);
    }

    await applyAndExpect('100%');

    final addSubstat = find.text('添加副词条');
    await tester.ensureVisible(addSubstat);
    await tester.tap(addSubstat);
    await tester.pump(const Duration(milliseconds: 250));
    expect(result('—'), findsOneWidget);
    expect(result('100%'), findsNothing);

    await tester.enterText(target, '50');
    await tester.pump(const Duration(milliseconds: 250));
    expect(result('—'), findsOneWidget);
    await applyAndExpect('0%');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('移除的参考不因重新导入同 ID 声骸而自动恢复', (tester) async {
    final initial = Library(echoes: [echo]);
    final store = _TestStore(catalog, initial);
    await openWithStore(tester, store);
    await tester.tap(find.byKey(const ValueKey('stop-reference-picker-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('warehouse-echo-${echo.id}')));
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('stop-reference-echo-0'));
    expect(card, findsOneWidget);
    for (final source in [Library.empty(), initial]) {
      store.incoming = source.serialize();
      await tester.tap(find.widgetWithText(OutlinedButton, '导入 JSON'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('替换本地'));
      await tester.pumpAndSettle();
      expect(card, findsNothing);
    }
    expect(store.saved.echoes.single.id, echo.id);
    expect(find.text('选择参考声骸 1'), findsOneWidget);
  });

  testWidgets('止损按条件挑选参考卡片，悬停显示词条与评分高亮', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const reference = Echo(
      id: 'comparison',
      name: '对比样例',
      cost: 4,
      primary: '暴击',
      mainValue: 22,
      secondaryValue: 150,
      sub: [
        StatValue('暴击', 8.1),
        StatValue('共鸣技能伤害加成', 9.4),
        StatValue('共鸣效率', 8.4),
        StatValue('防御', 40),
      ],
    );
    final library = Library(echoes: [reference, echo]);
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );
    await tester.tap(find.text('添加副词条'));
    await tester.pump();
    final type = find.byKey(const ValueKey('echo-sub-stat-0'));
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: tester.getCenter(type),
        scrollDelta: const Offset(0, -120),
        kind: PointerDeviceKind.mouse,
      ),
    );
    await tester.pump();
    expect(find.text('6.9%'), findsOneWidget);

    final picker = find.byKey(const ValueKey('stop-reference-picker-0'));
    await tester.ensureVisible(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('warehouse-search')),
      '对比',
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('warehouse-echo-sanhua-sample')),
      findsNothing,
    );
    await tester.tap(find.byKey(const ValueKey('warehouse-echo-comparison')));
    await tester.pumpAndSettle();
    final card = find.byKey(const ValueKey('stop-reference-echo-0'));
    expect(card, findsOneWidget);
    expect(find.text('拉满后超过'), findsOneWidget);
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(card));
    await tester.pump(const Duration(milliseconds: 330));
    await tester.pumpAndSettle();

    final crit = find.byKey(const ValueKey('echo-stat-comparison-sub-暴击'));
    final skill = find.byKey(
      const ValueKey('echo-stat-comparison-sub-共鸣技能伤害加成'),
    );
    final energy = find.byKey(const ValueKey('echo-stat-comparison-sub-共鸣效率'));
    final defense = find.byKey(const ValueKey('echo-stat-comparison-sub-防御'));
    final fixedAtk = find.byKey(const ValueKey('echo-stat-comparison-main-攻击'));
    expect(tester.widget<Text>(crit).style?.color, colors.statTierSFg);
    expect(tester.widget<Text>(skill).style?.color, colors.statTierAFg);
    expect(tester.widget<Text>(energy).style?.color, colors.statTierBFg);
    expect(tester.widget<Text>(defense).style?.color, colors.primaryText);
    expect(tester.widget<Text>(fixedAtk).style?.color, colors.statTierAFg);
    expect(find.text('8.1%'), findsOneWidget);
    await mouse.removePointer();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('仓库从图鉴录入的声骸可在配装页选用', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = Library.empty();
    final store = _TestStore(catalog, library);
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: store,
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pump();
    await tester.tap(find.widgetWithText(FilledButton, '新建声骸'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(OutlinedButton, '从图鉴选择'));
    await tester.pumpAndSettle();

    final search = find.byKey(const ValueKey('echo-catalog-search'));
    await tester.tap(find.byKey(const ValueKey('echo-catalog-set')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('此间永驻之光').last);
    await tester.pumpAndSettle();
    await tester.enterText(search, '霜');
    await tester.pump();
    expect(find.byKey(const ValueKey('echo-catalog-turtle')), findsNothing);
    await tester.tap(find.byKey(const ValueKey('echo-catalog-wolf')));
    await tester.pumpAndSettle();
    expect(find.text('霜鬃狼'), findsOneWidget);
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '1C')).selected,
      isTrue,
    );

    expect(find.text('此间永驻之光'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '保存声骸'));
    await tester.pumpAndSettle();

    final saved = store.saved.echoes.single;
    expect(saved.cost, 1);
    expect(saved.name, '霜鬃狼');
    expect(saved.catalogId, 'wolf');
    expect(saved.setId, 'light');
    expect(saved.setName, '此间永驻之光');
    expect(store.saved.loadouts, isEmpty);

    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pump();
    expect(find.text('新建并装备'), findsNothing);
    final firstSlot = find.byKey(const ValueKey('loadout-slot-picker-0'));
    await tester.ensureVisible(firstSlot);
    await tester.tap(firstSlot);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('warehouse-echo-${saved.id}')));
    await tester.pumpAndSettle();
    expect(store.saved.loadouts.single.slots.first, saved.id);
    expect(find.text('此间永驻之光'), findsOneWidget);
    final attack = find.byKey(const ValueKey('character-panel-total-攻击'));
    expect(tester.widget<Text>(attack).data, '357.5');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('配装左右布局、按角色显示武器并保留仅武器配装', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = Library(echoes: [echo]);
    final store = _TestStore(catalog, library);
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: store,
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pump();
    final left = find.byKey(const ValueKey('loadout-character-column'));
    final right = find.byKey(const ValueKey('loadout-echo-column'));
    expect(
      tester.getTopLeft(left).dy,
      closeTo(tester.getTopLeft(right).dy, 0.5),
    );
    expect(
      tester.getBottomLeft(left).dy,
      closeTo(tester.getBottomLeft(right).dy, 0.5),
    );
    expect(tester.getTopRight(left).dx, lessThan(tester.getTopLeft(right).dx));
    expect(find.text('新建并装备'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('loadout-weapon-picker')));
    await tester.pumpAndSettle();
    expect(find.text('测试四星迅刀'), findsOneWidget);
    expect(find.text('玉阙玄华'), findsNothing);
    await tester.tap(find.byKey(const ValueKey('loadout-weapon-test-sword')));
    await tester.pumpAndSettle();
    expect(store.saved.loadouts.single.weaponId, 'test-sword');
    expect(store.saved.loadouts.single.slots, [null, null, null, null, null]);
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('character-panel-total-攻击')))
          .data,
      '868',
    );
    expect(
      tester
          .widget<Text>(find.byKey(const ValueKey('character-panel-total-暴击')))
          .data,
      '25%',
    );

    await tester.tap(find.byKey(const ValueKey('loadout-slot-picker-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('warehouse-echo-${echo.id}')));
    await tester.pumpAndSettle();
    expect(store.saved.loadouts.single.slots.first, echo.id);
    expect(store.saved.loadouts.single.weaponId, 'test-sword');

    await tester.binding.setSurfaceSize(const Size(1366, 830));
    await tester.pumpAndSettle();
    final attributes = find.byKey(const ValueKey('character-panel'));
    final lastSlot = find.byKey(const ValueKey('loadout-slot-card-4'));
    expect(
      tester.getBottomLeft(attributes).dy,
      closeTo(tester.getBottomLeft(lastSlot).dy, 0.5),
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, '编辑'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, '删除声骸'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, '确认删除'));
    await tester.pumpAndSettle();
    expect(store.saved.echoes, isEmpty);
    expect(store.saved.loadouts.single.slots, [null, null, null, null, null]);
    expect(store.saved.loadouts.single.weaponId, 'test-sword');
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('角色面板随评分预设切换高亮属性名称和数值', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final allCharacterStats = CharacterStatsCatalog.fromJson(
      jsonDecode(File('data/character_stats.json').readAsStringSync()),
    );
    final library = Library.empty();
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: allCharacterStats,
        weapons: weapons,
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('select-loadout-character')));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const ValueKey('character-search')),
      '洛瑟菈',
    );
    await tester.pump();
    await tester.tap(find.widgetWithText(ListTile, '洛瑟菈'));
    await tester.pumpAndSettle();

    Text attribute(String field, String stat) => tester.widget<Text>(
      find.byKey(ValueKey('character-panel-$field-$stat')),
    );

    for (final field in ['label', 'total']) {
      expect(attribute(field, '攻击').style?.color, colors.statTierSFg);
      expect(attribute(field, '冷凝伤害加成').style?.color, colors.statTierSFg);
      expect(attribute(field, '普攻伤害加成').style?.color, colors.statTierAFg);
      expect(
        attribute(field, '共鸣技能伤害加成').style?.color,
        field == 'label' ? colors.muted : colors.primaryText,
      );
    }
    await tester.tap(find.widgetWithText(DropdownButton<String>, '洛瑟菈-霜渐'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('洛瑟菈-声骸').last);
    await tester.pumpAndSettle();

    for (final field in ['label', 'total']) {
      expect(attribute(field, '攻击').style?.color, colors.statTierSFg);
      expect(attribute(field, '普攻伤害加成').style?.color, colors.statTierBFg);
      expect(attribute(field, '共鸣技能伤害加成').style?.color, colors.statTierBFg);
      expect(
        attribute(field, '共鸣技能伤害加成').style?.fontWeight,
        field == 'label' ? FontWeight.w600 : FontWeight.w700,
      );
      expect(
        attribute(field, '生命').style?.color,
        field == 'label' ? colors.muted : colors.primaryText,
      );
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('武器选择和已装备武器悬停显示技能，可按专武角色搜索', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final library = Library.empty();
    final store = _TestStore(catalog, library);
    final effects = LoadoutEffectsCatalog.fromJson(
      characterData: {'characters': <String, Object?>{}},
      weaponData: {
        'weapons': {
          'test-sword': [
            {
              'id': 'weapon',
              'name': '迅刀谐振样例',
              'description': '施放变奏技能时，攻击提升10%。',
            },
          ],
        },
      },
      echoData: {'sets': <String, Object?>{}, 'echoes': <String, Object?>{}},
    );
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        loadoutEffects: effects,
        store: store,
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pumpAndSettle();
    final picker = find.byKey(const ValueKey('loadout-weapon-picker'));
    final weapon = find.byKey(const ValueKey('loadout-weapon-test-sword'));
    final skillText = find.text('施放变奏技能时，攻击提升10%。');
    final baseAttack = find.textContaining('基础攻击力 500');
    final secondary = find.textContaining('暴击率 20%');
    final signature = find.text('散华专武');

    await tester.tap(picker);
    await tester.pumpAndSettle();
    expect(signature, findsOneWidget);
    expect(find.text('测试四星迅刀'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('loadout-weapon-search')),
      '散华',
    );
    await tester.pump();
    expect(weapon, findsOneWidget);
    expect(find.text('测试四星迅刀'), findsNothing);
    expect(skillText, findsNothing);

    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(weapon));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(skillText, findsOneWidget);
    expect(baseAttack, findsAtLeastNWidgets(2));
    expect(secondary, findsAtLeastNWidgets(2));
    expect(store.saved.loadouts, isEmpty);

    await mouse.moveTo(const Offset(8, 8));
    await tester.pumpAndSettle();
    expect(skillText, findsNothing);
    await tester.tap(weapon);
    await tester.pumpAndSettle();
    expect(store.saved.loadouts.single.weaponId, 'test-sword');
    expect(signature, findsOneWidget);
    expect(skillText, findsNothing);

    await mouse.moveTo(tester.getCenter(picker));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();
    expect(skillText, findsOneWidget);
    expect(baseAttack, findsAtLeastNWidgets(2));
    expect(secondary, findsAtLeastNWidgets(2));
    await mouse.removePointer();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('共鸣链在窄屏直接可选，横屏仍可查看节点并应用选择', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.reset);
    final chains = LoadoutEffectOwner(
      source: EffectSource.resonanceChain,
      characterId: 1102,
      id: '1102',
      name: '散华',
      effects: [
        for (var i = 1; i <= 6; i++)
          LoadoutEffect(
            id: 'chain-$i',
            name: '节点$i',
            resonanceLevel: i,
            description: '说明$i',
          ),
      ],
    );
    int? chosen;
    await tester.pumpWidget(
      MaterialApp(
        theme: colors.buildTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                final result = await showLoadoutEffects(
                  context,
                  characterName: '散华',
                  owners: [chains],
                  selected: {},
                  resonanceLevel: 0,
                );
                chosen = result?.resonanceLevel;
              },
              child: const Text('技能'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('技能'));
    await tester.pumpAndSettle();
    final tab = find.byKey(
      const ValueKey('loadout-effects-tab-resonanceChain'),
    );
    expect(tab.hitTestable(), findsOneWidget);
    await tester.tap(tab);
    await tester.pumpAndSettle();
    final last = find.byKey(const ValueKey('resonance-level-6'));
    await tester.tap(last);
    await tester.pumpAndSettle();
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final size in [const Size(320, 245), const Size(568, 245)]) {
      tester.view.physicalSize = size;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('应用加成').hitTestable(), findsOneWidget);
      expect(tester.widget<ChoiceChip>(last).selected, isTrue);
    }
    await tester.ensureVisible(find.text('说明6'));
    await tester.pumpAndSettle();
    expect(find.text('说明6').hitTestable(), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, '应用加成'));
    await tester.pumpAndSettle();
    expect(chosen, 6);
  });

  testWidgets('配装查看技能与共鸣链，并在面板和明细中显示加成', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final effects = LoadoutEffectsCatalog.fromJson(
      characterData: {
        'characters': {
          '1102': [
            {
              'id': 'inherent',
              'name': '固有技能样例',
              'description': '固有技能的完整说明。',
              'bonuses': [
                {
                  'stat': '暴击',
                  'value': 2,
                  'condition': '状态甲',
                  'exclusiveGroup': 'mode',
                },
                {
                  'stat': '暴击',
                  'value': 6,
                  'condition': '状态乙',
                  'exclusiveGroup': 'mode',
                },
              ],
            },
          ],
        },
        'resonanceChains': {
          '1102': [
            {
              'id': 'chain-1',
              'name': '首链',
              'description': '常驻加成。',
              'bonuses': [
                {'stat': '暴击', 'value': 7},
              ],
            },
            {
              'id': 'chain-2',
              'name': '次链',
              'description': '条件加成。',
              'bonuses': [
                {'stat': '暴击', 'value': 10, 'condition': '第二链触发条件'},
              ],
            },
            for (var level = 3; level <= 6; level++)
              {
                'id': 'chain-$level',
                'name': '链节点 $level',
                'description': '节点说明。',
              },
          ],
        },
      },
      weaponData: {
        'weapons': {
          'test-sword': [
            {
              'id': 'weapon',
              'name': '武器技能样例',
              'description': '武器技能的完整说明。',
              'bonuses': [
                {'stat': '暴击', 'value': 3},
              ],
            },
          ],
        },
      },
      echoData: {
        'sets': {
          'havoc': [
            {
              'id': 'sonata',
              'name': '1件套',
              'pieces': 1,
              'description': '合鸣套装的完整说明。',
              'bonuses': [
                {'stat': '暴击', 'value': 4},
              ],
            },
          ],
        },
        'echoes': {
          'dreamless': [
            {
              'id': 'echo',
              'name': '声骸技能样例',
              'description': '首位声骸的完整说明。',
              'bonuses': [
                {'stat': '暴击', 'value': 5},
              ],
            },
          ],
        },
      },
    );
    final library = Library(
      echoes: const [
        Echo(
          id: 'slot-zero',
          name: '无妄者',
          cost: 4,
          primary: '暴击伤害',
          mainValue: 44,
          secondaryValue: 150,
          sub: [],
        ),
      ],
      loadouts: const [
        Loadout(
          characterId: 1102,
          presetFile: 'calc.json',
          slots: ['slot-zero', null, null, null, null],
          weaponId: 'test-sword',
        ),
      ],
    );
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        loadoutEffects: effects,
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pump();

    final boosted = find.byKey(const ValueKey('character-panel-boosted-暴击'));
    TextSpan boostedText() =>
        tester.widget<Text>(boosted).textSpan! as TextSpan;
    String paintedText(TextSpan span) =>
        span.toPlainText(includeSemanticsLabels: false);
    final total = find.byKey(const ValueKey('character-panel-total-暴击'));
    expect(tester.widget<Text>(total).data, '37%');
    expect(paintedText(boostedText()), '(25% · +3% +4% +5%)');
    final button = find.byKey(const ValueKey('loadout-effects'));
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('固有技能的完整说明。'), findsOneWidget);
    final modeA = find.widgetWithText(CheckboxListTile, '状态甲');
    final modeB = find.widgetWithText(CheckboxListTile, '状态乙');
    expect(tester.widget<CheckboxListTile>(modeA).value, isFalse);
    await tester.tap(modeA);
    await tester.pump();
    await tester.tap(modeB);
    await tester.pump();
    expect(tester.widget<CheckboxListTile>(modeA).value, isFalse);
    expect(tester.widget<CheckboxListTile>(modeB).value, isTrue);

    for (final (tab, description) in [
      ('weapon', '武器技能的完整说明。'),
      ('sonata', '合鸣套装的完整说明。'),
      ('echo', '首位声骸的完整说明。'),
    ]) {
      await tester.tap(find.byKey(ValueKey('loadout-effects-tab-$tab')));
      await tester.pumpAndSettle();
      expect(find.text(description), findsOneWidget);
    }
    final chainTab = find.byKey(
      const ValueKey('loadout-effects-tab-resonanceChain'),
    );
    await tester.ensureVisible(chainTab);
    await tester.tap(chainTab);
    await tester.pumpAndSettle();
    final zero = find.byKey(const ValueKey('resonance-level-0'));
    final second = find.byKey(const ValueKey('resonance-level-2'));
    final chainTrigger = find.widgetWithText(CheckboxListTile, '第二链触发条件');
    expect(tester.widget<ChoiceChip>(zero).selected, isTrue);
    expect(chainTrigger, findsNothing);
    await tester.tap(second);
    await tester.pumpAndSettle();
    expect(find.text('暴击率 +7%'), findsOneWidget);
    expect(tester.widget<CheckboxListTile>(chainTrigger).value, isFalse);
    await tester.tap(chainTrigger);
    await tester.pumpAndSettle();

    final apply = find.widgetWithText(FilledButton, '应用加成');
    await tester.tap(apply);
    await tester.pumpAndSettle();
    final span = boostedText();
    expect(tester.widget<Text>(total).data, '60%');
    await tester.binding.setSurfaceSize(const Size(520, 768));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(total).data, '60%');
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(total).data, '60%');
    expect(paintedText(span), '(25% · +6% +3% +4% +5% +17%)');
    final colored = span.children!.whereType<TextSpan>().where(
      (child) => child.style?.color != null,
    );
    expect(colored.map((child) => child.style!.color).toSet(), hasLength(5));
    expect(colored.map((child) => child.semanticsLabel?.trim()), [
      '固有技能 +6%',
      '武器技能 +3%',
      '合鸣套装 +4%',
      '声骸技能 +5%',
      '共鸣链 +17%',
    ]);

    final close = find.widgetWithText(TextButton, '关闭');
    await tester.tap(find.byKey(const ValueKey('character-panel-details')));
    await tester.pumpAndSettle();
    final detail = find.widgetWithText(AlertDialog, '散华 · 属性明细');
    final detailTotal = find.descendant(of: detail, matching: find.text('60%'));
    final detailBreakdown = find.descendant(
      of: detail,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Text &&
            widget.textSpan?.toPlainText(includeSemanticsLabels: false) ==
                '(25% · +6% +3% +4% +5% +17%)',
      ),
    );
    expect(
      tester.getCenter(detailTotal).dy,
      closeTo(tester.getCenter(detailBreakdown).dy, .5),
    );

    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 676);
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(null);
    await tester.pumpAndSettle();
    final label = find.descendant(of: detail, matching: find.text('暴击率'));
    final table = find.descendant(
      of: detail,
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is SingleChildScrollView &&
            widget.scrollDirection == Axis.horizontal,
      ),
    );
    final labelPosition = tester.getCenter(label);
    await tester.drag(table, const Offset(-740, 0));
    await tester.pumpAndSettle();
    expect(tester.getCenter(label), labelPosition);
    expect(tester.getCenter(detailBreakdown).dy, closeTo(labelPosition.dy, .5));
    expect(tester.getTopRight(detailBreakdown).dx, lessThanOrEqualTo(320));
    expect(tester.takeException(), isNull);
    tester.view.physicalSize = const Size(1024, 768);
    await tester.pumpAndSettle();
    await tester.tap(close);
    await tester.pumpAndSettle();

    await tester.tap(button);
    await tester.pumpAndSettle();
    await tester.ensureVisible(chainTab);
    await tester.tap(chainTab);
    await tester.pumpAndSettle();
    expect(tester.widget<ChoiceChip>(second).selected, isTrue);
    expect(tester.widget<CheckboxListTile>(chainTrigger).value, isTrue);
    await tester.tap(zero);
    await tester.pumpAndSettle();
    expect(chainTrigger, findsNothing);
    await tester.tap(apply);
    await tester.pumpAndSettle();
    expect(tester.widget<Text>(total).data, '43%');
    expect(paintedText(boostedText()), '(25% · +6% +3% +4% +5%)');

    await tester.tap(find.byKey(const ValueKey('preview-echo-slot-0')));
    await tester.pumpAndSettle();
    expect(find.text('首位声骸的完整说明。'), findsOneWidget);
    expect(find.text('合鸣套装的完整说明。'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  for (final colors in EchoPalette.values) {
    testWidgets('${colors.name} 主题色彩、等级徽章与技能来源对比度满足可读性规范', (tester) async {
      final theme = colors.buildTheme();
      final scheme = theme.colorScheme;
      expect(theme.brightness, colors.brightness);
      expect(colors.statTierSFg, isNot(colors.accent));
      for (final surface in [
        theme.scaffoldBackgroundColor,
        colors.headerColor,
        scheme.surface,
        colors.panelInset,
        theme.inputDecorationTheme.fillColor!,
        theme.dialogTheme.backgroundColor!,
        (theme.tooltipTheme.decoration! as BoxDecoration).color!,
        theme.snackBarTheme.backgroundColor!,
      ]) {
        expect(
          ThemeData.estimateBrightnessForColor(surface),
          colors.brightness,
        );
        expect(
          _contrastRatio(colors.primaryText, surface),
          greaterThanOrEqualTo(7.0),
        );
      }
      final pairs = <(String, Color, Color)>[
        ('onSurface / surface', scheme.onSurface, scheme.surface),
        ('onSurfaceVariant / surface', scheme.onSurfaceVariant, scheme.surface),
        ('onPrimary / primary', scheme.onPrimary, scheme.primary),
        (
          'onPrimaryContainer / primaryContainer',
          scheme.onPrimaryContainer,
          scheme.primaryContainer,
        ),
        (
          'onSecondaryContainer / secondaryContainer',
          scheme.onSecondaryContainer,
          scheme.secondaryContainer,
        ),
        ('onError / error', scheme.onError, scheme.error),
        (
          'onErrorContainer / errorContainer',
          scheme.onErrorContainer,
          scheme.errorContainer,
        ),
        ('onTertiary / tertiary', scheme.onTertiary, scheme.tertiary),
        ('muted / panelInset', colors.muted, colors.panelInset),
        ('subtleText / panelInset', colors.subtleText, colors.panelInset),
        (
          'primaryText / appBackground',
          colors.primaryText,
          colors.appBackground,
        ),
        ('primaryText / panelColor', colors.primaryText, colors.panelColor),
        (
          'primaryText / panelElevated',
          colors.primaryText,
          colors.panelElevated,
        ),
        ('primaryText / fieldColor', colors.primaryText, colors.fieldColor),
        ('muted / panelColor', colors.muted, colors.panelColor),
        ('muted / fieldColor', colors.muted, colors.fieldColor),
        ('subtleText / appBackground', colors.subtleText, colors.appBackground),
        ('accent / panelColor', colors.accent, colors.panelColor),
        ('accent / accentSoftBg', colors.accent, colors.accentSoftBg),
        ('positiveColor / positiveBg', colors.positiveColor, colors.positiveBg),
        ('warningText / warningBg', colors.warningText, colors.warningBg),
        ('dangerText / dangerBg', colors.dangerText, colors.dangerBg),
        (
          'tooltip textStyle / panelElevated',
          theme.tooltipTheme.textStyle!.color!,
          colors.panelElevated,
        ),
      ];
      for (final (name, fg, bg) in pairs) {
        expect(
          _contrastRatio(fg, bg),
          greaterThanOrEqualTo(4.5),
          reason: '$name 对比度不足',
        );
      }

      for (final label in [
        'SSS',
        'SS',
        'S',
        'A',
        'B',
        'C',
        '4C',
        '3C',
        '1C',
        '+25',
      ]) {
        final palette = colors.gradePalette(label);
        expect(
          _contrastRatio(palette.fg, palette.bg),
          greaterThanOrEqualTo(4.5),
          reason: 'GradeChip($label) 对比度不足',
        );
      }

      for (final label in ['SSS', 'SS', 'S', 'A', 'B', 'C']) {
        final color = colors.gradePalette(label).fg;
        for (final opacity in [0.0, 0.14, 0.26]) {
          final fill = Color.alphaBlend(
            color.withValues(alpha: opacity),
            colors.fieldColor,
          );
          expect(
            _contrastRatio(colors.primaryText, fill),
            greaterThanOrEqualTo(7.0),
            reason: '$label 柱内分数在填充透明度 $opacity 下对比度不足',
          );
          expect(
            _contrastRatio(color, fill),
            greaterThanOrEqualTo(4.5),
            reason: '$label 柱内评级在填充透明度 $opacity 下对比度不足',
          );
        }
      }
      expect(
        _contrastRatio(colors.subtleText, colors.fieldColor),
        greaterThanOrEqualTo(4.5),
      );

      for (final tier in const [
        StatWeightTier.s,
        StatWeightTier.a,
        StatWeightTier.b,
      ]) {
        final style = colors.statTierStyle(tier)!;
        for (final bg in [
          style.bg,
          colors.panelInset,
          colors.fieldColor,
          colors.panelColor,
          colors.panelElevated,
          colors.accentSoftBg,
        ]) {
          expect(
            _contrastRatio(style.fg, bg),
            greaterThanOrEqualTo(7.0),
            reason: '词条权重 ${style.label} 档在背景 $bg 上对比度不足',
          );
        }
      }

      for (final source in EffectSource.values) {
        for (final bg in [
          colors.panelColor,
          colors.panelElevated,
          colors.panelInset,
          colors.fieldColor,
        ]) {
          expect(
            _contrastRatio(source.color(colors), bg),
            greaterThanOrEqualTo(4.5),
            reason: '${source.label} 对比度不足',
          );
        }
      }

      for (final attr in ['冷凝', '热熔', '导电', '气动', '衍射', '湮灭']) {
        expect(
          _contrastRatio(colors.elementColor(attr), colors.elementBg(attr)),
          greaterThanOrEqualTo(4.5),
          reason: '$attr 元素胶囊对比度不足',
        );
        expect(
          _contrastRatio(colors.elementColor(attr), colors.panelColor),
          greaterThanOrEqualTo(4.5),
          reason: '$attr 元素色在面板上对比度不足',
        );
      }

      final chipSelectedBg = theme.chipTheme.color!.resolve({
        WidgetState.selected,
      })!;
      final chipSelectedFg = WidgetStateProperty.resolveAs<Color?>(
        theme.chipTheme.labelStyle!.color,
        {WidgetState.selected},
      )!;
      final chipDefaultFg = WidgetStateProperty.resolveAs<Color?>(
        theme.chipTheme.labelStyle!.color,
        {},
      )!;
      expect(
        _contrastRatio(chipSelectedFg, chipSelectedBg),
        greaterThanOrEqualTo(4.5),
      );
      expect(
        _contrastRatio(chipDefaultFg, colors.fieldColor),
        greaterThanOrEqualTo(4.5),
      );
    });
  }

  testWidgets('超长声骸别名不会挤掉短窗口中的详情和关闭按钮', (tester) async {
    final alias = '测试声骸' * 120;
    final archive = Library.parse(
      Library(echoes: [echo]).serialize().replaceFirst(echo.name, alias),
      catalog,
    );
    final store = _TestStore(catalog, archive);
    await openWithStore(tester, store);
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(ValueKey('warehouse-echo-${echo.id}')));
    await tester.pumpAndSettle();
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(568, 245);
    addTearDown(tester.view.reset);
    await tester.binding.setSurfaceSize(null);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    final stats = find.byKey(const ValueKey('echo-stat-sanhua-sample-sub-暴击'));
    await tester.ensureVisible(stats);
    await tester.pumpAndSettle();
    expect(stats.hitTestable(), findsOneWidget);
    await tester.tap(find.byTooltip('关闭'));
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(store.saved.echoes.single.name, alias);
  });

  testWidgets('悬停声骸卡片与武器列表时保持主题字体和高对比度', (tester) async {
    void expectTooltipFont(Finder text) {
      final context = tester.element(text);
      final fallback = DefaultTextStyle.of(context).style.fontFamilyFallback;
      expect(fallback, isNotEmpty);
      expect(fallback, TooltipTheme.of(context).textStyle!.fontFamilyFallback);
    }

    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final effects = LoadoutEffectsCatalog.fromJson(
      characterData: {'characters': <String, Object?>{}},
      weaponData: {
        'weapons': {
          'test-sword': [
            {
              'id': 'weapon',
              'name': '迅刀谐振样例',
              'description': '施放变奏技能时，攻击提升10%。',
            },
          ],
        },
      },
      echoData: {'sets': <String, Object?>{}, 'echoes': <String, Object?>{}},
    );
    final library = Library(echoes: [echo]);
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        loadoutEffects: effects,
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );

    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pump();
    final echoCard = find.byKey(const ValueKey('warehouse-echo-sanhua-sample'));
    final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: tester.getCenter(echoCard));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expectTooltipFont(find.text('散华样例').last);
    final tooltipTitle = tester.widget<Text>(find.text('散华样例').last);
    expect(
      _contrastRatio(tooltipTitle.style!.color!, colors.panelElevated),
      greaterThanOrEqualTo(7.0),
    );
    final tooltipStat = tester.widget<Text>(
      find.byKey(const ValueKey('echo-stat-sanhua-sample-sub-暴击')).last,
    );
    expect(
      _contrastRatio(tooltipStat.style!.color!, colors.panelElevated),
      greaterThanOrEqualTo(7.0),
    );
    final tooltipTierA = tester.widget<Text>(
      find.byKey(const ValueKey('echo-stat-sanhua-sample-sub-共鸣技能伤害加成')).last,
    );
    expect(tooltipTierA.style!.color, colors.statTierAFg);
    expect(
      _contrastRatio(tooltipTierA.style!.color!, colors.panelElevated),
      greaterThanOrEqualTo(7.0),
    );

    await mouse.moveTo(const Offset(8, 8));
    await tester.pumpAndSettle();

    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('loadout-weapon-picker')));
    await tester.pumpAndSettle();
    final weaponItem = find.byKey(const ValueKey('loadout-weapon-test-sword'));
    await mouse.moveTo(tester.getCenter(weaponItem));
    await tester.pump(const Duration(milliseconds: 350));
    await tester.pumpAndSettle();

    expectTooltipFont(find.text('施放变奏技能时，攻击提升10%。'));
    final skillDesc = tester.widget<Text>(find.text('施放变奏技能时，攻击提升10%。'));
    expect(
      _contrastRatio(skillDesc.style!.color!, colors.panelElevated),
      greaterThanOrEqualTo(7.0),
    );
    await mouse.removePointer();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('配装右栏声骸弹窗支持筛选、排序与卸下，面板数值右对齐', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const oneCost = Echo(
      id: 'filter-one-cost',
      name: '霜鬃狼·攻击',
      cost: 1,
      primary: '攻击%',
      mainValue: 18,
      secondaryValue: 2280,
      sub: [StatValue('暴击', 8.1)],
      setId: 'light',
      setName: '此间永驻之光',
    );
    final library = Library(echoes: [echo, oneCost]);
    final store = _TestStore(catalog, library);
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: store,
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pump();

    final panelRect = tester.getRect(
      find.byKey(const ValueKey('character-panel')),
    );
    final hpTotalRect = tester.getRect(
      find.byKey(const ValueKey('character-panel-total-生命')),
    );
    expect(panelRect.right - hpTotalRect.right, lessThan(32));

    await tester.tap(find.byKey(const ValueKey('loadout-slot-picker-0')));
    await tester.pumpAndSettle();
    expect(find.textContaining('可用 COST 上限 12'), findsOneWidget);
    await tester.enterText(
      find.byKey(const ValueKey('warehouse-search')),
      '霜鬃狼',
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('warehouse-echo-sanhua-sample')),
      findsNothing,
    );
    await tester.tap(
      find.byKey(const ValueKey('warehouse-echo-filter-one-cost')),
    );
    await tester.pumpAndSettle();
    expect(store.saved.loadouts.single.slots.first, oneCost.id);

    await tester.tap(find.byKey(const ValueKey('loadout-slot-picker-0')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey('loadout-slot-clear')));
    await tester.pumpAndSettle();
    expect(store.saved.loadouts, isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('同种异相可装备，选槽可过滤，配装与合鸣详情显示实际计数', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1280, 900));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    Object? asset(String name) =>
        jsonDecode(File('data/$name.json').readAsStringSync());
    Echo crown(String id, String name) => Echo(
      id: id,
      name: name,
      cost: 4,
      primary: '暴击',
      mainValue: 22,
      secondaryValue: 150,
      sub: const [],
      catalogId: id,
      setId: '6',
    );
    final normal = crown('6000042', '无冠者');
    final nightmare = crown('6000090', '梦魇·无冠者');
    final phantom = crown('6010042', '异相·无冠者');
    final library = Library(
      echoes: [normal, nightmare, phantom, echo],
      loadouts: [
        Loadout(
          characterId: 1102,
          presetFile: 'calc.json',
          slots: [normal.id, nightmare.id, null, null, null],
        ),
      ],
    );
    final store = _TestStore(catalog, library);
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: EchoEncyclopedia.fromJson(asset('echo_catalog')),
        characterStats: characterStats,
        weapons: weapons,
        loadoutEffects: LoadoutEffectsCatalog.fromJson(
          characterData: asset('loadout_character_effects'),
          weaponData: asset('loadout_weapon_effects'),
          echoData: asset('loadout_echo_effects'),
        ),
        store: store,
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pumpAndSettle();

    Finder badge(int index) =>
        find.byKey(ValueKey('loadout-slot-duplicate-$index'));
    final close = find.widgetWithText(TextButton, '关闭');
    Future<void> openSonataTab() async {
      final effects = find.byKey(const ValueKey('loadout-effects'));
      await tester.ensureVisible(effects);
      await tester.tap(effects);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('loadout-effects-tab-sonata')),
      );
      await tester.pumpAndSettle();
    }

    expect(badge(0), findsNothing);
    expect(badge(1), findsNothing);
    await openSonataTab();
    expect(find.text('已装备 2 件'), findsOneWidget);
    expect(find.byType(SonataDuplicateWarning), findsNothing);
    await tester.tap(close);
    await tester.pumpAndSettle();

    final picker = find.byKey(const ValueKey('loadout-slot-picker-2'));
    await tester.ensureVisible(picker);
    await tester.tap(picker);
    await tester.pumpAndSettle();
    final duplicate = find.byKey(ValueKey('warehouse-echo-${phantom.id}'));
    final compatible = find.byKey(ValueKey('warehouse-echo-${echo.id}'));
    final filter = find.byKey(const ValueKey('warehouse-hide-duplicates'));
    expect(
      tester.widget<EchoSummaryCard>(duplicate).warningBadge,
      '同种已装 · 不计套装',
    );
    expect(
      tester.widget<EchoSummaryCard>(duplicate).warningTooltip,
      contains('与槽位 1 的「无冠者」同种'),
    );
    expect(tester.widget<EchoSummaryCard>(compatible).warningBadge, isNull);
    expect(tester.widget<FilterChip>(filter).selected, isFalse);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    expect(duplicate, findsNothing);
    expect(compatible, findsOneWidget);
    await tester.tap(filter);
    await tester.pumpAndSettle();
    await tester.ensureVisible(duplicate);
    await tester.tap(duplicate);
    await tester.pumpAndSettle();
    expect(store.saved.loadouts.single.slots[2], phantom.id);

    expect(badge(0), findsOneWidget);
    expect(badge(1), findsNothing);
    expect(badge(2), findsOneWidget);
    final slotCard = find.byKey(const ValueKey('loadout-slot-card-0'));
    final material = tester.widget<Material>(
      find.descendant(of: slotCard, matching: find.byType(Material)).first,
    );
    expect(
      (material.shape! as RoundedRectangleBorder).side.color,
      colors.warningBorder,
    );
    final warningValue = tester
        .widget<Tooltip>(
          find.ancestor(of: badge(0), matching: find.byType(Tooltip)).first,
        )
        .message!;
    expect(warningValue, contains('与槽位 3 的「无冠者」同种'));
    expect(warningValue, contains('异相与本体视为同种，其他前缀不受影响'));

    final echoPreview = find.byKey(const ValueKey('preview-echo-slot-0'));
    await tester.ensureVisible(echoPreview);
    await tester.tap(echoPreview);
    await tester.pumpAndSettle();
    expect(find.text(warningValue), findsOneWidget);
    await tester.tap(close);
    await tester.pumpAndSettle();

    await openSonataTab();
    expect(find.text('有效 2 件 / 已装 3 件'), findsOneWidget);
    expect(find.text('同种声骸不重复计入套装（异相与本体视为同种）：无冠者'), findsOneWidget);
    await tester.tap(close);
    await tester.pumpAndSettle();

    final nightmarePicker = find.byKey(const ValueKey('loadout-slot-picker-1'));
    await tester.ensureVisible(nightmarePicker);
    await tester.tap(nightmarePicker);
    await tester.pumpAndSettle();
    expect(filter, findsNothing);
    expect(find.text('同种已装 · 不计套装'), findsNothing);
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('词条编辑区按权重档位区分主副词条边框与下拉选项高亮', (tester) async {
    await tester.binding.setSurfaceSize(const Size(1024, 768));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    const tiered = Echo(
      id: 'tiered-echo',
      name: '分级测试',
      cost: 4,
      primary: '暴击',
      mainValue: 22,
      secondaryValue: 150,
      sub: [
        StatValue('暴击', 8.1),
        StatValue('共鸣技能伤害加成', 9.4),
        StatValue('共鸣效率', 8.4),
        StatValue('防御', 40),
      ],
    );
    final library = Library(echoes: [tiered]);
    await tester.pumpWidget(
      EchoHelperApp(
        catalog: catalog,
        encyclopedia: encyclopedia,
        characterStats: characterStats,
        weapons: weapons,
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '声骸仓库'));
    await tester.pump();
    await tester.tap(find.widgetWithText(OutlinedButton, '编辑'));
    await tester.pumpAndSettle();

    expect(
      tester
          .widget<CompactSelect<String>>(
            find.byKey(const ValueKey('echo-main-stat')),
          )
          .highlightTier,
      StatWeightTier.s,
    );
    final fixedBox = tester.widget<Container>(
      find.byKey(const ValueKey('echo-fixed-main-stat')),
    );
    expect(
      (fixedBox.decoration! as BoxDecoration).border,
      Border.all(color: colors.statTierABorder),
    );
    expect(
      tester
          .widget<CompactSelect<String>>(
            find.byKey(const ValueKey('echo-sub-stat-0')),
          )
          .highlightTier,
      StatWeightTier.s,
    );
    expect(
      tester
          .widget<CompactSelect<String>>(
            find.byKey(const ValueKey('echo-sub-stat-1')),
          )
          .highlightTier,
      StatWeightTier.a,
    );
    expect(
      tester
          .widget<CompactSelect<String>>(
            find.byKey(const ValueKey('echo-sub-stat-2')),
          )
          .highlightTier,
      StatWeightTier.b,
    );
    expect(
      tester
          .widget<CompactSelect<String>>(
            find.byKey(const ValueKey('echo-sub-stat-3')),
          )
          .highlightTier,
      StatWeightTier.none,
    );
    expect(find.byType(StatTierLegend), findsAtLeastNWidgets(1));
    await tester.tap(find.widgetWithText(TextButton, '取消'));
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
