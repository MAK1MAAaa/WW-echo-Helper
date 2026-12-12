import 'dart:async';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../data/echo_encyclopedia.dart';
import '../data/echo_screenshot_ocr.dart';
import '../data/screenshot_clipboard.dart';
import '../domain/echo_rolls.dart';
import '../domain/echo_screenshot.dart';
import '../domain/scoring.dart';
import 'components.dart';
import 'echo_catalog_picker.dart';

const _elements = ['冷凝', '热熔', '导电', '气动', '衍射', '湮灭'];
const _statMenuHeight = 648.0;
const _screenshotTypes = XTypeGroup(
  label: 'PNG / JPEG',
  extensions: ['png', 'jpg', 'jpeg'],
  mimeTypes: ['image/png', 'image/jpeg'],
  uniformTypeIdentifiers: ['public.png', 'public.jpeg'],
);

class EchoDraft {
  const EchoDraft._({
    required this.cost,
    required this.primary,
    this.sub = const [],
    double? savedMain,
    double? savedSecondary,
  }) : _savedMain = savedMain,
       _savedSecondary = savedSecondary;

  factory EchoDraft.forCost(int cost, String attr) => EchoDraft._(
    cost: cost,
    primary: switch (cost) {
      4 => '暴击',
      3 => '${_elements.contains(attr) ? attr : _elements.first}伤害加成',
      _ => '攻击%',
    },
  );

  factory EchoDraft.fromEcho(Echo echo) => EchoDraft._(
    cost: echo.cost,
    primary: echo.primary,
    savedMain: echo.mainValue,
    savedSecondary: echo.secondaryValue,
    sub: echo.sub,
  );

  final int cost;
  final String primary;
  final List<StatValue> sub;
  final double? _savedMain;
  final double? _savedSecondary;

  EchoDraft copyWith({String? primary, List<StatValue>? sub}) {
    final stat = primary ?? this.primary;
    final sameStat = stat == this.primary;
    // 只改其他内容时保留旧存档的实际数值，首次录入或变更词条使用满级值。
    return EchoDraft._(
      cost: cost,
      primary: stat,
      sub: sub ?? this.sub,
      savedMain: sameStat ? _savedMain : null,
      savedSecondary: sameStat ? _savedSecondary : null,
    );
  }

  List<StatValue> get enteredMain =>
      getMainStats(cost, primary, _savedMain, _savedSecondary);

  Echo toEcho(
    String id,
    String name, {
    String? catalogId,
    String? setId,
    String? setName,
  }) {
    final main = enteredMain;
    return Echo(
      id: id,
      name: name.trim(),
      cost: cost,
      primary: primary,
      mainValue: main[0].value,
      secondaryValue: main[1].value,
      sub: sub,
      catalogId: catalogId,
      setId: setId,
      setName: setName,
    );
  }
}

class EchoFields extends StatelessWidget {
  const EchoFields({
    super.key,
    required this.draft,
    required this.attr,
    required this.onChanged,
    this.maxCost = 4,
    this.lockedCost = false,
    this.preset,
  });

  final EchoDraft draft;
  final String attr;
  final ValueChanged<EchoDraft> onChanged;
  final int maxCost;
  final bool lockedCost;
  final ScoringPreset? preset;

  @override
  Widget build(BuildContext context) {
    final main = draft.enteredMain;
    return _EchoAttributeFields(
      cost: draft.cost,
      primary: draft.primary,
      firstMain: main.first,
      fixedMain: main[1],
      attr: attr,
      sub: [
        for (final value in draft.sub) (stat: value.stat, value: value.value),
      ],
      maxCost: maxCost,
      lockedCost: lockedCost,
      preset: preset,
      onCost: (cost) =>
          onChanged(EchoDraft.forCost(cost, attr).copyWith(sub: draft.sub)),
      onPrimary: (stat) => onChanged(draft.copyWith(primary: stat)),
      onSub: (rows) => onChanged(
        draft.copyWith(
          sub: [for (final row in rows) StatValue(row.stat!, row.value!)],
        ),
      ),
    );
  }
}

typedef _SubFieldValue = ({String? stat, double? value});

