import 'package:material_ui/material_ui.dart';

import '../domain/character_stats.dart';
import '../domain/loadout_effects.dart';
import '../domain/scoring.dart';
import 'components.dart';
import 'loadout_effects.dart';

const _summaryStats = ['生命', '攻击', '防御', '共鸣效率', '暴击', '暴击伤害'];
const _damageStats = ['治疗效果加成', '普攻伤害加成', '重击伤害加成', '共鸣技能伤害加成', '共鸣解放伤害加成'];
const _flatExtraStats = {'共鸣能量', '协奏能量', '谐度破坏增幅'};
const _detailOrder = [
  '生命',
  '生命%',
  '攻击',
  '攻击%',
  '防御',
  '防御%',
  '暴击',
  '暴击伤害',
  '共鸣效率',
];

class CharacterPanelView extends StatefulWidget {
  const CharacterPanelView({
    super.key,
    required this.character,
    required this.preset,
    required this.panel,
    required this.effects,
  });

  final Character character;
  final ScoringPreset preset;
  final CharacterPanel? panel;
  final List<LoadoutEffectOwner> effects;

  @override
  State<CharacterPanelView> createState() => _CharacterPanelViewState();
}

class _CharacterPanelViewState extends State<CharacterPanelView> {
  Set<EffectTrigger> _selected = {};
  int _resonanceLevel = 0;

  Set<EffectTrigger> _availableTriggers(int resonanceLevel) => {
    for (final owner in loadoutEffectsAtResonanceLevel(
      widget.effects,
      resonanceLevel,
    ))
      ...owner.triggersAtResonanceLevel(resonanceLevel),
  };

  @override
  void didUpdateWidget(CharacterPanelView oldWidget) {
    super.didUpdateWidget(oldWidget);
    _selected.retainAll(_availableTriggers(_resonanceLevel));
  }

