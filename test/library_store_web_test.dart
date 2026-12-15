@TestOn('browser')
library;

import 'dart:async';
import 'dart:js_interop';

import 'package:flutter_test/flutter_test.dart';
import 'package:web/web.dart' as web;
import 'package:ww_echo_helper/data/library.dart';
import 'package:ww_echo_helper/data/library_store.dart';
import 'package:ww_echo_helper/domain/scoring.dart';

void main() {
  const key = 'ww-echo-helper.library';
  final storage = web.window.localStorage;
  final catalog = EchoCatalog.fromJson({
    'meta': {'scoring_grades': <String, num>{}},
    'characters': [],
  });
  final conflict = throwsA(
    isA<LibraryChangedException>().having(
      (error) => error.message,
      'message',
      contains('刷新'),
    ),
  );
  final library = Library(
    echoes: const [
      Echo(
        id: 'sample',
        name: '冰盈舞者',
        cost: 1,
        primary: '攻击%',
        mainValue: 18,
        secondaryValue: 2280,
        sub: [],
      ),
    ],
  );

  setUp(() {
    expect(storage.getItem(key), isNull);
    addTearDown(() => storage.removeItem(key));
  });

  test('空库打开的两个标签页，旧页连续保存都不能覆盖另一页新增的声骸', () async {
    final a = LibraryStore(catalog);
    final b = LibraryStore(catalog);
    await a.load();
    final old = await b.load();
    await a.save(library);
    final stale = old.copyWith(resourceMode: 'tuners');
    await expectLater(b.save(stale), conflict);
    await expectLater(b.save(stale), conflict);
    final current = await b.load();
    expect(current.echoes.single.id, 'sample');
    await b.save(current.copyWith(resourceMode: 'experience'));
    expect((await a.load()).resourceMode, 'experience');
  });

  test('其他标签页修改或清除档案时，不写回本页的旧快照', () async {
    final store = LibraryStore(catalog);
    await store.save(library);
    final remote = library.copyWith(resourceMode: 'auto').serialize();
    storage.setItem(key, remote);
    await expectLater(store.save(library), conflict);
    expect(storage.getItem(key), remote);
    final loaded = await store.load();
    storage.removeItem(key);
    await expectLater(store.save(loaded), conflict);
    expect(storage.getItem(key), isNull);
  });

  test('未被其他标签页修复的损坏档案可以从备份恢复', () async {
    storage.setItem(key, '{');
    final store = LibraryStore(catalog);
    await expectLater(store.load(), throwsFormatException);
    await store.save(library);
    expect((await store.load()).echoes.single.id, 'sample');
  });

  test('其他页面持锁修复档案时，旧页须等到获得锁后再核对', () async {
    storage.setItem(key, '{');
    final store = LibraryStore(catalog);
    await expectLater(store.load(), throwsFormatException);
    final remote = library.copyWith(resourceMode: 'auto').serialize();
    final acquired = Completer<void>();
    final release = Completer<void>();
    final repair = web.window.navigator.locks
        .request(
          key,
          (() {
            acquired.complete();
            return release.future.toJS;
          }).toJS,
        )
        .toDart;
    await acquired.future;
    final pending = expectLater(store.save(library), conflict);
    await Future<void>.delayed(Duration.zero);
    storage.setItem(key, remote);
    release.complete();
    await repair;
    await pending;
    expect(storage.getItem(key), remote);
  });

  test('同一页按提交顺序保存并等待所有写入完成', () async {
    final store = LibraryStore(catalog);
    await store.load();
    final writes = [
      store.save(library),
      store.save(library.copyWith(resourceMode: 'balanced')),
      store.save(library.copyWith(resourceMode: 'auto')),
    ];
    await store.flush();
    expect(
      storage.getItem(key),
      library.copyWith(resourceMode: 'auto').serialize(),
    );
    await Future.wait(writes);
  });

  test('后提交的校验失败不能早于上次成功保存返回', () async {
    final current = LibraryStore(catalog);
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
}