class _EchoAttributeFields extends StatelessWidget {
  const _EchoAttributeFields({
    required this.cost,
    required this.primary,
    required this.firstMain,
    required this.fixedMain,
    required this.attr,
    required this.sub,
    required this.maxCost,
    required this.lockedCost,
    required this.preset,
    required this.onCost,
    required this.onPrimary,
    required this.onSub,
    this.allowIncomplete = false,
  });

  final int? cost;
  final String? primary;
  final StatValue? firstMain;
  final StatValue? fixedMain;
  final String attr;
  final List<_SubFieldValue> sub;
  final int maxCost;
  final bool lockedCost;
  final ScoringPreset? preset;
  final bool allowIncomplete;
  final ValueChanged<int> onCost;
  final ValueChanged<String?> onPrimary;
  final ValueChanged<List<_SubFieldValue>> onSub;

  Iterable<String> get _allowedPrimary =>
      mainStats[cost] ??
      {
        for (final allowed in costs.where((value) => value <= maxCost))
          ...mainStats[allowed]!,
      };

  Map<String, String> get _primaryChoices => {
    if (allowIncomplete) '': '待选择',
    for (final stat in _allowedPrimary)
      if (stat == '属性伤害加成')
        for (final element in _elements) '${element}伤害加成': '${element}伤害加成'
      else
        stat: statTitle(stat),
    if (primary == '属性伤害加成') '属性伤害加成': '属性伤害加成',
  };

  void _replaceSub(int index, _SubFieldValue value) {
    final updated = [...sub];
    updated[index] = value;
    onSub(updated);
  }

  StatWeightTier _mainTier(String stat) {
    final rule = preset;
    final selectedCost = cost;
    return rule == null || selectedCost == null || stat.isEmpty
        ? StatWeightTier.none
        : mainStatWeightTier(rule, selectedCost, stat, attr: attr);
  }

  StatWeightTier _subTier(String stat) {
    final rule = preset;
    return rule == null ? StatWeightTier.none : subStatWeightTier(rule, stat);
  }

