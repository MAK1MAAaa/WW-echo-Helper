import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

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
    required this.canEdit,
    required this.onModeChanged,
    required this.onInventoryChanged,
    required this.onSaveEcho,
    required this.onEditEcho,
  });

  final EchoCatalog catalog;
  final Library library;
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
  final _experience = TextEditingController();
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
    if (inventoryChanged) _syncInventory();
    if (previous.resourceMode != next.resourceMode ||
        (_mode == 'auto' && inventoryChanged) ||
        _referenceIds.any(
          (id) =>
              id.isNotEmpty && _findEcho(previous, id) != _findEcho(next, id),
        )) {
      _invalidateAnalysis();
    }
  }

  void _syncInventory() {
    syncController(_experience, _inventory?.experience?.toString() ?? '');
    syncController(_tuners, _inventory?.tuners?.toString() ?? '');
  }

  @override
  void dispose() {
    _target.dispose();
    _replacement.dispose();
    _experience.dispose();
    _tuners.dispose();
    super.dispose();
  }

  Echo? _findEcho(Library library, String id) =>
      library.echoes.where((echo) => echo.id == id).firstOrNull;

  List<_Comparison?> _references() => [
    for (final id in _referenceIds)
      if (_findEcho(widget.library, id) case final echo?)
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
      validationMessage = '请填写背包经验和调谐器数量';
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

  void _changeStock(String text, {required bool experience}) {
    final value = int.tryParse(text);
    if (text.isNotEmpty && (value == null || value > maxInventoryQuantity)) {
      _syncInventory();
      return;
    }
    widget.onInventoryChanged(
      ResourceInventory(
        experience: experience ? value : _inventory?.experience,
        tuners: experience ? _inventory?.tuners : value,
      ),
    );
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
      style: const TextStyle(fontSize: 12),
      inputFormatters: [decimalInput],
      decoration: InputDecoration(suffixText: unit),
      onChanged: onChanged,
    ),
  );

  Widget _stockField(
    String label,
    TextEditingController controller, {
    required bool experience,
  }) => FieldLabel(
    label,
    TextField(
      controller: controller,
      enabled: widget.canEdit,
      style: const TextStyle(fontSize: 12),
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      onChanged: (text) => _changeStock(text, experience: experience),
    ),
  );

  Widget _settings(List<_Comparison?> selected) {
    final threshold = _threshold(selected);
    final automatic = _automatic;
    return Panel(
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
          const Divider(),
          const SectionHeading('目标与资源'),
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
              '同主词条新胚子估价',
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
                  () => _paidStage = stage == _draft.sub.length ? null : stage,
                ),
              ),
            ),
          ]),
          const SizedBox(height: 8),
          Wrap(
            spacing: 5,
            runSpacing: 3,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Text('资源紧缺', style: TextStyle(color: muted, fontSize: 12)),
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
                style: const TextStyle(color: muted, fontSize: 11),
              ),
            ],
          ),
          if (_mode == 'auto') ...[
            const SizedBox(height: 7),
            GridFields([
              _stockField('剩余声骸经验', _experience, experience: true),
              _stockField('剩余调谐器', _tuners, experience: false),
              FieldLabel('自动判断', _ValueBox(automatic?.title ?? '—')),
            ]),
          ],
        ],
      ),
    );
  }

  Future<void> _pickReference(int index) async {
    final otherId = _referenceIds[1 - index];
    final echoes = widget.library.echoes
        .where((echo) => echo.id != otherId)
        .toList();
    final id = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('选择参考声骸 ${index + 1}'),
        content: SizedBox(
          width: 760,
          child: SingleChildScrollView(
            child: EchoInventoryView(
              echoes: echoes,
              character: _character,
              preset: _preset,
              selectedId: _referenceIds[index],
              onSelect: (echo) => Navigator.pop(context, echo.id),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
        ],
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
    final number = index + 1;
    final pickerKey = ValueKey('stop-reference-picker-$index');
    if (reference == null) {
      final canChoose = widget.library.echoes.any(
        (echo) => echo.id != _referenceIds[1 - index],
      );
      return OutlinedButton(
        key: pickerKey,
        onPressed: canChoose ? () => _pickReference(index) : null,
        child: Text('选择参考声骸 $number'),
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
                style: const TextStyle(color: muted, fontSize: 12),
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
          score: reference.rating,
          preset: _preset,
          attr: _character.attr,
          scoreLabel: '参考分',
          onEdit: widget.canEdit
              ? () =>
                    widget.onEditEcho(reference.echo, _character.attr, _preset)
              : null,
        ),
        const SizedBox(height: 5),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text('拉满后超过', style: TextStyle(color: muted, fontSize: 11)),
            Text(
              probability == null ? '—' : _probability(probability),
              style: const TextStyle(
                color: accent,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _comparisons(List<_Comparison?> selected) {
    final probabilities = _analysis?.probabilities;
    final count = selected.whereType<_Comparison>().length;
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            '已有声骸对比',
            trailing: InkWell(
              onTap: widget.library.echoes.isEmpty && !_referenceTarget
                  ? null
                  : () => _update(() => _referenceTarget = !_referenceTarget),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _referenceTarget
                        ? Icons.check_box
                        : Icons.check_box_outline_blank,
                    size: 16,
                    color: accent,
                  ),
                  const SizedBox(width: 4),
                  const Text('用参考声骸作目标', style: TextStyle(fontSize: 11)),
                ],
              ),
            ),
          ),
          if (widget.library.echoes.isEmpty)
            const Text('声骸库为空', style: TextStyle(color: muted))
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
                  style: const TextStyle(color: accent),
                ),
              ],
            ),
            if (_referenceTarget)
              Wrap(
                spacing: 5,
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
          ],
          if (_analysis?.comparisonError case final error?)
            Text(error, style: const TextStyle(color: warningText)),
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
          result: _analysis?.stop,
          status:
              _analysis?.stopError ??
              _validationMessage ??
              (_running ? '计算中…' : '待应用计算'),
          running: _running,
          stage: _stage,
          opened: _draft.sub.length,
          inventory: _mode == 'auto' && _automatic != null ? _inventory : null,
          onApply: _running ? null : _applyCalculation,
          onSave: widget.canEdit
              ? () => widget.onSaveEcho(_draft, _character.attr, _preset)
              : null,
        ),
        const SizedBox(height: 9),
        _comparisons(references),
      ],
    );
    final settings = _settings(references);
    return LayoutBuilder(
      builder: (context, constraints) => constraints.maxWidth < 720
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [settings, const SizedBox(height: 10), right],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 6, child: settings),
                const SizedBox(width: 13),
                Expanded(flex: 4, child: right),
              ],
            ),
    );
  }
}

