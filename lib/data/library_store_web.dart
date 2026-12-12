import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';

import '../domain/resource_preference.dart' show balancedResourceMode;
import '../domain/scoring.dart';
import 'library.dart';

const _storageKey = 'ww-echo-helper.library';
const _themeKey = 'ww-echo-helper.theme';
const _exportName = 'ww-echo-helper.json';
const _jsonType = XTypeGroup(
  label: 'JSON',
  extensions: ['json'],
  mimeTypes: ['application/json'],
);

@JS('window.localStorage')
external _Storage get _localStorage;

@JS('window.applyEchoTheme')
external void _applyEchoTheme(bool dark);

extension type _Storage(JSObject _) implements JSObject {
  external String? getItem(String key);
  external void setItem(String key, String value);
}

class LibraryStore {
  LibraryStore(this.catalog);

  final EchoCatalog catalog;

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
    final text = _localStorage.getItem(_storageKey);
    return text == null ? Library.empty() : Library.parse(text, catalog);
  }

  Future<void> save(Library library) async {
    final text = Library.parse(library.serialize(), catalog).serialize();
    _localStorage.setItem(_storageKey, text);
  }

  Future<void> flush() async {}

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
    final text = Library.parse(snapshot.serialize(), catalog).serialize();
    final file = XFile.fromData(
      Uint8List.fromList(utf8.encode(text)),
      mimeType: 'application/json',
      name: _exportName,
    );
    await file.saveTo(_exportName);
    return true;
  }
}
