import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../domain/scoring.dart';

const appBackground = Color(0xff10161a);
const panelColor = Color(0xff172023);
const fieldColor = Color(0xff10191d);
const lineColor = Color(0xff314244);
const accent = Color(0xff95e2c6);
const muted = Color(0xffa4b4b1);
const lightText = Color(0xffe9efed);
const warningText = Color(0xfff2d7ad);

ThemeData buildEchoTheme() {
  const outline = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(7)),
    borderSide: BorderSide(color: lineColor),
  );
  final theme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    scaffoldBackgroundColor: appBackground,
    colorScheme: const ColorScheme.dark(
      primary: accent,
      onPrimary: Color(0xff132a23),
      surface: panelColor,
      onSurface: lightText,
      onSurfaceVariant: muted,
      outline: lineColor,
      error: Color(0xffffbdab),
    ),
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    inputDecorationTheme: const InputDecorationTheme(
      isDense: true,
      filled: true,
      fillColor: fieldColor,
      contentPadding: EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      border: outline,
      enabledBorder: outline,
      hintStyle: TextStyle(color: muted, fontSize: 12),
    ),
    dividerTheme: const DividerThemeData(color: lineColor, space: 20),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        side: const BorderSide(color: lineColor),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(0, 32),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
    ),
  );
  return theme.copyWith(
    textTheme: theme.textTheme.copyWith(
      bodyMedium: const TextStyle(color: lightText, fontSize: 13),
      bodySmall: const TextStyle(color: muted, fontSize: 11),
      labelLarge: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child, this.tint = panelColor});

  final Widget child;
  final Color tint;

  @override
  Widget build(BuildContext context) => Material(
    color: tint,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: lineColor),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Padding(padding: const EdgeInsets.all(14), child: child),
  );
}

class SectionHeading extends StatelessWidget {
  const SectionHeading(this.title, {super.key, this.trailing});

  final String title;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 7),
    child: Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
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
      Text(label, style: const TextStyle(color: muted, fontSize: 12)),
      const SizedBox(height: 4),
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
  });

  final T value;
  final Map<T, String> choices;
  final ValueChanged<T>? onChanged;

  @override
  Widget build(BuildContext context) => Container(
    height: 34,
    padding: const EdgeInsets.symmetric(horizontal: 9),
    decoration: BoxDecoration(
      color: fieldColor,
      border: Border.all(color: lineColor),
      borderRadius: BorderRadius.circular(7),
    ),
    child: DropdownButtonHideUnderline(
      child: DropdownButton<T>(
        value: value,
        isExpanded: true,
        isDense: true,
        dropdownColor: panelColor,
        menuMaxHeight: 380,
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(color: lightText, fontSize: 12),
        items: [
          for (final item in choices.entries)
            DropdownMenuItem(
              value: item.key,
              child: Text(item.value, overflow: TextOverflow.ellipsis),
            ),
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

class GridFields extends StatelessWidget {
  const GridFields(this.fields, {super.key, this.minimumWidth = 106});

  final List<Widget> fields;
  final double minimumWidth;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      const gap = 8.0;
      final columns = ((constraints.maxWidth + gap) / (minimumWidth + gap))
          .floor()
          .clamp(1, fields.length);
      final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
      return Wrap(
        spacing: gap,
        runSpacing: gap,
        children: [
          for (final field in fields) SizedBox(width: width, child: field),
        ],
      );
    },
  );
}

class GradeChip extends StatelessWidget {
  const GradeChip(this.grade, {super.key});

  final String grade;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: grade == 'SSS' ? const Color(0xff493b28) : const Color(0xff223a33),
      border: Border.all(color: lineColor),
      borderRadius: BorderRadius.circular(5),
    ),
    child: Text(
      grade,
      style: TextStyle(
        color: grade == 'SSS' ? warningText : accent,
        fontSize: 11,
      ),
    ),
  );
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

class CharacterFields extends StatelessWidget {
  const CharacterFields({
    super.key,
    required this.catalog,
    required this.character,
    required this.preset,
    required this.onChanged,
  });

  final EchoCatalog catalog;
  final Character character;
  final ScoringPreset preset;
  final void Function(Character, ScoringPreset) onChanged;

  @override
  Widget build(BuildContext context) => GridFields([
    FieldLabel(
      '角色',
      CompactSelect(
        value: character.id,
        choices: {
          for (final option in catalog.characters)
            option.id: '${option.name} · ${option.attr}',
        },
        onChanged: (id) {
          final option = catalog.characters.firstWhere((item) => item.id == id);
          onChanged(option, option.presets.first);
        },
      ),
    ),
    FieldLabel(
      '评分预设',
      CompactSelect(
        value: preset.file,
        choices: {
          for (final option in character.presets) option.file: option.name,
        },
        onChanged: (file) => onChanged(
          character,
          character.presets.firstWhere((item) => item.file == file),
        ),
      ),
    ),
  ]);
}

Character initialCharacter(EchoCatalog catalog) =>
    catalog.characters.firstWhere(
      (item) => item.id == 1102,
      orElse: () => catalog.characters.first,
    );