class _ValueBox extends StatelessWidget {
  const _ValueBox(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    height: 34,
    alignment: Alignment.centerLeft,
    padding: const EdgeInsets.symmetric(horizontal: 10),
    decoration: BoxDecoration(
      color: const Color(0xff203832),
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: lineColor),
    ),
    child: Text(text, style: const TextStyle(color: accent, fontSize: 12)),
  );
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value, {this.large = false});
  final String label;
  final String value;
  final bool large;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(color: muted, fontSize: 11)),
      Text(
        value,
        style: TextStyle(
          color: accent,
          fontSize: large ? 23 : 14,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

class _ResultPanel extends StatelessWidget {
  const _ResultPanel({
    required this.current,
    required this.result,
    required this.status,
    required this.running,
    required this.stage,
    required this.opened,
    required this.inventory,
    required this.onApply,
    required this.onSave,
  });

  final EchoScore current;
  final StopResult? result;
  final String status;
  final bool running;
  final int stage;
  final int opened;
  final ResourceInventory? inventory;
  final VoidCallback? onApply;
  final VoidCallback? onSave;

  @override
  Widget build(BuildContext context) {
    final outcome = result;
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
            _ => status,
          };
    final reason = missing.isNotEmpty
        ? '下一条还缺 ${missing.join('、')}。补足后继续开。'
        : _reasons[outcome?.reason];
    final caution = missing.isNotEmpty || outcome?.action == 'stop';
    return Panel(
      tint: const Color(0xff1b2a28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            '止损结果',
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                GradeChip('+${stage * 5}'),
                const SizedBox(width: 6),
                FilledButton(
                  key: const ValueKey('apply-stop-calculation'),
                  onPressed: onApply,
                  child: Text(running ? '计算中…' : '应用计算'),
                ),
              ],
            ),
          ),
          const Text(
            '当前评分 · 主词条按满级',
            style: TextStyle(color: muted, fontSize: 12),
          ),
          Row(
            children: [
              Text(
                current.score.toStringAsFixed(2),
                style: const TextStyle(
                  fontSize: 39,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                ),
              ),
              const SizedBox(width: 7),
              const Text('/ 50', style: TextStyle(color: muted)),
              const Spacer(),
              GradeChip(current.grade),
            ],
          ),
          const Divider(),
          Row(
            children: [
              Expanded(
                child: _Metric(
                  '拉满达标率',
                  outcome == null ? '—' : _probability(outcome.probability),
                  large: true,
                ),
              ),
              Expanded(
                child: _Metric(
                  '最终最高分',
                  outcome?.bestPossibleScore.toStringAsFixed(2) ?? '—',
                  large: true,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: outcome?.probability ?? 0,
            minHeight: 3,
            borderRadius: BorderRadius.circular(3),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: caution
                  ? const Color(0xff382e23)
                  : const Color(0xff203832),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: lineColor),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  action,
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: caution ? warningText : accent,
                  ),
                ),
                if (reason != null)
                  Text(reason, style: const TextStyle(fontSize: 11)),
              ],
            ),
          ),
          if (outcome != null) ...[
            const SizedBox(height: 6),
            if (opened < 5)
              _cost('下一条消耗', outcome.nextExperience, outcome.nextTuners),
            if (stage > 0)
              _cost('当前回收估算', outcome.recoverExperience, outcome.recoverTuners),
          ],
          const SizedBox(height: 6),
          OutlinedButton(onPressed: onSave, child: const Text('加入声骸库')),
          ExpansionTile(
            dense: true,
            minTileHeight: 28,
            tilePadding: EdgeInsets.zero,
            title: const Text('模型假设', style: TextStyle(fontSize: 11)),
            children: const [
              Text('概率按当前胚子开完五条计算。词条类型无放回，各档位按库洛韩服公布的条件概率独立抽取。'),
              SizedBox(height: 4),
              Text('满级目标使用 +25 主词条。回收按 75% 经验、30% 调谐器估算，换胚子沿用角色、COST 和主词条。'),
            ],
          ),
        ],
      ),
    );
  }

  Widget _cost(String label, num xp, num tuners) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: muted, fontSize: 11)),
        Text(
          '${amountText(xp)} 经验 · ${amountText(tuners)} 调谐器',
          style: const TextStyle(fontSize: 11),
        ),
      ],
    ),
  );
}
