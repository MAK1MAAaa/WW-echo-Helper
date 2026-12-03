import 'package:material_ui/material_ui.dart';

import '../domain/loadout_effects.dart';
import '../domain/scoring.dart';
import 'components.dart';
import 'loadout_effects.dart';

class EchoSummaryCard extends StatelessWidget {
  const EchoSummaryCard({
    super.key,
    required this.echo,
    required this.score,
    required this.preset,
    required this.attr,
    this.onEdit,
    this.onSelect,
    this.scoreLabel,
    this.selected = false,
  });

  final Echo echo;
  final EchoScore score;
  final ScoringPreset preset;
  final String attr;
  final VoidCallback? onEdit;
  final VoidCallback? onSelect;
  final String? scoreLabel;
  final bool selected;

  void _showDetails(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(echoTitle(echo)),
        content: SizedBox(
          width: 320,
          child: SingleChildScrollView(
            child: EchoStatDetails(echo: echo, preset: preset, attr: attr),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scoreText = score.score.toStringAsFixed(2);
    final primaryMatches =
        mainStatWeight(preset, echo.cost, echo.primary, attr: attr) > 0;
    final details = EchoStatDetails(echo: echo, preset: preset, attr: attr);
    final shape = RoundedRectangleBorder(
      side: BorderSide(color: selected ? accent : lineColor),
      borderRadius: BorderRadius.circular(8),
    );
    final edit = onEdit;
    final rating = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 5,
      runSpacing: 3,
      children: [
        Text(
          scoreLabel == null ? scoreText : '$scoreLabel $scoreText',
          style: const TextStyle(color: accent, fontWeight: FontWeight.w700),
        ),
        GradeChip(score.grade),
        if (edit != null)
          OutlinedButton(onPressed: edit, child: const Text('编辑')),
      ],
    );
    return Tooltip(
      richMessage: WidgetSpan(
        child: SizedBox(
          width: 232,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                echoTitle(echo),
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 6),
              details,
            ],
          ),
        ),
      ),
      waitDuration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.all(8),
      padding: const EdgeInsets.all(10),
      verticalOffset: 18,
      decoration: BoxDecoration(
        color: panelColor,
        border: Border.all(color: lineColor),
        borderRadius: BorderRadius.circular(8),
      ),
      excludeFromSemantics: true,
      ignorePointer: true,
      child: Material(
        color: selected ? const Color(0xff203832) : fieldColor,
        shape: shape,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              customBorder: shape,
              onTap: onSelect ?? () => _showDetails(context),
              child: Padding(
                padding: EdgeInsets.fromLTRB(9, 8, 9, edit == null ? 6 : 3),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            echoTitle(echo),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(width: 5),
                        GradeChip('${echo.cost}C'),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text.rich(
                      TextSpan(
                        children: [
                          if (echo.setName case final set?)
                            TextSpan(text: '$set · '),
                          TextSpan(
                            text: statTitle(echo.primary),
                            style: primaryMatches
                                ? const TextStyle(color: accent)
                                : null,
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 11, color: muted),
                    ),
                    if (edit == null) ...[const SizedBox(height: 5), rating],
                  ],
                ),
              ),
            ),
            if (edit != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(9, 0, 9, 6),
                child: rating,
              ),
          ],
        ),
      ),
    );
  }
}

Future<void> showEchoPreview(
  BuildContext context, {
  required String characterName,
  required int slot,
  required Echo echo,
  required EchoScore? score,
  required String? setName,
  required List<LoadoutEffectOwner> effects,
  required ScoringPreset preset,
  required String attr,
}) => showDialog<void>(
  context: context,
  builder: (context) => AlertDialog(
    title: Text('$characterName · 声骸预览'),
    content: SizedBox(
      width: 370,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Panel(
              tint: fieldColor,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeading(
                    echoTitle(echo),
                    trailing: GradeChip('${echo.cost}C'),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('槽位 $slot', style: const TextStyle(color: muted)),
                      if (setName != null) Text(setName),
                      if (score != null)
                        Text(
                          '${score.score.toStringAsFixed(2)} 分 · ${score.grade}',
                          style: const TextStyle(color: accent),
                        ),
                    ],
                  ),
                  const Divider(),
                  EchoStatDetails(echo: echo, preset: preset, attr: attr),
                ],
              ),
            ),
            for (final effect in effects)
              if (effect.effects.isNotEmpty) ...[
                const SizedBox(height: 9),
                LoadoutEffectDetails(owner: effect),
              ],
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('关闭'),
      ),
    ],
  ),
);

class EchoStatDetails extends StatelessWidget {
  const EchoStatDetails({
    super.key,
    required this.echo,
    required this.preset,
    required this.attr,
    this.compact = false,
  });

  final Echo echo;
  final ScoringPreset? preset;
  final String attr;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final rule = preset;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatList(
          '主词条',
          getMainStats(
            echo.cost,
            echo.primary,
            echo.mainValue,
            echo.secondaryValue,
          ),
          keyPrefix: 'echo-stat-${echo.id}-main',
          compact: compact,
          matches: (stat) =>
              rule != null &&
              mainStatWeight(rule, echo.cost, stat, attr: attr) > 0,
        ),
        SizedBox(height: compact ? 5 : 8),
        _StatList(
          '副词条 · ${echo.sub.length} / 5',
          echo.sub,
          keyPrefix: 'echo-stat-${echo.id}-sub',
          compact: compact,
          matches: (stat) => rule != null && subStatWeight(rule, stat) > 0,
        ),
      ],
    );
  }
}

class _StatList extends StatelessWidget {
  const _StatList(
    this.label,
    this.stats, {
    required this.keyPrefix,
    required this.compact,
    required this.matches,
  });

  final String label;
  final List<StatValue> stats;
  final String keyPrefix;
  final bool compact;
  final bool Function(String) matches;

  Widget _statRow(StatValue stat) {
    final matched = matches(stat.stat);
    final style = TextStyle(
      color: matched ? accent : lightText,
      fontWeight: matched ? FontWeight.w700 : null,
      fontSize: compact ? 12 : null,
      height: compact ? 1.15 : null,
    );
    return Padding(
      padding: EdgeInsets.only(top: compact ? 2 : 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Text(
              statTitle(stat.stat),
              key: ValueKey('$keyPrefix-${stat.stat}'),
              style: style,
            ),
          ),
          SizedBox(width: compact ? 4 : 7),
          Text(statText(stat), style: style),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: const TextStyle(color: muted, fontSize: 12)),
      for (final stat in stats) _statRow(stat),
    ],
  );
}
