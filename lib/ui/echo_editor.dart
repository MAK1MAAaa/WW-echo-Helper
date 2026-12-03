import 'package:material_ui/material_ui.dart';

import '../domain/echo_rolls.dart';
import '../domain/scoring.dart';
import 'components.dart';

const _elements = ['冷凝', '热熔', '导电', '气动', '衍射', '湮灭'];

class EchoDraft {
  const EchoDraft({
    required this.cost,
    required this.primary,
    this.mainText = '',
    this.secondaryText = '',
    this.sub = const [],
  });

  factory EchoDraft.forCost(int cost, String attr) => EchoDraft(
    cost: cost,
    primary: switch (cost) {
      4 => '暴击',
      3 => '${_elements.contains(attr) ? attr : _elements.first}伤害加成',
      _ => '攻击%',
    },
  );

  factory EchoDraft.fromEcho(Echo echo) => EchoDraft(
    cost: echo.cost,
    primary: echo.primary,
    mainText: numericText(echo.mainValue),
    secondaryText: numericText(echo.secondaryValue),
    sub: echo.sub,
  );

  final int cost;
  final String primary;
  final String mainText;
  final String secondaryText;
  final List<StatValue> sub;

  EchoDraft copyWith({
    String? primary,
    String? mainText,
    String? secondaryText,
    List<StatValue>? sub,
  }) => EchoDraft(
    cost: cost,
    primary: primary ?? this.primary,
    mainText: mainText ?? this.mainText,
    secondaryText: secondaryText ?? this.secondaryText,
    sub: sub ?? this.sub,
  );

  List<StatValue>? get enteredMain {
    final maximum = getMainStats(cost, primary);
    final first = mainText.isEmpty
        ? maximum[0].value
        : double.tryParse(mainText);
    final second = secondaryText.isEmpty
        ? maximum[1].value
        : double.tryParse(secondaryText);
    if (first == null ||
        second == null ||
        !first.isFinite ||
        !second.isFinite ||
        first < 0 ||
        first > maximum[0].value ||
        second < 0 ||
        second > maximum[1].value) {
      return null;
    }
    return [StatValue(primary, first), StatValue(maximum[1].stat, second)];
  }

  Echo toEcho(String id, String name) {
    final main = enteredMain;
    if (main == null) throw const FormatException('请输入有效的主词条数值');
    return Echo(
      id: id,
      name: name.trim(),
      cost: cost,
      primary: primary,
      mainValue: main[0].value,
      secondaryValue: main[1].value,
      sub: sub,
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
  });

  final EchoDraft draft;
  final String attr;
  final ValueChanged<EchoDraft> onChanged;
  final int maxCost;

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

  Widget _mainValue({
    required String label,
    required StatValue maximum,
    required String value,
    required Key inputKey,
    required ValueChanged<String> onChange,
  }) => FieldLabel(
    label,
    TextFormField(
      key: inputKey,
      initialValue: value,
      style: const TextStyle(fontSize: 12),
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      inputFormatters: [decimalInput],
      decoration: InputDecoration(
        hintText: '满级 ${numericText(maximum.value)}',
        suffixText: isFlatStat(maximum.stat) ? null : '%',
      ),
      onChanged: onChange,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final maximum = getMainStats(draft.cost, draft.primary);
    final used = draft.sub.map((value) => value.stat).toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          '主词条',
          trailing: Wrap(
            spacing: 4,
            children: [
              for (final cost in costs)
                ChoiceChip(
                  label: Text('${cost}C'),
                  selected: cost == draft.cost,
                  showCheckmark: false,
                  onSelected: cost > maxCost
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
            '第一主词条',
            CompactSelect(
              value: draft.primary,
              choices: _primaryChoices,
              onChanged: (stat) =>
                  onChanged(draft.copyWith(primary: stat, mainText: '')),
            ),
          ),
          _mainValue(
            label: '第一条当前数值',
            maximum: maximum[0],
            value: draft.mainText,
            inputKey: ValueKey('main-${draft.cost}-${draft.primary}'),
            onChange: (value) => onChanged(draft.copyWith(mainText: value)),
          ),
          _mainValue(
            label: '第二条 · ${statTitle(maximum[1].stat)}',
            maximum: maximum[1],
            value: draft.secondaryText,
            inputKey: ValueKey('secondary-${draft.cost}'),
            onChange: (value) =>
                onChanged(draft.copyWith(secondaryText: value)),
          ),
        ]),
        const SizedBox(height: 10),
        SectionHeading('已开副词条', trailing: Text('${draft.sub.length} / 5')),
        for (final (index, value) in draft.sub.indexed)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(
              children: [
                SizedBox(
                  width: 32,
                  child: Text(
                    '+${(index + 1) * 5}',
                    style: const TextStyle(color: accent),
                  ),
                ),
                Expanded(
                  child: CompactSelect(
                    value: value.stat,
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
                  width: 82,
                  child: CompactSelect(
                    value: value.value,
                    choices: {
                      for (final roll in substatRolls[value.stat]!)
                        roll.value: statText(StatValue(value.stat, roll.value)),
                    },
                    onChanged: (number) =>
                        _replaceSub(index, StatValue(value.stat, number)),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  tooltip: '移除第 ${index + 1} 条副词条',
                  icon: const Icon(Icons.close, size: 16),
                  constraints: const BoxConstraints.tightFor(
                    width: 30,
                    height: 32,
                  ),
                  padding: EdgeInsets.zero,
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onChanged(
                    draft.copyWith(sub: [...draft.sub]..removeAt(index)),
                  ),
                ),
              ],
            ),
          ),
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
  EchoDraft? initial,
  Echo? existing,
  int maxCost = 4,
  bool equip = false,
}) => showDialog<EchoEditResult>(
  context: context,
  builder: (_) => _EchoEditor(
    id: id,
    attr: attr,
    initial: initial,
    existing: existing,
    maxCost: maxCost,
    equip: equip,
  ),
);

class _EchoEditor extends StatefulWidget {
  const _EchoEditor({
    required this.id,
    required this.attr,
    required this.initial,
    required this.existing,
    required this.maxCost,
    required this.equip,
  });

  final String id;
  final String attr;
  final EchoDraft? initial;
  final Echo? existing;
  final int maxCost;
  final bool equip;

  @override
  State<_EchoEditor> createState() => _EchoEditorState();
}

class _EchoEditorState extends State<_EchoEditor> {
  late EchoDraft _draft;
  late final TextEditingController _name;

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
    title: Text(
      widget.existing != null
          ? '编辑声骸'
          : widget.equip
          ? '新建并装备声骸'
          : '新建声骸',
    ),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            FieldLabel(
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
            const Divider(),
            EchoFields(
              draft: _draft,
              attr: widget.attr,
              maxCost: widget.maxCost,
              onChanged: (draft) => setState(() => _draft = draft),
            ),
          ],
        ),
      ),
    ),
    actions: [
      if (widget.existing != null)
        TextButton(onPressed: _remove, child: const Text('删除声骸')),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('取消'),
      ),
      FilledButton(
        onPressed: _draft.enteredMain == null
            ? null
            : () => Navigator.pop(
                context,
                EchoEditResult.save(_draft.toEcho(widget.id, _name.text)),
              ),
        child: Text(widget.equip ? '保存并装备' : '保存声骸'),
      ),
    ],
  );
}
