import 'dart:async';
import 'dart:math' show max;
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart' show FilteringTextInputFormatter;
import 'package:material_ui/material_ui.dart';

import '../data/echo_encyclopedia.dart';
import '../data/echo_screenshot_ocr.dart';
import '../data/library.dart' show LibraryChangedException;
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
    Set<String> used, {
    required double width,
    required double extra,
  }) {
    const emptyValue = -1.0;
    final compact = width < 320;
    // 为最长的词条名、小数百分比和强化等级预留放大后的文字宽度。
    final stacked = width < (compact ? 280 : 316) + extra * 15;
    final fieldWidth = width - (compact ? 148 : 166) - extra * 7;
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

    final badge = Container(
      width: (compact ? 32 : 36) + extra * 3,
      height: 26 + extra,
      margin: EdgeInsets.only(right: compact ? 4 : 6),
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
          fontWeight: tierStyle != null ? FontWeight.w700 : FontWeight.w500,
          fontFeatures: tabularFigures,
        ),
      ),
    );
    final statField = CompactSelect(
      key: ValueKey('echo-sub-stat-$index'),
      dense: compact,
      menuWidth: stacked ? null : max(fieldWidth, 188 + extra * 10),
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
    );
    final valueField = CompactSelect(
      key: ValueKey('echo-sub-value-$index'),
      dense: compact,
      menuWidth: 112 + extra * 5,
      value: value.value ?? emptyValue,
      menuMaxHeight: _statMenuHeight,
      highlightTier: tier,
      choices: {
        if (allowIncomplete) emptyValue: '待选择',
        for (final tier in tiers)
          tier.value: statText(StatValue(currentStat!, tier.value)),
      },
      onChanged: currentStat == null ? null : select,
    );
    final remove = IconButton(
      tooltip: '移除第 ${index + 1} 条副词条',
      icon: const Icon(Icons.close, size: 16),
      constraints: const BoxConstraints.tightFor(width: 30, height: 32),
      padding: EdgeInsets.zero,
      visualDensity: VisualDensity.compact,
      onPressed: () => onSub([...sub]..removeAt(index)),
    );
    final controls = Row(
      children: [
        badge,
        if (!stacked) ...[
          Expanded(child: statField),
          SizedBox(width: compact ? 4 : 6),
        ],
        if (stacked)
          Expanded(child: valueField)
        else
          SizedBox(width: (compact ? 74 : 84) + extra * 4, child: valueField),
        const SizedBox(width: 4),
        remove,
      ],
    );
    return Padding(
      padding: EdgeInsets.only(bottom: stacked ? 12 : 5),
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
        child: stacked
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [statField, const SizedBox(height: 4), controls],
              )
            : controls,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final extra = max(0.0, MediaQuery.textScalerOf(context).scale(13) - 13);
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
        ], minimumWidth: 140 + extra * 8),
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
            final stacked =
                constraints.maxWidth <
                420 * MediaQuery.textScalerOf(context).scale(12) / 12;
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
        if (sub.isNotEmpty)
          LayoutBuilder(
            builder: (context, constraints) => Column(
              children: [
                for (final (index, value) in sub.indexed)
                  _subRow(
                    context,
                    index,
                    value,
                    used,
                    width: constraints.maxWidth,
                    extra: extra,
                  ),
              ],
            ),
          ),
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

typedef EchoReloadResult = ({String? copyId, int maxCost});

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
  Future<void> Function(EchoEditResult)? onCommit,
  Future<EchoReloadResult> Function()? onReload,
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
    onCommit: onCommit,
    onReload: onReload,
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
    required this.onCommit,
    required this.onReload,
  });

  final String id;
  final String attr;
  final EchoEncyclopedia encyclopedia;
  final ScoringPreset? preset;
  final EchoDraft? initial;
  final Echo? existing;
  final int maxCost;
  final Future<EchoScreenshotDraft?> Function()? screenshotReader;
  final Future<void> Function(EchoEditResult)? onCommit;
  final Future<EchoReloadResult> Function()? onReload;

  @override
  State<_EchoEditor> createState() => _EchoEditorState();
}

