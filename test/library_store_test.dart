import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as path;
import 'package:ww_echo_helper/data/library.dart';
import 'package:ww_echo_helper/data/library_store.dart';
import 'package:ww_echo_helper/domain/scoring.dart';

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
    expect(files.map((entry) => path.basename(entry.path)), ['library.json']);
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
}
