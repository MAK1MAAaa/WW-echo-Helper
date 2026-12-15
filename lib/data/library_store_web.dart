import 'dart:convert';
import 'dart:js_interop';

import 'package:file_selector/file_selector.dart';
import 'package:web/web.dart' as web;

import '../domain/resource_preference.dart' show balancedResourceMode;
import '../domain/scoring.dart';
import 'library.dart';
import 'library_write_queue.dart';

const _storageKey = 'ww-echo-helper.library';
const _themeKey = 'ww-echo-helper.theme';
const _exportName = 'ww-echo-helper.json';
const _jsonType = XTypeGroup(
  label: 'JSON',
  extensions: ['json'],
  mimeTypes: ['application/json'],
);

web.Storage get _localStorage => web.window.localStorage;

@JS('navigator.locks')
external web.LockManager? get _locks;

@JS('window.applyEchoTheme')
external void _applyEchoTheme(bool dark);

class LibraryStore {
  LibraryStore(this.catalog);

  final EchoCatalog catalog;
  String? _snapshot;
  final _writes = LibraryWriteQueue();

  Future<bool> loadDarkMode() async {
    try {
      return _localStorage.getItem(_themeKey) == 'dark';
    } catch (_) {
      return false;
    }
  }

  Future<void> saveDarkMode(bool dark) async {
    _applyEchoTheme(dark);
    _localStorage.setItem(_themeKey, dark ? 'dark' : 'light');
  }

  Future<Library> load() async {
    await flush();
    final text = _localStorage.getItem(_storageKey);
    // 保留原文，解析失败后仍可用备份替换未被其他页面改动的损坏档案。
    _snapshot = text;
    return text == null ? Library.empty() : Library.parse(text, catalog);
  }

  Future<void> save(Library library) =>
      _writes.enqueue(() => _writeIfUnchanged(library.validatedJson(catalog)));

  Future<void> _writeIfUnchanged(String text) async {
    var changed = false;
    void write() {
      changed = _localStorage.getItem(_storageKey) != _snapshot;
      if (changed) return;
      _localStorage.setItem(_storageKey, text);
      _snapshot = text;
    }

    // 支持 Web Locks 时将跨标签页的比较和写入放在同一个独占锁内。
    final locks = _locks;
    if (locks == null) {
      write();
    } else {
      await locks.request(_storageKey, write.toJS).toDart;
    }
    if (changed) {
      throw const LibraryChangedException('其他页面已更改或清除声骸库，请刷新页面后重试。');
    }
  }

  Future<void> flush() => _writes.flush();

  Future<String?> importJson() async {
    final file = await openFile(acceptedTypeGroups: [_jsonType]);
    if (file == null) return null;
    if (await file.length() > maxLibraryBytes) {
      throw const FormatException('请选择不超过 2 MiB 的 JSON 文件');
    }
    try {
      return utf8.decode(await file.readAsBytes());
    } on FormatException {
      throw const FormatException('文件内容不是有效的 UTF-8 JSON');
    }
  }

  Future<bool> exportJson(Library library) async {
    final snapshot = library.copyWith(
      resourceMode: library.resourceMode ?? balancedResourceMode,
    );
    final text = snapshot.validatedJson(catalog);
    final file = XFile.fromData(
      utf8.encode(text),
      mimeType: 'application/json',
      name: _exportName,
    );
    await file.saveTo(_exportName);
    return true;
  }
}