typedef _EditorFields = ({
  TextEditingValue name,
  String? catalogId,
  String? setId,
  String? setName,
  int? cost,
  int? level,
  String? primary,
  List<_SubFieldValue>? sub,
});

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
  bool _saving = false;
  bool _reloadRequired = false;
  String? _copyId;
  late int _maxCost = widget.maxCost;
  String? _saveError;
  bool _screenshotBusy = false;
  String? _screenshotError;
  _EditorFields? _beforeScreenshot;
  VoidCallback? _stopScreenshotPaste;

  EchoSpecies? get _species => widget.encyclopedia.echoesById[_catalogId];
  bool get _allowScreenshot =>
      widget.existing == null && widget.initial == null;
  bool get _canDelete =>
      widget.existing != null && !_reloadRequired && _copyId == null;
  bool get _overBudget => _screenshotSub == null && _draft.cost > _maxCost;
  String? get _message =>
      _saveError ?? (_overBudget ? '最新配装最多可用 $_maxCost COST，请调整声骸。' : null);

  bool get _canSave =>
      !_overBudget &&
      !_saving &&
      !_screenshotBusy &&
      (_screenshotSub == null ||
          (_screenshotCost != null &&
              _screenshotPrimary != null &&
              _screenshotLevel == 25 &&
              _screenshotSub!.every(
                (row) => row.stat != null && row.value != null,
              )));

  String get _displaySetId {
    if (_setId != null) return _setId!;
    if (_setName != null) return 'legacy:$_setName';
    if (widget.existing == null) return '';
    // 旧档没有套装记录时，仅展示当前名称与 COST 对应的唯一套装。
    final echo = _draft.toEcho(widget.id, _name.text, catalogId: _catalogId);
    return widget.encyclopedia.setOf(echo)?.id ?? '';
  }

  Map<String, String> get _setChoices {
    final sets = widget.encyclopedia.sets;
    final eligible = _species?.setIds ?? sets.keys;
    return {
      '': '未选择',
      if (_setId == null && _setName != null) 'legacy:$_setName': _setName!,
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
                costs.lastWhere((cost) => cost <= _maxCost),
                widget.attr,
              );
    _name = TextEditingController(text: existing?.name ?? '');
    _catalogId = existing?.catalogId;
    _setId =
        existing?.setId ??
        (existing?.setName == null
            ? null
            : widget.encyclopedia.setOf(existing!)?.id);
    _setName = widget.encyclopedia.sets[_setId]?.name ?? existing?.setName;
    if (_allowScreenshot) {
      _stopScreenshotPaste = listenForScreenshotPaste(
        draftKey: () => (_draft, _fields),
        isActive: () =>
            mounted &&
            !_saving &&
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
    if (_saving || _screenshotBusy) return;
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

  _EditorFields get _fields => (
    name: _name.value,
    catalogId: _catalogId,
    setId: _setId,
    setName: _setName,
    cost: _screenshotCost,
    level: _screenshotLevel,
    primary: _screenshotPrimary,
    sub: _screenshotSub,
  );

  void _restoreFields(_EditorFields previous) {
    _name.value = previous.name;
    _catalogId = previous.catalogId;
    _setId = previous.setId;
    _setName = previous.setName;
    _screenshotCost = previous.cost;
    _screenshotLevel = previous.level;
    _screenshotPrimary = previous.primary;
    _screenshotSub = previous.sub;
    _screenshotError = null;
    _saveError = null;
    _beforeScreenshot = null;
  }

  void _applyScreenshot(EchoScreenshotDraft result) {
    // 手填词条始终保存在 _draft。只留上一次被覆盖的字段，不保留图片。
    _beforeScreenshot = _fields;
    _saveError = null;
    final encyclopedia = widget.encyclopedia;
    final match = encyclopedia.echoesById[result.catalogId];
    final recognizedCost = result.cost ?? match?.cost;
    final cost =
        recognizedCost != null &&
            costs.contains(recognizedCost) &&
            recognizedCost <= _maxCost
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
                        value <= _maxCost && getMainMax(value, primary) != null,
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
      maxCost: _maxCost,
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
        maxCost: _maxCost,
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
      maxCost: _maxCost,
      lockedCost: _catalogId != null,
      preset: widget.preset,
      allowIncomplete: true,
      onCost: (cost) => setState(() => _selectScreenshotCost(cost)),
      onPrimary: (stat) => setState(() => _screenshotPrimary = stat),
      onSub: (value) => setState(() => _screenshotSub = value),
    );
  }

  Future<void> _reload() async {
    if (_saving || !_reloadRequired) return;
    setState(() => _saving = true);
    try {
      final latest = await widget.onReload!();
      if (!mounted) return;
      setState(() {
        _copyId ??= latest.copyId;
        _maxCost = _copyId == null ? latest.maxCost : costs.last;
        _reloadRequired = false;
        _saveError = _copyId == null ? null : '原声骸已被修改或删除，当前草稿可另存为新声骸。';
      });
    } catch (error) {
      if (mounted) setState(() => _saveError = '载入失败。${displayError(error)}');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _commit(EchoEditResult result) async {
    if (_saving) return;
    final commit = widget.onCommit;
    if (commit != null) {
      setState(() {
        _saving = true;
        _saveError = null;
      });
      try {
        await commit(result);
      } catch (error) {
        if (mounted) {
          setState(() {
            _saving = false;
            _reloadRequired =
                error is LibraryChangedException && widget.onReload != null;
            _saveError = _reloadRequired
                ? '声骸库已在其他窗口更新，载入最新档案会保留当前草稿。'
                : '保存失败。${displayError(error)}';
          });
        }
        return;
      }
    }
    if (mounted) Navigator.pop(context, result);
  }

  Future<void> _save() async {
    final sub = _screenshotSub;
    final draft = sub == null
        ? _draft
        : EchoDraft.forCost(_screenshotCost!, widget.attr).copyWith(
            primary: _screenshotPrimary!,
            sub: [for (final row in sub) StatValue(row.stat!, row.value!)],
          );
    await _commit(
      EchoEditResult.save(
        draft.toEcho(
          _copyId ?? widget.id,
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
        scrollable: true,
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
    if (mounted && confirmed == true) {
      await _commit(const EchoEditResult.remove());
    }
  }

  @override
  Widget build(BuildContext context) => PopScope<EchoEditResult>(
    canPop: !_saving,
    child: AbsorbPointer(
      absorbing: _saving,
      child: ExcludeFocus(excluding: _saving, child: _dialog(context)),
    ),
  );

  Widget _dialog(BuildContext context) => AlertDialog(
    insetPadding: EdgeInsets.symmetric(
      horizontal: MediaQuery.sizeOf(context).width < 480 ? 8 : 24,
      vertical: 12,
    ),
    titlePadding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
    contentPadding: MediaQuery.sizeOf(context).width < 400
        ? const EdgeInsets.fromLTRB(12, 12, 12, 4)
        : const EdgeInsets.fromLTRB(24, 12, 24, 4),
    actionsPadding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
    title: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(
              widget.existing != null
                  ? Icons.edit_outlined
                  : Icons.add_box_outlined,
              color: context.colors.accent,
              size: 21,
            ),
            const SizedBox(width: 9),
            Expanded(child: Text(widget.existing != null ? '编辑声骸' : '新建声骸')),
            if (_canDelete && MediaQuery.sizeOf(context).width < 420)
              IconButton(
                tooltip: '删除声骸',
                color: context.colors.dangerText,
                onPressed: _remove,
                icon: const Icon(Icons.delete_outline),
              ),
          ],
        ),
        if (_message case final error?)
          Semantics(
            liveRegion: true,
            child: Tooltip(
              message: error,
              excludeFromSemantics: true,
              child: Text(
                error,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: context.colors.dangerText,
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
          ),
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
                      if (_beforeScreenshot case final previous?)
                        TextButton.icon(
                          onPressed: _screenshotBusy
                              ? null
                              : () => setState(() => _restoreFields(previous)),
                          icon: const Icon(Icons.undo_rounded, size: 17),
                          label: const Text('撤销识别'),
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
            GridFields(
              [
                FieldLabel(
                  '声骸名称',
                  TextField(
                    controller: _name,
                    autofocus: true,
                    readOnly: _screenshotBusy,
                    maxLength: 80,
                    minLines: 1,
                    maxLines: 3,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.done,
                    inputFormatters: [
                      FilteringTextInputFormatter.singleLineFormatter,
                    ],
                    decoration: const InputDecoration(
                      hintText: '选填',
                      counterText: '',
                    ),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (MediaQuery.textScalerOf(context).scale(13) > 17)
                        IconButton.outlined(
                          tooltip: '从图鉴选择',
                          onPressed: _screenshotBusy ? null : _chooseSpecies,
                          icon: const Icon(Icons.menu_book_outlined, size: 17),
                        )
                      else
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size(0, 40),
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
                ),
                FieldLabel(
                  '合鸣套装',
                  ValueListenableBuilder(
                    valueListenable: _name,
                    builder: (context, _, _) => CompactSelect<String>(
                      key: const ValueKey('echo-editor-set'),
                      value: _displaySetId,
                      choices: _setChoices,
                      onChanged: _screenshotBusy
                          ? null
                          : (id) {
                              if (_setId == null && id == 'legacy:$_setName')
                                return;
                              setState(
                                () => _setSonata(id.isEmpty ? null : id),
                              );
                            },
                    ),
                  ),
                ),
              ],
              minimumWidth: 256,
              crossAxisAlignment: WrapCrossAlignment.end,
            ),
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
      if (_canDelete && MediaQuery.sizeOf(context).width >= 420)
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
      if (_reloadRequired)
        FilledButton(
          onPressed: _saving || _screenshotBusy ? null : _reload,
          child: Text(_saving ? '正在载入…' : '载入最新档案'),
        )
      else
        FilledButton(
          onPressed: _canSave ? _save : null,
          child: Text(
            _saving
                ? '正在保存…'
                : _copyId != null
                ? '另存为新声骸'
                : '保存声骸',
          ),
        ),
    ],
  );
}