  Widget _subRow(
    BuildContext context,
    int index,
    _SubFieldValue value,
    Set<String> used,
  ) {
    const emptyValue = -1.0;
    final currentStat = value.stat;
    final tiers = substatRolls[currentStat] ?? const <RollTier>[];
    final tier = currentStat == null
        ? StatWeightTier.none
        : _subTier(currentStat);
    final tierStyle = context.colors.statTierStyle(tier);
    void select(double number) => _replaceSub(index, (
      stat: currentStat,
      value: number == emptyValue ? null : number,
    ));

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Listener(
        key: ValueKey('echo-sub-row-$index'),
        behavior: HitTestBehavior.opaque,
        onPointerSignal: (event) {
          if (tiers.isEmpty ||
              event is! PointerScrollEvent ||
              event.scrollDelta.dy == 0) {
            return;
          }
          GestureBinding.instance.pointerSignalResolver.register(event, (
            signal,
          ) {
            // 数值切换占用本次滚轮，页面和父级滚动区不再响应。
            signal.respond(allowPlatformDefault: false);
            final current = tiers.indexWhere(
              (tier) => tier.value == value.value,
            );
            final direction = event.scrollDelta.dy < 0 ? 1 : -1;
            final next = (current + direction).clamp(0, tiers.length - 1);
            if (next != current) select(tiers[next].value);
          });
        },
        child: Row(
          children: [
            Container(
              width: 36,
              height: 26,
              margin: const EdgeInsets.only(right: 6),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tierStyle?.bg ?? context.colors.fieldColor,
                border: Border.all(
                  color: tierStyle?.border ?? context.colors.lineColor,
                ),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '+${(index + 1) * 5}',
                style: TextStyle(
                  color: tierStyle?.fg ?? context.colors.muted,
                  fontSize: 11,
                  fontWeight: tierStyle != null
                      ? FontWeight.w700
                      : FontWeight.w500,
                  fontFeatures: tabularFigures,
                ),
              ),
            ),
            Expanded(
              child: CompactSelect(
                key: ValueKey('echo-sub-stat-$index'),
                value: currentStat ?? '',
                menuMaxHeight: _statMenuHeight,
                highlightTier: tier,
                itemTier: preset == null ? null : _subTier,
                choices: {
                  if (allowIncomplete) '': '待选择',
                  for (final stat in substatRolls.keys)
                    if (stat == currentStat || !used.contains(stat))
                      stat: statTitle(stat),
                },
                onChanged: (stat) => _replaceSub(index, (
                  stat: stat.isEmpty ? null : stat,
                  value: allowIncomplete
                      ? (stat == currentStat ? value.value : null)
                      : substatRolls[stat]!.first.value,
                )),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 84,
              child: CompactSelect(
                key: ValueKey('echo-sub-value-$index'),
                value: value.value ?? emptyValue,
                menuMaxHeight: _statMenuHeight,
                highlightTier: tier,
                choices: {
                  if (allowIncomplete) emptyValue: '待选择',
                  for (final tier in tiers)
                    tier.value: statText(StatValue(currentStat!, tier.value)),
                },
                onChanged: currentStat == null ? null : select,
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: '移除第 ${index + 1} 条副词条',
              icon: const Icon(Icons.close, size: 16),
              constraints: const BoxConstraints.tightFor(width: 30, height: 32),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              onPressed: () => onSub([...sub]..removeAt(index)),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final first = firstMain;
    final secondary = fixedMain;
    final used = {for (final row in sub) ?row.stat};
    final primaryTier = _mainTier(primary ?? '');
    final secondaryTier = _mainTier(secondary?.stat ?? '');
    final secondaryStyle = context.colors.statTierStyle(secondaryTier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          '主词条',
          icon: Icons.layers_outlined,
          trailing: Wrap(
            spacing: 5,
            children: [
              for (final available in costs)
                ChoiceChip(
                  label: Text('${available}C'),
                  selected: available == cost,
                  showCheckmark: false,
                  onSelected:
                      available > maxCost || (lockedCost && available != cost)
                      ? null
                      : (_) {
                          if (available != cost) onCost(available);
                        },
                ),
            ],
          ),
        ),
        GridFields([
          FieldLabel(
            first == null ? '第一主词条' : '第一主词条 · ${statText(first)}',
            CompactSelect(
              key: const ValueKey('echo-main-stat'),
              value: primary ?? '',
              menuMaxHeight: _statMenuHeight,
              highlightTier: primaryTier,
              itemTier: preset == null ? null : _mainTier,
              choices: _primaryChoices,
              onChanged: (stat) => onPrimary(stat.isEmpty ? null : stat),
            ),
          ),
          FieldLabel(
            '固定主词条',
            Container(
              key: const ValueKey('echo-fixed-main-stat'),
              height: 39,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: secondaryStyle != null
                    ? secondaryStyle.bg.withValues(alpha: 0.72)
                    : context.colors.fieldColor,
                border: Border.all(
                  color: secondaryStyle?.border ?? context.colors.lineColor,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      secondary == null
                          ? '—'
                          : '${statTitle(secondary.stat)} ${statText(secondary)}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: secondaryStyle?.fg ?? context.colors.primaryText,
                        fontSize: 13,
                        fontWeight: secondaryStyle != null
                            ? FontWeight.w600
                            : null,
                        fontFeatures: tabularFigures,
                      ),
                    ),
                  ),
                  if (secondaryTier != StatWeightTier.none) ...[
                    const SizedBox(width: 6),
                    StatTierBadge(secondaryTier),
                  ],
                ],
              ),
            ),
          ),
        ]),
        SizedBox(height: MediaQuery.sizeOf(context).height < 670 ? 12 : 22),
        LayoutBuilder(
          builder: (context, constraints) {
            final count = Text(
              '${sub.where((row) => row.value != null).length} / 5',
              style: TextStyle(
                color: context.colors.muted,
                fontSize: 12,
                fontFeatures: tabularFigures,
              ),
            );
            final stacked = constraints.maxWidth < 420;
            final heading = SectionHeading(
              '已开副词条',
              icon: Icons.format_list_bulleted_rounded,
              trailing: preset == null || stacked
                  ? count
                  : Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const StatTierLegend(),
                        const SizedBox(
                          height: 14,
                          child: VerticalDivider(width: 26),
                        ),
                        count,
                      ],
                    ),
            );
            if (preset == null || !stacked) return heading;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                heading,
                const StatTierLegend(),
                const SizedBox(height: 7),
              ],
            );
          },
        ),
        for (final (index, value) in sub.indexed)
          _subRow(context, index, value, used),
        if (sub.length < 5)
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              backgroundColor: context.colors.fieldColor,
              foregroundColor: context.colors.accent,
              minimumSize: Size(0, sub.isEmpty ? 58 : 44),
              side: BorderSide(color: context.colors.accentBorder),
            ),
            onPressed: () {
              if (allowIncomplete) {
                onSub([...sub, (stat: null, value: null)]);
                return;
              }
              final stat = substatRolls.keys.firstWhere(
                (stat) => !used.contains(stat),
              );
              onSub([
                ...sub,
                (stat: stat, value: substatRolls[stat]!.first.value),
              ]);
            },
            icon: Icon(
              Icons.add_rounded,
              size: 18,
              color: context.colors.accent,
            ),
            label: const Text('添加副词条'),
          ),
      ],
    );
  }
}

