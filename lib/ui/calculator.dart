import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/echo_encyclopedia.dart';
import '../data/library.dart';
import '../domain/resource_preference.dart';
import '../domain/scoring.dart';
import '../domain/stop_model.dart';
import 'character_fields.dart';
import 'components.dart';
import 'echo_editor.dart';
import 'echo_inventory.dart';
import 'echo_preview.dart';

const _reasons = {
  'target-impossible': '剩余词条即使全部抽到最高贡献，也无法达到目标分。',
  'fully-tuned': '五条副词条已开完，声骸达到目标分。',
  'continue-cheaper': '再开一条的期望成本较低，开出后可以重新判断。',
  'replace-cheaper': '当前阶段回收并换同主词条新胚子的期望成本较低。',
  'no-replacement-path': '当前声骸仍有达标路线。',
  'start-tuning': '从当前同主词条胚子开始调谐。',
};

String _probability(double probability) {
  final percent = probability * 100;
  if (percent <= 0 || percent >= 100) return '${percent.round()}%';
  if (percent < .01) return '<0.01%';
  if (percent > 99.99) return '>99.99%';
  return '${percent.toStringAsFixed(2)}%';
}

class _Comparison {
  const _Comparison(this.echo, this.rating);

  final Echo echo;
  final EchoScore rating;

  double get score => rating.score;
}

class _AnalysisInput {
  const _AnalysisInput(
    this.stop,
    this.mainRaw,
    this.maxScore,
    this.weights,
    this.opened,
    this.benchmarks,
  );

  final StopInput? stop;
  final double mainRaw;
  final double maxScore;
  final Map<String, double> weights;
  final List<StatValue> opened;
  final List<double> benchmarks;
}

class _Analysis {
  const _Analysis({
    this.stop,
    this.probabilities,
    this.stopError,
    this.comparisonError,
  });

  final StopResult? stop;
  final List<double>? probabilities;
  final String? stopError;
  final String? comparisonError;
}

_Analysis _calculate(_AnalysisInput input) {
  StopResult? stop;
  List<double>? probabilities;
  String? stopError;
  String? comparisonError;
  final stopInput = input.stop;
  if (stopInput != null) {
    try {
      stop = analyzeStop(stopInput);
    } catch (error) {
      stopError = error.toString();
    }
  }
  if (input.benchmarks.isNotEmpty) {
    try {
      final byScore = <double, double>{
        if (stop != null && stopInput != null && stopInput.strictTarget)
          stopInput.target: stop.probability,
      };
      final remaining = input.benchmarks
          .toSet()
          .where((score) => !byScore.containsKey(score))
          .toList();
      if (remaining.isNotEmpty) {
        final calculated = compareCompletion(
          mainRaw: input.mainRaw,
          maxScore: input.maxScore,
          weights: input.weights,
          opened: input.opened,
          benchmarkScores: remaining,
        );
        for (final (index, score) in remaining.indexed) {
          byScore[score] = calculated[index];
        }
      }
      probabilities = [for (final score in input.benchmarks) byScore[score]!];
    } catch (error) {
      comparisonError = error.toString();
    }
  }
  return _Analysis(
    stop: stop,
    probabilities: probabilities,
    stopError: stopError,
    comparisonError: comparisonError,
  );
}

class CalculatorPage extends StatefulWidget {
  const CalculatorPage({
    super.key,
    required this.catalog,
    required this.library,
    this.encyclopedia,
    required this.canEdit,
    required this.onModeChanged,
    required this.onInventoryChanged,
    required this.onSaveEcho,
    required this.onEditEcho,
  });

  final EchoCatalog catalog;
  final Library library;
  final EchoEncyclopedia? encyclopedia;
  final bool canEdit;
  final ValueChanged<String> onModeChanged;
  final ValueChanged<ResourceInventory> onInventoryChanged;
  final void Function(EchoDraft draft, String attr, ScoringPreset preset)
  onSaveEcho;
  final void Function(Echo echo, String attr, ScoringPreset preset) onEditEcho;

  @override
  State<CalculatorPage> createState() => _CalculatorPageState();
}

