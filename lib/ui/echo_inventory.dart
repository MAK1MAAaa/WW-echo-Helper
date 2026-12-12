import 'package:material_ui/material_ui.dart';

import '../domain/scoring.dart';
import 'components.dart';
import 'echo_preview.dart';

class EchoInventoryView extends StatefulWidget {
  const EchoInventoryView({
    super.key,
    required this.echoes,
    required this.character,
    required this.preset,
    this.setNames,
    this.initialDescending = false,
    this.heading,
    this.onEdit,
    this.onSelect,
    this.duplicateWarnings = const {},
    this.selectedId,
    this.trailing,
  });

  final List<Echo> echoes;
  final Character character;
  final ScoringPreset preset;
  final Map<String, String?>? setNames;
  final bool initialDescending;
  final String? heading;
  final ValueChanged<Echo>? onEdit;
  final ValueChanged<Echo>? onSelect;
  final Map<String, String> duplicateWarnings;
  final String? selectedId;
  final Widget? trailing;

  @override
  State<EchoInventoryView> createState() => _EchoInventoryViewState();
}

class _EchoInventoryViewState extends State<EchoInventoryView> {
  final _search = TextEditingController();
  String _set = '';
  int _cost = 0;
  String _main = '';
  bool _hideDuplicates = false;
  late bool _descending;
  late Map<String, String> _setNamesById;
  late Map<String, String> _setChoices;
  late Map<int, String> _costChoices;
  late Map<String, String> _mainChoices;

  @override
  void initState() {
    super.initState();
    _descending = widget.initialDescending;
    _refreshChoices();
  }

  @override
  void didUpdateWidget(EchoInventoryView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.echoes != widget.echoes ||
        oldWidget.setNames != widget.setNames) {
      _refreshChoices();
    }
    if (widget.duplicateWarnings.isEmpty) _hideDuplicates = false;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _setKey(Echo echo) {
    final name =
        widget.setNames?[echo.id] ?? _setNamesById[echo.setId] ?? echo.setName;
    if (name != null) return 'name:$name';
    if (echo.setId case final id?) return 'id:$id';
    return 'unset';
  }

  void _refreshChoices() {
    final echoes = widget.echoes;
    _setNamesById = {
      for (final echo in echoes)
        if (echo.setId != null && echo.setName != null)
          echo.setId!: echo.setName!,
    };
    _setChoices = {
      '': '全部套装',
      for (final echo in echoes)
        _setKey(echo):
            widget.setNames?[echo.id] ??
            _setNamesById[echo.setId] ??
            echo.setName ??
            echo.setId ??
            '未选套装',
    };
    final knownCosts = echoes.map((echo) => echo.cost).toSet();
    _costChoices = {
      0: '全部 COST',
      for (final cost in costs)
        if (knownCosts.contains(cost)) cost: '${cost}C',
    };
    _mainChoices = {
      '': '全部主词条',
      for (final echo in echoes) echo.primary: statTitle(echo.primary),
    };
    if (!_setChoices.containsKey(_set)) _set = '';
    if (!_costChoices.containsKey(_cost)) _cost = 0;
    if (!_mainChoices.containsKey(_main)) _main = '';
  }

  void _clearFilters() => setState(() {
    _search.clear();
    _set = '';
    _cost = 0;
    _main = '';
    _hideDuplicates = false;
  });

