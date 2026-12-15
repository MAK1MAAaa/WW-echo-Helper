import 'package:material_ui/material_ui.dart';

import '../data/echo_encyclopedia.dart';
import '../domain/echo_text.dart';
import '../domain/scoring.dart';
import 'components.dart';
import 'echo_preview.dart';

class EchoInventoryView extends StatefulWidget {
  const EchoInventoryView({
    super.key,
    required this.echoes,
    required this.character,
    required this.preset,
    this.encyclopedia,
    this.header,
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
  final EchoEncyclopedia? encyclopedia;
  final Widget? header;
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
  static const _minimumCardWidth = 205.0;
  final _search = TextEditingController();
  final _scroll = ScrollController();
  final _searchKeys = <Echo, (String, String?)>{};
  final _scores = <Echo, EchoScore>{};
  List<Echo>? _ranked;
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
        oldWidget.preset != widget.preset ||
        oldWidget.character.attr != widget.character.attr) {
      _scores.clear();
      _ranked = null;
    }
    if (oldWidget.echoes != widget.echoes ||
        oldWidget.encyclopedia != widget.encyclopedia ||
        oldWidget.setNames != widget.setNames) {
      _searchKeys.clear();
      _refreshChoices();
    }
    if (widget.duplicateWarnings.isEmpty) _hideDuplicates = false;
  }

  @override
  void dispose() {
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  String? _setName(Echo echo) =>
      widget.setNames?[echo.id] ??
      widget.encyclopedia?.displaySetName(echo) ??
      _setNamesById[echo.setId] ??
      echo.setName;

  String _setKey(Echo echo) {
    final name = _setName(echo);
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
        _setKey(echo): _setName(echo) ?? echo.setId ?? '未选套装',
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

  EchoScore _score(Echo echo) => _scores.putIfAbsent(
    echo,
    () => scoreSavedEcho(widget.preset, echo, widget.character.attr),
  );

  bool _matchesName(Echo echo, String query) {
    final (title, species) = _searchKeys.putIfAbsent(echo, () {
      final name = widget.encyclopedia?.speciesOf(echo)?.name;
      return (
        echoNameKey(echoTitle(echo)),
        name != null && name != echo.name ? echoNameKey(name) : null,
      );
    });
    return title.contains(query) || (species?.contains(query) ?? false);
  }

  List<Echo> _rankByScore(List<Echo> echoes) {
    final ranked = [
      for (final (index, echo) in echoes.indexed)
        (index: index, echo: echo, score: _score(echo).score),
    ];
    ranked.sort((left, right) {
      final order = right.score.compareTo(left.score);
      return order == 0 ? left.index.compareTo(right.index) : order;
    });
    return [for (final entry in ranked) entry.echo];
  }

  List<Echo> _matchingEchoes(String query, bool hasFilters) {
    if (!hasFilters) {
      if (!_descending) return widget.echoes;
      return _ranked ??= _rankByScore(widget.echoes);
    }
    // 已经排过全库时直接筛选，先筛后排序时只评分命中项。
    final ranked = _descending ? _ranked : null;
    final matches = [
      for (final echo in ranked ?? widget.echoes)
        if ((_set.isEmpty || _setKey(echo) == _set) &&
            (_cost == 0 || echo.cost == _cost) &&
            (_main.isEmpty || echo.primary == _main) &&
            (!_hideDuplicates ||
                !widget.duplicateWarnings.containsKey(echo.id)) &&
            (query.isEmpty || _matchesName(echo, query)))
          echo,
    ];
    return _descending && ranked == null ? _rankByScore(matches) : matches;
  }

  @override
  Widget build(BuildContext context) {
    final query = echoNameKey(_search.text);
    final hasFilters =
        query.isNotEmpty ||
        _set.isNotEmpty ||
        _cost != 0 ||
        _main.isNotEmpty ||
        _hideDuplicates;
    final matches = _matchingEchoes(query, hasFilters);
    final total = widget.echoes.length;
    final count = hasFilters ? '${matches.length} / $total' : '$total';

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = GridFields.columnsFor(width, _minimumCardWidth);
        // 搜索结果变少时保持弹窗高度，避免输入框随居中的弹窗上下跳动。
        final picker = widget.onSelect != null && total > 0;
        final list = CustomScrollView(
          controller: _scroll,
          primary: false,
          shrinkWrap: !picker,
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ?widget.header,
                  _filters(context, count, hasFilters),
                  if (total > 0 && matches.isEmpty)
                    const _InventoryEmpty('没有符合条件的声骸'),
                ],
              ),
            ),
            SliverList.builder(
              itemCount: (matches.length + columns - 1) ~/ columns,
              itemBuilder: (context, row) {
                final start = row * columns;
                return Padding(
                  padding: EdgeInsets.only(top: row == 0 ? 0 : GridFields.gap),
                  child: GridFields(
                    [
                      for (
                        var i = start;
                        i < start + columns && i < matches.length;
                        i++
                      )
                        _card(matches[i]),
                    ],
                    minimumWidth: _minimumCardWidth,
                    fillRow: false,
                    availableWidth: width,
                  ),
                );
              },
            ),
          ],
        );
        return Stack(
          alignment: Alignment.bottomCenter,
          children: [
            if (picker && total <= columns)
              SizedBox(height: widget.header == null ? 560 : 620, child: list)
            else
              list,
            Positioned(
              bottom: 8,
              child: ListenableBuilder(
                listenable: _scroll,
                builder: (context, child) {
                  if (!_scroll.hasClients ||
                      !_scroll.position.hasContentDimensions ||
                      _scroll.offset <
                          _scroll.position.viewportDimension * .75) {
                    return const SizedBox.shrink();
                  }
                  return child!;
                },
                child: Material(
                  elevation: 3,
                  color: context.colors.panelElevated,
                  shape: CircleBorder(
                    side: BorderSide(color: context.colors.lineStrong),
                  ),
                  child: IconButton(
                    tooltip: '返回顶部',
                    icon: const Icon(
                      Icons.vertical_align_top_rounded,
                      size: 20,
                    ),
                    color: context.colors.accent,
                    onPressed: () => _scroll.animateTo(
                      0,
                      duration: const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _card(Echo echo) {
    final onEdit = widget.onEdit;
    final onSelect = widget.onSelect;
    return EchoSummaryCard(
      key: ValueKey('warehouse-echo-${echo.id}'),
      selected: echo.id == widget.selectedId,
      echo: echo,
      score: _score(echo),
      preset: widget.preset,
      attr: widget.character.attr,
      setNameOverride: _setName(echo),
      warningBadge: widget.duplicateWarnings.containsKey(echo.id)
          ? '同种已装 · 不计套装'
          : null,
      warningTooltip: widget.duplicateWarnings[echo.id],
      onEdit: onEdit == null ? null : () => onEdit(echo),
      onSelect: onSelect == null ? null : () => onSelect(echo),
    );
  }

  Widget _filters(BuildContext context, String count, bool hasFilters) {
    final echoes = widget.echoes;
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
                  decoration: InputDecoration(
                    constraints: const BoxConstraints.tightFor(height: 39),
                    hintText: '搜索声骸名称',
                    prefixIcon: const Icon(Icons.search, size: 16),
                    prefixIconConstraints: const BoxConstraints(minWidth: 30),
                    suffixIconConstraints: const BoxConstraints(minWidth: 32),
                    suffixIcon: _search.text.isEmpty
                        ? null
                        : IconButton(
                            tooltip: '清除搜索',
                            onPressed: () => setState(_search.clear),
                            icon: const Icon(Icons.close, size: 16),
                          ),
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