class _CalculatorPageState extends State<CalculatorPage> {
  late Character _character;
  late ScoringPreset _preset;
  late EchoDraft _draft;
  final _target = TextEditingController(text: '39');
  final _replacement = TextEditingController(text: '0');
  final _tubeCounts = {
    for (final tube in EchoTube.values) tube: TextEditingController(),
  };
  final _tuners = TextEditingController();
  final _referenceIds = ['', ''];
  bool _referenceTarget = false;
  bool _referenceBoth = false;
  int? _paidStage;
  int _revision = 0;
  bool _running = false;
  _Analysis? _analysis;
  String? _validationMessage;

  int get _stage => math.max(_paidStage ?? 0, _draft.sub.length);
  String get _mode => widget.library.resourceMode ?? balancedResourceMode;
  ResourceInventory? get _inventory => widget.library.resourceInventory;
  ResourceChoice? get _automatic =>
      estimateResourcePreference(_inventory?.experience, _inventory?.tuners);

  @override
  void initState() {
    super.initState();
    _character = initialCharacter(widget.catalog);
    _preset = _character.presets.first;
    _draft = EchoDraft.forCost(4, _character.attr);
    _syncInventory();
  }

  @override
  void didUpdateWidget(CalculatorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.library;
    final next = widget.library;
    final inventoryChanged =
        previous.resourceInventory?.experience !=
            next.resourceInventory?.experience ||
        previous.resourceInventory?.tuners != next.resourceInventory?.tuners;
    // 快速写入失败可能在同一帧内回退，前后库存相同，输入框仍需恢复。
    _syncInventory();
    var referencesChanged = false;
    if (!identical(previous.echoes, next.echoes)) {
      for (final (index, id) in _referenceIds.indexed) {
        if (id.isEmpty) continue;
        final reference = next.echoById(id);
        if (reference == null) _referenceIds[index] = '';
        if (previous.echoById(id) != reference) referencesChanged = true;
      }
    }
    if (previous.resourceMode != next.resourceMode ||
        (_mode == 'auto' && inventoryChanged) ||
        referencesChanged) {
      _invalidateAnalysis();
    }
  }

  void _syncInventory() {
    for (final entry in _tubeCounts.entries) {
      syncController(
        entry.value,
        _inventory?.tubes[entry.key]?.toString() ?? '',
      );
    }
    syncController(_tuners, _inventory?.tuners?.toString() ?? '');
  }

  @override
  void dispose() {
    _target.dispose();
    _replacement.dispose();
    for (final controller in _tubeCounts.values) {
      controller.dispose();
    }
    _tuners.dispose();
    super.dispose();
  }

  List<_Comparison?> _references() => [
    for (final id in _referenceIds)
      if (widget.library.echoById(id) case final echo?)
        _Comparison(echo, scoreSavedEcho(_preset, echo, _character.attr))
      else
        null,
  ];

  double? _threshold(List<_Comparison?> selected) {
    final scores = selected.whereType<_Comparison>().map((item) => item.score);
    if (scores.isEmpty) return null;
    return _referenceBoth ? scores.reduce(math.max) : scores.reduce(math.min);
  }

  void _update(VoidCallback update) {
    setState(() {
      update();
      _invalidateAnalysis();
    });
  }

  void _invalidateAnalysis() {
    _revision++;
    _analysis = null;
    _validationMessage = null;
  }

  EchoScore _scoreDraft() => scoreEcho(
    _preset,
    cost: _draft.cost,
    main: getMainStats(_draft.cost, _draft.primary),
    sub: _draft.sub,
    attr: _character.attr,
  );

