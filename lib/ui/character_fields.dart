import 'package:material_ui/material_ui.dart';

import '../domain/scoring.dart';
import 'components.dart';

class CharacterFields extends StatelessWidget {
  const CharacterFields({
    super.key,
    required this.catalog,
    required this.character,
    required this.preset,
    required this.onChanged,
    this.characterKey,
    this.presetKey,
    this.availableWidth,
  });

  final EchoCatalog catalog;
  final Character character;
  final ScoringPreset preset;
  final void Function(Character, ScoringPreset) onChanged;
  final Key? characterKey;
  final Key? presetKey;
  final double? availableWidth;

  Future<void> _pickCharacter(BuildContext context) async {
    final selected = await showDialog<Character>(
      context: context,
      builder: (context) => _CharacterPicker(
        characters: catalog.characters,
        selectedId: character.id,
      ),
    );
    if (!context.mounted || selected == null || selected.id == character.id) {
      return;
    }
    onChanged(selected, selected.presets.first);
  }

  @override
  Widget build(BuildContext context) => GridFields(
    [
      FieldLabel(
        '角色',
        SizedBox(
          height: 39,
          child: OutlinedButton(
            key: characterKey,
            style: OutlinedButton.styleFrom(
              backgroundColor: context.colors.fieldColor,
              padding: const EdgeInsets.symmetric(horizontal: 11),
            ),
            onPressed: () => _pickCharacter(context),
            child: Row(
              children: [
                Icon(
                  elementIcon(character.attr),
                  color: context.colors.elementColor(character.attr),
                  size: 17,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${character.name} · ${character.attr}',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                Icon(Icons.search, size: 17, color: context.colors.muted),
              ],
            ),
          ),
        ),
      ),
      FieldLabel(
        '评分预设',
        CompactSelect<String>(
          key: presetKey,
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
    ],
    minimumWidth: 140,
    availableWidth: availableWidth,
  );
}

class _CharacterPicker extends StatefulWidget {
  const _CharacterPicker({required this.characters, required this.selectedId});

  final List<Character> characters;
  final int selectedId;

  @override
  State<_CharacterPicker> createState() => _CharacterPickerState();
}

class _CharacterPickerState extends State<_CharacterPicker> {
  final _search = TextEditingController();
  String _attribute = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final narrow = MediaQuery.sizeOf(context).width < 400;
    final query = _search.text.trim().toLowerCase();
    final terms = query.split(RegExp(r'\s+'));
    final matches = [
      for (final character in widget.characters)
        if ((_attribute.isEmpty || character.attr == _attribute) &&
            terms.every(
              (term) =>
                  character.name.toLowerCase().contains(term) ||
                  character.attr.contains(term),
            ))
          character,
    ];
    return PickerDialog(
      title: '选择角色',
      content: SizedBox(
        width: 400,
        height: (MediaQuery.sizeOf(context).height * .5).clamp(180, 350),
        child: Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('character-search'),
                    controller: _search,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: '搜索角色',
                      prefixIcon: const Icon(Icons.search, size: 16),
                      suffixIcon: _search.text.isEmpty
                          ? null
                          : IconButton(
                              tooltip: '清除搜索',
                              icon: const Icon(Icons.close, size: 16),
                              onPressed: () => setState(_search.clear),
                            ),
                    ),
                    onChanged: (_) => setState(() {}),
                    onSubmitted: (value) {
                      if (matches.isNotEmpty &&
                          (value.trim().isNotEmpty || matches.length == 1)) {
                        Navigator.of(context).pop(matches.first);
                      }
                    },
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: narrow ? 92 : 106,
                  child: CompactSelect<String>(
                    key: const ValueKey('character-attribute-filter'),
                    dense: narrow,
                    value: _attribute,
                    choices: {
                      '': '全部属性',
                      for (final character in widget.characters)
                        character.attr: character.attr,
                    },
                    onChanged: (value) => setState(() => _attribute = value),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Expanded(
              child: matches.isEmpty
                  ? const Center(child: Text('未找到匹配的角色'))
                  : ListView.builder(
                      key: ValueKey((query, _attribute)),
                      itemCount: matches.length,
                      itemBuilder: (context, index) {
                        final character = matches[index];
                        return ListTile(
                          key: ValueKey('character-${character.id}'),
                          dense: true,
                          selected: character.id == widget.selectedId,
                          title: Text(
                            character.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          trailing: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.elementBg(character.attr),
                              border: Border.all(
                                color: colors
                                    .elementColor(character.attr)
                                    .withValues(alpha: 0.45),
                              ),
                              borderRadius: BorderRadius.circular(5),
                            ),
                            child: Text(
                              character.attr,
                              style: TextStyle(
                                color: colors.elementColor(character.attr),
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          onTap: () => Navigator.of(context).pop(character),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