class EchoEditResult {
  const EchoEditResult.save(this.echo) : delete = false;
  const EchoEditResult.remove() : echo = null, delete = true;

  final Echo? echo;
  final bool delete;
}

Future<EchoEditResult?> showEchoEditor(
  BuildContext context, {
  required String id,
  required String attr,
  required EchoEncyclopedia encyclopedia,
  ScoringPreset? preset,
  EchoDraft? initial,
  Echo? existing,
  int maxCost = 4,
  Future<EchoScreenshotDraft?> Function()? screenshotReader,
}) => showDialog<EchoEditResult>(
  context: context,
  builder: (_) => _EchoEditor(
    id: id,
    attr: attr,
    encyclopedia: encyclopedia,
    preset: preset,
    initial: initial,
    existing: existing,
    maxCost: maxCost,
    screenshotReader: screenshotReader,
  ),
);

class _EchoEditor extends StatefulWidget {
  const _EchoEditor({
    required this.id,
    required this.attr,
    required this.encyclopedia,
    required this.preset,
    required this.initial,
    required this.existing,
    required this.maxCost,
    required this.screenshotReader,
  });

  final String id;
  final String attr;
  final EchoEncyclopedia encyclopedia;
  final ScoringPreset? preset;
  final EchoDraft? initial;
  final Echo? existing;
  final int maxCost;
  final Future<EchoScreenshotDraft?> Function()? screenshotReader;

  @override
  State<_EchoEditor> createState() => _EchoEditorState();
}

class _EchoEditorState extends State<_EchoEditor> {
  late EchoDraft _draft;
  late final TextEditingController _name;
  String? _catalogId;
  String? _setId;
  String? _setName;
  int? _screenshotCost;
  int? _screenshotLevel;
  String? _screenshotPrimary;
  List<_SubFieldValue>? _screenshotSub;
  bool _screenshotBusy = false;
  String? _screenshotError;
  VoidCallback? _stopScreenshotPaste;

  EchoSpecies? get _species => widget.encyclopedia.echoesById[_catalogId];
  bool get _allowScreenshot =>
      widget.existing == null && widget.initial == null;
  bool get _canSave =>
      !_screenshotBusy &&
      (_screenshotSub == null ||
          (_screenshotCost != null &&
              _screenshotPrimary != null &&
              _screenshotLevel == 25 &&
              _screenshotSub!.every(
                (row) => row.stat != null && row.value != null,
              )));

