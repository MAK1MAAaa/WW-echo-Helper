import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/scoring.dart';
import 'echo_theme.dart';

export 'echo_theme.dart';

String displayError(Object error) =>
    error is FormatException ? error.message : error.toString();

const tabularFigures = [FontFeature.tabularFigures()];

IconData elementIcon(String attr) => switch (attr) {
  '冷凝' => Icons.ac_unit_rounded,
  '热熔' => Icons.local_fire_department_outlined,
  '导电' => Icons.bolt_rounded,
  '气动' => Icons.air_rounded,
  '衍射' => Icons.wb_sunny_outlined,
  '湮灭' => Icons.nightlight_outlined,
  _ => Icons.person_outline,
};

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.tint,
    this.borderColor,
    this.padding = const EdgeInsets.all(15),
    this.elevation = 2,
  });

  final Widget child;
  final Color? tint;
  final Color? borderColor;
  final EdgeInsetsGeometry padding;
  final double elevation;

  @override
  Widget build(BuildContext context) => Material(
    color: tint ?? context.colors.panelColor,
    elevation: elevation,
    shadowColor: context.colors.panelShadow,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: borderColor ?? context.colors.lineColor),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(padding: padding, child: child),
  );
}

class PickerDialog extends StatelessWidget {
  const PickerDialog({
    super.key,
    required this.title,
    required this.content,
    this.extraAction,
    this.closeLabel = '取消',
  });

  final String title;
  final Widget content;
  final Widget? extraAction;
  final String closeLabel;

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final narrow = size.width < 480;
    final height =
        size.height -
        MediaQuery.viewInsetsOf(context).vertical -
        MediaQuery.paddingOf(context).vertical;
    final compact = height < 420;
    final side = narrow ? 12.0 : 24.0;
    void cancel() => Navigator.pop(context);
    return AlertDialog(
      insetPadding: EdgeInsets.symmetric(
        horizontal: narrow ? 8 : 24,
        vertical: compact ? 6 : 16,
      ),
      titlePadding: compact ? const EdgeInsets.fromLTRB(16, 4, 6, 0) : null,
      title: compact
          ? Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ?extraAction,
                IconButton(
                  tooltip: closeLabel,
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: cancel,
                ),
              ],
            )
          : Text(title, maxLines: 2, overflow: TextOverflow.ellipsis),
      contentPadding: EdgeInsets.fromLTRB(
        side,
        compact ? 4 : 16,
        side,
        compact ? 12 : 8,
      ),
      content: content,
      actions: compact
          ? null
          : [
              ?extraAction,
              TextButton(onPressed: cancel, child: Text(closeLabel)),
            ],
    );
  }
}

class HorizontalScrollArea extends StatefulWidget {
  const HorizontalScrollArea({super.key, required this.child});

  final Widget child;

  @override
  State<HorizontalScrollArea> createState() => _HorizontalScrollAreaState();
}

class _HorizontalScrollAreaState extends State<HorizontalScrollArea> {
  final _controller = ScrollController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scrollbar(
    controller: _controller,
    thumbVisibility: true,
    interactive: true,
    child: ScrollConfiguration(
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: SingleChildScrollView(
        controller: _controller,
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.only(bottom: 10),
        child: widget.child,
      ),
    ),
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.icon, this.trailing});

  final String title;
  final IconData? icon;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 6,
      runSpacing: 6,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(icon, color: context.colors.accent, size: 18),
              const SizedBox(width: 8),
            ],
            Flexible(
              child: Text(
                title,
                style: TextStyle(
                  color: context.colors.primaryText,
                  fontSize: 15,
                  letterSpacing: .25,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
        ?trailing,
      ],
    ),
  );
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.label, this.child, {super.key, this.trailing});

  final String label;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final title = Text(
      label,
      strutStyle: const StrutStyle(
        fontSize: 12.5,
        height: 1.4,
        forceStrutHeight: true,
      ),
      style: TextStyle(
        color: context.colors.muted,
        fontSize: 12.5,
        fontWeight: FontWeight.w500,
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (trailing case final actions?)
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(child: title),
              actions,
            ],
          )
        else
          title,
        const SizedBox(height: 7),
        child,
      ],
    );
  }
}

