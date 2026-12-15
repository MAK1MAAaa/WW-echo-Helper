import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/scoring.dart';

typedef StatTierStyle = ({
  String label,
  String range,
  Color fg,
  Color bg,
  Color border,
});

const _webFont = 'Echo Han';

// CanvasKit 无法直接使用桌面系统字体，首次绘制前注册本地中文子集。
Future<void> loadWebFont() async {
  if (!kIsWeb) return;
  final loader = FontLoader(_webFont)
    ..addFont(rootBundle.load('assets/fonts/EchoHan.ttf'));
  try {
    await loader.load();
  } catch (error) {
    debugPrint('本地中文字体加载失败，使用默认字体。$error');
  }
}

const _fontFallback = [
  if (kIsWeb) _webFont,
  'PingFang SC',
  'Hiragino Sans GB',
  'Microsoft YaHei',
  'Noto Sans SC',
  'sans-serif',
];

extension EchoThemeContext on BuildContext {
  EchoPalette get colors => Theme.of(this).brightness == Brightness.dark
      ? EchoPalette.dark
      : EchoPalette.light;
}

enum EchoPalette {
  light(Brightness.light),
  dark(Brightness.dark);

  const EchoPalette(this.brightness);
  final Brightness brightness;
  bool get isDark => this == dark;

  Color get appBackground =>
      isDark ? const Color(0xFF0D1015) : const Color(0xFFF1F5FB);
  Color get headerColor => isDark ? const Color(0xFF12151B) : Colors.white;
  Color get panelColor => isDark ? const Color(0xFF171B22) : Colors.white;
  Color get panelElevated => isDark ? const Color(0xFF1D222B) : Colors.white;
  Color get panelInset =>
      isDark ? const Color(0xFF10141A) : const Color(0xFFEFF4FB);
  Color get fieldColor =>
      isDark ? const Color(0xFF10141A) : const Color(0xFFF7F9FD);
  Color get lineColor =>
      isDark ? const Color(0xFF2D333D) : const Color(0xFFDCE4F0);
  Color get lineStrong =>
      isDark ? const Color(0xFF404957) : const Color(0xFFC5D1E3);
  Color get panelShadow =>
      isDark ? const Color(0x73000000) : const Color(0x1F254775);

  Color get primaryText =>
      isDark ? const Color(0xFFF3F4F6) : const Color(0xFF182641);
  Color get muted => isDark ? const Color(0xFFAAB3C1) : const Color(0xFF475976);
  Color get subtleText =>
      isDark ? const Color(0xFF8B97AA) : const Color(0xFF5D6C84);

  Color get accent =>
      isDark ? const Color(0xFFF1CF8D) : const Color(0xFF2657D2);
  Color get accentOnPrimary => isDark ? const Color(0xFF14110A) : Colors.white;
  Color get accentSoftBg =>
      isDark ? const Color(0xFF2B261D) : const Color(0xFFEAF1FF);
  Color get accentBorder =>
      isDark ? const Color(0xFF776143) : const Color(0xFFB0C8FA);

  Color get positiveColor =>
      isDark ? const Color(0xFF5DD39E) : const Color(0xFF006142);
  Color get positiveBg =>
      isDark ? const Color(0xFF132620) : const Color(0xFFE4F7ED);
  Color get positiveBorder =>
      isDark ? const Color(0xFF275948) : const Color(0xFFA5DCC2);

  Color get warningText =>
      isDark ? const Color(0xFFF6B26B) : const Color(0xFF934307);
  Color get warningBg =>
      isDark ? const Color(0xFF2B1F16) : const Color(0xFFFFF2E5);
  Color get warningBorder =>
      isDark ? const Color(0xFF6B4829) : const Color(0xFFF1C496);

  Color get dangerText =>
      isDark ? const Color(0xFFFF8A80) : const Color(0xFFB72842);
  Color get dangerBg =>
      isDark ? const Color(0xFF2D1719) : const Color(0xFFFFEDF1);
  Color get dangerBorder =>
      isDark ? const Color(0xFF6E2F34) : const Color(0xFFF4BBC5);

  Color get statTierSFg =>
      isDark ? const Color(0xFFEFC67E) : const Color(0xFF794300);
  Color get statTierSBg =>
      isDark ? const Color(0xFF2B2212) : const Color(0xFFFFF6DF);
  Color get statTierSBorder =>
      isDark ? const Color(0xFF7B6334) : const Color(0xFFECCB83);

  Color get statTierAFg =>
      isDark ? const Color(0xFFD2A8FF) : const Color(0xFF5E34A4);
  Color get statTierABg =>
      isDark ? const Color(0xFF241B35) : const Color(0xFFF3EFFF);
  Color get statTierABorder =>
      isDark ? const Color(0xFF5E448C) : const Color(0xFFCFC0F6);