  Future<void> _applyCalculation() async {
    if (_running) return;
    final revision = _revision;
    final references = _references();
    final threshold = _threshold(references);
    final target = _referenceTarget ? threshold : double.tryParse(_target.text);
    final replacement = _replacement.text.isEmpty
        ? 0.0
        : double.tryParse(_replacement.text);
    final draftScore = _scoreDraft();
    final opened = List<StatValue>.unmodifiable(_draft.sub);
    final tunerWeight = _mode == 'auto'
        ? _automatic?.tunerWeight
        : resourceChoices
              .firstWhere((choice) => choice.id == _mode)
              .tunerWeight;
    String? validationMessage;
    StopInput? stop;
    if (_referenceTarget && threshold == null) {
      validationMessage = '请选择参考声骸';
    } else if (tunerWeight == null) {
      final missing = [
        if (_inventory?.experience == null) '密音筒',
        if (_inventory?.tuners == null) '调谐器',
      ];
      validationMessage = '请填写${missing.join('和')}数量';
    } else if (target == null ||
        !target.isFinite ||
        target < 0 ||
        target > 50 ||
        replacement == null ||
        !replacement.isFinite ||
        replacement < 0) {
      validationMessage = '请检查目标分数与新胚子估价';
    } else {
      stop = StopInput(
        mainRaw: draftScore.mainRaw,
        maxScore: draftScore.maxScore,
        weights: _preset.effectiveSubProps,
        opened: opened,
        target: target,
        strictTarget: _referenceTarget,
        tunerWeight: tunerWeight.toDouble(),
        replacementCost: replacement,
        enhancedStage: _stage,
      );
    }
    final benchmarks = references
        .whereType<_Comparison>()
        .map((item) => item.score)
        .toList();
    setState(() {
      _analysis = null;
      _validationMessage = validationMessage;
      _running = stop != null || benchmarks.isNotEmpty;
    });
    if (!_running) return;
    final input = _AnalysisInput(
      stop,
      draftScore.mainRaw,
      draftScore.maxScore,
      _preset.effectiveSubProps,
      opened,
      benchmarks,
    );
    _Analysis? result;
    try {
      if (kIsWeb) {
        // Web compute shares the UI event loop. Paint the busy state first.
        await WidgetsBinding.instance.endOfFrame;
        await Future<void>.delayed(Duration.zero);
      }
      if (!mounted || revision != _revision) return;
      result = await compute(
        _calculate,
        input,
        debugLabel: 'echo-stop-analysis',
      );
    } catch (error) {
      result = _Analysis(
        stopError: stop == null ? null : error.toString(),
        comparisonError: benchmarks.isEmpty ? null : error.toString(),
      );
    } finally {
      if (mounted) {
        setState(() {
          _running = false;
          if (revision == _revision) _analysis = result;
        });
      }
    }
  }

  void _changeStock({required bool editingTube}) {
    final previous = _inventory;
    try {
      final tuners = _tuners.text.isEmpty ? null : int.parse(_tuners.text);
      if (tuners != null && tuners > maxInventoryQuantity) {
        _syncInventory();
        return;
      }
      final tubes = {
        for (final entry in _tubeCounts.entries)
          if (entry.value.text.isNotEmpty)
            entry.key: int.parse(entry.value.text),
      };
      // 旧档只保存了总经验，修改调谐器时不能将其清空或重复计入。
      final keepLegacy =
          !editingTube &&
          tubes.isEmpty &&
          previous != null &&
          previous.tubes.isEmpty;
      widget.onInventoryChanged(
        keepLegacy
            ? ResourceInventory(experience: previous.experience, tuners: tuners)
            : ResourceInventory.fromTubes(tubes: tubes, tuners: tuners),
      );
    } on FormatException {
      _syncInventory();
    }
  }

  Widget _numericField(
    String label,
    TextEditingController controller,
    ValueChanged<String> onChanged, {
    String? unit,
  }) => FieldLabel(
    label,
    TextField(
      controller: controller,
      style: const TextStyle(fontSize: 13, fontFeatures: tabularFigures),
      inputFormatters: [decimalInput],
      decoration: InputDecoration(
        constraints: const BoxConstraints.tightFor(height: 39),
        suffixText: unit,
      ),
      onChanged: onChanged,
    ),
  );

