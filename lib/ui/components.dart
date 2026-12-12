import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/scoring.dart';

// 黑曜流金（鸣潮终端风）高对比度色彩系统
const appBackground = Color(0xFF0D1015);
const headerColor = Color(0xFF12151B);
const panelColor = Color(0xFF171B22);
const panelElevated = Color(0xFF1D222B);
const fieldColor = Color(0xFF10141A);
const lineColor = Color(0xFF2D333D);
const lineStrong = Color(0xFF404957);

const lightText = Color(0xFFF3F4F6);
const muted = Color(0xFFAAB3C1);
const subtleText = Color(0xFF8B97AA);

const accent = Color(0xFFF1CF8D);
const accentOnPrimary = Color(0xFF14110A);
const accentSoftBg = Color(0xFF2B261D);
const accentBorder = Color(0xFF776143);

const positiveColor = Color(0xFF5DD39E);
const positiveBg = Color(0xFF132620);
const positiveBorder = Color(0xFF275948);

const warningText = Color(0xFFF6B26B);
const warningBg = Color(0xFF2B1F16);
const warningBorder = Color(0xFF6B4829);

const dangerText = Color(0xFFFF8A80);
const dangerBg = Color(0xFF2D1719);
const dangerBorder = Color(0xFF6E2F34);

// 词条权重分级配色（深色黑曜底高对比度适配，S/A/B 在各表面上对比度均 ≥ 7.4:1）
const statTierAFg = Color(0xFFD2A8FF);
const statTierABg = Color(0xFF241B35);
const statTierABorder = Color(0xFF5E448C);

const statTierBFg = Color(0xFF5BC4A8);
const statTierBBg = Color(0xFF122521);
const statTierBBorder = Color(0xFF275A4E);

typedef StatTierStyle = ({
  String label,
  String range,
  Color fg,
  Color bg,
  Color border,
});

StatTierStyle? statTierStyle(StatWeightTier tier) => switch (tier) {
  StatWeightTier.s => (
    label: 'S',
    range: '≥0.5',
    fg: accent,
    bg: accentSoftBg,
    border: accentBorder,
  ),
  StatWeightTier.a => (
    label: 'A',
    range: '≥0.2',
    fg: statTierAFg,
    bg: statTierABg,
    border: statTierABorder,
  ),
  StatWeightTier.b => (
    label: 'B',
    range: '>0',
    fg: statTierBFg,
    bg: statTierBBg,
    border: statTierBBorder,
  ),
  StatWeightTier.none => null,
};

const tabularFigures = [FontFeature.tabularFigures()];

const _fontFallback = [
  'PingFang SC',
  'Hiragino Sans GB',
  'Microsoft YaHei',
  'Noto Sans SC',
  'sans-serif',
];

IconData elementIcon(String attr) => switch (attr) {
  '冷凝' => Icons.ac_unit_rounded,
  '热熔' => Icons.local_fire_department_outlined,
  '导电' => Icons.bolt_rounded,
  '气动' => Icons.air_rounded,
  '衍射' => Icons.wb_sunny_outlined,
  '湮灭' => Icons.nightlight_outlined,
  _ => Icons.person_outline,
};

Color elementColor(String attr) => switch (attr) {
  '冷凝' => const Color(0xFF6DD5FA),
  '热熔' => const Color(0xFFFF8668),
  '导电' => const Color(0xFFC58CFF),
  '气动' => const Color(0xFF5EEAD4),
  '衍射' => const Color(0xFFF6D365),
  '湮灭' => const Color(0xFFF472B6),
  _ => accent,
};

Color elementBg(String attr) => switch (attr) {
  '冷凝' => const Color(0xFF132634),
  '热熔' => const Color(0xFF2D1B17),
  '导电' => const Color(0xFF231933),
  '气动' => const Color(0xFF122724),
  '衍射' => const Color(0xFF2B2413),
  '湮灭' => const Color(0xFF2C1625),
  _ => accentSoftBg,
};