  @override
  Widget build(BuildContext context) {
    final echoes = widget.echoes;
    final query = _search.text.trim().toLowerCase();
    final hasFilters =
        query.isNotEmpty ||
        _set.isNotEmpty ||
        _cost != 0 ||
        _main.isNotEmpty ||
        _hideDuplicates;
    final rows = [
      for (final (index, echo) in echoes.indexed)
        if ((_set.isEmpty || _setKey(echo) == _set) &&
            (_cost == 0 || echo.cost == _cost) &&
            (_main.isEmpty || echo.primary == _main) &&
            (!_hideDuplicates ||
                !widget.duplicateWarnings.containsKey(echo.id)) &&
            echoTitle(echo).toLowerCase().contains(query))
          (
            index: index,
            echo: echo,
            score: scoreSavedEcho(widget.preset, echo, widget.character.attr),
          ),
    ];
    if (_descending) {
      rows.sort((left, right) {
        final order = right.score.score.compareTo(left.score.score);
        return order == 0 ? left.index.compareTo(right.index) : order;
      });
    }
    final count = hasFilters
        ? '${rows.length} / ${echoes.length}'
        : '${echoes.length}';
    final onEdit = widget.onEdit;
    final onSelect = widget.onSelect;

    if (echoes.isEmpty && widget.trailing != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 74),
        child: Column(
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: context.colors.accentSoftBg,
                border: Border.all(color: context.colors.accentBorder),
              ),
              child: Icon(
                Icons.inventory_2_outlined,
                color: context.colors.accent,
                size: 32,
              ),
            ),
            const SizedBox(height: 17),
            const Text(
              '声骸仓库为空',
              style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 19),
            widget.trailing!,
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeading(
          '${widget.heading ?? '已存声骸'} · $count',
          icon: Icons.inventory_2_outlined,
          trailing: widget.trailing,
        ),
        if (echoes.isEmpty)
          const _InventoryEmpty('声骸仓库为空')
        else ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: context.colors.panelInset,
              borderRadius: BorderRadius.circular(10),
            ),
            child: GridFields([
              FieldLabel(
                '名称',
                TextField(
                  key: const ValueKey('warehouse-search'),
                  controller: _search,
                  onChanged: (_) => setState(() {}),
                  style: const TextStyle(fontSize: 13),
                  decoration: const InputDecoration(
                    constraints: BoxConstraints.tightFor(height: 39),
                    hintText: '搜索声骸名称',
                    prefixIcon: Icon(Icons.search, size: 16),
                    prefixIconConstraints: BoxConstraints(minWidth: 30),
                  ),
                ),
              ),
              FieldLabel(
                '合鸣套装',
                CompactSelect<String>(
                  key: const ValueKey('warehouse-set'),
                  value: _set,
                  choices: _setChoices,
                  onChanged: (value) => setState(() => _set = value),
                ),
              ),
              FieldLabel(
                'COST',
                CompactSelect<int>(
                  key: const ValueKey('warehouse-cost'),
                  value: _cost,
                  choices: _costChoices,
                  onChanged: (value) => setState(() => _cost = value),
                ),
              ),
              FieldLabel(
                '主词条',
                CompactSelect<String>(
                  key: const ValueKey('warehouse-main'),
                  value: _main,
                  choices: _mainChoices,
                  onChanged: (value) => setState(() => _main = value),
                ),
              ),
              FieldLabel(
                '排序',
                CompactSelect<bool>(
                  key: const ValueKey('warehouse-sort'),
                  value: _descending,
                  choices: const {false: '入库顺序', true: '评分从高到低'},
                  onChanged: (value) => setState(() => _descending = value),
                ),
              ),
            ], minimumWidth: 125),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 12,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      '评分 · ${widget.character.name} · ${widget.preset.name}',
                      style: TextStyle(
                        color: context.colors.muted,
                        fontSize: 12,
                      ),
                    ),
                    const StatTierLegend(),
                    if (widget.duplicateWarnings.isNotEmpty)
                      FilterChip(
                        key: const ValueKey('warehouse-hide-duplicates'),
                        label: const Text('隐藏同种重复'),
                        selected: _hideDuplicates,
                        onSelected: (value) =>
                            setState(() => _hideDuplicates = value),
                      ),
                  ],
                ),
              ),
              if (hasFilters)
                TextButton(onPressed: _clearFilters, child: const Text('清除筛选')),
            ],
          ),
          const SizedBox(height: 14),
          if (rows.isEmpty)
            const _InventoryEmpty('没有符合条件的声骸')
          else
            GridFields(
              [
                for (final row in rows)
                  EchoSummaryCard(
                    key: ValueKey('warehouse-echo-${row.echo.id}'),
                    selected: row.echo.id == widget.selectedId,
                    echo: row.echo,
                    score: row.score,
                    preset: widget.preset,
                    attr: widget.character.attr,
                    setNameOverride: widget.setNames?[row.echo.id],
                    warningBadge:
                        widget.duplicateWarnings.containsKey(row.echo.id)
                        ? '同种已装 · 不计套装'
                        : null,
                    warningTooltip: widget.duplicateWarnings[row.echo.id],
                    onEdit: onEdit == null ? null : () => onEdit(row.echo),
                    onSelect: onSelect == null
                        ? null
                        : () => onSelect(row.echo),
                  ),
              ],
              minimumWidth: 205,
              fillRow: false,
            ),
        ],
      ],
    );
  }
}

class _InventoryEmpty extends StatelessWidget {
  const _InventoryEmpty(this.message);

  final String message;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 28),
    child: Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.inventory_2_outlined,
            color: context.colors.subtleText,
            size: 26,
          ),
          const SizedBox(height: 6),
          Text(message, style: TextStyle(color: context.colors.muted)),
        ],
      ),
    ),
  );
}