class CompactSelect<T> extends StatelessWidget {
  const CompactSelect({
    super.key,
    required this.value,
    required this.choices,
    required this.onChanged,
    this.menuMaxHeight = 380,
    this.menuWidth,
    this.dense = false,
    this.highlighted = false,
    this.highlightTier,
    this.itemTier,
  });

  final T value;
  final Map<T, String> choices;
  final ValueChanged<T>? onChanged;
  final double menuMaxHeight;
  final double? menuWidth;
  final bool dense;
  final bool highlighted;
  final StatWeightTier? highlightTier;
  final StatWeightTier Function(T value)? itemTier;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final highlight = highlightTier != null
        ? colors.statTierStyle(highlightTier!)
        : (highlighted ? colors.statTierStyle(StatWeightTier.s) : null);
    final entries = choices.entries.toList();
    return Container(
      height: 39,
      padding: EdgeInsets.symmetric(horizontal: dense ? 6 : 11),
      decoration: BoxDecoration(
        color: highlight?.bg ?? colors.fieldColor,
        border: Border.all(color: highlight?.border ?? colors.lineStrong),
        borderRadius: BorderRadius.circular(8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          dropdownColor: colors.panelElevated,
          iconEnabledColor: highlight?.fg ?? colors.muted,
          iconDisabledColor: colors.subtleText,
          icon: Icon(Icons.keyboard_arrow_down_rounded, size: dense ? 16 : 18),
          menuMaxHeight: menuMaxHeight,
          menuWidth: menuWidth,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: highlight?.fg ?? colors.primaryText,
            fontSize: 13,
            fontWeight: highlight != null ? FontWeight.w600 : FontWeight.w500,
          ),
          selectedItemBuilder: (context) => [
            for (final item in entries)
              Align(
                alignment: Alignment.centerLeft,
                child: Text(item.value, overflow: TextOverflow.ellipsis),
              ),
          ],
          items: [
            for (final item in entries)
              () {
                final tier = itemTier?.call(item.key) ?? StatWeightTier.none;
                final itemStyle = colors.statTierStyle(tier);
                return DropdownMenuItem<T>(
                  value: item.key,
                  child: itemStyle == null
                      ? Text(
                          item.value,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: colors.primaryText),
                        )
                      : Row(
                          children: [
                            Expanded(
                              child: Text(
                                item.value,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  color: itemStyle.fg,
                                  fontWeight: tier == StatWeightTier.s
                                      ? FontWeight.w700
                                      : FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            StatTierBadge(tier),
                          ],
                        ),
                );
              }(),
          ],
          onChanged: onChanged == null
              ? null
              : (value) {
                  if (value != null) onChanged!(value);
                },
        ),
      ),
    );
  }
}

class StatTierBadge extends StatelessWidget {
  const StatTierBadge(this.tier, {super.key});

  final StatWeightTier tier;

  @override
  Widget build(BuildContext context) {
    final style = context.colors.statTierStyle(tier);
    if (style == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0.5),
      decoration: BoxDecoration(
        color: style.bg,
        border: Border.all(color: style.border),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        style.label,
        style: TextStyle(
          color: style.fg,
          fontSize: 9.5,
          height: 1.15,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class StatTierLegend extends StatelessWidget {
  const StatTierLegend({super.key});

  @override
  Widget build(BuildContext context) => Tooltip(
    message:
        '词条权重分级（副词条以满档暴伤 21 为 1.00，主词条以同 COST 最高主词条为 1.00）\n'
        'S ≥0.5 核心词条 · A ≥0.2 有效词条 · B >0 低权有效',
    child: Wrap(
      spacing: 10,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final tier in const [
          StatWeightTier.s,
          StatWeightTier.a,
          StatWeightTier.b,
        ])
          () {
            final style = context.colors.statTierStyle(tier)!;
            return Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 7,
                  height: 7,
                  margin: const EdgeInsets.only(right: 4),
                  decoration: BoxDecoration(
                    color: style.fg,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: style.label,
                        style: TextStyle(
                          color: style.fg,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      TextSpan(
                        text: ' ${style.range}',
                        style: TextStyle(color: context.colors.muted),
                      ),
                    ],
                  ),
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ],
            );
          }(),
      ],
    ),
  );
}