  Widget _stockField(
    String label,
    TextEditingController controller, {
    EchoTube? tube,
  }) => FieldLabel(
    label,
    TextField(
      key: ValueKey(tube == null ? 'stop-tuners' : 'stop-tube-${tube.name}'),
      controller: controller,
      enabled: widget.canEdit,
      style: const TextStyle(fontSize: 13, fontFeatures: tabularFigures),
      decoration: InputDecoration(
        constraints: const BoxConstraints(minHeight: 39),
        hintText: '—',
        suffixIconConstraints: const BoxConstraints(),
        suffixIcon: tube == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(right: 9),
                child: Center(
                  widthFactor: 1,
                  heightFactor: 1,
                  child: Text(
                    '×${amountText(tube.experience)}',
                    style: TextStyle(
                      fontFeatures: tabularFigures,
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: switch (tube) {
                        EchoTube.premium => context.colors.statTierSFg,
                        EchoTube.advanced => context.colors.statTierAFg,
                        EchoTube.medium => context.colors.elementColor('冷凝'),
                        EchoTube.basic => context.colors.positiveColor,
                      },
                    ),
                  ),
                ),
              ),
      ),
      keyboardType: TextInputType.number,
      textInputAction: tube == null
          ? TextInputAction.done
          : TextInputAction.next,
      inputFormatters: [
        TextInputFormatter.withFunction(
          (old, next) => RegExp(r'^[0-9]*$').hasMatch(next.text) ? next : old,
        ),
      ],
      onChanged: (_) => _changeStock(editingTube: tube != null),
    ),
  );

  Widget _inventoryFields() {
    final automatic = _automatic;
    final inventory = _inventory;
    final experience = inventory?.experience;
    final legacy =
        inventory != null && experience != null && inventory.tubes.isEmpty;
    final minWidth =
        108.0 * math.max(1.0, MediaQuery.textScalerOf(context).scale(13) / 13);
    Widget pair(Iterable<EchoTube> tubes) => GridFields([
      for (final tube in tubes)
        _stockField(tube.label, _tubeCounts[tube]!, tube: tube),
    ], minimumWidth: minWidth);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GridFields([
          pair(EchoTube.values.take(2)),
          pair(EchoTube.values.skip(2)),
        ], minimumWidth: minWidth * 2 + GridFields.gap),
        const SizedBox(height: 12),
        GridFields([
          FieldLabel(
            legacy ? '原有经验' : '声骸经验合计',
            _ValueBox(
              experience == null ? '—' : amountText(experience),
              highlighted: experience != null,
            ),
          ),
          _stockField('剩余调谐器', _tuners),
          FieldLabel(
            '自动判断',
            _ValueBox(automatic?.title ?? '—', highlighted: automatic != null),
          ),
        ], minimumWidth: minWidth),
      ],
    );
  }

  Widget _settings(List<_Comparison?> selected) {
    final colors = context.colors;
    final threshold = _threshold(selected);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CharacterFields(
                catalog: widget.catalog,
                character: _character,
                preset: _preset,
                characterKey: const ValueKey('stop-character'),
                onChanged: (character, preset) {
                  _update(() {
                    _character = character;
                    _preset = preset;
                  });
                },
              ),
              const Divider(),
              EchoFields(
                draft: _draft,
                attr: _character.attr,
                preset: _preset,
                onChanged: (draft) => _update(() => _draft = draft),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Panel(
          padding: const EdgeInsets.all(22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SectionHeading('目标与资源', icon: Icons.track_changes_outlined),
              GridFields([
                if (_referenceTarget)
                  FieldLabel(
                    '目标分数',
                    _ValueBox(
                      threshold == null
                          ? '—'
                          : '> ${threshold.toStringAsFixed(2)} 分',
                    ),
                  )
                else
                  _numericField(
                    '目标分数',
                    _target,
                    (_) => _update(() {}),
                    unit: '/ 50',
                  ),
                _numericField(
                  '同主词条胚子估价',
                  _replacement,
                  (_) => _update(() {}),
                  unit: '经验',
                ),
                FieldLabel(
                  '当前强化阶段',
                  CompactSelect(
                    value: _stage,
                    choices: {
                      for (var stage = _draft.sub.length; stage <= 5; stage++)
                        stage: '+${stage * 5}',
                    },
                    onChanged: (stage) => _update(
                      () => _paidStage = stage == _draft.sub.length
                          ? null
                          : stage,
                    ),
                  ),
                ),
              ]),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '资源倾向',
                    style: TextStyle(color: colors.muted, fontSize: 12.5),
                  ),
                  for (final mode in [
                    'auto',
                    ...resourceChoices.map((option) => option.id),
                  ])
                    ChoiceChip(
                      label: Text(resourceModeLabel(mode)),
                      selected: mode == _mode,
                      showCheckmark: false,
                      onSelected: !widget.canEdit
                          ? null
                          : (_) => widget.onModeChanged(mode),
                    ),
                  Text(
                    '1 调谐器 ≈ ${amountText(_mode == 'auto' ? tunerExperienceRate : resourceChoices.firstWhere((item) => item.id == _mode).tunerWeight)} 经验',
                    style: TextStyle(
                      color: colors.muted,
                      fontSize: 11,
                      fontFeatures: tabularFigures,
                    ),
                  ),
                ],
              ),
              if (_mode == 'auto') ...[
                const SizedBox(height: 14),
                _inventoryFields(),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _pickReference(int index) async {
    final otherId = _referenceIds[1 - index];
    final echoes = widget.library.echoes
        .where((echo) => echo.id != otherId)
        .toList();
    final id = await showDialog<String>(
      context: context,
      builder: (context) => PickerDialog(
        title: '选择参考声骸 ${index + 1}',
        content: SizedBox(
          width: 760,
          child: EchoInventoryView(
            echoes: echoes,
            encyclopedia: widget.encyclopedia,
            character: _character,
            preset: _preset,
            selectedId: _referenceIds[index],
            onSelect: (echo) => Navigator.pop(context, echo.id),
          ),
        ),
      ),
    );
    if (!mounted || id == null || id == _referenceIds[index]) return;
    _update(() => _referenceIds[index] = id);
  }

  Widget _referenceSlot(
    int index,
    _Comparison? reference,
    double? probability,
  ) {
    final colors = context.colors;
    final number = index + 1;
    final pickerKey = ValueKey('stop-reference-picker-$index');
    if (reference == null) {
      final canChoose = widget.library.echoes.any(
        (echo) => echo.id != _referenceIds[1 - index],
      );
      return OutlinedButton.icon(
        key: pickerKey,
        onPressed: canChoose ? () => _pickReference(index) : null,
        icon: const Icon(Icons.add_circle_outline_rounded, size: 15),
        label: Text('选择参考声骸 $number'),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                '参考声骸 $number',
                style: TextStyle(color: colors.muted, fontSize: 12),
              ),
            ),
            IconButton(
              key: pickerKey,
              tooltip: '更换参考声骸 $number',
              icon: const Icon(Icons.swap_horiz, size: 16),
              visualDensity: VisualDensity.compact,
              onPressed: () => _pickReference(index),
            ),
            IconButton(
              key: ValueKey('stop-reference-clear-$index'),
              tooltip: '清除参考声骸 $number',
              icon: const Icon(Icons.close, size: 16),
              visualDensity: VisualDensity.compact,
              onPressed: () => _update(() => _referenceIds[index] = ''),
            ),
          ],
        ),
        EchoSummaryCard(
          key: ValueKey('stop-reference-echo-$index'),
          echo: reference.echo,
          setNameOverride: widget.encyclopedia?.displaySetName(reference.echo),
          score: reference.rating,
          preset: _preset,
          attr: _character.attr,
          scoreLabel: '参考分',
          onEdit: widget.canEdit
              ? () =>
                    widget.onEditEcho(reference.echo, _character.attr, _preset)
              : null,
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('拉满后超过', style: TextStyle(color: colors.muted, fontSize: 11)),
            Text(
              probability == null ? '—' : _probability(probability),
              style: TextStyle(
                color: colors.accent,
                fontWeight: FontWeight.w700,
                fontFeatures: tabularFigures,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _comparisons(List<_Comparison?> selected) {
    final colors = context.colors;
    final probabilities = _analysis?.probabilities;
    final count = selected.whereType<_Comparison>().length;
    return Panel(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            '已有声骸对比',
            icon: Icons.compare_arrows_rounded,
            trailing: widget.library.echoes.isEmpty && !_referenceTarget
                ? null
                : InkWell(
                    borderRadius: BorderRadius.circular(6),
                    onTap: () =>
                        _update(() => _referenceTarget = !_referenceTarget),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _referenceTarget
                                ? Icons.check_box
                                : Icons.check_box_outline_blank,
                            size: 16,
                            color: _referenceTarget
                                ? colors.accent
                                : colors.muted,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '用参考声骸作目标',
                            style: TextStyle(
                              color: _referenceTarget
                                  ? colors.primaryText
                                  : colors.muted,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          ),
          if (widget.library.echoes.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 10),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.inventory_2_outlined,
                    color: colors.subtleText,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text('声骸库为空', style: TextStyle(color: colors.muted)),
                ],
              ),
            )
          else
            GridFields([
              for (var index = 0; index < 2; index++)
                _referenceSlot(
                  index,
                  selected[index],
                  selected[index] == null
                      ? null
                      : probabilities?[index == 1 && selected[0] != null
                            ? 1
                            : 0],
                ),
            ], minimumWidth: 154),
          if (count == 2) ...[
            const Divider(),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('拉满后同时超过两件'),
                Text(
                  probabilities == null
                      ? '—'
                      : _probability(probabilities.reduce(math.min)),
                  style: TextStyle(color: colors.accent),
                ),
              ],
            ),
            if (_referenceTarget)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: const Text('超过任意一件'),
                      selected: !_referenceBoth,
                      showCheckmark: false,
                      onSelected: (_) => _update(() => _referenceBoth = false),
                    ),
                    ChoiceChip(
                      label: const Text('同时超过两件'),
                      selected: _referenceBoth,
                      showCheckmark: false,
                      onSelected: (_) => _update(() => _referenceBoth = true),
                    ),
                  ],
                ),
              ),
          ],
          if (_analysis?.comparisonError case final error?) ...[
            const SizedBox(height: 6),
            Text(error, style: TextStyle(color: colors.warningText)),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = _scoreDraft();
    final references = _references();
    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ResultPanel(
          current: current,
          target: _referenceTarget
              ? _threshold(references)
              : double.tryParse(_target.text),
          result: _analysis?.stop,
          error: _analysis?.stopError ?? _validationMessage,
          running: _running,
          stage: _stage,
          opened: _draft.sub.length,
          inventory: _mode == 'auto' && _automatic != null ? _inventory : null,
          onApply: _running ? null : _applyCalculation,
          onSave: widget.canEdit
              ? () => widget.onSaveEcho(_draft, _character.attr, _preset)
              : null,
        ),
        const SizedBox(height: 16),
        _comparisons(references),
      ],
    );
    final settings = _settings(references);
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 720
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [settings, const SizedBox(height: 16), right],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 7, child: settings),
                const SizedBox(width: 18),
                Expanded(flex: 5, child: right),
              ],
            ),
    );
  }
}