ThemeData buildEchoTheme() {
  const outline = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
    borderSide: BorderSide(color: lineStrong),
  );
  const focusedOutline = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(8)),
    borderSide: BorderSide(color: accent, width: 1.4),
  );
  const colorScheme = ColorScheme.dark(
    primary: accent,
    onPrimary: accentOnPrimary,
    primaryContainer: accentSoftBg,
    onPrimaryContainer: accent,
    secondary: accent,
    onSecondary: accentOnPrimary,
    secondaryContainer: accentSoftBg,
    onSecondaryContainer: accent,
    tertiary: positiveColor,
    onTertiary: Color(0xFF0A1F17),
    surface: panelColor,
    onSurface: lightText,
    surfaceDim: appBackground,
    surfaceBright: panelElevated,
    surfaceContainerLowest: appBackground,
    surfaceContainerLow: headerColor,
    surfaceContainer: panelColor,
    surfaceContainerHigh: panelElevated,
    surfaceContainerHighest: Color(0xFF292F39),
    onSurfaceVariant: muted,
    outline: lineStrong,
    outlineVariant: lineColor,
    error: dangerText,
    onError: Color(0xFF2A0C0B),
    surfaceTint: Colors.transparent,
  );
  final base = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: appBackground,
    colorScheme: colorScheme,
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    fontFamilyFallback: _fontFallback,
    textSelectionTheme: TextSelectionThemeData(
      cursorColor: accent,
      selectionColor: accent.withValues(alpha: 0.28),
      selectionHandleColor: accent,
    ),
    inputDecorationTheme: const InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: fieldColor,
      contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      border: outline,
      enabledBorder: outline,
      focusedBorder: focusedOutline,
      disabledBorder: outline,
      hintStyle: TextStyle(color: subtleText, fontSize: 12),
      labelStyle: TextStyle(color: muted, fontSize: 12),
      floatingLabelStyle: TextStyle(color: accent, fontSize: 12),
      suffixStyle: TextStyle(color: muted, fontSize: 11),
      prefixIconColor: muted,
      suffixIconColor: muted,
    ),
    dividerTheme: const DividerThemeData(color: lineColor, space: 30),
    dialogTheme: DialogThemeData(
      backgroundColor: panelColor,
      surfaceTintColor: Colors.transparent,
      elevation: 16,
      shadowColor: Colors.black.withValues(alpha: 0.65),
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: lineStrong),
        borderRadius: BorderRadius.circular(14),
      ),
      titleTextStyle: const TextStyle(
        color: lightText,
        fontSize: 18,
        fontWeight: FontWeight.w700,
        fontFamilyFallback: _fontFallback,
      ),
      contentTextStyle: const TextStyle(
        color: lightText,
        fontSize: 13,
        height: 1.45,
        fontFamilyFallback: _fontFallback,
      ),
    ),
    tooltipTheme: TooltipThemeData(
      waitDuration: const Duration(milliseconds: 280),
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
      margin: const EdgeInsets.all(8),
      textStyle: const TextStyle(
        color: lightText,
        fontSize: 12,
        height: 1.4,
        fontFamilyFallback: _fontFallback,
      ),
      decoration: BoxDecoration(
        color: panelElevated,
        border: Border.all(color: lineStrong),
        borderRadius: BorderRadius.circular(9),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.5),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
    ),
    chipTheme: ChipThemeData(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      labelPadding: const EdgeInsets.symmetric(horizontal: 3),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      showCheckmark: false,
      color: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return fieldColor.withValues(alpha: 0.55);
        }
        if (states.contains(WidgetState.selected)) return accent;
        if (states.contains(WidgetState.hovered)) return panelElevated;
        return fieldColor;
      }),
      side: WidgetStateBorderSide.resolveWith((states) {
        if (states.contains(WidgetState.disabled)) {
          return BorderSide(color: lineColor.withValues(alpha: 0.5));
        }
        if (states.contains(WidgetState.selected)) {
          return const BorderSide(color: accent);
        }
        if (states.contains(WidgetState.hovered)) {
          return const BorderSide(color: lineStrong);
        }
        return const BorderSide(color: lineColor);
      }),
      labelStyle: TextStyle(
        fontSize: 12,
        fontWeight: FontWeight.w600,
        fontFamilyFallback: _fontFallback,
        color: WidgetStateColor.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) return subtleText;
          if (states.contains(WidgetState.selected)) return accentOnPrimary;
          return muted;
        }),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        foregroundColor: lightText,
        backgroundColor: Colors.transparent,
        side: const BorderSide(color: lineStrong),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 44),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        foregroundColor: accentOnPrimary,
        backgroundColor: accent,
        disabledBackgroundColor: lineColor,
        disabledForegroundColor: subtleText,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        foregroundColor: muted,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    ),
    listTileTheme: ListTileThemeData(
      dense: true,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      textColor: lightText,
      iconColor: muted,
      selectedColor: accent,
      selectedTileColor: accentSoftBg,
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.selected)) return accent;
        return Colors.transparent;
      }),
      checkColor: const WidgetStatePropertyAll(accentOnPrimary),
      side: const BorderSide(color: lineStrong, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
    ),
    tabBarTheme: const TabBarThemeData(
      dividerColor: lineColor,
      indicatorColor: accent,
      labelColor: lightText,
      unselectedLabelColor: muted,
      indicatorSize: TabBarIndicatorSize.label,
    ),
    expansionTileTheme: const ExpansionTileThemeData(
      textColor: muted,
      collapsedTextColor: muted,
      iconColor: muted,
      collapsedIconColor: muted,
      shape: Border(),
      collapsedShape: Border(),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: accent,
      linearTrackColor: lineColor,
      linearMinHeight: 4,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: panelElevated,
      contentTextStyle: const TextStyle(
        color: lightText,
        fontSize: 13,
        fontFamilyFallback: _fontFallback,
      ),
      shape: RoundedRectangleBorder(
        side: const BorderSide(color: lineStrong),
        borderRadius: BorderRadius.circular(10),
      ),
    ),
    scrollbarTheme: ScrollbarThemeData(
      thumbColor: WidgetStateProperty.resolveWith((states) {
        if (states.contains(WidgetState.hovered)) {
          return muted.withValues(alpha: 0.65);
        }
        return lineStrong.withValues(alpha: 0.8);
      }),
      radius: const Radius.circular(4),
      thickness: const WidgetStatePropertyAll(6),
    ),
  );
  return base.copyWith(
    textTheme: base.textTheme
        .apply(
          bodyColor: lightText,
          displayColor: lightText,
          fontFamilyFallback: _fontFallback,
        )
        .copyWith(
          bodyMedium: const TextStyle(
            color: lightText,
            fontSize: 13,
            height: 1.4,
            fontFamilyFallback: _fontFallback,
          ),
          bodySmall: const TextStyle(
            color: muted,
            fontSize: 11,
            height: 1.35,
            fontFamilyFallback: _fontFallback,
          ),
          labelLarge: const TextStyle(
            color: lightText,
            fontSize: 13,
            fontWeight: FontWeight.w600,
            fontFamilyFallback: _fontFallback,
          ),
        ),
  );
}