class GridFields extends StatelessWidget {
  const GridFields(
    this.fields, {
    super.key,
    this.minimumWidth = 106,
    this.availableWidth,
    this.fillRow = true,
    this.crossAxisAlignment = WrapCrossAlignment.start,
  });

  final List<Widget> fields;
  final double minimumWidth;
  final double? availableWidth;
  final bool fillRow;
  final WrapCrossAlignment crossAxisAlignment;

  static const gap = 12.0;

  static int columnsFor(double maxWidth, double minimumWidth) =>
      math.max(1, ((maxWidth + gap) / (minimumWidth + gap)).floor());

  Widget _buildForWidth(double maxWidth) {
    if (fields.isEmpty) return const SizedBox.shrink();
    final capacity = columnsFor(maxWidth, minimumWidth);
    final columns = fillRow ? math.min(capacity, fields.length) : capacity;
    final width = (maxWidth - gap * (columns - 1)) / columns;
    return Wrap(
      crossAxisAlignment: crossAxisAlignment,
      spacing: gap,
      runSpacing: gap,
      children: [
        for (final (index, field) in fields.indexed)
          SizedBox(
            width: fillRow && index == fields.length - 1 && index % columns == 0
                ? maxWidth
                : width,
            child: field,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    if (availableWidth case final width?) return _buildForWidth(width);
    return LayoutBuilder(
      builder: (context, constraints) => _buildForWidth(constraints.maxWidth),
    );
  }
}

class GradeChip extends StatelessWidget {
  const GradeChip(this.grade, {super.key});

  final String grade;

  @override
  Widget build(BuildContext context) {
    final palette = context.colors.gradePalette(grade);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
      decoration: BoxDecoration(
        color: palette.bg,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        grade,
        style: TextStyle(
          color: palette.fg,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.2,
          fontFeatures: tabularFigures,
        ),
      ),
    );
  }
}

String statTitle(String stat) => switch (stat) {
  '暴击' => '暴击率',
  '攻击%' => '攻击力%',
  '攻击' => '固定攻击',
  '生命' => '固定生命',
  '防御' => '固定防御',
  _ => stat,
};

bool isFlatStat(String stat) => const ['攻击', '生命', '防御'].contains(stat);

String numericText(double number) => number == number.truncateToDouble()
    ? number.toInt().toString()
    : number.toString();

String statText(StatValue value) =>
    '${numericText(value.value)}${isFlatStat(value.stat) ? '' : '%'}';

String echoTitle(Echo echo) =>
    echo.name.isEmpty ? '${echo.cost}C ${statTitle(echo.primary)}' : echo.name;

String amountText(num number) =>
    numericText(number.toDouble())
        .replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');

final decimalInput = TextInputFormatter.withFunction(
  (previous, next) =>
      RegExp(r'^\d*\.?\d*$').hasMatch(next.text) ? next : previous,
);

void syncController(TextEditingController controller, String text) {
  if (controller.text == text) return;
  controller.value = TextEditingValue(
    text: text,
    selection: TextSelection.collapsed(offset: text.length),
  );
}

Character initialCharacter(EchoCatalog catalog) =>
    catalog.characters.firstWhere(
      (item) => item.id == 1102,
      orElse: () => catalog.characters.first,
    );
