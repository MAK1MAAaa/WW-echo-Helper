import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ww_echo_helper/data/library.dart';
import 'package:ww_echo_helper/data/library_store.dart';
import 'package:ww_echo_helper/domain/scoring.dart';
import 'package:ww_echo_helper/main.dart';

class _TestStore extends LibraryStore {
  _TestStore(super.catalog, this.saved);

  Library saved;
  Library? exported;
  String? incoming;

  @override
  Future<Library> load() async => saved;

  @override
  Future<void> save(Library library) async {
    saved = Library.parse(library.serialize(), catalog);
  }

  @override
  Future<String?> importJson() async => incoming;

  @override
  Future<bool> exportJson(Library library) async {
    exported = library;
    return true;
  }
}

void main() {
  final catalog = EchoCatalog.fromJson(
    jsonDecode(File('data/loping151_builtin_weights.json').readAsStringSync()),
  );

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
        store: store,
        initialLibrary: initial,
      ),
    );

    await open(library);
    expect(
      tester.widget<ChoiceChip>(find.widgetWithText(ChoiceChip, '自动')).selected,
      isTrue,
    );
    expect(find.text('120000'), findsOneWidget);
    expect(find.text('80'), findsOneWidget);
    expect(find.text('自动判断'), findsOneWidget);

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
    expect(store.exported?.resourceInventory?.tuners, 80);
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
        store: _TestStore(catalog, library),
        initialLibrary: library,
      ),
    );
    await tester.tap(find.widgetWithText(TextButton, '角色配装'));
    await tester.pump();
    expect(find.text('4 / 12'), findsOneWidget);
    expect(find.text('40.67'), findsNWidgets(3));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