  Color get statTierBFg =>
      isDark ? const Color(0xFF5BC4A8) : const Color(0xFF005A50);
  Color get statTierBBg =>
      isDark ? const Color(0xFF122521) : const Color(0xFFE4F8F4);
  Color get statTierBBorder =>
      isDark ? const Color(0xFF275A4E) : const Color(0xFF9FDCD1);

  StatTierStyle? statTierStyle(StatWeightTier tier) => switch (tier) {
    StatWeightTier.s => (
      label: 'S',
      range: '≥0.5',
      fg: statTierSFg,
      bg: statTierSBg,
      border: statTierSBorder,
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

  Color elementColor(String attr) => switch (attr) {
    '冷凝' => isDark ? const Color(0xFF6DD5FA) : const Color(0xFF006697),
    '热熔' => isDark ? const Color(0xFFFF8668) : const Color(0xFFB73A1B),
    '导电' => isDark ? const Color(0xFFC58CFF) : const Color(0xFF7638B8),
    '气动' => isDark ? const Color(0xFF5EEAD4) : const Color(0xFF006D62),
    '衍射' => isDark ? const Color(0xFFF6D365) : const Color(0xFF835600),
    '湮灭' => isDark ? const Color(0xFFF472B6) : const Color(0xFFA6276B),
    _ => accent,
  };

  Color elementBg(String attr) => switch (attr) {
    '冷凝' => isDark ? const Color(0xFF132634) : const Color(0xFFE2F5FF),
    '热熔' => isDark ? const Color(0xFF2D1B17) : const Color(0xFFFFEDE7),
    '导电' => isDark ? const Color(0xFF231933) : const Color(0xFFF3ECFF),
    '气动' => isDark ? const Color(0xFF122724) : const Color(0xFFE0F8F4),
    '衍射' => isDark ? const Color(0xFF2B2413) : const Color(0xFFFFF5D9),
    '湮灭' => isDark ? const Color(0xFF2C1625) : const Color(0xFFFFEAF4),
    _ => accentSoftBg,
  };

  ({Color bg, Color fg, Color border}) gradePalette(String label) =>
      switch (label) {
        'SSS' ||
        '4C' => (bg: statTierSBg, fg: statTierSFg, border: statTierSBorder),
        'SS' => (bg: statTierABg, fg: statTierAFg, border: statTierABorder),
        'S' || '3C' => (
          bg: isDark ? const Color(0xFF132533) : const Color(0xFFE4F4FF),
          fg: isDark ? const Color(0xFF6DD5FA) : const Color(0xFF075680),
          border: isDark ? const Color(0xFF2D5B78) : const Color(0xFFACD7F3),
        ),
        'A' => (bg: positiveBg, fg: positiveColor, border: positiveBorder),
        _ when label.startsWith('+') => (
          bg: accentSoftBg,
          fg: accent,
          border: accentBorder,
        ),
        _ => (
          bg: panelInset,
          fg: isDark ? const Color(0xFFB4BFCE) : const Color(0xFF43506A),
          border: lineStrong,
        ),
      };

  ThemeData buildTheme() {
    final outline = OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radius.circular(8)),
      borderSide: BorderSide(color: lineStrong),
    );
    final focusedOutline = OutlineInputBorder(
      borderRadius: const BorderRadius.all(Radius.circular(8)),
      borderSide: BorderSide(color: accent, width: 1.4),
    );
    final colorScheme = ColorScheme(
      brightness: brightness,
      primary: accent,
      onPrimary: accentOnPrimary,
      primaryContainer: accentSoftBg,
      onPrimaryContainer: accent,
      secondary: accent,
      onSecondary: accentOnPrimary,
      secondaryContainer: accentSoftBg,
      onSecondaryContainer: accent,
      tertiary: positiveColor,
      onTertiary: isDark ? const Color(0xFF0A1F17) : Colors.white,
      tertiaryContainer: positiveBg,
      onTertiaryContainer: positiveColor,
      surface: panelColor,
      onSurface: primaryText,
      surfaceDim: isDark ? appBackground : lineColor,
      surfaceBright: panelElevated,
      surfaceContainerLowest: isDark ? appBackground : panelColor,
      surfaceContainerLow: fieldColor,
      surfaceContainer: isDark ? panelColor : appBackground,
      surfaceContainerHigh: isDark ? panelElevated : panelInset,
      surfaceContainerHighest: isDark ? const Color(0xFF292F39) : lineColor,
      onSurfaceVariant: muted,
      outline: lineStrong,
      outlineVariant: lineColor,
      error: dangerText,
      onError: isDark ? const Color(0xFF2A0C0B) : Colors.white,
      errorContainer: dangerBg,
      onErrorContainer: dangerText,
      surfaceTint: Colors.transparent,
    );
    final base = ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: appBackground,
      colorScheme: colorScheme,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      fontFamilyFallback: _fontFallback,
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: accent,
        selectionColor: accent.withValues(alpha: 0.17),
        selectionHandleColor: accent,
      ),
      inputDecorationTheme: InputDecorationTheme(
        isDense: true,
        filled: true,
        fillColor: fieldColor,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 12,
        ),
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
      dividerTheme: DividerThemeData(color: lineColor, space: 30),
      dialogTheme: DialogThemeData(
        backgroundColor: panelColor,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shadowColor: isDark ? Colors.black54 : const Color(0x44234179),
        barrierColor: isDark ? Colors.black54 : const Color(0x5C172945),
        shape: RoundedRectangleBorder(
          side: BorderSide(color: lineStrong),
          borderRadius: BorderRadius.circular(14),
        ),
        titleTextStyle: TextStyle(
          color: primaryText,
          fontSize: 18,
          fontWeight: FontWeight.w700,
          fontFamilyFallback: _fontFallback,
        ),
        contentTextStyle: TextStyle(
          color: primaryText,
          fontSize: 13,
          height: 1.45,
          fontFamilyFallback: _fontFallback,
        ),
      ),
      tooltipTheme: TooltipThemeData(
        waitDuration: const Duration(milliseconds: 280),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        margin: const EdgeInsets.all(8),
        textStyle: TextStyle(
          color: primaryText,
          fontSize: 12,
          height: 1.4,
          fontFamilyFallback: _fontFallback,
        ),
        decoration: BoxDecoration(
          color: panelElevated,
          border: Border.all(color: lineColor),
          borderRadius: BorderRadius.circular(9),
          boxShadow: [
            BoxShadow(
              color: isDark ? Colors.black54 : const Color(0x24223D70),
              blurRadius: 20,
              offset: const Offset(0, 7),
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
          if (states.contains(WidgetState.hovered)) return accentSoftBg;
          return fieldColor;
        }),
        side: WidgetStateBorderSide.resolveWith((states) {
          if (states.contains(WidgetState.disabled)) {
            return BorderSide(color: lineColor.withValues(alpha: 0.5));
          }
          if (states.contains(WidgetState.selected)) {
            return BorderSide(color: accent);
          }
          if (states.contains(WidgetState.hovered)) {
            return BorderSide(color: accentBorder);
          }
          return BorderSide(color: lineColor);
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
          foregroundColor: primaryText,
          disabledForegroundColor: subtleText,
          disabledBackgroundColor: fieldColor,
          overlayColor: accent,
          backgroundColor: Colors.transparent,
          side: BorderSide(color: lineStrong),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 44),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
          foregroundColor: accentOnPrimary,
          backgroundColor: accent,
          disabledBackgroundColor: panelInset,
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
        textColor: primaryText,
        iconColor: muted,
        selectedColor: accent,
        selectedTileColor: accentSoftBg,
      ),
      checkboxTheme: CheckboxThemeData(
        fillColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.selected)) return accent;
          return Colors.transparent;
        }),
        checkColor: WidgetStatePropertyAll(accentOnPrimary),
        side: BorderSide(color: subtleText, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      tabBarTheme: TabBarThemeData(
        dividerColor: lineColor,
        indicatorColor: accent,
        labelColor: primaryText,
        unselectedLabelColor: muted,
        indicatorSize: TabBarIndicatorSize.label,
      ),
      expansionTileTheme: ExpansionTileThemeData(
        textColor: muted,
        collapsedTextColor: muted,
        iconColor: muted,
        collapsedIconColor: muted,
        shape: const Border(),
        collapsedShape: const Border(),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: accent,
        linearTrackColor: lineColor,
        linearMinHeight: 4,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: panelElevated,
        contentTextStyle: TextStyle(
          color: primaryText,
          fontSize: 13,
          fontFamilyFallback: _fontFallback,
        ),
        shape: RoundedRectangleBorder(
          side: BorderSide(color: lineStrong),
          borderRadius: BorderRadius.circular(10),
        ),
      ),
      scrollbarTheme: ScrollbarThemeData(
        thumbColor: WidgetStateProperty.resolveWith((states) {
          if (states.contains(WidgetState.hovered)) {
            return muted.withValues(alpha: 0.65);
          }
          return subtleText.withValues(alpha: 0.45);
        }),
        radius: const Radius.circular(4),
        thickness: WidgetStatePropertyAll(6),
      ),
    );
    return base.copyWith(
      textTheme: base.textTheme
          .apply(
            bodyColor: primaryText,
            displayColor: primaryText,
            fontFamilyFallback: _fontFallback,
          )
          .copyWith(
            bodyMedium: TextStyle(
              color: primaryText,
              fontSize: 13,
              height: 1.4,
              fontFamilyFallback: _fontFallback,
            ),
            bodySmall: TextStyle(
              color: muted,
              fontSize: 11,
              height: 1.35,
              fontFamilyFallback: _fontFallback,
            ),
            labelLarge: TextStyle(
              color: primaryText,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              fontFamilyFallback: _fontFallback,
            ),
          ),
    );
  }
}
