import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/foundation.dart' show listEquals;
import 'package:path/path.dart' as path;
import 'package:path_provider/path_provider.dart';

import '../domain/resource_preference.dart' show balancedResourceMode;
import '../domain/scoring.dart';
import 'library.dart';
import 'library_write_queue.dart';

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
  // 同一进程内的文件锁可能共享所有权，各个窗口还需要共用写入队列。
  static final _writes = LibraryWriteQueue();
  _Snapshot _snapshot = _absent;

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
      _saveLocal(_themeName, () => dark ? 'dark' : 'light');

  Future<Library> load() async {
    await flush();
    final file = await _localFile(_libraryName);
    // 即使解码或校验失败也记录当时的内容，允许用备份恢复未变动的损坏档案。
    _snapshot = await _readSnapshot(file);
    if (_snapshot != _absent) {
      return Library.parse(_decodeJson(_snapshot), catalog);
    }

    // 旧 Electron 文件只读，Flutter 后续保存使用自己的目录。
    final legacyFile = _legacyFile;
    if (legacyFile != null) {
      try {
        if (await legacyFile.exists()) {
          return Library.parse(
            _decodeJson(await _readSnapshot(legacyFile)),
            catalog,
          );
        }
      } on FileSystemException {
        // macOS 沙箱可能要求用户通过 JSON 文件选择器打开旧文件。
      }
    }
    return Library.empty();
  }

  Future<void> save(Library library) =>
      _saveLocal(_libraryName, () => library.validatedJson(catalog));

  Future<void> _saveLocal(String name, String Function() encode) =>
      _writes.enqueue(() async {
        final text = encode();
        final file = await _localFile(name);
        await file.parent.create(recursive: true);
        final bytes = utf8.encode(text);
        if (name == _libraryName) {
          await _writeIfUnchanged(file, bytes);
        } else {
          await _writeAtomically(file, bytes);
        }
      });

  Future<void> _writeIfUnchanged(File file, Uint8List bytes) async {
    // 档案会被原子替换，因此锁使用独立的固定文件，不能锁旧档案句柄。
    final lock = await File('${file.path}.lock').open(mode: FileMode.append);
    try {
      try {
        await lock.lock();
      } on FileSystemException {
        throw const FormatException('无法锁定声骸库，请稍后重试。');
      }
      final current = await _readSnapshot(file);
      if (current.oversized != _snapshot.oversized ||
          !listEquals(current.bytes, _snapshot.bytes)) {
        throw const LibraryChangedException('其他窗口已更改或清除声骸库，请重新打开应用后重试。');
      }
      await _writeAtomically(file, bytes);
      _snapshot = (bytes: bytes, oversized: null);
    } finally {
      await lock.close();
    }
  }

  Future<void> flush() => _writes.flush();

  Future<String?> importJson() async {
    final file = await openFile(acceptedTypeGroups: [_jsonType]);
    if (file == null) return null;
    return _decodeJson(await _readSnapshot(File(file.path)));
  }

  Future<bool> exportJson(Library library) async {
    final snapshot = library.copyWith(
      resourceMode: library.resourceMode ?? balancedResourceMode,
    );
    final text = snapshot.validatedJson(catalog);
    final location = await getSaveLocation(
      acceptedTypeGroups: [_jsonType],
      suggestedName: _exportName,
    );
    if (location == null) return false;
    await _checkExportTarget(File(location.path));

    // 原生文件选择器授予 macOS 沙箱对选定文件的写入权限。
    final file = XFile.fromData(
      utf8.encode(text),
      mimeType: 'application/json',
      name: _exportName,
    );
    await file.saveTo(location.path);
    return true;
  }

  Future<void> _checkExportTarget(File target) async {
    final library = await _localFile(_libraryName);
    final output = await _canonicalPath(target);
    final exists = await target.exists();
    for (final file in [
      library,
      File('${library.path}.lock'),
      await _localFile(_themeName),
      ?_legacyFile,
    ]) {
      final reserved = await _canonicalPath(file);
      // 直接导出不能绕开存档快照和锁。已存在的文件还需识别硬链接。
      if (path.equals(output, reserved) ||
          (Platform.isMacOS &&
              output.toLowerCase() == reserved.toLowerCase()) ||
          (exists &&
              await file.exists() &&
              await FileSystemEntity.identical(output, reserved))) {
        throw const FormatException('不能覆盖应用正在使用的文件，请另选备份位置。');
      }
    }
  }
}

Future<String> _canonicalPath(File file) async {
  if (await file.exists() || await FileSystemEntity.isLink(file.path)) {
    return file.resolveSymbolicLinks();
  }
  // 首次保存时文件可能还不存在，父目录仍可能通过别名访问。
  if (await file.parent.exists()) {
    return path.join(
      await file.parent.resolveSymbolicLinks(),
      path.basename(file.path),
    );
  }
  return path.normalize(file.absolute.path);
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

// 超限档案不读入内存，保留大小和时间戳以便用户从备份恢复。
typedef _Snapshot = ({Uint8List? bytes, (int, DateTime, DateTime)? oversized});
const _Snapshot _absent = (bytes: null, oversized: null);

Future<_Snapshot> _readSnapshot(File file) async {
  final stats = await file.stat();
  if (stats.type == FileSystemEntityType.notFound) return _absent;
  if (stats.type != FileSystemEntityType.file) {
    throw const FormatException('请选择有效的 JSON 文件');
  }
  if (stats.size > maxLibraryBytes) {
    return (
      bytes: null,
      oversized: (stats.size, stats.modified, stats.changed),
    );
  }

  final bytes = BytesBuilder(copy: false);
  // 读取期间文件可能增长，最多多读一个字节来验证大小。
  await for (final chunk in file.openRead(0, maxLibraryBytes + 1)) {
    bytes.add(chunk);
    if (bytes.length > maxLibraryBytes) {
      throw const FormatException('声骸库 JSON 超过 2 MiB');
    }
  }
  return (bytes: bytes.takeBytes(), oversized: null);
}

String _decodeJson(_Snapshot snapshot) {
  final bytes = snapshot.bytes;
  if (bytes == null) {
    throw FormatException(
      snapshot.oversized == null ? '找不到 JSON 文件' : '请选择不超过 2 MiB 的 JSON 文件',
    );
  }
  try {
    return utf8.decode(bytes);
  } on FormatException {
    throw const FormatException('文件内容不是有效的 UTF-8 JSON');
  }
}

Future<void> _writeAtomically(File file, Uint8List bytes) async {
  final scratch = await file.parent.createTemp('.ww-echo-save-');
  try {
    final temporary = File(path.join(scratch.path, path.basename(file.path)));
    await temporary.writeAsBytes(bytes, flush: true);
    await temporary.rename(file.path);
  } finally {
    try {
      await scratch.delete(recursive: true);
    } on FileSystemException {
      // 保留原有的写入结果。
    }
  }
}
