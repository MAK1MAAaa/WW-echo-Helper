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
    this.setNameOverride,
    this.onEdit,
    this.onSelect,
    this.scoreLabel,
    this.warningBadge,
    this.warningTooltip,
    this.selected = false,
  });

  final Echo echo;
  final EchoScore score;
  final ScoringPreset preset;
  final String attr;
  final String? setNameOverride;
  final VoidCallback? onEdit;
  final VoidCallback? onSelect;
  final String? scoreLabel;
  final String? warningBadge;
  final String? warningTooltip;
  final bool selected;

  void _showDetails(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(echoTitle(echo)),
        content: SizedBox(
          width: 320,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                const StatTierLegend(),
                const SizedBox(height: 8),
                EchoStatDetails(echo: echo, preset: preset, attr: attr),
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
  }

  @override
  Widget build(BuildContext context) {
    final scoreText = score.score.toStringAsFixed(2);
    final primaryStyle = context.colors.statTierStyle(
      mainStatWeightTier(preset, echo.cost, echo.primary, attr: attr),
    );
    final details = EchoStatDetails(echo: echo, preset: preset, attr: attr);
    final shape = RoundedRectangleBorder(
      side: BorderSide(
        color: warningBadge != null
            ? context.colors.warningBorder
            : selected
            ? context.colors.accent
            : context.colors.lineColor,
      ),
      borderRadius: BorderRadius.circular(10),
    );
    final edit = onEdit;
    final rating = Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 4,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  scoreLabel == null ? scoreText : '$scoreLabel $scoreText',
                  style: TextStyle(
                    color: context.colors.accent,
                    fontSize: scoreLabel == null ? 20 : 15,
                    fontWeight: FontWeight.w700,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 6),
            GradeChip(score.grade),
          ],
        ),
        if (edit != null)
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              minimumSize: const Size(0, 38),
            ),
            onPressed: edit,
            child: const Text('编辑'),
          ),
      ],
    );
    return Tooltip(
      textStyle: TextStyle(
        color: context.colors.primaryText,
        fontSize: 12,
        height: 1.4,
      ),
      richMessage: WidgetSpan(
        child: DefaultTextStyle(
          style: TextStyle(
            color: context.colors.primaryText,
            fontSize: 12,
            height: 1.4,
          ),
          child: SizedBox(
            width: 232,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  echoTitle(echo),
                  style: TextStyle(
                    color: context.colors.primaryText,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                if (warningTooltip case final warning?) ...[
                  Text(
                    warning,
                    style: TextStyle(color: context.colors.warningText),
                  ),
                  const SizedBox(height: 6),
                ],
                details,
              ],
            ),
          ),
        ),
      ),
      waitDuration: const Duration(milliseconds: 300),
      margin: const EdgeInsets.all(8),
      padding: const EdgeInsets.all(11),
      verticalOffset: 18,
      excludeFromSemantics: true,
      ignorePointer: true,
      child: Material(
        color: selected
            ? context.colors.accentSoftBg
            : context.colors.panelColor,
        elevation: 2,
        shadowColor: context.colors.panelShadow,
        shape: shape,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            InkWell(
              customBorder: shape,
              onTap: onSelect ?? () => _showDetails(context),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  13,
                  13,
                  13,
                  edit == null ? 12 : 10,
                ),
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
                            style: TextStyle(
                              color: context.colors.primaryText,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 5),
                        GradeChip('${echo.cost}C'),
                      ],
                    ),
                    const SizedBox(height: 7),
                    Text.rich(
                      TextSpan(
                        children: [
                          if ((setNameOverride ?? echo.setName) case final set?)
                            TextSpan(text: '$set · '),
                          TextSpan(
                            text: statTitle(echo.primary),
                            style: primaryStyle != null
                                ? TextStyle(
                                    color: primaryStyle.fg,
                                    fontWeight: FontWeight.w600,
                                  )
                                : null,
                          ),
                        ],
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        color: context.colors.muted,
                      ),
                    ),
                    if (warningBadge case final label?) ...[
                      const SizedBox(height: 5),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: context.colors.warningBg,
                            border: Border.all(
                              color: context.colors.warningBorder,
                            ),
                            borderRadius: BorderRadius.circular(5),
                          ),
                          child: Text(
                            label,
                            style: TextStyle(
                              color: context.colors.warningText,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (edit == null) ...[const SizedBox(height: 6), rating],
                  ],
                ),
              ),
            ),
            if (edit != null)
              Container(
                padding: const EdgeInsets.fromLTRB(13, 8, 13, 11),
                decoration: BoxDecoration(
                  border: Border(
                    top: BorderSide(
                      color: context.colors.lineColor.withValues(alpha: 0.7),
                    ),
                  ),
                ),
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
  String? sonataWarning,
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
              tint: context.colors.fieldColor,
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
                      Text(
                        '槽位 $slot',
                        style: TextStyle(color: context.colors.muted),
                      ),
                      if (setName != null) Text(setName),
                      if (score != null)
                        Text(
                          '${score.score.toStringAsFixed(2)} 分 · ${score.grade}',
                          style: TextStyle(color: context.colors.accent),
                        ),
                    ],
                  ),
                  if (sonataWarning != null) ...[
                    const SizedBox(height: 8),
                    SonataDuplicateWarning(sonataWarning),
                  ],
                  const Divider(),
                  const StatTierLegend(),
                  const SizedBox(height: 8),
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
          tierOf: (stat) => rule == null
              ? StatWeightTier.none
              : mainStatWeightTier(rule, echo.cost, stat, attr: attr),
        ),
        SizedBox(height: compact ? 5 : 8),
        _StatList(
          '副词条 · ${echo.sub.length} / 5',
          echo.sub,
          keyPrefix: 'echo-stat-${echo.id}-sub',
          compact: compact,
          tierOf: (stat) => rule == null
              ? StatWeightTier.none
              : subStatWeightTier(rule, stat),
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
    required this.tierOf,
  });

  final String label;
  final List<StatValue> stats;
  final String keyPrefix;
  final bool compact;
  final StatWeightTier Function(String) tierOf;

  Widget _statRow(BuildContext context, StatValue stat) {
    final tier = tierOf(stat.stat);
    final tierStyle = context.colors.statTierStyle(tier);
    final style = TextStyle(
      color: tierStyle?.fg ?? context.colors.primaryText,
      fontWeight: switch (tier) {
        StatWeightTier.s => FontWeight.w700,
        StatWeightTier.a || StatWeightTier.b => FontWeight.w600,
        StatWeightTier.none => null,
      },
      fontSize: compact ? 12 : null,
      height: compact ? 1.15 : null,
    );
    return Padding(
      padding: EdgeInsets.only(top: compact ? 2 : 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Row(
              children: [
                Flexible(
                  child: Text(
                    statTitle(stat.stat),
                    key: ValueKey('$keyPrefix-${stat.stat}'),
                    style: style,
                  ),
                ),
                if (!compact && tier != StatWeightTier.none) ...[
                  const SizedBox(width: 5),
                  StatTierBadge(tier),
                ],
              ],
            ),
          ),
          SizedBox(width: compact ? 4 : 7),
          Text(
            statText(stat),
            style: style.copyWith(fontFeatures: tabularFigures),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(label, style: TextStyle(color: context.colors.muted, fontSize: 12)),
      for (final stat in stats) _statRow(context, stat),
    ],
  );
}