  Map<String, String> get _setChoices {
    final sets = widget.encyclopedia.sets;
    final eligible = _species?.setIds ?? sets.keys;
    return {
      '': '未选择',
      for (final id in eligible) id: sets[id]!.name,
      if (_setId != null && !eligible.contains(_setId))
        _setId!: sets[_setId]?.name ?? _setName ?? _setId!,
    };
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _draft = existing != null
        ? EchoDraft.fromEcho(existing)
        : widget.initial ??
              EchoDraft.forCost(
                costs.lastWhere((cost) => cost <= widget.maxCost),
                widget.attr,
              );
    _name = TextEditingController(text: existing?.name ?? '');
    _catalogId = existing?.catalogId;
    _setId = existing?.setId;
    _setName = widget.encyclopedia.sets[_setId]?.name ?? existing?.setName;
    if (_allowScreenshot) {
      _stopScreenshotPaste = listenForScreenshotPaste(
        isActive: () =>
            mounted &&
            !_screenshotBusy &&
            ModalRoute.isCurrentOf(context) == true,
        onImage: (image) => unawaited(
          _importScreenshot(() async => _recognizeScreenshot(await image)),
        ),
      );
    }
  }

  void _setSonata(String? id) {
    _setId = id;
    _setName = widget.encyclopedia.sets[id]?.name;
  }

  Future<EchoScreenshotDraft?> _readScreenshot() async {
    final image = await openFile(acceptedTypeGroups: [_screenshotTypes]);
    if (image == null || !mounted) return null;
    return _recognizeScreenshot(await image.readAsBytes());
  }

  Future<EchoScreenshotDraft?> _readClipboardScreenshot() async {
    final Uint8List? bytes;
    try {
      bytes = await readScreenshotClipboard();
    } catch (_) {
      throw const FormatException('无法访问剪贴板，可按 Ctrl+V / ⌘V 重试。');
    }
    if (bytes == null || bytes.isEmpty) {
      throw const FormatException('未能读取剪贴板图片，请先复制截图或按 Ctrl+V / ⌘V 粘贴。');
    }
    return _recognizeScreenshot(bytes);
  }

  Future<EchoScreenshotDraft?> _recognizeScreenshot(Uint8List bytes) async {
    if (!mounted) return null;
    return recognizeEchoScreenshot(bytes, widget.encyclopedia);
  }

