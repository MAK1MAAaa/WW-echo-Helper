import 'package:material_ui/material_ui.dart';

import '../data/echo_encyclopedia.dart';
import '../data/library.dart';
import '../domain/scoring.dart';
import 'character_fields.dart';
import 'components.dart';
import 'echo_inventory.dart';

class EchoWarehousePage extends StatelessWidget {
  const EchoWarehousePage({
    super.key,
    required this.library,
    required this.catalog,
    this.encyclopedia,
    required this.character,
    required this.preset,
    required this.onSelectionChanged,
    required this.onCreate,
    required this.onEdit,
  });

  final Library library;
  final EchoCatalog catalog;
  final EchoEncyclopedia? encyclopedia;
  final Character character;
  final ScoringPreset preset;
  final void Function(Character, ScoringPreset) onSelectionChanged;
  final VoidCallback? onCreate;
  final ValueChanged<Echo>? onEdit;

  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.all(22),
    child: EchoInventoryView(
      header: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CharacterFields(
            key: const ValueKey('warehouse-character-fields'),
            characterKey: const ValueKey('warehouse-character'),
            presetKey: const ValueKey('warehouse-preset'),
            catalog: catalog,
            character: character,
            preset: preset,
            onChanged: onSelectionChanged,
          ),
          const Divider(height: 36),
        ],
      ),
      echoes: library.echoes,
      encyclopedia: encyclopedia,
      character: character,
      preset: preset,
      onEdit: onEdit,
      trailing: FilledButton.icon(
        onPressed: onCreate,
        icon: const Icon(Icons.add_rounded, size: 18),
        label: const Text('新建声骸'),
      ),
    ),
  );
}