  Future<void> _openEffects() async {
    final preview = await showLoadoutEffects(
      context,
      characterName: widget.character.name,
      owners: widget.effects,
      selected: _selected,
      resonanceLevel: _resonanceLevel,
    );
    if (!mounted || preview == null) return;
    setState(() {
      _resonanceLevel = preview.resonanceLevel;
      _selected = preview.selected.intersection(
        _availableTriggers(_resonanceLevel),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final character = widget.character;
    final stats = widget.panel;
    final preview = stats == null
        ? null
        : calculateCharacterBonuses(
            stats,
            character.attr,
            widget.effects,
            _selected,
            resonanceLevel: _resonanceLevel,
          );
    final displayStats = {
      ..._summaryStats,
      if (character.attr.isNotEmpty) '${character.attr}伤害加成',
      ..._damageStats,
      if (preview != null)
        for (final stat in preview.byStat.keys)
          if (!stat.endsWith('%')) stat,
    };
    final statTiers = {
      for (final stat in displayStats)
        stat: characterStatWeightTier(
          widget.preset,
          stat,
          attr: character.attr,
        ),
    };
    final sources = {
      if (preview != null)
        for (final amounts in preview.byStat.values) ...amounts.keys,
    };
    return Panel(
      key: const ValueKey('character-panel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: stats != null
            ? MainAxisAlignment.spaceBetween
            : MainAxisAlignment.start,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        elementIcon(character.attr),
                        color: colors.elementColor(character.attr),
                        size: 17,
                      ),
                      const SizedBox(width: 7),
                      Flexible(
                        child: Text(
                          '${character.name} · ${character.attr}',
                          style: TextStyle(
                            color: colors.primaryText,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      OutlinedButton(
                        key: const ValueKey('loadout-effects'),
                        onPressed: _openEffects,
                        child: const Text('技能、套装、共鸣链'),
                      ),
                      if (stats != null)
                        OutlinedButton(
                          key: const ValueKey('character-panel-details'),
                          onPressed: () =>
                              _showDetails(context, stats, preview!),
                          child: const Text('属性明细'),
                        ),
                    ],
                  ),
                ],
              ),
              if (stats != null) ...[
                const SizedBox(height: 10),
                const StatTierLegend(),
                const SizedBox(height: 12),
              ] else
                const SizedBox(height: 10),
            ],
          ),
          if (stats == null)
            Text('暂无该角色的属性数据', style: TextStyle(color: colors.muted))
          else
            for (final (index, stat) in displayStats.indexed)
              () {
                final tier = statTiers[stat] ?? StatWeightTier.none;
                final tierStyle = colors.statTierStyle(tier);
                return Container(
                  decoration: BoxDecoration(
                    color: index.isEven ? colors.panelInset : null,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 146),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                _statLabel(stat),
                                key: ValueKey('character-panel-label-$stat'),
                                style: tierStyle != null
                                    ? TextStyle(
                                        color: tierStyle.fg,
                                        fontSize: 12,
                                        fontWeight: tier == StatWeightTier.s
                                            ? FontWeight.w700
                                            : FontWeight.w600,
                                      )
                                    : TextStyle(
                                        color: colors.muted,
                                        fontSize: 12,
                                      ),
                              ),
                            ),
                            if (tier != StatWeightTier.none) ...[
                              const SizedBox(width: 5),
                              StatTierBadge(tier),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _StatPreview(
                          stat: stat,
                          original: stats.total[stat] ?? 0,
                          preview: preview!,
                          color: tierStyle?.fg ?? colors.primaryText,
                        ),
                      ),
                    ],
                  ),
                );
              }(),
          if (sources.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 10,
                runSpacing: 3,
                children: [
                  for (final source in EffectSource.values)
                    if (sources.contains(source))
                      Text(
                        source.label,
                        style: TextStyle(
                          color: source.color(colors),
                          fontSize: 11,
                        ),
                      ),
                ],
              ),
            ),
        ],
      ),
    );
  }

  void _showDetails(
    BuildContext context,
    CharacterPanel stats,
    CharacterBonusPreview preview,
  ) {
    final colors = context.colors;
    final character = widget.character;
    final hasBonuses = preview.byStat.isNotEmpty;
    final sources = [
      stats.base,
      stats.weapon,
      stats.nodes,
      stats.echoes,
      stats.total,
    ];
    final populated = {
      ...preview.byStat.keys,
      for (final source in sources)
        for (final item in source.entries)
          if (item.value != 0) item.key,
    };
    final ordered = [
      for (final key in _detailOrder)
        if (_summaryStats.contains(key) || populated.contains(key)) key,
      ...populated.difference(_detailOrder.toSet()),
    ];

    Widget details(BuildContext context, BoxConstraints constraints) {
      // 左右两部分共享行高，横向查看加成时属性名仍和数值对齐。
      final height = MediaQuery.textScalerOf(context).scale(12) * 1.5 + 14;
      Widget cell(Widget child, {bool pinned = false}) => SizedBox(
        height: height,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Align(
            alignment: pinned ? Alignment.centerLeft : Alignment.centerRight,
            child: pinned
                ? FittedBox(fit: BoxFit.scaleDown, child: child)
                : child,
          ),
        ),
      );

      Table table({required bool pinned}) => Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder(
          horizontalInside: BorderSide(color: colors.lineColor),
        ),
        children: [
          TableRow(
            decoration: BoxDecoration(
              color: colors.fieldColor,
              borderRadius: BorderRadius.horizontal(
                left: pinned ? const Radius.circular(6) : Radius.zero,
                right: pinned ? Radius.zero : const Radius.circular(6),
              ),
            ),
            children: [
              for (final heading
                  in pinned
                      ? const ['属性']
                      : [
                          '90级基础',
                          '武器',
                          '常驻技能',
                          '声骸',
                          '原面板',
                          if (hasBonuses) '加成后',
                        ])
                cell(
                  _tableText(heading, colors.muted, weight: FontWeight.w600),
                  pinned: pinned,
                ),
            ],
          ),
          for (final stat in ordered)
            TableRow(
              children: [
                if (pinned)
                  cell(
                    _tableText(_statLabel(stat), colors.primaryText),
                    pinned: true,
                  )
                else ...[
                  for (final (index, source) in sources.indexed)
                    cell(
                      _tableText(
                        _valueText(stat, source[stat]),
                        !hasBonuses && index == sources.length - 1
                            ? colors.accent
                            : colors.primaryText,
                      ),
                    ),
                  if (hasBonuses)
                    cell(
                      preview.byStat.containsKey(stat)
                          ? _StatPreview(
                              stat: stat,
                              original: stats.total[stat] ?? 0,
                              preview: preview,
                              color: colors.accent,
                              inDetails: true,
                            )
                          : _tableText(
                              _valueText(stat, preview.total[stat]),
                              colors.accent,
                            ),
                    ),
                ],
              ],
            ),
        ],
      );
      return Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          ConstrainedBox(
            constraints: BoxConstraints(maxWidth: constraints.maxWidth * .42),
            child: table(pinned: true),
          ),
          Expanded(
            child: LayoutBuilder(
              builder: (context, area) => HorizontalScrollArea(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minWidth: area.maxWidth),
                  child: table(pinned: false),
                ),
              ),
            ),
          ),
        ],
      );
    }

    showDialog<void>(
      context: context,
      builder: (context) => PickerDialog(
        title: '${character.name} · 属性明细',
        closeLabel: '关闭',
        content: SizedBox(
          width: hasBonuses ? 820 : 660,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                LayoutBuilder(builder: details),
                if (stats.includedInherent.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    [
                      '原面板已含固有技能',
                      for (final entry in stats.includedInherent.entries)
                        '${_statLabel(entry.key)} ${_signedStat(entry.key, entry.value)}',
                    ].join(' · '),
                    style: TextStyle(
                      color: EffectSource.inherent.color(colors),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _StatPreview extends StatelessWidget {
  const _StatPreview({
    required this.stat,
    required this.original,
    required this.preview,
    required this.color,
    this.inDetails = false,
  });

  final String stat;
  final double original;
  final CharacterBonusPreview preview;
  final Color color;
  final bool inDetails;

  @override
  Widget build(BuildContext context) {
    final total = preview.total[stat] ?? original;
    final amounts = preview.byStat[stat];
    return Wrap(
      alignment: WrapAlignment.end,
      runAlignment: WrapAlignment.end,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          _valueText(stat, total),
          key: inDetails ? null : ValueKey('character-panel-total-$stat'),
          style: TextStyle(
            color: color,
            fontSize: inDetails ? 12 : null,
            fontWeight: FontWeight.w700,
            fontFeatures: tabularFigures,
          ),
        ),
        if (amounts != null)
          Padding(
            padding: const EdgeInsets.only(left: 4),
            child: _breakdown(context.colors, total, amounts),
          ),
      ],
    );
  }

  Widget _breakdown(
    EchoPalette colors,
    double total,
    Map<EffectSource, double> amounts,
  ) => Tooltip(
    message: [
      '加成后 ${_valueText(stat, total)}',
      for (final source in EffectSource.values)
        if (amounts[source] case final amount?)
          '${source.label} ${_signedStat(stat, amount)}',
    ].join('\n'),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '(${_valueText(stat, original)} ·',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          for (final source in EffectSource.values)
            if (amounts[source] case final amount?)
              TextSpan(
                text: ' ${_signedStat(stat, amount)}',
                semanticsLabel: ' ${source.label} ${_signedStat(stat, amount)}',
                style: TextStyle(color: source.color(colors)),
              ),
          const TextSpan(text: ')'),
        ],
      ),
      key: inDetails ? null : ValueKey('character-panel-boosted-$stat'),
      textAlign: TextAlign.right,
      style: TextStyle(
        fontSize: 11,
        color: colors.primaryText,
        fontFeatures: tabularFigures,
      ),
    ),
  );
}

String _signedStat(String stat, double value) =>
    '${value >= 0 ? '+' : ''}${_valueText(stat, value)}';

Widget _tableText(String text, Color color, {FontWeight? weight}) => Text(
  text,
  maxLines: 1,
  softWrap: false,
  style: TextStyle(
    color: color,
    fontSize: 12,
    fontWeight: weight,
    fontFeatures: tabularFigures,
  ),
);

String _statLabel(String stat) => switch (stat) {
  '生命' => '生命值',
  '攻击' => '攻击力',
  '防御' => '防御力',
  '生命%' => '生命值%',
  '防御%' => '防御力%',
  '属性伤害加成' => '未指定元素伤害加成',
  _ => statTitle(stat),
};

String _valueText(String stat, double? value) {
  if (value == null) return '—';
  final rounded = double.parse(value.toStringAsFixed(2));
  final flat = isFlatStat(stat) || _flatExtraStats.contains(stat);
  return flat ? amountText(rounded) : '${numericText(rounded)}%';
}
