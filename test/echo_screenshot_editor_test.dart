import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ww_echo_helper/data/echo_encyclopedia.dart';
import 'package:ww_echo_helper/domain/echo_screenshot.dart';
import 'package:ww_echo_helper/ui/components.dart';
import 'package:ww_echo_helper/ui/echo_editor.dart';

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
  ],
});

Finder _importButton() => find.byKey(const ValueKey('echo-editor-screenshot'));

Finder _saveButton() => find.widgetWithText(FilledButton, '保存声骸');

Future<void> _openEditor(
  WidgetTester tester, {
  required Future<EchoScreenshotDraft?> Function() read,
  ValueChanged<EchoEditResult?>? onResult,
}) async {
  await tester.binding.setSurfaceSize(const Size(1000, 850));
  addTearDown(() => tester.binding.setSurfaceSize(null));
  await tester.pumpWidget(
    MaterialApp(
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
    await tester.enterText(name, '手工草稿');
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
    const channel = MethodChannel('pasteboard');
    final clipboard = Completer<Object?>();
    var reads = 0;
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      expect(call.method, 'image');
      if (reads++ == 0) return clipboard.future;
      throw PlatformException(code: 'clipboard_denied');
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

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

    clipboard.complete(null);
    await tester.pumpAndSettle();
    expect(find.textContaining('未能读取剪贴板图片'), findsOneWidget);
    expect(tester.widget<TextField>(name).controller!.text, '手工草稿');
    expect(tester.widget<FilledButton>(_saveButton()).onPressed, isNotNull);

    await tester.tap(paste);
    await tester.pumpAndSettle();
    expect(reads, 2);
    expect(find.textContaining('无法访问剪贴板'), findsOneWidget);
    expect(tester.widget<TextField>(name).controller!.text, '手工草稿');
    expect(tester.widget<FilledButton>(_saveButton()).onPressed, isNotNull);
  });
}