class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.tint = panelColor,
    this.borderColor = lineColor,
    this.padding = const EdgeInsets.all(15),
    this.elevation = 0,
  });

  final Widget child;
  final Color tint;
  final Color borderColor;
  final EdgeInsetsGeometry padding;
  final double elevation;

  @override
  Widget build(BuildContext context) => Material(
    color: tint,
    elevation: elevation,
    shadowColor: Colors.black.withValues(alpha: 0.45),
    shape: RoundedRectangleBorder(
      side: BorderSide(color: borderColor),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Padding(padding: padding, child: child),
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
    child: Row(
      children: [
        if (icon != null) ...[
          Icon(icon, color: accent, size: 18),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: Text(
            title,
            style: const TextStyle(
              color: lightText,
              fontSize: 15,
              letterSpacing: .25,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        ?trailing,
      ],
    ),
  );
}

class FieldLabel extends StatelessWidget {
  const FieldLabel(this.label, this.child, {super.key});

  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: const TextStyle(
          color: muted,
          fontSize: 12.5,
          fontWeight: FontWeight.w500,
        ),
      ),
      const SizedBox(height: 7),
      child,
    ],
  );
}

class CompactSelect<T> extends StatelessWidget {
  const CompactSelect({
    super.key,
    required this.value,
    required this.choices,
    required this.onChanged,
    this.menuMaxHeight = 380,
    this.highlighted = false,
    this.highlightTier,
    this.itemTier,
  });

