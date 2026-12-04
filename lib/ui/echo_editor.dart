import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../data/echo_encyclopedia.dart';
import '../domain/echo_rolls.dart';
import '../domain/scoring.dart';
import 'components.dart';
import 'echo_catalog_picker.dart';

const _elements = ['冷凝', '热熔', '导电', '气动', '衍射', '湮灭'];
const _statMenuHeight = 648.0;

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

  Map<String, String> get _primaryChoices => {
    for (final stat in mainStats[draft.cost]!)
      if (stat == '属性伤害加成')
        for (final element in _elements) '${element}伤害加成': '${element}伤害加成'
      else
        stat: statTitle(stat),
    if (draft.primary == '属性伤害加成') draft.primary: draft.primary,
  };

  void _replaceSub(int index, StatValue value) {
    final updated = [...draft.sub];
    updated[index] = value;
    onChanged(draft.copyWith(sub: updated));
  }

  StatWeightTier _mainTier(String stat) {
    final rule = preset;
    return rule == null
        ? StatWeightTier.none
        : mainStatWeightTier(rule, draft.cost, stat, attr: attr);
  }

  StatWeightTier _subTier(String stat) {
    final rule = preset;
    return rule == null ? StatWeightTier.none : subStatWeightTier(rule, stat);
  }

  Widget _subRow(int index, StatValue value, Set<String> used) {
    final tiers = substatRolls[value.stat]!;
    final tier = _subTier(value.stat);
    final tierStyle = statTierStyle(tier);
    void select(double number) =>
        _replaceSub(index, StatValue(value.stat, number));

    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Listener(
        key: ValueKey('echo-sub-row-$index'),
        behavior: HitTestBehavior.opaque,
        onPointerSignal: (event) {
          if (event is! PointerScrollEvent || event.scrollDelta.dy == 0) return;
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
                color: tierStyle?.bg ?? fieldColor,
                border: Border.all(color: tierStyle?.border ?? lineColor),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '+${(index + 1) * 5}',
                style: TextStyle(
                  color: tierStyle?.fg ?? muted,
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
                value: value.stat,
                menuMaxHeight: _statMenuHeight,
                highlightTier: tier,
                itemTier: preset == null ? null : _subTier,
                choices: {
                  for (final stat in substatRolls.keys)
                    if (stat == value.stat || !used.contains(stat))
                      stat: statTitle(stat),
                },
                onChanged: (stat) => _replaceSub(
                  index,
                  StatValue(stat, substatRolls[stat]!.first.value),
                ),
              ),
            ),
            const SizedBox(width: 6),
            SizedBox(
              width: 84,
              child: CompactSelect(
                key: ValueKey('echo-sub-value-$index'),
                value: value.value,
                menuMaxHeight: _statMenuHeight,
                highlightTier: tier,
                choices: {
                  for (final tier in tiers)
                    tier.value: statText(StatValue(value.stat, tier.value)),
                },
                onChanged: select,
              ),
            ),
            const SizedBox(width: 4),
            IconButton(
              tooltip: '移除第 ${index + 1} 条副词条',
              icon: const Icon(Icons.close, size: 16),
              constraints: const BoxConstraints.tightFor(width: 30, height: 32),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              onPressed: () => onChanged(
                draft.copyWith(sub: [...draft.sub]..removeAt(index)),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final main = draft.enteredMain;
    final secondary = main[1];
    final used = draft.sub.map((value) => value.stat).toSet();
    final primaryTier = _mainTier(draft.primary);
    final secondaryTier = _mainTier(secondary.stat);
    final secondaryStyle = statTierStyle(secondaryTier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          '主词条',
          trailing: Wrap(
            spacing: 5,
            children: [
              for (final cost in costs)
                ChoiceChip(
                  label: Text('${cost}C'),
                  selected: cost == draft.cost,
                  showCheckmark: false,
                  onSelected:
                      cost > maxCost || (lockedCost && cost != draft.cost)
                      ? null
                      : (_) {
                          if (cost != draft.cost) {
                            onChanged(
                              EchoDraft.forCost(
                                cost,
                                attr,
                              ).copyWith(sub: draft.sub),
                            );
                          }
                        },
                ),
            ],
          ),
        ),
        GridFields([
          FieldLabel(
            '第一主词条 · ${statText(main.first)}',
            CompactSelect(
              key: const ValueKey('echo-main-stat'),
              value: draft.primary,
              menuMaxHeight: _statMenuHeight,
              highlightTier: primaryTier,
              itemTier: preset == null ? null : _mainTier,
              choices: _primaryChoices,
              onChanged: (stat) => onChanged(draft.copyWith(primary: stat)),
            ),
          ),
          FieldLabel(
            '固定主词条',
            Container(
              key: const ValueKey('echo-fixed-main-stat'),
              height: 35,
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: secondaryStyle != null
                    ? secondaryStyle.bg.withValues(alpha: 0.72)
                    : fieldColor,
                border: Border.all(color: secondaryStyle?.border ?? lineColor),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${statTitle(secondary.stat)} ${statText(secondary)}',
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: secondaryStyle?.fg ?? lightText,
                        fontSize: 12,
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
        const SizedBox(height: 12),
        SectionHeading(
          '已开副词条',
          trailing: Text(
            '${draft.sub.length} / 5',
            style: const TextStyle(
              color: muted,
              fontSize: 12,
              fontFeatures: tabularFigures,
            ),
          ),
        ),
        if (preset != null)
          const Padding(
            padding: EdgeInsets.only(bottom: 7),
            child: StatTierLegend(),
          ),
        for (final (index, value) in draft.sub.indexed)
          _subRow(index, value, used),
        if (draft.sub.length < 5)
          OutlinedButton.icon(
            onPressed: () {
              final stat = substatRolls.keys.firstWhere(
                (stat) => !used.contains(stat),
              );
              onChanged(
                draft.copyWith(
                  sub: [
                    ...draft.sub,
                    StatValue(stat, substatRolls[stat]!.first.value),
                  ],
                ),
              );
            },
            icon: const Icon(Icons.add, size: 15),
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
  });

  final String id;
  final String attr;
  final EchoEncyclopedia encyclopedia;
  final ScoringPreset? preset;
  final EchoDraft? initial;
  final Echo? existing;
  final int maxCost;

  @override
  State<_EchoEditor> createState() => _EchoEditorState();
}

class _EchoEditorState extends State<_EchoEditor> {
  late EchoDraft _draft;
  late final TextEditingController _name;
  String? _catalogId;
  String? _setId;
  String? _setName;

  EchoSpecies? get _species => widget.encyclopedia.echoesById[_catalogId];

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
  }

  void _setSonata(String? id) {
    _setId = id;
    _setName = widget.encyclopedia.sets[id]?.name;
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
      if (_draft.cost != species.cost) {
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

  @override
  void dispose() {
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
              backgroundColor: dangerText,
              foregroundColor: const Color(0xFF2A0C0B),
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
    insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
    titlePadding: const EdgeInsets.fromLTRB(24, 16, 24, 0),
    contentPadding: const EdgeInsets.fromLTRB(24, 12, 24, 8),
    title: Text(widget.existing != null ? '编辑声骸' : '新建声骸'),
    content: SizedBox(
      width: 640,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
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
                    onPressed: _chooseSpecies,
                    icon: const Icon(Icons.menu_book_outlined, size: 15),
                    label: const Text('从图鉴选择'),
                  ),
                  if (_catalogId != null)
                    IconButton(
                      tooltip: '取消关联图鉴条目',
                      onPressed: () => setState(() => _catalogId = null),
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
                  onChanged: (id) =>
                      setState(() => _setSonata(id.isEmpty ? null : id)),
                ),
              ),
            ], minimumWidth: 256),
            const Divider(),
            EchoFields(
              draft: _draft,
              attr: widget.attr,
              preset: widget.preset,
              maxCost: widget.maxCost,
              lockedCost: _catalogId != null,
              onChanged: (draft) => setState(() => _draft = draft),
            ),
          ],
        ),
      ),
    ),
    actions: [
      if (widget.existing != null)
        TextButton(
          style: TextButton.styleFrom(foregroundColor: dangerText),
          onPressed: _remove,
          child: const Text('删除声骸'),
        ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          EchoEditResult.save(
            _draft.toEcho(
              widget.id,
              _name.text,
              catalogId: _catalogId,
              setId: _setId,
              setName: _setName,
            ),
          ),
        ),
        child: const Text('保存声骸'),
      ),
    ],
  );
}
