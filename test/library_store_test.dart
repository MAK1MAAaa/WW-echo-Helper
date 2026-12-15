import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:ww_echo_helper/data/library.dart';
import 'package:ww_echo_helper/data/library_store.dart';
import 'package:ww_echo_helper/data/library_write_queue.dart';
import 'package:ww_echo_helper/domain/scoring.dart';

class _ExportPicker extends FileSelectorPlatform {
  String? target;

  @override
  Future<FileSaveLocation?> getSaveLocation({
    List<XTypeGroup>? acceptedTypeGroups,
    SaveDialogOptions options = const SaveDialogOptions(),
  }) async => target == null ? null : FileSaveLocation(target!);
}

void main() {
  late EchoCatalog catalog;
  late Directory testDirectory;
  late Directory applicationDirectory;
  late File legacy;

  setUpAll(() {
    final text = File('data/loping151_builtin_weights.json').readAsStringSync();
    catalog = EchoCatalog.fromJson(jsonDecode(text));
  });

  setUp(() async {
    testDirectory = await Directory.systemTemp.createTemp('ww-echo-library-');
    applicationDirectory = Directory(path.join(testDirectory.path, 'flutter'));
    legacy = File(path.join(testDirectory.path, 'electron', 'library.json'));
  });

  tearDown(() => testDirectory.delete(recursive: true));

  LibraryStore store() => LibraryStore(
    catalog,
    directory: applicationDirectory,
    legacyFile: legacy,
  );

  test('备份不能通过活动档案、旧档案或链接绕过保存冲突保护', () async {
    final original = FileSelectorPlatform.instance;
    final picker = _ExportPicker();
    FileSelectorPlatform.instance = picker;
    addTearDown(() => FileSelectorPlatform.instance = original);

    final writer = store();
    final stale = store();
    final snapshot = await stale.load();
    await writer.save(Library(resourceMode: 'experience'));
    final active = File(path.join(applicationDirectory.path, 'library.json'));
    await legacy.parent.create(recursive: true);
    await legacy.writeAsString('旧档原文');
    final aliases = [active.path, legacy.path];
    if (!Platform.isWindows) {
      final link = Link(path.join(testDirectory.path, '导出链接.json'));
      await link.create(active.path);
      aliases.add(link.path);
    }
    for (final destination in aliases) {
      picker.target = destination;
      await expectLater(stale.exportJson(snapshot), throwsFormatException);
    }
    expect((await writer.load()).resourceMode, 'experience');
    expect(await legacy.readAsString(), '旧档原文');

    picker.target = path.join(testDirectory.path, 'library.json');
    expect(await stale.exportJson(snapshot), isTrue);
    final backup = Library.parse(
      await File(picker.target!).readAsString(),
      catalog,
    );
    expect(backup.resourceMode, 'balanced');
    picker.target = null;
    expect(await stale.exportJson(snapshot), isFalse);
  });

  test('主题默认浅色，重启后恢复选择且与声骸档案互不覆盖', () async {
    final current = store();
    expect(await current.loadDarkMode(), isFalse);
    expect(await applicationDirectory.exists(), isFalse);

    await current.saveDarkMode(true);
    final local = File(path.join(applicationDirectory.path, 'library.json'));
    expect(await local.exists(), isFalse);
    await current.save(Library.empty().copyWith(resourceMode: 'experience'));
    expect(await store().loadDarkMode(), isTrue);
    final snapshot = await local.readAsBytes();

    await current.saveDarkMode(false);
    expect(await store().loadDarkMode(), isFalse);
    expect(await local.readAsBytes(), snapshot);
  });

  test('连续切换主题并保存声骸时，退出刷新保留最后一次选择', () async {
    final current = store();
    final pending = [
      current.saveDarkMode(true),
      current.save(Library.empty().copyWith(resourceMode: 'tuners')),
      current.saveDarkMode(false),
      current.saveDarkMode(true),
    ];
    await current.flush();
    expect(await store().loadDarkMode(), isTrue);
    expect((await store().load()).resourceMode, 'tuners');
    await Future.wait(pending);
  });

  test('主题文件损坏时回退浅色，声骸档案仍可独立读写', () async {
    final current = store();
    await applicationDirectory.create();
    final theme = File(path.join(applicationDirectory.path, 'theme.txt'));
    await theme.writeAsBytes([0xff]);
    expect(await current.loadDarkMode(), isFalse);
    await current.save(Library.empty().copyWith(resourceMode: 'balanced'));
    expect((await current.load()).resourceMode, 'balanced');
    await current.saveDarkMode(true);
    expect(await store().loadDarkMode(), isTrue);
  });

  test('新档不存在时读旧 Electron 文件，保存后以新档为准', () async {
    const oldInventory = ResourceInventory(experience: 0, tuners: 30);
    final old = Library.empty().copyWith(
      resourceMode: 'auto',
      resourceInventory: oldInventory,
    );
    await legacy.parent.create(recursive: true);
    final source = '\uFEFF${old.serialize()}';
    await legacy.writeAsString(source);

    final migrated = await store().load();
    expect(migrated.resourceMode, 'auto');
    expect(migrated.resourceInventory?.toJson(), oldInventory.toJson());
    expect(await applicationDirectory.exists(), isFalse);

    await store().save(migrated.copyWith(resourceMode: 'experience'));
    expect(await legacy.readAsBytes(), utf8.encode(source));
    final refreshed = await store().load();
    expect(refreshed.resourceMode, 'experience');
    expect(refreshed.resourceInventory?.toJson(), oldInventory.toJson());
  });

  test('无新旧档时为空，连写依调用顺序生效并清理临时目录', () async {
    final current = store();
    expect((await current.load()).echoes, isEmpty);

    final pending = [
      current.save(Library.empty().copyWith(resourceMode: 'experience')),
      current.save(Library.empty().copyWith(resourceMode: 'tuners')),
      current.save(
        Library.empty().copyWith(
          resourceMode: 'auto',
          resourceInventory: const ResourceInventory(experience: 0, tuners: 15),
        ),
      ),
    ];
    await current.flush();
    await Future.wait(pending);

    final restored = await store().load();
    expect(restored.resourceMode, 'auto');
    expect(restored.resourceInventory?.experience, 0);
    expect(restored.resourceInventory?.tuners, 15);
    final files = await applicationDirectory.list().toList();
    expect(
      files.map((entry) => path.basename(entry.path)),
      unorderedEquals(['library.json', 'library.json.lock']),
    );
  });

  test('写入失败会回传错误，之后仍能保存', () async {
    final blocker = File(applicationDirectory.path);
    await blocker.writeAsString('已有同名文件');
    final current = store();
    final library = Library.empty().copyWith(resourceMode: 'balanced');

    await expectLater(
      current.save(library),
      throwsA(isA<FileSystemException>()),
    );
    await blocker.delete();
    await current.save(library);
    expect((await current.load()).resourceMode, 'balanced');
  });

  test('保存统一清理名称与套装，非法档位或中文超长时保留上一个有效档案', () async {
    final current = store();
    Library sample(String name, double value) => Library(
      echoes: [
        Echo(
          id: 'ice',
          name: name,
          cost: 1,
          primary: '攻击%',
          mainValue: 18,
          secondaryValue: 2280,
          sub: [StatValue('暴击', value)],
          setName: ' 雪落无声之愿 ',
        ),
      ],
    );
    await current.save(sample(' 冰盈舞者 ', 6.3));
    final persisted = (await current.load()).echoes.single;
    expect(persisted.name, '冰盈舞者');
    expect(persisted.setName, '雪落无声之愿');
    await expectLater(current.save(sample('非法档位', 9.7)), throwsFormatException);
    await expectLater(
      current.save(sample('冰' * (maxLibraryBytes ~/ 3 + 1), 6.3)),
      throwsFormatException,
    );
    expect((await current.load()).echoes.single.name, '冰盈舞者');
  });

  test('拒绝超限或 UTF-8 损坏的本地文件', () async {
    await applicationDirectory.create();
    final local = File(path.join(applicationDirectory.path, 'library.json'));
    await local.writeAsBytes([0xff]);
    await expectLater(
      store().load(),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          '错误原因',
          contains('UTF-8'),
        ),
      ),
    );

    final handle = await local.open(mode: FileMode.write);
    try {
      await handle.truncate(maxLibraryBytes + 1);
    } finally {
      await handle.close();
    }
    await expectLater(
      store().load(),
      throwsA(
        isA<FormatException>().having(
          (error) => error.message,
          '错误原因',
          contains('2 MiB'),
        ),
      ),
    );
  });

  test('退出刷新等待期间追加的写入也必须完成', () async {
    final queue = LibraryWriteQueue();
    final releaseFirst = Completer<void>();
    final secondStarted = Completer<void>();
    final releaseSecond = Completer<void>();
    final first = queue.enqueue(() => releaseFirst.future);
    var finished = false;
    final flush = queue.flush().then((_) => finished = true);
    final second = queue.enqueue(() async {
      secondStarted.complete();
      await releaseSecond.future;
    });
    releaseFirst.complete();
    await secondStarted.future;
    expect(finished, isFalse);
    releaseSecond.complete();
    await Future.wait([first, second, flush]);
    expect(finished, isTrue);
  });

  test('后提交的校验失败不能早于上次成功保存返回', () async {
    final current = store();
    final sequence = <String>[];
    final valid = current
        .save(Library.empty().copyWith(resourceMode: 'auto'))
        .then((_) => sequence.add('已保存'));
    final invalid = current
        .save(Library.empty().copyWith(resourceMode: 'bad'))
        .catchError((Object error) {
          expect(error, isA<FormatException>());
          sequence.add('校验失败');
        });
    await Future.wait([valid, invalid]);
    expect(sequence, ['已保存', '校验失败']);
    expect((await current.load()).resourceMode, 'auto');
  });

  test('两个窗口共享档案时，旧快照不能覆盖新建、修改或删除', () async {
    final a = store();
    final b = store();
    final original = await a.load();
    await b.load();
    final conflict = throwsA(
      isA<LibraryChangedException>().having(
        (error) => error.message,
        '冲突提示',
        contains('重新打开'),
      ),
    );
    await a.save(original.copyWith(resourceMode: 'balanced'));
    await expectLater(b.save(original), conflict);
    expect((await b.load()).resourceMode, 'balanced');
    await a.save(original.copyWith(resourceMode: 'experience'));
    await expectLater(b.save(original), conflict);
    expect((await b.load()).resourceMode, 'experience');
    final local = File(path.join(applicationDirectory.path, 'library.json'));
    await local.delete();
    await expectLater(a.save(original), conflict);
    expect(await local.exists(), isFalse);
    await a.load();
    await a.save(original.copyWith(resourceMode: 'tuners'));
    expect((await store().load()).resourceMode, 'tuners');
  });

  test('同一份空档案的两个并发首写只有一个成功', () async {
    final a = store();
    final b = store();
    await Future.wait([a.load(), b.load()]);
    Future<String?> write(LibraryStore instance, String mode) async {
      try {
        await instance.save(Library.empty().copyWith(resourceMode: mode));
        return mode;
      } on FormatException {
        return null;
      }
    }

    final results = await Future.wait([write(a, 'auto'), write(b, 'tuners')]);
    final winner = results.whereType<String>().single;
    expect((await store().load()).resourceMode, winner);
  });

  test('损坏的档案可从备份恢复，另一个窗口不能覆盖恢复结果', () async {
    await applicationDirectory.create();
    final local = File(path.join(applicationDirectory.path, 'library.json'));
    for (final bytes in [
      utf8.encode('{'),
      [0xff],
      List<int>.filled(maxLibraryBytes + 1, 0),
    ]) {
      await local.writeAsBytes(bytes);
      final a = store();
      final b = store();
      await expectLater(a.load(), throwsFormatException);
      await expectLater(b.load(), throwsFormatException);
      await a.save(Library.empty().copyWith(resourceMode: 'auto'));
      await expectLater(b.save(Library.empty()), throwsFormatException);
      expect((await store().load()).resourceMode, 'auto');
    }
  });
}
