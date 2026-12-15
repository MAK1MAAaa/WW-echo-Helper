import 'dart:async';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ww_echo_helper/data/echo_encyclopedia.dart';
import 'package:ww_echo_helper/domain/echo_screenshot.dart';
import 'package:ww_echo_helper/ui/components.dart';
import 'package:ww_echo_helper/ui/echo_editor.dart';

import 'support/clipboard_native.dart'
    if (dart.library.js_interop) 'support/clipboard_web.dart';

final _encyclopedia = EchoEncyclopedia.fromJson({
  'sets': [
    {'id': '27', 'name': '长路启航之星'},
  ],
  'echoes': [
    {
      'id': '6010180',
      'name': '异相·双极·渊陨重锋',
      'cost': 3,
      'setIds': ['27'],
    },
    {
      'id': '6000199',
      'name': '共鸣回响·鸣式·虚造神型',
      'cost': 4,
      'setIds': ['27'],
    },
  ],
});

Finder _importButton() => find.byKey(const ValueKey('echo-editor-screenshot'));

Finder _saveButton() => find.widgetWithText(FilledButton, '保存声骸');

Future<void> _openEditor(
  WidgetTester tester, {
  required Future<EchoScreenshotDraft?> Function() read,
  ValueChanged<EchoEditResult?>? onResult,
  Size size = const Size(1000, 850),
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      theme: EchoPalette.light.buildTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async {
              final result = await showEchoEditor(
                context,
                id: 'screenshot-echo',
                attr: '热熔',
                encyclopedia: _encyclopedia,
                screenshotReader: read,
              );
              onResult?.call(result);
            },
            child: const Text('新建'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('新建'));
  await tester.pumpAndSettle();
}

Future<void> _select(WidgetTester tester, String key, String option) async {
  await tester.tap(find.byKey(ValueKey(key)));
  await tester.pumpAndSettle();
  await tester.tap(find.text(option).last);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('截图字段原位预填，补齐未知词条后使用正常档案格式保存', (tester) async {
    final recognized = Completer<EchoScreenshotDraft?>();
    EchoEditResult? result;
    await _openEditor(
      tester,
      read: () => recognized.future,
      onResult: (value) => result = value,
    );
    await tester.tap(_importButton());
    await tester.pump();
    expect(find.text('正在识别…'), findsOneWidget);
    expect(tester.widget<FilledButton>(_saveButton()).onPressed, isNull);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    expect(
      tester
          .widget<CompactSelect<String>>(
            find.byKey(const ValueKey('echo-editor-set')),
          )
          .onChanged,
      isNull,
    );

    recognized.complete(
      const EchoScreenshotDraft(
        name: '异相·双极·渊陨重锋',
        catalogId: '6010180',
        setId: '27',
        cost: 3,
        level: 25,
        subs: [
          EchoScreenshotSub(stat: '暴击', value: 6.3),
          EchoScreenshotSub(stat: '共鸣效率'),
          EchoScreenshotSub(),
        ],
      ),
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      '异相·双极·渊陨重锋',
    );
    final selectedSet = tester.widget<CompactSelect<String>>(
      find.byKey(const ValueKey('echo-editor-set')),
    );
    expect(selectedSet.value, '27');
    expect(find.text('固定攻击 100'), findsOneWidget);
    expect(
      tester
          .widget<CompactSelect<String>>(
            find.byKey(const ValueKey('echo-main-stat')),
          )
          .value,
      isEmpty,
    );
    expect(find.text('共鸣效率'), findsOneWidget);
    expect(find.text('待选择'), findsAtLeastNWidgets(3));
    expect(tester.widget<FilledButton>(_saveButton()).onPressed, isNull);

    await _select(tester, 'echo-main-stat', '攻击力%');
    await _select(tester, 'echo-sub-value-1', '9.2%');
    await _select(tester, 'echo-sub-stat-2', '暴击伤害');
    expect(tester.widget<FilledButton>(_saveButton()).onPressed, isNull);
    await _select(tester, 'echo-sub-value-2', '15%');
    await tester.tap(_saveButton());
    await tester.pumpAndSettle();

    final echo = result?.echo;
    expect(echo?.id, 'screenshot-echo');
    expect(echo?.cost, 3);
    expect(echo?.primary, '攻击%');
    expect(echo?.mainValue, 30);
    expect(echo?.secondaryValue, 100);
    expect(echo?.sub.map((value) => value.value), [6.3, 9.2, 15]);
  });

  testWidgets('识别后在手机、桌面和大字号下无需滚动即可核对完整声骸名称', (tester) async {
    await _openEditor(
      tester,
      size: const Size(410, 680),
      read: () async => const EchoScreenshotDraft(
        catalogId: '6000199',
        cost: 4,
        level: 25,
        primary: '暴击伤害',
      ),
    );
    await tester.tap(_importButton());
    await tester.pumpAndSettle();
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    for (final (width, scale) in [
      (410.0, 1.0),
      (960.0, 1.0),
      (320.0, 1.0),
      (320.0, 2.0),
    ]) {
      tester.view.physicalSize = Size(width, 680);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      await tester.pumpAndSettle();
      final editable = find.byType(EditableText);
      expect(
        tester.widget<EditableText>(editable).controller.text,
        '共鸣回响·鸣式·虚造神型',
      );
      final viewport = tester.state<ScrollableState>(
        find.descendant(of: editable, matching: find.byType(Scrollable)),
      );
      expect(
        viewport.position.maxScrollExtent,
        0,
        reason: '宽 $width 字号 $scale',
      );
      expect(find.byTooltip('取消关联图鉴条目'), findsOneWidget);
      if (width == 960) {
        expect(
          tester.getBottomLeft(find.text('声骸名称')).dy,
          closeTo(tester.getBottomLeft(find.text('合鸣套装')).dy, 2),
          reason: '并排显示时，图鉴按钮不应将名称标签抬高',
        );
      }
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('320 像素窗口可完整核对长副词条和展开菜单', (tester) async {
    await _openEditor(
      tester,
      size: const Size(320, 680),
      read: () async => const EchoScreenshotDraft(
        catalogId: '6010180',
        cost: 3,
        level: 25,
        primary: '热熔伤害加成',
        subs: [EchoScreenshotSub(stat: '共鸣解放伤害加成', value: 10.1)],
      ),
    );
    await tester.tap(_importButton());
    await tester.pumpAndSettle();
    final name = find.text('共鸣解放伤害加成');
    await tester.ensureVisible(name);
    await tester.pumpAndSettle();
    expect(
      tester.renderObject<RenderParagraph>(name).didExceedMaxLines,
      isFalse,
    );
    await tester.tap(find.byKey(const Key('echo-sub-stat-0')));
    await tester.pumpAndSettle();
    final alternative = find.text('共鸣技能伤害加成').last;
    expect(
      tester.renderObject<RenderParagraph>(alternative).didExceedMaxLines,
      isFalse,
    );
    await tester.tap(alternative);
    await tester.pumpAndSettle();
    expect(find.text('共鸣技能伤害加成'), findsOneWidget);
    expect(tester.widget<FilledButton>(_saveButton()).onPressed, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('大字号窄屏可核对长副词条并从菜单修改小数档位', (tester) async {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await _openEditor(
      tester,
      size: const Size(320, 680),
      read: () async => const EchoScreenshotDraft(
        catalogId: '6010180',
        cost: 3,
        level: 25,
        primary: '热熔伤害加成',
        subs: [EchoScreenshotSub(stat: '共鸣解放伤害加成', value: 10.1)],
      ),
    );
    await tester.ensureVisible(_importButton());
    await tester.tap(_importButton());
    await tester.pumpAndSettle();
    Future<void> checkText(Finder text) async {
      await tester.ensureVisible(text);
      await tester.pumpAndSettle();
      expect(
        tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
        isFalse,
        reason: text.toString(),
      );
    }

    await checkText(find.text('共鸣解放伤害加成'));
    await checkText(find.text('10.1%'));
    await tester.tap(find.byKey(const Key('echo-sub-value-0')));
    await tester.pumpAndSettle();
    final nextValue = find.text('11.6%').last;
    await checkText(nextValue);
    await tester.tap(nextValue);
    await tester.pumpAndSettle();
    await checkText(find.text('11.6%'));
    expect(tester.takeException(), isNull);
  });

  testWidgets('识别结果可撤销，连续换图时回到上一份已经校正的草稿', (tester) async {
    var reads = 0;
    await _openEditor(
      tester,
      read: () async => EchoScreenshotDraft(
        name: '识别 ${++reads}',
        cost: 3,
        level: 25,
        primary: '攻击%',
        subs: const [EchoScreenshotSub(stat: '暴击', value: 6.3)],
      ),
    );
    final name = find.byType(TextField);
    await tester.enterText(name, '手工输入');
    await tester.tap(find.text('添加副词条'));
    await tester.pumpAndSettle();
    await tester.tap(_importButton());
    await tester.pumpAndSettle();
    expect(find.text('识别 1'), findsOneWidget);
    await tester.tap(find.text('撤销识别'));
    await tester.pumpAndSettle();
    expect(find.text('手工输入'), findsOneWidget);
    expect(find.text('固定攻击 150'), findsOneWidget);
    expect(find.byKey(const ValueKey('echo-sub-row-0')), findsOneWidget);
    expect(find.text('撤销识别'), findsNothing);
    await tester.tap(_importButton());
    await tester.pumpAndSettle();
    await tester.enterText(name, '补录后的名称');
    await _select(tester, 'echo-sub-value-0', '7.5%');
    await tester.tap(_importButton());
    await tester.pumpAndSettle();
    expect(find.text('识别 3'), findsOneWidget);
    await tester.tap(find.text('撤销识别'));
    await tester.pumpAndSettle();
    expect(find.text('补录后的名称'), findsOneWidget);
    expect(find.text('7.5%'), findsOneWidget);
    expect(tester.widget<FilledButton>(_saveButton()).onPressed, isNotNull);
  });

  testWidgets('取消选图与识别失败保留手工输入', (tester) async {
    var attempts = 0;
    await _openEditor(
      tester,
      read: () async {
        if (attempts++ == 0) return null;
        throw const FormatException('图片无法读取');
      },
    );
    final name = find.byType(TextField);
    await tester.enterText(name, '手工\n草稿');
    expect(tester.widget<TextField>(name).controller!.text, '手工草稿');
    await tester.tap(_importButton());
    await tester.pumpAndSettle();
    expect(tester.widget<TextField>(name).controller!.text, '手工草稿');
    expect(tester.widget<FilledButton>(_saveButton()).onPressed, isNotNull);

    await tester.tap(_importButton());
    await tester.pumpAndSettle();
    expect(find.text('图片无法读取'), findsOneWidget);
    expect(tester.widget<TextField>(name).controller!.text, '手工草稿');
    expect(tester.widget<FilledButton>(_saveButton()).onPressed, isNotNull);
  });

  testWidgets('粘贴截图等待期间锁定表单，无图和访问失败保留草稿', (tester) async {
    final clipboard = Completer<void>();
    var reads = 0;
    mockEmptyClipboard(() async {
      if (reads++ == 0) return clipboard.future;
      throw PlatformException(code: 'clipboard_denied');
    });

    await _openEditor(
      tester,
      read: () async => throw StateError('粘贴不应打开文件选择器'),
    );
    final name = find.byType(TextField);
    final paste = find.byKey(const ValueKey('echo-editor-paste-screenshot'));
    await tester.enterText(name, '手工草稿');
    await tester.tap(paste);
    await tester.pump();
    expect(reads, 1);
    expect(find.text('正在识别…'), findsOneWidget);
    expect(tester.widget<FilledButton>(_saveButton()).onPressed, isNull);

    Future<void> finishRead() async {
      // 浏览器的 Clipboard Promise 在真实事件循环中完成。
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
    }

    clipboard.complete();
    await finishRead();
    expect(find.textContaining('未能读取剪贴板图片'), findsOneWidget);
    expect(tester.widget<TextField>(name).controller!.text, '手工草稿');
    expect(tester.widget<FilledButton>(_saveButton()).onPressed, isNotNull);

    await tester.tap(paste);
    await finishRead();
    expect(reads, 2);
    expect(find.textContaining('无法访问剪贴板'), findsOneWidget);
    expect(tester.widget<TextField>(name).controller!.text, '手工草稿');
    expect(tester.widget<FilledButton>(_saveButton()).onPressed, isNotNull);
  });
}
