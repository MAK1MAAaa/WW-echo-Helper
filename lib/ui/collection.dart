import 'package:material_ui/material_ui.dart';

import '../data/library.dart';
import '../domain/scoring.dart';
import 'components.dart';

typedef SlotTarget = ({int characterId, String presetFile, int index});
typedef LibraryMutation = Library Function(Library current);

List<String?> slotsFor(Library library, int characterId, String presetFile) =>
    library.loadouts
        .where(
          (loadout) =>
              loadout.characterId == characterId &&
              loadout.presetFile == presetFile,
        )
        .firstOrNull
        ?.slots ??
    List<String?>.filled(5, null);

Library equipEcho(Library library, SlotTarget slot, String? echoId) {
  final slots = [...slotsFor(library, slot.characterId, slot.presetFile)];
  slots[slot.index] = echoId;
  return library.copyWith(
    loadouts: [
      for (final loadout in library.loadouts)
        if (loadout.characterId != slot.characterId ||
            loadout.presetFile != slot.presetFile)
          loadout,
      if (slots.any((id) => id != null))
        Loadout(
          characterId: slot.characterId,
          presetFile: slot.presetFile,
          slots: slots,
        ),
    ],
  );
}

class CollectionPage extends StatefulWidget {
  const CollectionPage({
    super.key,
    required this.catalog,
    required this.library,
    required this.canEdit,
    required this.onMutate,
    required this.onCreate,
    required this.onEdit,
  });

  final EchoCatalog catalog;
  final Library library;
  final bool canEdit;
  final Future<bool> Function(LibraryMutation) onMutate;
  final void Function(SlotTarget?, int maxCost, String attr) onCreate;
  final void Function(Echo, String attr) onEdit;

  @override
  State<CollectionPage> createState() => _CollectionPageState();
}

class _CollectionPageState extends State<CollectionPage> {
  late Character _character;
  late ScoringPreset _preset;

  @override
  void initState() {
    super.initState();
    _character = initialCharacter(widget.catalog);
    _preset = _character.presets.first;
  }

  SlotTarget _slot(int index) =>
      (characterId: _character.id, presetFile: _preset.file, index: index);

  @override
  Widget build(BuildContext context) {
    final slotIds = slotsFor(widget.library, _character.id, _preset.file);
    final byId = {for (final echo in widget.library.echoes) echo.id: echo};
    final equipped = slotIds.map((id) => byId[id]).toList();
    final total = scoreLoadout(_preset, equipped, _character.attr);
    final usedCost = equipped.fold(0, (sum, echo) => sum + (echo?.cost ?? 0));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final fields = CharacterFields(
                    catalog: widget.catalog,
                    character: _character,
                    preset: _preset,
                    onChanged: (character, preset) => setState(() {
                      _character = character;
                      _preset = preset;
                    }),
                  );
                  final score = _LoadoutTotal(total, usedCost);
                  if (constraints.maxWidth < 640) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [fields, const SizedBox(height: 10), score],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: fields),
                      const SizedBox(width: 20),
                      score,
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              GridFields([
                for (final (index, echo) in equipped.indexed)
                  _EchoSlot(
                    index: index,
                    echo: echo,
                    score: total.entries[index],
                    choices: [
                      for (final item in widget.library.echoes)
                        if ((item.id == echo?.id ||
                                !slotIds.contains(item.id)) &&
                            usedCost - (echo?.cost ?? 0) + item.cost <= 12)
                          item,
                    ],
                    canEdit: widget.canEdit,
                    onNew: usedCost < 12
                        ? () => widget.onCreate(
                            _slot(index),
                            12 - usedCost,
                            _character.attr,
                          )
                        : null,
                    onEquip: (id) => widget.onMutate(
                      (current) => equipEcho(current, _slot(index), id),
                    ),
                  ),
              ], minimumWidth: 130),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SectionHeading(
                '声骸库 · ${widget.library.echoes.length}',
                trailing: FilledButton.icon(
                  onPressed: widget.canEdit
                      ? () => widget.onCreate(null, 4, _character.attr)
                      : null,
                  icon: const Icon(Icons.add, size: 15),
                  label: const Text('新建声骸'),
                ),
              ),
              if (widget.library.echoes.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 22),
                  child: Center(
                    child: Text('声骸库为空', style: TextStyle(color: muted)),
                  ),
                )
              else
                for (final echo in widget.library.echoes)
                  _LibraryRow(
                    echo: echo,
                    score: scoreSavedEcho(_preset, echo, _character.attr),
                    onEdit: widget.canEdit
                        ? () => widget.onEdit(echo, _character.attr)
                        : null,
                  ),
            ],
          ),
        ),
      ],
    );
  }
}