  final T value;
  final Map<T, String> choices;
  final ValueChanged<T>? onChanged;
  final double menuMaxHeight;
  final bool highlighted;
  final StatWeightTier? highlightTier;
  final StatWeightTier Function(T value)? itemTier;

  @override
  Widget build(BuildContext context) {
    final highlight = highlightTier != null
        ? statTierStyle(highlightTier!)
        : (highlighted ? statTierStyle(StatWeightTier.s) : null);
    final entries = choices.entries.toList();
    return Container(
      height: 39,
      padding: const EdgeInsets.symmetric(horizontal: 11),
      decoration: BoxDecoration(
        color: highlight == null
            ? fieldColor
            : Color.alphaBlend(
                highlight.fg.withValues(alpha: .055),
                fieldColor,
              ),
        border: Border.all(color: highlight?.border ?? lineStrong),
        borderRadius: BorderRadius.circular(8),
      ),
      child: DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          value: value,
          isExpanded: true,
          isDense: true,
          dropdownColor: panelElevated,
          iconEnabledColor: highlight?.fg ?? muted,
          iconDisabledColor: subtleText,
          icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 18),
          menuMaxHeight: menuMaxHeight,
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
            color: highlight?.fg ?? lightText,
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
                final itemStyle = statTierStyle(tier);
                return DropdownMenuItem<T>(
                  value: item.key,
                  child: itemStyle == null
                      ? Text(
                          item.value,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: lightText),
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
    final style = statTierStyle(tier);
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
            final style = statTierStyle(tier)!;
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
                        style: const TextStyle(color: muted),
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
  });

  final List<Widget> fields;
  final double minimumWidth;
  final double? availableWidth;
  final bool fillRow;

  Widget _buildForWidth(double maxWidth) {
    if (fields.isEmpty) return const SizedBox.shrink();
    const gap = 12.0;
    final capacity = math.max(
      1,
      ((maxWidth + gap) / (minimumWidth + gap)).floor(),
    );
    final columns = fillRow ? math.min(capacity, fields.length) : capacity;
    final width = (maxWidth - gap * (columns - 1)) / columns;
    return Wrap(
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

  static ({Color bg, Color fg, Color border}) paletteFor(String label) =>
      switch (label) {
        'SSS' => (
          bg: const Color(0xFF2B2212),
          fg: accent,
          border: const Color(0xFF7B6334),
        ),
        'SS' => (
          bg: const Color(0xFF231A33),
          fg: const Color(0xFFC99BFF),
          border: const Color(0xFF5A3F87),
        ),
        'S' => (
          bg: const Color(0xFF132533),
          fg: const Color(0xFF6DD5FA),
          border: const Color(0xFF2D5B78),
        ),
        'A' => (bg: positiveBg, fg: positiveColor, border: positiveBorder),
        '4C' => (bg: accentSoftBg, fg: accent, border: accentBorder),
        '3C' => (
          bg: const Color(0xFF132533),
          fg: const Color(0xFF6DD5FA),
          border: const Color(0xFF2D5B78),
        ),
        _ when label.startsWith('+') => (
          bg: const Color(0xFF1A2232),
          fg: const Color(0xFFCAD4E4),
          border: lineStrong,
        ),
        _ => (
          bg: const Color(0xFF1B2230),
          fg: const Color(0xFFB4BFCE),
          border: lineStrong,
        ),
      };

  @override
  Widget build(BuildContext context) {
    final palette = paletteFor(grade);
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
