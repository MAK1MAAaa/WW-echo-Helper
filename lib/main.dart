import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:ui' show AppExitResponse;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'data/echo_encyclopedia.dart';
import 'data/library.dart';
import 'data/library_store.dart';
import 'domain/character_stats.dart';
import 'domain/loadout_effects.dart';
import 'domain/resource_preference.dart';
import 'domain/scoring.dart';
import 'domain/weapon_catalog.dart';
import 'ui/calculator.dart';
import 'ui/collection.dart';
import 'ui/components.dart';
import 'ui/echo_editor.dart';
import 'ui/echo_warehouse.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final EchoCatalog catalog;
  final EchoEncyclopedia encyclopedia;
  final CharacterStatsCatalog characterStats;
  final WeaponCatalog weapons;
  final LoadoutEffectsCatalog loadoutEffects;
  try {
    final source = await rootBundle.loadString(
      'data/loping151_builtin_weights.json',
    );
    catalog = EchoCatalog.fromJson(jsonDecode(source));
    encyclopedia = EchoEncyclopedia.fromJson(
      jsonDecode(await rootBundle.loadString('data/echo_catalog.json')),
    );
    characterStats = CharacterStatsCatalog.fromJson(
      jsonDecode(await rootBundle.loadString('data/character_stats.json')),
    );
    weapons = WeaponCatalog.fromJson(
      jsonDecode(await rootBundle.loadString('data/weapon_catalog.json')),
    );
    final effects = await Future.wait([
      rootBundle.loadString('data/loadout_character_effects.json'),
      rootBundle.loadString('data/loadout_weapon_effects.json'),
      rootBundle.loadString('data/loadout_echo_effects.json'),
    ]);
    loadoutEffects = LoadoutEffectsCatalog.fromJson(
      characterData: jsonDecode(effects[0]),
      weaponData: jsonDecode(effects[1]),
      echoData: jsonDecode(effects[2]),
    );
  } catch (error) {
    runApp(
      MaterialApp(
        title: '声骸助手',
        theme: buildEchoTheme(),
        home: Scaffold(body: Center(child: Text('内置数据读取失败：$error'))),
      ),
    );
    return;
  }
  final store = LibraryStore(catalog);
  var library = Library.empty();
  String? loadError;
  try {
    library = await store.load();
  } catch (error) {
    loadError = error.toString();
  }
  runApp(
    EchoHelperApp(
      catalog: catalog,
      encyclopedia: encyclopedia,
      characterStats: characterStats,
      weapons: weapons,
      loadoutEffects: loadoutEffects,
      store: store,
      initialLibrary: library,
      loadError: loadError,
    ),
  );
}

class EchoHelperApp extends StatelessWidget {
  const EchoHelperApp({
    super.key,
    required this.catalog,
    required this.encyclopedia,
    required this.characterStats,
    required this.weapons,
    this.loadoutEffects = const LoadoutEffectsCatalog.empty(),
    required this.store,
    required this.initialLibrary,
    this.loadError,
  });

  final EchoCatalog catalog;
  final EchoEncyclopedia encyclopedia;
  final CharacterStatsCatalog characterStats;
  final WeaponCatalog weapons;
  final LoadoutEffectsCatalog loadoutEffects;
  final LibraryStore store;
  final Library initialLibrary;
  final String? loadError;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '声骸助手',
    debugShowCheckedModeBanner: false,
    theme: buildEchoTheme(),
    home: _Home(
      catalog: catalog,
      encyclopedia: encyclopedia,
      characterStats: characterStats,
      weapons: weapons,
      loadoutEffects: loadoutEffects,
      store: store,
      initialLibrary: initialLibrary,
      loadError: loadError,
    ),
  );
}

class _Home extends StatefulWidget {
  const _Home({
    required this.catalog,
    required this.encyclopedia,
    required this.characterStats,
    required this.weapons,
    required this.loadoutEffects,
    required this.store,
    required this.initialLibrary,
    required this.loadError,
  });

  final EchoCatalog catalog;
  final EchoEncyclopedia encyclopedia;
  final CharacterStatsCatalog characterStats;
  final WeaponCatalog weapons;
  final LoadoutEffectsCatalog loadoutEffects;
  final LibraryStore store;
  final Library initialLibrary;
  final String? loadError;

  @override
  State<_Home> createState() => _HomeState();
}

enum _ImportChoice { merge, replace }

class _HomeState extends State<_Home> {
  final _random = Random.secure();
  late Library _library;
  late Library _saved;
  late Character _loadoutCharacter;
  late ScoringPreset _loadoutPreset;
  late String? _loadError;
  late final AppLifecycleListener _lifecycle;
  bool _busy = false;
  int _tab = 0;

