import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../domain/resource_preference.dart' show balancedResourceMode;
import '../domain/scoring.dart';
import 'library.dart';

const _jsonType = XTypeGroup(
  label: 'JSON',
  extensions: ['json'],
  uniformTypeIdentifiers: ['public.json'],
);
const _exportName = 'ww-echo-helper.json';
const _libraryName = 'library.json';
const _themeName = 'theme.txt';

class LibraryStore {
  LibraryStore(this.catalog, {Directory? directory, File? legacyFile})
    : _directory = directory,
      _legacyFile =
          legacyFile ?? (directory == null ? _findLegacyFile() : null);

  final EchoCatalog catalog;
  final Directory? _directory;
  final File? _legacyFile;
  Future<void> _pending = Future.value();

  Future<File> _localFile(String name) async {
    final directory =
        _directory ??
        Directory(
          path.join(
            (await getApplicationSupportDirectory()).path,
            'ww_echo_helper',
          ),
        );
    return File(path.join(directory.path, name));
  }

  Future<bool> loadDarkMode() async {
    await flush();
    try {
      final file = await _localFile(_themeName);
      return await file.exists() && await file.readAsString() == 'dark';
    } catch (_) {
      // 主题偏好不可用不应阻止加载声骸档案。
      return false;
    }
  }

  Future<void> saveDarkMode(bool dark) =>
      _saveLocal(_themeName, dark ? 'dark' : 'light');

  Future<Library> load() async {
    await flush();
    final file = await _localFile(_libraryName);
    if (await file.exists())
      return Library.parse(await _readJsonText(file), catalog);

    // 旧 Electron 文件只读，Flutter 后续保存使用自己的目录。
    final legacyFile = _legacyFile;
    if (legacyFile != null) {
      try {
        if (await legacyFile.exists()) {
          return Library.parse(await _readJsonText(legacyFile), catalog);
        }
      } on FileSystemException {
        // macOS 沙箱可能要求用户通过 JSON 文件选择器打开旧文件。
      }
    }
    return Library.empty();
  }

  Future<void> save(Library library) async {
    final text = Library.parse(library.serialize(), catalog).serialize();
    await _saveLocal(_libraryName, text);
  }

  Future<void> _saveLocal(String name, String text) async {
    final save = _pending.then((_) async {
      final file = await _localFile(name);
      await file.parent.create(recursive: true);
      await _writeAtomically(file, text);
    });
    _pending = save.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    await save;
  }

  Future<void> flush() => _pending;

  Future<String?> importJson() async {
    final file = await openFile(acceptedTypeGroups: [_jsonType]);
    if (file == null) return null;
    return _readJsonText(File(file.path));
  }

  Future<bool> exportJson(Library library) async {
    final snapshot = library.copyWith(
      resourceMode: library.resourceMode ?? balancedResourceMode,
    );
    final text = Library.parse(snapshot.serialize(), catalog).serialize();
    final location = await getSaveLocation(
      acceptedTypeGroups: [_jsonType],
      suggestedName: _exportName,
    );
    if (location == null) return false;

    // 原生文件选择器授予 macOS 沙箱对选定文件的写入权限。
    final file = XFile.fromData(
      Uint8List.fromList(utf8.encode(text)),
      mimeType: 'application/json',
      name: _exportName,
    );
    await file.saveTo(location.path);
    return true;
  }
}

File? _findLegacyFile() {
  if (Platform.isMacOS) {
    final home = Platform.environment['HOME'];
    if (home != null && home.isNotEmpty) {
      return File(
        path.join(
          home,
          'Library',
          'Application Support',
          'WW Echo Helper',
          'library.json',
        ),
      );
    }
  } else if (Platform.isWindows) {
    final appData = Platform.environment['APPDATA'];
    if (appData != null && appData.isNotEmpty) {
      return File(path.join(appData, 'WW Echo Helper', 'library.json'));
    }
  }
  return null;
}

Future<String> _readJsonText(File file) async {
  final stats = await file.stat();
  if (stats.type != FileSystemEntityType.file || stats.size > maxLibraryBytes) {
    throw const FormatException('请选择不超过 2 MiB 的 JSON 文件');
  }

  final bytes = BytesBuilder(copy: false);
  // 读取期间文件可能增长，最多多读一个字节来验证大小。
  await for (final chunk in file.openRead(0, maxLibraryBytes + 1)) {
    bytes.add(chunk);
    if (bytes.length > maxLibraryBytes) {
      throw const FormatException('声骸库 JSON 超过 2 MiB');
    }
  }
  try {
    return utf8.decode(bytes.takeBytes());
  } on FormatException {
    throw const FormatException('文件内容不是有效的 UTF-8 JSON');
  }
}

Future<void> _writeAtomically(File file, String text) async {
  final scratch = await file.parent.createTemp('.ww-echo-save-');
  try {
    final temporary = File(path.join(scratch.path, path.basename(file.path)));
    await temporary.writeAsString(text, flush: true);
    await temporary.rename(file.path);
  } finally {
    try {
      await scratch.delete(recursive: true);
    } on FileSystemException {
      // 保留原有的写入结果。
    }
  }
}
