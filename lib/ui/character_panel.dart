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

  @override
  void didUpdateWidget(CharacterPanelView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final available = {for (final owner in widget.effects) ...owner.triggers};
    _selected.retainAll(available);
  }

  Future<void> _openEffects() async {
    final selected = await showLoadoutEffects(
      context,
      characterName: widget.character.name,
      owners: widget.effects,
      selected: _selected,
    );
    if (!mounted || selected == null) return;
    final available = {for (final owner in widget.effects) ...owner.triggers};
    setState(() => _selected = selected.intersection(available));
  }

  @override
  Widget build(BuildContext context) {
    final character = widget.character;
    final stats = widget.panel;
    final preview = stats == null
        ? null
        : calculateCharacterBonuses(
            stats,
            character.attr,
            widget.effects,
            _selected,
          );
    final displayStats = {
      ..._summaryStats,
      if (character.attr.isNotEmpty) '${character.attr}伤害加成',
      ..._damageStats,
      if (preview != null)
        for (final stat in preview.byStat.keys)
          if (!stat.endsWith('%')) stat,
    };
    final highlightedStats = {
      for (final stat in displayStats)
        if (_hasRatingWeight(widget.preset, stat, character.attr)) stat,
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
                      Container(
                        width: 8,
                        height: 8,
                        margin: const EdgeInsets.only(right: 7),
                        decoration: BoxDecoration(
                          color: elementColor(character.attr),
                          shape: BoxShape.circle,
                        ),
                      ),
                      Flexible(
                        child: Text(
                          '${character.name} · ${character.attr} · Lv.90 · 满技能',
                          style: const TextStyle(
                            color: lightText,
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
                        child: const Text('技能与套装'),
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
              const SizedBox(height: 10),
            ],
          ),
          if (stats == null)
            const Text('暂无该角色的属性数据', style: TextStyle(color: muted))
          else
            for (final (index, stat) in displayStats.indexed)
              Container(
                decoration: BoxDecoration(
                  color: index.isEven ? fieldColor : null,
                  borderRadius: BorderRadius.circular(6),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Row(
                  children: [
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 136),
                      child: Text(
                        _statLabel(stat),
                        key: ValueKey('character-panel-label-$stat'),
                        style: highlightedStats.contains(stat)
                            ? const TextStyle(
                                color: accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              )
                            : const TextStyle(color: muted, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerRight,
                        child: Wrap(
                          alignment: WrapAlignment.end,
                          runAlignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 4,
                          children: [
                            Text(
                              _valueText(stat, stats.total[stat] ?? 0),
                              key: ValueKey('character-panel-total-$stat'),
                              style: TextStyle(
                                color: highlightedStats.contains(stat)
                                    ? accent
                                    : lightText,
                                fontWeight: FontWeight.w700,
                                fontFeatures: tabularFigures,
                              ),
                            ),
                            if (preview!.byStat[stat] case final amounts?)
                              _BonusValue(stat, preview.total[stat]!, amounts),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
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
                        style: TextStyle(color: source.color, fontSize: 11),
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
    final character = widget.character;
    final hasBonuses = preview.byStat.isNotEmpty;
    final sources = [
      stats.base,
      stats.weapon,
      stats.nodes,
      stats.echoes,
      stats.total,
      if (hasBonuses) preview.total,
    ];
    final populated = {
      for (final source in sources)
        for (final item in source.entries)
          if (item.value != 0) item.key,
    };
    final ordered = [
      for (final key in _detailOrder)
        if (_summaryStats.contains(key) || populated.contains(key)) key,
      ...populated.difference(_detailOrder.toSet()),
    ];

    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('${character.name} · 属性明细'),
        content: SizedBox(
          width: hasBonuses ? 740 : 660,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Table(
                  defaultVerticalAlignment: TableCellVerticalAlignment.middle,
                  columnWidths: const {0: FlexColumnWidth(1.65)},
                  border: const TableBorder(
                    horizontalInside: BorderSide(color: lineColor),
                  ),
                  children: [
                    TableRow(
                      decoration: BoxDecoration(
                        color: fieldColor,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      children: [
                        for (final (index, heading) in [
                          '属性',
                          '90级基础',
                          '武器',
                          '常驻技能',
                          '声骸',
                          '原面板',
                          if (hasBonuses) '加成后',
                        ].indexed)
                          _tableCell(
                            heading,
                            index,
                            color: muted,
                            weight: FontWeight.w600,
                          ),
                      ],
                    ),
                    for (final stat in ordered)
                      TableRow(
                        children: [
                          _tableCell(_statLabel(stat), 0),
                          for (final (index, source) in sources.indexed)
                            if (preview.byStat[stat] case final amounts?
                                when hasBonuses && index == sources.length - 1)
                              Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 6,
                                ),
                                child: _BonusValue(
                                  stat,
                                  source[stat]!,
                                  amounts,
                                ),
                              )
                            else
                              _tableCell(
                                _valueText(stat, source[stat]),
                                index + 1,
                                color: index == sources.length - 1
                                    ? accent
                                    : null,
                              ),
                        ],
                      ),
                  ],
                ),
                if (stats.includedInherent.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Text(
                    [
                      '原面板已含固有技能',
                      for (final entry in stats.includedInherent.entries)
                        '${_statLabel(entry.key)} ${_signedStat(entry.key, entry.value)}',
                    ].join(' · '),
                    style: TextStyle(color: EffectSource.inherent.color),
                  ),
                ],
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }
}

class _BonusValue extends StatelessWidget {
  const _BonusValue(this.stat, this.value, this.amounts);

  final String stat;
  final double value;
  final Map<EffectSource, double> amounts;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: [
      '加成后 ${_valueText(stat, value)}',
      for (final source in EffectSource.values)
        if (amounts[source] case final amount?)
          '${source.label} ${_signedStat(stat, amount)}',
    ].join('\n'),
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: '(${_valueText(stat, value)} ·',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          for (final source in EffectSource.values)
            if (amounts[source] case final amount?)
              TextSpan(
                text: ' ${_signedStat(stat, amount)}',
                semanticsLabel: ' ${source.label} ${_signedStat(stat, amount)}',
                style: TextStyle(color: source.color),
              ),
          const TextSpan(text: ')'),
        ],
      ),
      key: ValueKey('character-panel-boosted-$stat'),
      textAlign: TextAlign.right,
      style: const TextStyle(fontSize: 11, color: lightText),
    ),
  );
}

String _signedStat(String stat, double value) =>
    '${value >= 0 ? '+' : ''}${_valueText(stat, value)}';

Widget _tableCell(
  String text,
  int column, {
  Color? color,
  FontWeight? weight,
}) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 7),
  child: Text(
    text,
    textAlign: column == 0 ? TextAlign.left : TextAlign.right,
    style: TextStyle(
      color: color ?? lightText,
      fontSize: 12,
      fontWeight: weight,
      fontFeatures: tabularFigures,
    ),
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

bool _hasRatingWeight(ScoringPreset preset, String stat, String attr) {
  final relatedStats = [
    stat,
    if (stat == '生命' || stat == '攻击' || stat == '防御') '$stat%',
  ];
  return relatedStats.any(
    (key) =>
        subStatWeight(preset, key) > 0 ||
        costs.any(
          (cost) =>
              getMainMax(cost, key) != null &&
              mainStatWeight(preset, cost, key, attr: attr) > 0,
        ),
  );
}

String _valueText(String stat, double? value) {
  if (value == null) return '—';
  final rounded = double.parse(value.toStringAsFixed(2));
  final flat = isFlatStat(stat) || _flatExtraStats.contains(stat);
  return flat ? amountText(rounded) : '${numericText(rounded)}%';
}