class _LoadoutTotal extends StatelessWidget {
  const _LoadoutTotal(this.total, this.usedCost);

  final LoadoutScore total;
  final int usedCost;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('角色总分', style: TextStyle(color: muted, fontSize: 11)),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                total.score.toStringAsFixed(2),
                style: const TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(width: 5),
              const Text('/ 250', style: TextStyle(color: muted)),
              const SizedBox(width: 6),
              GradeChip(total.grade),
            ],
          ),
        ],
      ),
      const SizedBox(width: 14),
      Container(
        padding: const EdgeInsets.only(left: 12),
        decoration: const BoxDecoration(
          border: Border(left: BorderSide(color: lineColor)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('COST', style: TextStyle(color: muted, fontSize: 11)),
            Text(
              '$usedCost / 12',
              style: const TextStyle(
                color: accent,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
          ],
        ),
      ),
    ],
  );
}

class _EchoSlot extends StatelessWidget {
  const _EchoSlot({
    required this.index,
    required this.echo,
    required this.score,
    required this.choices,
    required this.canEdit,
    required this.onNew,
    required this.onEquip,
  });

  final int index;
  final Echo? echo;
  final EchoScore? score;
  final List<Echo> choices;
  final bool canEdit;
  final VoidCallback? onNew;
  final ValueChanged<String?> onEquip;

  @override
  Widget build(BuildContext context) {
    final current = echo;
    final rating = score;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: current == null ? fieldColor : const Color(0xff192b29),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: lineColor),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                '槽位 ${index + 1}',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
              if (current != null) GradeChip('${current.cost}C'),
            ],
          ),
          SizedBox(
            height: 74,
            child: current == null
                ? Center(
                    child: TextButton.icon(
                      onPressed: canEdit ? onNew : null,
                      icon: const Icon(Icons.add, size: 16),
                      label: const Text('新建并装备'),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        echoTitle(current),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.bold),
                      ),
                      Text(
                        '${statTitle(current.primary)} ${statText(StatValue(current.primary, current.mainValue))}',
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(color: muted, fontSize: 11),
                      ),
                      if (rating != null)
                        Row(
                          children: [
                            Text(
                              rating.score.toStringAsFixed(2),
                              style: const TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const SizedBox(width: 5),
                            GradeChip(rating.grade),
                          ],
                        ),
                    ],
                  ),
          ),
          CompactSelect<String>(
            value: current?.id ?? '',
            choices: {
              '': current == null ? '从声骸库选择' : '卸下声骸',
              for (final item in choices)
                item.id: '${item.cost}C · ${echoTitle(item)}',
            },
            onChanged: !canEdit
                ? null
                : (id) => onEquip(id.isEmpty ? null : id),
          ),
        ],
      ),
    );
  }
}

class _LibraryRow extends StatelessWidget {
  const _LibraryRow({
    required this.echo,
    required this.score,
    required this.onEdit,
  });

  final Echo echo;
  final EchoScore score;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 5),
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
    decoration: BoxDecoration(
      color: fieldColor,
      borderRadius: BorderRadius.circular(7),
      border: Border.all(color: lineColor),
    ),
    child: Row(
      children: [
        GradeChip('${echo.cost}C'),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(echoTitle(echo), overflow: TextOverflow.ellipsis),
              Text(
                '${statTitle(echo.primary)} ${statText(StatValue(echo.primary, echo.mainValue))} · ${echo.sub.length} 条副词条',
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 11, color: muted),
              ),
            ],
          ),
        ),
        Text(
          score.score.toStringAsFixed(2),
          style: const TextStyle(color: accent, fontWeight: FontWeight.bold),
        ),
        const SizedBox(width: 7),
        GradeChip(score.grade),
        const SizedBox(width: 7),
        OutlinedButton(onPressed: onEdit, child: const Text('编辑')),
      ],
    ),
  );
}