  @override
  void initState() {
    super.initState();
    _library = _saved = widget.initialLibrary;
    _loadoutCharacter = initialCharacter(widget.catalog);
    _loadoutPreset = _loadoutCharacter.presets.first;
    _loadError = widget.loadError;
    _lifecycle = AppLifecycleListener(
      onExitRequested: () async {
        await widget.store.flush();
        return AppExitResponse.exit;
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  bool get _canEdit => !_busy && _loadError == null;

  void _notify(String message, {bool error = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            message,
            style: TextStyle(color: error ? warningText : lightText),
          ),
          backgroundColor: error ? const Color(0xff382e23) : panelColor,
        ),
      );
  }

  Future<bool> _save(
    LibraryMutation update, {
    bool optimistic = false,
    bool replaceDamaged = false,
    String? message,
  }) async {
    if (_busy || (_loadError != null && !replaceDamaged)) return false;
    Library? candidate;
    try {
      candidate = update(_library);
      if (identical(candidate, _library)) return true;
      final next = candidate;
      setState(() {
        if (optimistic) {
          _library = next;
        } else {
          _busy = true;
        }
      });
      await widget.store.save(next);
      _saved = next;
      if (!mounted) return true;
      if (!optimistic) {
        setState(() {
          _library = next;
          _loadError = null;
        });
      }
      if (message != null) _notify(message);
      return true;
    } catch (error) {
      if (mounted && (!optimistic || identical(_library, candidate))) {
        setState(() => _library = _saved);
      }
      _notify('保存失败。$error', error: true);
      return false;
    } finally {
      if (mounted && !optimistic && _busy) setState(() => _busy = false);
    }
  }

  String _newId() {
    final bytes = List.generate(16, (_) => _random.nextInt(256));
    return bytes.map((byte) => byte.toRadixString(16).padLeft(2, '0')).join();
  }

  Future<void> _openEditor(
    String attr, {
    required ScoringPreset preset,
    Echo? existing,
    EchoDraft? initial,
  }) async {
    if (!_canEdit) return;
    final result = await showEchoEditor(
      context,
      id: existing?.id ?? _newId(),
      attr: attr,
      preset: preset,
      encyclopedia: widget.encyclopedia,
      existing: existing,
      initial: initial,
    );
    if (!mounted || result == null) return;
    if (result.delete && existing != null) {
      await _save((current) {
        final loadouts = [
          for (final loadout in current.loadouts)
            Loadout(
              characterId: loadout.characterId,
              presetFile: loadout.presetFile,
              weaponId: loadout.weaponId,
              slots: loadout.slots
                  .map((id) => id == existing.id ? null : id)
                  .toList(),
            ),
        ];
        return current.copyWith(
          echoes: current.echoes
              .where((echo) => echo.id != existing.id)
              .toList(),
          loadouts: loadouts
              .where(
                (loadout) =>
                    loadout.weaponId != null ||
                    loadout.slots.any((id) => id != null),
              )
              .toList(),
        );
      }, message: '声骸已删除');
    } else if (result.echo case final echo?) {
      await _save(
        (current) => current.copyWith(
          echoes: [
            if (existing == null) echo,
            for (final item in current.echoes) item.id == echo.id ? echo : item,
          ],
        ),
        message: '声骸已保存',
      );
    }
  }

  void _selectLoadout(Character character, ScoringPreset preset) =>
      setState(() {
        _loadoutCharacter = character;
        _loadoutPreset = preset;
      });

  Future<void> _import() async {
    if (_busy) return;
    try {
      final text = await widget.store.importJson();
      if (!mounted || text == null) return;
      final incoming = Library.parse(text, widget.catalog);
      final stock = incoming.resourceInventory;
      final mode = incoming.resourceMode;
      final choice = await showDialog<_ImportChoice>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('导入声骸库'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '文件包含 ${incoming.echoes.length} 件声骸和 ${incoming.loadouts.length} 份配装。',
              ),
              if (stock != null)
                Text(
                  '背包余量 ${stock.experience ?? '—'} 经验 · ${stock.tuners ?? '—'} 调谐器',
                ),
              if (mode != null) Text('资源倾向 ${resourceModeLabel(mode)}'),
              const SizedBox(height: 8),
              const Text('合并时同 ID 声骸、同角色预设配装及文件中提供的资源设置以导入文件为准。替换会覆盖本地档案。'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('取消'),
            ),
            OutlinedButton(
              onPressed: () => Navigator.pop(context, _ImportChoice.replace),
              child: const Text('替换本地'),
            ),
            FilledButton(
              onPressed: _loadError == null
                  ? () => Navigator.pop(context, _ImportChoice.merge)
                  : null,
              child: const Text('合并导入'),
            ),
          ],
        ),
      );
      if (!mounted || choice == null) return;
      final replace = choice == _ImportChoice.replace;
      await _save(
        (current) =>
            replace ? incoming : current.merge(incoming, widget.catalog),
        replaceDamaged: replace,
        message: '声骸库已导入',
      );
    } catch (error) {
      _notify('导入失败。$error', error: true);
    }
  }

  Future<void> _export() async {
    if (!_canEdit) return;
    try {
      if (await widget.store.exportJson(_library)) _notify('声骸库已导出');
    } catch (error) {
      _notify('导出失败。$error', error: true);
    }
  }

  Widget _header() {
    final workspace = Wrap(
      spacing: 5,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final (index, label) in ['止损计算', '角色配装', '声骸仓库'].indexed)
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: _tab == index ? accent : muted,
            ),
            onPressed: () => setState(() => _tab = index),
            child: Text(
              label,
              style: TextStyle(
                fontWeight: _tab == index ? FontWeight.bold : FontWeight.normal,
              ),
            ),
          ),
      ],
    );
    final files = Wrap(
      spacing: 6,
      children: [
        OutlinedButton(
          onPressed: _busy ? null : _import,
          child: const Text('导入 JSON'),
        ),
        OutlinedButton(
          onPressed: _canEdit ? _export : null,
          child: const Text('导出 JSON'),
        ),
      ],
    );
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xff11181c),
        border: Border(bottom: BorderSide(color: lineColor)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 19, vertical: 6),
      child: LayoutBuilder(
        builder: (context, constraints) {
          const brand = Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.graphic_eq, color: accent, size: 21),
              SizedBox(width: 6),
              Text(
                '声骸助手',
                style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
              ),
            ],
          );
          if (constraints.maxWidth < 530) {
            return Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [brand, files],
                ),
                Align(alignment: Alignment.centerLeft, child: workspace),
              ],
            );
          }
          return Row(
            children: [brand, const Spacer(), workspace, const Spacer(), files],
          );
        },
      ),
    );
  }

  Widget _page(String title, Widget body) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(19, 11, 19, 16),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1280),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(
                fontSize: 27,
                fontWeight: FontWeight.bold,
                height: 1.2,
              ),
            ),
            const SizedBox(height: 9),
            if (_loadError case final error?) ...[
              Panel(
                child: Text(
                  '本地档案读取失败，可通过 JSON 恢复。$error',
                  style: const TextStyle(color: warningText),
                ),
              ),
              const SizedBox(height: 9),
            ],
            body,
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Column(
        children: [
          _header(),
          Expanded(
            child: IndexedStack(
              index: _tab,
              sizing: StackFit.expand,
              children: [
                _page(
                  '声骸止损',
                  CalculatorPage(
                    catalog: widget.catalog,
                    library: _library,
                    canEdit: _canEdit,
                    onModeChanged: (mode) => unawaited(
                      _save(
                        (current) => current.copyWith(resourceMode: mode),
                        optimistic: true,
                      ),
                    ),
                    onInventoryChanged: (inventory) => unawaited(
                      _save(
                        (current) =>
                            current.copyWith(resourceInventory: inventory),
                        optimistic: true,
                      ),
                    ),
                    onSaveEcho: (draft, attr, preset) => unawaited(
                      _openEditor(attr, initial: draft, preset: preset),
                    ),
                    onEditEcho: (echo, attr, preset) => unawaited(
                      _openEditor(attr, existing: echo, preset: preset),
                    ),
                  ),
                ),
                _page(
                  '角色配装',
                  CollectionPage(
                    catalog: widget.catalog,
                    encyclopedia: widget.encyclopedia,
                    characterStats: widget.characterStats,
                    weapons: widget.weapons,
                    loadoutEffects: widget.loadoutEffects,
                    library: _library,
                    character: _loadoutCharacter,
                    preset: _loadoutPreset,
                    canEdit: _canEdit,
                    onSelectionChanged: _selectLoadout,
                    onMutate: _save,
                  ),
                ),
                _page(
                  '声骸仓库',
                  EchoWarehousePage(
                    library: _library,
                    catalog: widget.catalog,
                    character: _loadoutCharacter,
                    preset: _loadoutPreset,
                    onSelectionChanged: _selectLoadout,
                    onCreate: _canEdit
                        ? () => unawaited(
                            _openEditor(
                              _loadoutCharacter.attr,
                              preset: _loadoutPreset,
                            ),
                          )
                        : null,
                    onEdit: _canEdit
                        ? (echo) => unawaited(
                            _openEditor(
                              _loadoutCharacter.attr,
                              existing: echo,
                              preset: _loadoutPreset,
                            ),
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