  Future<void> _importScreenshot(
    Future<EchoScreenshotDraft?> Function() read,
  ) async {
    if (_screenshotBusy) return;
    FocusScope.of(context).unfocus();
    setState(() {
      _screenshotBusy = true;
      _screenshotError = null;
    });
    try {
      final result = await read();
      if (!mounted || result == null) return;
      if (result.name == null &&
          result.catalogId == null &&
          result.cost == null &&
          result.level == null &&
          result.primary == null &&
          result.setId == null &&
          result.subs.every((row) => row.stat == null)) {
        throw const FormatException('未识别到声骸详情，请选择详情页截图。');
      }
      setState(() => _applyScreenshot(result));
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _screenshotError = error.message.toString());
      }
    } catch (_) {
      if (mounted) {
        setState(() => _screenshotError = '截图识别失败，请重试。');
      }
    } finally {
      if (mounted) setState(() => _screenshotBusy = false);
    }
  }

  void _applyScreenshot(EchoScreenshotDraft result) {
    final encyclopedia = widget.encyclopedia;
    final match = encyclopedia.echoesById[result.catalogId];
    final recognizedCost = result.cost ?? match?.cost;
    final cost =
        recognizedCost != null &&
            costs.contains(recognizedCost) &&
            recognizedCost <= widget.maxCost
        ? recognizedCost
        : null;
    final species = match?.cost == cost ? match : null;
    _catalogId = species?.id;
    syncController(_name, species?.name ?? result.name ?? '');
    final setId = result.setId;
    _setSonata(
      encyclopedia.sets.containsKey(setId) &&
              (species == null || species.setIds.contains(setId))
          ? setId
          : null,
    );
    _screenshotCost = cost;
    _screenshotLevel = result.level;
    final primary = result.primary;
    _screenshotPrimary =
        primary != null &&
            (cost == null
                ? costs.any(
                    (value) =>
                        value <= widget.maxCost &&
                        getMainMax(value, primary) != null,
                  )
                : getMainMax(cost, primary) != null)
        ? primary
        : null;
    final used = <String>{};
    _screenshotSub = [
      for (final row in result.subs.take(5))
        if (row.stat case final stat?
            when substatRolls.containsKey(stat) && used.add(stat))
          (
            stat: stat,
            value: substatRolls[stat]!.any((tier) => tier.value == row.value)
                ? row.value
                : null,
          )
        else
          (stat: null, value: null),
    ];
  }

  void _selectScreenshotCost(int cost) {
    _screenshotCost = cost;
    final primary = _screenshotPrimary;
    if (primary != null && getMainMax(cost, primary) == null) {
      _screenshotPrimary = null;
    }
  }

  Future<void> _chooseSpecies() async {
    final choice = await showEchoCatalogPicker(
      context,
      encyclopedia: widget.encyclopedia,
      maxCost: widget.maxCost,
      selected: _species,
    );
    if (!mounted || choice == null) return;
    final species = choice.species;
    final filteredSet = choice.setId;
    setState(() {
      if (_catalogId != species.id || _name.text.trim().isEmpty) {
        syncController(_name, species.name);
      }
      _catalogId = species.id;
      if (_screenshotSub != null) {
        _selectScreenshotCost(species.cost);
      } else if (_draft.cost != species.cost) {
        _draft = EchoDraft.forCost(
          species.cost,
          widget.attr,
        ).copyWith(sub: _draft.sub);
      }
      if (filteredSet != null && species.setIds.contains(filteredSet)) {
        _setSonata(filteredSet);
      } else if (!species.setIds.contains(_setId)) {
        _setSonata(species.setIds.singleOrNull);
      }
    });
  }

  Widget _attributeFields() {
    final sub = _screenshotSub;
    if (sub == null) {
      return EchoFields(
        draft: _draft,
        attr: widget.attr,
        preset: widget.preset,
        maxCost: widget.maxCost,
        lockedCost: _catalogId != null,
        onChanged: (draft) => setState(() => _draft = draft),
      );
    }

    final cost = _screenshotCost;
    final primary = _screenshotPrimary;
    final main = cost == null || _screenshotLevel != 25
        ? null
        : getMainStats(cost, primary ?? '攻击%');
    return _EchoAttributeFields(
      cost: cost,
      primary: primary,
      firstMain: primary == null ? null : main?.first,
      fixedMain: main?[1],
      attr: widget.attr,
      sub: sub,
      maxCost: widget.maxCost,
      lockedCost: _catalogId != null,
      preset: widget.preset,
      allowIncomplete: true,
      onCost: (cost) => setState(() => _selectScreenshotCost(cost)),
      onPrimary: (stat) => setState(() => _screenshotPrimary = stat),
      onSub: (value) => setState(() => _screenshotSub = value),
    );
  }

  void _save() {
    final sub = _screenshotSub;
    final draft = sub == null
        ? _draft
        : EchoDraft.forCost(_screenshotCost!, widget.attr).copyWith(
            primary: _screenshotPrimary!,
            sub: [for (final row in sub) StatValue(row.stat!, row.value!)],
          );
    Navigator.pop(
      context,
      EchoEditResult.save(
        draft.toEcho(
          widget.id,
          _name.text,
          catalogId: _catalogId,
          setId: _setId,
          setName: _setName,
        ),
      ),
    );
  }

  @override
  void dispose() {
    _stopScreenshotPaste?.call();
    _name.dispose();
    super.dispose();
  }

  Future<void> _remove() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('删除声骸'),
        content: const Text('删除后会从所有角色配装中卸下这件声骸。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: context.colors.dangerText,
              foregroundColor: Theme.of(context).colorScheme.onError,
            ),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (mounted && confirmed == true)
      Navigator.pop(context, const EchoEditResult.remove());
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    insetPadding: EdgeInsets.symmetric(
      horizontal: MediaQuery.sizeOf(context).width < 480 ? 8 : 24,
      vertical: 12,
    ),
    titlePadding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
    contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 4),
    actionsPadding: const EdgeInsets.fromLTRB(20, 6, 20, 14),
    title: Row(
      children: [
        Icon(
          widget.existing != null
              ? Icons.edit_outlined
              : Icons.add_box_outlined,
          color: context.colors.accent,
          size: 21,
        ),
        const SizedBox(width: 9),
        Text(widget.existing != null ? '编辑声骸' : '新建声骸'),
      ],
    ),
    content: SizedBox(
      width: 640,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_allowScreenshot) ...[
              GridFields([
                OutlinedButton.icon(
                  key: const ValueKey('echo-editor-screenshot'),
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 51),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    backgroundColor: context.colors.accentSoftBg,
                    foregroundColor: context.colors.accent,
                    side: BorderSide(color: context.colors.accentBorder),
                  ),
                  onPressed: _screenshotBusy
                      ? null
                      : () => _importScreenshot(
                          widget.screenshotReader ?? _readScreenshot,
                        ),
                  icon: _screenshotBusy
                      ? const SizedBox.square(
                          dimension: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.image_search_outlined, size: 19),
                  label: Text(_screenshotBusy ? '正在识别…' : '截图识别'),
                ),
                Tooltip(
                  message: 'Ctrl+V / ⌘V',
                  child: OutlinedButton.icon(
                    key: const ValueKey('echo-editor-paste-screenshot'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 51),
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      backgroundColor: context.colors.fieldColor,
                    ),
                    onPressed: _screenshotBusy
                        ? null
                        : () => _importScreenshot(_readClipboardScreenshot),
                    icon: const Icon(Icons.content_paste_outlined, size: 18),
                    label: const Text('粘贴截图'),
                  ),
                ),
              ], minimumWidth: 112),
              if (_screenshotSub != null)
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: Wrap(
                    spacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _screenshotLevel == null
                            ? '强化等级待确认'
                            : '强化等级 +$_screenshotLevel',
                        style: TextStyle(
                          color: context.colors.muted,
                          fontSize: 12,
                        ),
                      ),
                      if (_screenshotLevel != 25)
                        TextButton(
                          onPressed: _screenshotBusy
                              ? null
                              : () => setState(() => _screenshotLevel = 25),
                          child: const Text('按 +25 录入'),
                        ),
                    ],
                  ),
                ),
              if (_screenshotError case final error?)
                Semantics(
                  liveRegion: true,
                  child: Padding(
                    padding: const EdgeInsets.only(top: 10),
                    child: Text(
                      error,
                      style: TextStyle(
                        color: context.colors.dangerText,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              const SizedBox(height: 18),
            ],
            GridFields([
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: FieldLabel(
                      '声骸名称',
                      TextField(
                        controller: _name,
                        autofocus: true,
                        readOnly: _screenshotBusy,
                        maxLength: 80,
                        decoration: const InputDecoration(
                          hintText: '选填',
                          counterText: '',
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 47),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                    ),
                    onPressed: _screenshotBusy ? null : _chooseSpecies,
                    icon: const Icon(Icons.menu_book_outlined, size: 15),
                    label: const Text('从图鉴选择'),
                  ),
                  if (_catalogId != null)
                    IconButton(
                      tooltip: '取消关联图鉴条目',
                      onPressed: _screenshotBusy
                          ? null
                          : () => setState(() => _catalogId = null),
                      icon: const Icon(Icons.link_off, size: 17),
                    ),
                ],
              ),
              FieldLabel(
                '合鸣套装',
                CompactSelect<String>(
                  key: const ValueKey('echo-editor-set'),
                  value: _setId ?? '',
                  choices: _setChoices,
                  onChanged: _screenshotBusy
                      ? null
                      : (id) =>
                            setState(() => _setSonata(id.isEmpty ? null : id)),
                ),
              ),
            ], minimumWidth: 256),
            const Divider(height: 20),
            IgnorePointer(
              ignoring: _screenshotBusy,
              child: ExcludeFocus(
                excluding: _screenshotBusy,
                child: _attributeFields(),
              ),
            ),
          ],
        ),
      ),
    ),
    actions: [
      if (widget.existing != null)
        TextButton(
          style: TextButton.styleFrom(
            foregroundColor: context.colors.dangerText,
          ),
          onPressed: _remove,
          child: const Text('删除声骸'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: _canSave ? _save : null,
        child: const Text('保存声骸'),
      ),
    ],
  );
}
