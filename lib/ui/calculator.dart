import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/library.dart';
import '../domain/resource_preference.dart';
import '../domain/scoring.dart';
import '../domain/stop_model.dart';
import 'components.dart';
import 'echo_editor.dart';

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
  const _Comparison(this.echo, this.score);

  final Echo echo;
  final double score;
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
      probabilities = compareCompletion(
        mainRaw: input.mainRaw,
        maxScore: input.maxScore,
        weights: input.weights,
        opened: input.opened,
        benchmarkScores: input.benchmarks,
      );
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
  });

  final EchoCatalog catalog;
  final Library library;
  final bool canEdit;
  final ValueChanged<String> onModeChanged;
  final ValueChanged<ResourceInventory> onInventoryChanged;
  final void Function(EchoDraft, String) onSaveEcho;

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
  Timer? _debounce;
  int _revision = 0;
  bool _running = false;
  (int, _AnalysisInput)? _queued;
  _Analysis? _analysis;
  String _status = '计算中…';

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
    _scheduleAnalysis();
  }

  @override
  void didUpdateWidget(CalculatorPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previous = oldWidget.library;
    final next = widget.library;
    if (previous.resourceInventory != next.resourceInventory) _syncInventory();
    if (previous.resourceMode != next.resourceMode ||
        previous.resourceInventory != next.resourceInventory ||
        previous.echoes != next.echoes) {
      _scheduleAnalysis();
    }
  }

  void _syncInventory() {
    syncController(_experience, _inventory?.experience?.toString() ?? '');
    syncController(_tuners, _inventory?.tuners?.toString() ?? '');
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _queued = null;
    _target.dispose();
    _replacement.dispose();
    _experience.dispose();
    _tuners.dispose();
    super.dispose();
  }

  List<_Comparison?> _references() => [
    for (final id in _referenceIds)
      widget.library.echoes
          .where((echo) => echo.id == id)
          .map(
            (echo) => _Comparison(
              echo,
              scoreSavedEcho(_preset, echo, _character.attr).score,
            ),
          )
          .firstOrNull,
  ];

  double? _threshold(List<_Comparison?> selected) {
    final scores = selected.whereType<_Comparison>().map((item) => item.score);
    if (scores.isEmpty) return null;
    return _referenceBoth ? scores.reduce(math.max) : scores.reduce(math.min);
  }

  void _update(VoidCallback update) {
    setState(() {
      update();
      _scheduleAnalysis();
    });
  }

  void _scheduleAnalysis() {
    _debounce?.cancel();
    _queued = null;
    _analysis = null;
    final revision = ++_revision;
    final references = _references();
    final threshold = _threshold(references);
    final target = _referenceTarget ? threshold : double.tryParse(_target.text);
    final replacement = _replacement.text.isEmpty
        ? 0.0
        : double.tryParse(_replacement.text);
    final full = scoreEcho(
      _preset,
      cost: _draft.cost,
      main: getMainStats(_draft.cost, _draft.primary),
      attr: _character.attr,
    );
    final tunerWeight = _mode == 'auto'
        ? _automatic?.tunerWeight
        : resourceChoices
              .firstWhere((choice) => choice.id == _mode)
              .tunerWeight;
    StopInput? stop;
    if (_referenceTarget && threshold == null) {
      _status = '请选择参考声骸';
    } else if (tunerWeight == null) {
      _status = '请填写背包经验和调谐器数量';
    } else if (target == null ||
        !target.isFinite ||
        target < 0 ||
        target > 50 ||
        replacement == null ||
        !replacement.isFinite ||
        replacement < 0 ||
        _draft.enteredMain == null) {
      _status = '请检查目标与词条数值';
    } else {
      _status = '计算中…';
      stop = StopInput(
        mainRaw: full.mainRaw,
        maxScore: full.maxScore,
        weights: _preset.effectiveSubProps,
        opened: _draft.sub,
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
    if (stop == null && benchmarks.isEmpty) return;
    final input = _AnalysisInput(
      stop,
      full.mainRaw,
      full.maxScore,
      _preset.effectiveSubProps,
      _draft.sub,
      benchmarks,
    );
    _debounce = Timer(const Duration(milliseconds: 120), () {
      _queued = (revision, input);
      unawaited(_runQueued());
    });
  }

  Future<void> _runQueued() async {
    if (_running) return;
    _running = true;
    try {
      while (_queued != null) {
        final (revision, input) = _queued!;
        _queued = null;
        _Analysis result;
        try {
          result = await compute(_calculate, input);
        } catch (error) {
          result = _Analysis(
            stopError: error.toString(),
            comparisonError: error.toString(),
          );
        }
        if (mounted && revision == _revision)
          setState(() => _analysis = result);
      }
    } finally {
      _running = false;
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
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    FieldLabel(
                      '参考声骸 ${index + 1}',
                      CompactSelect(
                        value: selected[index]?.echo.id ?? '',
                        choices: {
                          '': '不选择',
                          for (final echo in widget.library.echoes)
                            if (echo.id != selected[1 - index]?.echo.id)
                              echo.id: '${echoTitle(echo)} · ${echo.cost}C',
                        },
                        onChanged: (id) =>
                            _update(() => _referenceIds[index] = id),
                      ),
                    ),
                    if (selected[index] case final reference?) ...[
                      const SizedBox(height: 5),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          _Metric('参考分', reference.score.toStringAsFixed(2)),
                          _Metric(
                            '拉满后超过',
                            probabilities == null
                                ? '—'
                                : _probability(
                                    probabilities[index == 1 &&
                                            selected[0] != null
                                        ? 1
                                        : 0],
                                  ),
                            alignEnd: true,
                          ),
                        ],
                      ),
                    ],
                  ],
                ),
            ]),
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
    final entered = _draft.enteredMain;
    final current = entered == null
        ? null
        : scoreEcho(
            _preset,
            cost: _draft.cost,
            main: entered,
            sub: _draft.sub,
            attr: _character.attr,
          );
    final references = _references();
    final right = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ResultPanel(
          current: current,
          result: _analysis?.stop,
          status: _analysis?.stopError ?? _status,
          stage: _stage,
          opened: _draft.sub.length,
          estimated:
              _stage < 5 &&
              (_draft.mainText.isEmpty || _draft.secondaryText.isEmpty),
          inventory: _mode == 'auto' && _automatic != null ? _inventory : null,
          onSave: current == null || !widget.canEdit
              ? null
              : () => widget.onSaveEcho(_draft, _character.attr),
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
  const _Metric(
    this.label,
    this.value, {
    this.large = false,
    this.alignEnd = false,
  });
  final String label;
  final String value;
  final bool large;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: alignEnd
        ? CrossAxisAlignment.end
        : CrossAxisAlignment.start,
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
    required this.stage,
    required this.opened,
    required this.estimated,
    required this.inventory,
    required this.onSave,
  });

  final EchoScore? current;
  final StopResult? result;
  final String status;
  final int stage;
  final int opened;
  final bool estimated;
  final ResourceInventory? inventory;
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
          SectionHeading('止损结果', trailing: GradeChip('+${stage * 5}')),
          Text(
            estimated ? '当前评分 · 未填主词条按满级' : '当前评分',
            style: const TextStyle(color: muted, fontSize: 12),
          ),
          Row(
            children: [
              Text(
                current?.score.toStringAsFixed(2) ?? '—',
                style: const TextStyle(
                  fontSize: 39,
                  fontWeight: FontWeight.w700,
                  height: 1.1,
                ),
              ),
              const SizedBox(width: 7),
              const Text('/ 50', style: TextStyle(color: muted)),
              const Spacer(),
              if (current case final rating?) GradeChip(rating.grade),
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