class _ValueBox extends StatelessWidget {
  const _ValueBox(this.text, {this.highlighted = true});
  final String text;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    return Container(
      height: 39,
      alignment: Alignment.centerLeft,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(
        color: highlighted
            ? colors.accentSoftBg.withValues(alpha: 0.65)
            : colors.fieldColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: highlighted ? colors.accentBorder : colors.lineColor,
        ),
      ),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          text,
          style: TextStyle(
            color: highlighted ? colors.accent : colors.muted,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            fontFeatures: tabularFigures,
          ),
        ),
      ),
    );
  }
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, {required this.color});
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text(
        label,
        style: TextStyle(color: context.colors.muted, fontSize: 12.5),
      ),
      const SizedBox(height: 4),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          value,
          style: TextStyle(
            color: color,
            fontSize: 23,
            fontWeight: FontWeight.w700,
            fontFeatures: tabularFigures,
          ),
        ),
      ),
    ],
  );
}

class _ScoreDial extends StatelessWidget {
  const _ScoreDial({required this.current, required this.target});

  final EchoScore current;
  final double? target;

  @override
  Widget build(BuildContext context) {
    final goal = target;
    final colors = context.colors;
    final validGoal = goal != null && goal >= 0 && goal <= 50;
    return CustomPaint(
      painter: _ScoreScale(
        current.score / 50,
        validGoal ? goal / 50 : null,
        colors,
      ),
      child: SizedBox(
        height: 182,
        child: Center(
          child: Padding(
            padding: const EdgeInsets.only(top: 30),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Tooltip(
                    message: validGoal
                        ? '主词条按满级计算 · 菱形标记目标分 ${numericText(goal)}'
                        : '主词条按满级计算',
                    child: Text(
                      '当前评分',
                      style: TextStyle(color: colors.muted, fontSize: 13),
                    ),
                  ),
                  const SizedBox(height: 3),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        current.score.toStringAsFixed(2),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 43,
                          height: 1.1,
                          letterSpacing: -1.4,
                          fontFeatures: tabularFigures,
                        ),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '/ 50',
                        style: TextStyle(color: colors.muted, fontSize: 13),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  GradeChip(current.grade),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScoreScale extends CustomPainter {
  const _ScoreScale(this.progress, this.target, this.colors);

  final EchoPalette colors;

  final double progress;
  final double? target;

  @override
  void paint(Canvas canvas, Size size) {
    const start = math.pi * .78;
    const sweep = math.pi * 1.44;
    final center = Offset(size.width / 2, size.height * .6);
    final radius = math.min(size.width / 2 - 16, size.height * .5);
    final track = Rect.fromCircle(center: center, radius: radius);
    final halo = Rect.fromCircle(center: center, radius: radius * 1.12);
    final glow = colors.isDark
        ? colors.accent.withValues(alpha: .09)
        : colors.accentSoftBg;
    canvas.drawRect(
      halo,
      Paint()
        ..shader = RadialGradient(
          colors: [glow, glow.withValues(alpha: 0)],
          radius: .5,
        ).createShader(halo),
    );
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 6
      ..color = colors.lineStrong;
    canvas.drawArc(track, start, sweep, false, stroke);
    final fraction = progress.clamp(0.0, 1.0);
    if (fraction > 0) {
      // 渐变接缝放在仪表底部的缺口，避免圆形端点沾到末端颜色。
      stroke.shader = SweepGradient(
        startAngle: start - math.pi / 2,
        endAngle: start + sweep - math.pi / 2,
        transform: const GradientRotation(math.pi / 2),
        colors: colors.isDark
            ? [const Color(0xFFECA45D), colors.accent, const Color(0xFFFFEAC0)]
            : [const Color(0xFF379AED), colors.accent, const Color(0xFF443CDC)],
      ).createShader(track);
      canvas.drawArc(track, start, sweep * fraction, false, stroke);
      stroke.shader = null;
    }
    final sideWidth = center.dx - radius - 26;
    if (sideWidth > 32) {
      final wave = Paint()
        ..strokeWidth = 1.5
        ..strokeCap = StrokeCap.round;
      for (var x = 0.0; x < sideWidth; x += 5) {
        final t = x / sideWidth;
        final strength = math.pow(math.sin(t * math.pi), 2);
        final amplitude =
            1 + strength * (6 + 14 * math.sin(5 * math.pi * t).abs());
        wave.color = colors.accent.withValues(alpha: .08 + strength * .29);
        for (final dx in [x, size.width - x]) {
          canvas.drawLine(
            Offset(dx, center.dy - amplitude),
            Offset(dx, center.dy + amplitude),
            wave,
          );
        }
      }
    }
    // 每小格为一分，菱形指向当前手填或参考声骸的目标分。
    for (var index = 0; index <= 50; index++) {
      final position = index / 50;
      final angle = start + sweep * position;
      final major = index % 5 == 0;
      stroke
        ..strokeWidth = major ? 1.7 : 1
        ..color = position <= fraction
            ? colors.accent
            : (major ? colors.subtleText : colors.lineStrong);
      canvas.drawLine(
        center + Offset.fromDirection(angle, radius + 8),
        center + Offset.fromDirection(angle, radius + (major ? 15 : 11)),
        stroke,
      );
    }
    if (target case final goal?) {
      final angle = start + sweep * goal;
      canvas.save();
      canvas.translate(center.dx, center.dy);
      canvas.rotate(angle);
      canvas.translate(radius, 0);
      canvas.rotate(math.pi / 4);
      final marker = Rect.fromCenter(center: Offset.zero, width: 9, height: 9);
      canvas.drawRect(marker, Paint()..color = colors.primaryText);
      canvas.drawRect(
        marker,
        stroke
          ..color = colors.panelColor
          ..strokeWidth = 1.5,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(_ScoreScale oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.target != target ||
      oldDelegate.colors != colors;
}

class _ResultPanel extends StatelessWidget {
  const _ResultPanel({
    required this.current,
    required this.target,
    required this.result,
    required this.error,
    required this.running,
    required this.stage,
    required this.opened,
    required this.inventory,
    required this.onApply,
    required this.onSave,
  });

  final EchoScore current;
  final double? target;
  final StopResult? result;
  final String? error;
  final bool running;
  final int stage;
  final int opened;
  final ResourceInventory? inventory;
  final VoidCallback? onApply;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final outcome = result;
    final colors = context.colors;
    final stock = inventory;
    final missing = <String>[];
    if (outcome != null && outcome.action == 'continue' && stock != null) {
      final experience = outcome.nextExperience - stock.experience!;
      final tuners = outcome.nextTuners - stock.tuners!;
      if (experience > 0) missing.add('${amountText(experience)} 经验');
      if (tuners > 0) missing.add('${amountText(tuners)} 调谐器');
    }
    final action = missing.isNotEmpty
        ? '材料不足，暂缓'
        : switch (outcome?.action) {
            'continue' => '继续开',
            'stop' => '止损',
            'complete' => '已达标',
            _ => error ?? '',
          };
    final reason = missing.isNotEmpty
        ? '下一条还缺 ${missing.join('、')}。补足后继续开。'
        : _reasons[outcome?.reason];
    final caution =
        missing.isNotEmpty || outcome?.action == 'stop' || error != null;
    final statusIcon = caution
        ? Icons.warning_amber_rounded
        : Icons.check_circle_outline_rounded;
    final statusColor = caution ? colors.warningText : colors.positiveColor;
    final probColor = outcome == null
        ? colors.muted
        : outcome.probability >= 0.5
        ? colors.positiveColor
        : outcome.probability >= 0.2
        ? colors.accent
        : colors.warningText;
    final showNotice = outcome != null || error != null;
    return Panel(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            '止损结果',
            icon: Icons.speed_rounded,
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!showNotice && !running) ...[
                  Text(
                    '待应用计算',
                    style: TextStyle(color: colors.muted, fontSize: 12),
                  ),
                  const SizedBox(width: 12),
                ],
                GradeChip('+${stage * 5}'),
              ],
            ),
          ),
          _ScoreDial(current: current, target: target),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: _Metric(
                  '拉满达标率',
                  outcome == null ? '—' : _probability(outcome.probability),
                  color: probColor,
                ),
              ),
              const SizedBox(height: 38, child: VerticalDivider(width: 1)),
              Expanded(
                child: _Metric(
                  '最终最高分',
                  outcome?.bestPossibleScore.toStringAsFixed(2) ?? '—',
                  color: outcome == null ? colors.muted : colors.primaryText,
                ),
              ),
            ],
          ),
          if (showNotice) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: caution ? colors.warningBg : colors.positiveBg,
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                  color: caution ? colors.warningBorder : colors.positiveBorder,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(statusIcon, size: 17, color: statusColor),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          action,
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: statusColor,
                          ),
                        ),
                        if (reason != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            reason,
                            style: TextStyle(
                              color: colors.primaryText,
                              fontSize: 11.5,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (outcome != null) ...[
            const SizedBox(height: 10),
            if (opened < 5)
              _cost(
                colors,
                '下一条消耗',
                outcome.nextExperience,
                outcome.nextTuners,
              ),
            if (stage > 0)
              _cost(
                colors,
                '当前回收估算',
                outcome.recoverExperience,
                outcome.recoverTuners,
              ),
          ],
          const SizedBox(height: 18),
          GridFields([
            FilledButton.icon(
              key: const ValueKey('apply-stop-calculation'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(0, 50),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              onPressed: onApply,
              icon: running
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.calculate_outlined, size: 18),
              label: Text(running ? '计算中…' : '应用计算'),
            ),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 50),
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
              onPressed: onSave,
              icon: const Icon(Icons.bookmark_add_outlined, size: 17),
              label: const Text('加入声骸库'),
            ),
          ], minimumWidth: 111),
          const SizedBox(height: 4),
          ExpansionTile(
            dense: true,
            minTileHeight: 28,
            tilePadding: EdgeInsets.zero,
            title: Text(
              '模型假设',
              style: TextStyle(color: colors.muted, fontSize: 11.5),
            ),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '概率按当前胚子开完五条计算。词条类型无放回，各档位按库洛韩服公布的条件概率独立抽取。',
                  style: TextStyle(color: colors.muted, fontSize: 11.5),
                ),
              ),
              const SizedBox(height: 4),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  '满级目标使用 +25 主词条。回收按 75% 经验、30% 调谐器估算，换胚子沿用角色、COST 和主词条。',
                  style: TextStyle(color: colors.muted, fontSize: 11.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cost(EchoPalette colors, String label, num xp, num tuners) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(color: colors.muted, fontSize: 11.5)),
        Text(
          '${amountText(xp)} 经验 · ${amountText(tuners)} 调谐器',
          style: TextStyle(
            color: colors.primaryText,
            fontSize: 11.5,
            fontFeatures: tabularFigures,
          ),
        ),
      ],
    ),
  );
}
