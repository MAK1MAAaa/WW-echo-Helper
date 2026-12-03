import 'package:material_ui/material_ui.dart';

import '../domain/character_stats.dart';
import '../domain/scoring.dart';
import 'components.dart';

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

class CharacterPanelView extends StatelessWidget {
  const CharacterPanelView({
    super.key,
    required this.character,
    required this.panel,
  });

  final Character character;
  final CharacterPanel? panel;

  @override
  Widget build(BuildContext context) {
    final stats = panel;
    return Panel(
      key: const ValueKey('character-panel'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SectionHeading(
            '角色面板',
            trailing: stats == null
                ? null
                : OutlinedButton(
                    key: const ValueKey('character-panel-details'),
                    onPressed: () => _showDetails(context, stats),
                    child: const Text('属性明细'),
                  ),
          ),
          Text('${character.name} · ${character.attr} · Lv.90 · 满技能'),
          const SizedBox(height: 8),
          if (stats == null)
            const Text('暂无该角色的属性数据', style: TextStyle(color: muted))
          else
            for (final (index, stat) in [
              ..._summaryStats,
              if (character.attr.isNotEmpty) '${character.attr}伤害加成',
              ..._damageStats,
            ].indexed)
              Container(
                color: index.isEven ? fieldColor : null,
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        _statLabel(stat),
                        style: const TextStyle(color: muted, fontSize: 12),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _valueText(stat, stats.total[stat] ?? 0),
                      key: ValueKey('character-panel-total-$stat'),
                      style: TextStyle(
                        color: stat == '暴击' || stat == '暴击伤害'
                            ? accent
                            : lightText,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }

  void _showDetails(BuildContext context, CharacterPanel stats) {
    final sources = [
      stats.base,
      stats.weapon,
      stats.nodes,
      stats.echoes,
      stats.total,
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
          width: 660,
          child: SingleChildScrollView(
            child: Table(
              defaultVerticalAlignment: TableCellVerticalAlignment.middle,
              columnWidths: const {0: FlexColumnWidth(1.65)},
              border: const TableBorder(
                horizontalInside: BorderSide(color: lineColor),
              ),
              children: [
                TableRow(
                  children: [
                    for (final (index, heading) in [
                      '属性',
                      '90级基础',
                      '武器',
                      '常驻技能',
                      '声骸',
                      '合计',
                    ].indexed)
                      _tableCell(heading, index, color: muted),
                  ],
                ),
                for (final stat in ordered)
                  TableRow(
                    children: [
                      _tableCell(_statLabel(stat), 0),
                      for (final (index, source) in sources.indexed)
                        _tableCell(
                          _valueText(stat, source[stat]),
                          index + 1,
                          color: index == sources.length - 1 ? accent : null,
                        ),
                    ],
                  ),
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

Widget _tableCell(String text, int column, {Color? color}) => Padding(
  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
  child: Text(
    text,
    textAlign: column == 0 ? TextAlign.left : TextAlign.right,
    style: TextStyle(color: color, fontSize: 12),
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
