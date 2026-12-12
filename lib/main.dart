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
        theme: EchoPalette.light.buildTheme(),
        home: Scaffold(body: Center(child: Text('内置数据读取失败：$error'))),
      ),
    );
    return;
  }
  final store = LibraryStore(catalog);
  final darkMode = await store.loadDarkMode();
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
      initialDarkMode: darkMode,
      loadError: loadError,
    ),
  );
}

class EchoHelperApp extends StatefulWidget {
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
    this.initialDarkMode = false,
  });

  final EchoCatalog catalog;
  final EchoEncyclopedia encyclopedia;
  final CharacterStatsCatalog characterStats;
  final WeaponCatalog weapons;
  final LoadoutEffectsCatalog loadoutEffects;
  final LibraryStore store;
  final Library initialLibrary;
  final String? loadError;
  final bool initialDarkMode;

  @override
  State<EchoHelperApp> createState() => _EchoHelperAppState();
}

class _EchoHelperAppState extends State<EchoHelperApp> {
  late bool _darkMode = widget.initialDarkMode;
  final _lightTheme = EchoPalette.light.buildTheme();
  final _darkTheme = EchoPalette.dark.buildTheme();

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: '声骸助手',
    debugShowCheckedModeBanner: false,
    theme: _lightTheme,
    darkTheme: _darkTheme,
    themeMode: _darkMode ? ThemeMode.dark : ThemeMode.light,
    themeAnimationDuration: Duration.zero,
    home: _Home(
      catalog: widget.catalog,
      encyclopedia: widget.encyclopedia,
      characterStats: widget.characterStats,
      weapons: widget.weapons,
      loadoutEffects: widget.loadoutEffects,
      store: widget.store,
      initialLibrary: widget.initialLibrary,
      loadError: widget.loadError,
      onThemeChanged: (dark) => setState(() => _darkMode = dark),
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
    required this.onThemeChanged,
  });

  final EchoCatalog catalog;
  final EchoEncyclopedia encyclopedia;
  final CharacterStatsCatalog characterStats;
  final WeaponCatalog weapons;
  final LoadoutEffectsCatalog loadoutEffects;
  final LibraryStore store;
  final Library initialLibrary;
  final String? loadError;

  final ValueChanged<bool> onThemeChanged;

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

  Future<void> _toggleTheme() async {
    final dark = !context.colors.isDark;
    ScaffoldMessenger.of(context).removeCurrentSnackBar();
    widget.onThemeChanged(dark);
    try {
      await widget.store.saveDarkMode(dark);
    } catch (_) {
      if (mounted) _notify('主题已切换，未能保存偏好。', error: true);
    }
  }

  void _notify(String message, {bool error = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          backgroundColor: error
              ? context.colors.dangerBg
              : context.colors.panelElevated,
          shape: RoundedRectangleBorder(
            side: BorderSide(
              color: error
                  ? context.colors.dangerBorder
                  : context.colors.lineStrong,
            ),
            borderRadius: BorderRadius.circular(10),
          ),
          content: Row(
            children: [
              Icon(
                error
                    ? Icons.error_outline_rounded
                    : Icons.check_circle_outline_rounded,
                size: 18,
                color: error
                    ? context.colors.dangerText
                    : context.colors.positiveColor,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  message,
                  style: TextStyle(
                    color: error
                        ? context.colors.dangerText
                        : context.colors.primaryText,
                  ),
                ),
              ),
            ],
          ),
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
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: context.colors.fieldColor,
                  border: Border.all(color: context.colors.lineColor),
                  borderRadius: BorderRadius.circular(9),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '文件包含 ${incoming.echoes.length} 件声骸和 ${incoming.loadouts.length} 份配装。',
                      style: TextStyle(
                        color: context.colors.primaryText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    if (stock != null) ...[
                      const SizedBox(height: 4),
                      Text(
                        '背包余量 ${stock.experience ?? '—'} 经验 · ${stock.tuners ?? '—'} 调谐器',
                        style: TextStyle(
                          color: context.colors.muted,
                          fontSize: 12,
                        ),
                      ),
                    ],
                    if (mode != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '资源倾向 ${resourceModeLabel(mode)}',
                        style: TextStyle(
                          color: context.colors.accent,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '合并时同 ID 声骸、同角色预设配装及文件中提供的资源设置以导入文件为准。替换会覆盖本地档案。',
                style: TextStyle(color: context.colors.muted, fontSize: 12),
              ),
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

  Widget _header() => Material(
    color: context.colors.headerColor,
    shape: Border(bottom: BorderSide(color: context.colors.lineColor)),
    child: Center(
      child: Container(
        constraints: const BoxConstraints(maxWidth: 1264),
        padding: const EdgeInsets.symmetric(horizontal: 20),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final narrow = constraints.maxWidth < 790;
            final compact = constraints.maxWidth < 340;
            const tabs = [
              ('止损计算', Icons.calculate_outlined),
              ('角色配装', Icons.person_outline_rounded),
              ('声骸仓库', Icons.inventory_2_outlined),
            ];
            final iconOnlyFiles = narrow
                ? constraints.maxWidth < 400
                : constraints.maxWidth < 880;
            final colors = context.colors;
            final brand = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CustomPaint(
                  size: const Size.square(34),
                  painter: _EchoMark(colors.accent),
                ),
                const SizedBox(width: 11),
                const Text(
                  '声骸助手',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
              ],
            );
            final navigation = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final (index, tab) in tabs.indexed)
                  Expanded(
                    child: Semantics(
                      selected: index == _tab,
                      child: TextButton(
                        style: TextButton.styleFrom(
                          foregroundColor: index == _tab
                              ? colors.accent
                              : colors.muted,
                          padding: EdgeInsets.zero,
                          minimumSize: Size(0, narrow ? 46 : 66),
                          shape: const RoundedRectangleBorder(),
                        ),
                        onPressed: () => setState(() => _tab = index),
                        child: Container(
                          height: narrow ? 44 : 64,
                          padding: const EdgeInsets.symmetric(horizontal: 6),
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                width: 2,
                                color: index == _tab
                                    ? colors.accent
                                    : Colors.transparent,
                              ),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (!compact) ...[
                                Icon(tab.$2, size: 18),
                                const SizedBox(width: 7),
                              ],
                              Flexible(
                                child: Text(
                                  tab.$1,
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontWeight: index == _tab
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                    fontSize: narrow ? 13 : 14,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            );
            Widget fileAction(
              String label,
              IconData icon,
              VoidCallback? action,
            ) => iconOnlyFiles
                ? IconButton(
                    tooltip: label,
                    onPressed: action,
                    icon: Icon(icon, size: 19),
                  )
                : OutlinedButton.icon(
                    onPressed: action,
                    style: OutlinedButton.styleFrom(
                      side: BorderSide.none,
                      foregroundColor: colors.muted,
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                    ),
                    icon: Icon(icon, size: 17),
                    label: Text(
                      label,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  );
            final files = Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                fileAction(
                  '导入 JSON',
                  Icons.file_upload_outlined,
                  _busy ? null : _import,
                ),
                const SizedBox(height: 15, child: VerticalDivider(width: 14)),
                fileAction(
                  '导出 JSON',
                  Icons.file_download_outlined,
                  _canEdit ? _export : null,
                ),
                const SizedBox(width: 8),
                IconButton(
                  key: const ValueKey('theme-toggle'),
                  tooltip: colors.isDark ? '切换到浅色模式' : '切换到深色模式',
                  onPressed: _toggleTheme,
                  style: IconButton.styleFrom(
                    backgroundColor: colors.accentSoftBg,
                    foregroundColor: colors.accent,
                    minimumSize: const Size.square(42),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  icon: Icon(
                    colors.isDark
                        ? Icons.light_mode_outlined
                        : Icons.dark_mode_outlined,
                    size: 19,
                  ),
                ),
              ],
            );
            if (narrow) {
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    height: 54,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        brand,
                        Flexible(
                          child: FittedBox(fit: BoxFit.scaleDown, child: files),
                        ),
                      ],
                    ),
                  ),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 400),
                    child: navigation,
                  ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: brand),
                SizedBox(width: 368, child: navigation),
                Expanded(
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: FittedBox(fit: BoxFit.scaleDown, child: files),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  Widget _page(Widget body) => SingleChildScrollView(
    padding: MediaQuery.sizeOf(context).width < 600
        ? const EdgeInsets.all(12)
        : const EdgeInsets.fromLTRB(20, 24, 20, 32),
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 1224),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_loadError case final error?) ...[
              Panel(
                tint: context.colors.warningBg,
                borderColor: context.colors.warningBorder,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.warning_amber_rounded,
                      color: context.colors.warningText,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '本地档案读取失败，可通过 JSON 恢复。$error',
                        style: TextStyle(color: context.colors.warningText),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 11),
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

class _EchoMark extends CustomPainter {
  const _EchoMark(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    canvas.translate(center.dx, center.dy);
    final line = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.7
      ..strokeCap = StrokeCap.round;
    for (final side in [-1.0, 1.0]) {
      final corner = Path()
        ..moveTo(-10, 6 * side)
        ..lineTo(0, 16 * side)
        ..lineTo(10, 6 * side);
      canvas.drawPath(corner, line);
    }
    line.strokeWidth = 2.8;
    const heights = [1.0, 3.0, 7.0, 4.0, 9.0, 3.0, 1.0];
    for (final (index, height) in heights.indexed) {
      final x = (index - 3) * 4.5;
      canvas.drawLine(Offset(x, -height), Offset(x, height), line);
    }
  }

  @override
  bool shouldRepaint(_EchoMark oldDelegate) => color != oldDelegate.color;
}
