import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:material_ui/material_ui.dart';

import '../data/echo_encyclopedia.dart';
import '../data/library.dart';
import '../domain/character_stats.dart';
import '../domain/loadout_effects.dart';
import '../domain/scoring.dart';
import '../domain/weapon_catalog.dart';
import 'character_fields.dart';
import 'character_panel.dart';
import 'components.dart';
import 'echo_preview.dart';
import 'weapon_picker.dart';

typedef SlotTarget = ({int characterId, String presetFile, int index});
typedef LibraryMutation = Library Function(Library current);

Loadout? _loadoutFor(Library library, int characterId, String presetFile) =>
    library.loadouts
        .where(
          (loadout) =>
              loadout.characterId == characterId &&
              loadout.presetFile == presetFile,
        )
        .firstOrNull;

Library equipEcho(Library library, SlotTarget slot, String? echoId) {
  final loadout = _loadoutFor(library, slot.characterId, slot.presetFile);
  final slots = [...(loadout?.slots ?? List<String?>.filled(5, null))];
  slots[slot.index] = echoId;
  return _saveLoadout(
    library,
    Loadout(
      characterId: slot.characterId,
      presetFile: slot.presetFile,
      slots: slots,
      weaponId: loadout?.weaponId,
    ),
  );
}

Library _saveLoadout(Library library, Loadout updated) => library.copyWith(
  loadouts: [
    for (final loadout in library.loadouts)
      if (loadout.characterId != updated.characterId ||
          loadout.presetFile != updated.presetFile)
        loadout,
    if (updated.weaponId != null || updated.slots.any((id) => id != null))
      updated,
  ],
);

class CollectionPage extends StatelessWidget {
  const CollectionPage({
    super.key,
    required this.catalog,
    required this.encyclopedia,
    required this.characterStats,
    required this.weapons,
    required this.loadoutEffects,
    required this.library,
    required this.character,
    required this.preset,
    required this.canEdit,
    required this.onSelectionChanged,
    required this.onMutate,
  });

  final EchoCatalog catalog;
  final EchoEncyclopedia encyclopedia;
  final CharacterStatsCatalog characterStats;
  final WeaponCatalog weapons;
  final LoadoutEffectsCatalog loadoutEffects;
  final Library library;
  final Character character;
  final ScoringPreset preset;
  final bool canEdit;
  final void Function(Character, ScoringPreset) onSelectionChanged;
  final Future<bool> Function(LibraryMutation) onMutate;

  SlotTarget _slot(int index) =>
      (characterId: character.id, presetFile: preset.file, index: index);

  String? _signatureOwner(Weapon weapon) {
    final ownerId = weapon.signatureCharacterId;
    if (ownerId == null) return null;
    return catalog.characters
        .where((role) => role.id == ownerId)
        .firstOrNull
        ?.name;
  }

  Future<void> _chooseWeapon(BuildContext context, String? currentId) async {
    final weaponId = await showWeaponPicker(
      context,
      weapons: weapons.forCharacter(character.id),
      selectedId: currentId,
      signatureOwner: _signatureOwner,
      skills: loadoutEffects.weapons,
    );
    if (!context.mounted || weaponId == null || weaponId == currentId) return;
    await onMutate((current) {
      final loadout = _loadoutFor(current, character.id, preset.file);
      return _saveLoadout(
        current,
        Loadout(
          characterId: character.id,
          presetFile: preset.file,
          slots: loadout?.slots ?? List<String?>.filled(5, null),
          weaponId: weaponId.isEmpty ? null : weaponId,
        ),
      );
    });
  }

  String? _setName(Echo echo) =>
      echo.setName ??
      (echo.setId == null
          ? encyclopedia.defaultSetName(echo)
          : encyclopedia.sets[echo.setId]?.name);

  @override
  Widget build(BuildContext context) {
    final loadout = _loadoutFor(library, character.id, preset.file);
    final slotIds = loadout?.slots ?? List<String?>.filled(5, null);
    final weaponType = weapons.characterTypes[character.id];
    final assignedWeapon = weapons.byId[loadout?.weaponId];
    final weapon = assignedWeapon?.type == weaponType ? assignedWeapon : null;
    final byId = {for (final echo in library.echoes) echo.id: echo};
    final equipped = slotIds.map((id) => byId[id]).toList();
    final total = scoreLoadout(preset, equipped, character.attr);
    final usedCost = equipped.fold(0, (sum, echo) => sum + (echo?.cost ?? 0));
    final stats = characterStats.byId[character.id];
    final effects = loadoutEffects.forLoadout(
      character,
      weapon,
      equipped,
      encyclopedia,
    );
    final echoEffects = {
      for (final owner in effects)
        if (owner.source == EffectSource.echo) owner.id: owner,
    };
    final setEffects = {
      for (final owner in effects)
        if (owner.source == EffectSource.sonata) owner.id: owner,
    };
    final setNames = {
      for (final echo in library.echoes) echo.id: _setName(echo),
    };
    final signatureOwner = weapon == null ? null : _signatureOwner(weapon);
    final weaponButton = OutlinedButton(
      key: const ValueKey('loadout-weapon-picker'),
      onPressed: !canEdit || (weaponType == null && loadout?.weaponId == null)
          ? null
          : () => _chooseWeapon(context, loadout?.weaponId),
      child: Row(
        children: [
          Expanded(
            child: weapon == null
                ? Text(loadout?.weaponId != null ? '已保存的武器不可用' : '选择武器')
                : WeaponName(weapon: weapon, signatureOwner: signatureOwner),
          ),
          const SizedBox(width: 6),
          const Icon(Icons.swap_horiz, size: 16),
        ],
      ),
    );
    final characterColumn = Column(
      key: const ValueKey('loadout-character-column'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              CharacterFields(
                catalog: catalog,
                character: character,
                preset: preset,
                characterKey: const ValueKey('select-loadout-character'),
                onChanged: onSelectionChanged,
              ),
              const SizedBox(height: 12),
              Text(
                weaponType == null ? '武器' : '武器 · $weaponType',
                style: const TextStyle(color: muted, fontSize: 11),
              ),
              const SizedBox(height: 4),
              if (weapon == null)
                weaponButton
              else
                WeaponHoverPreview(
                  weapon: weapon,
                  signatureOwner: signatureOwner,
                  skills: loadoutEffects.weapons[weapon.id] ?? const [],
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      weaponButton,
                      const SizedBox(height: 7),
                      WeaponStatsLine(weapon: weapon),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        CharacterPanelView(
          key: ValueKey((character.id, preset.file)),
          character: character,
          preset: preset,
          effects: effects,
          panel: stats == null
              ? null
              : calculateCharacterPanel(stats, equipped, weapon: weapon),
        ),
      ],
    );
    final echoColumn = Panel(
      key: const ValueKey('loadout-echo-column'),
      child: _LoadoutGrid([
        _LoadoutTotal(
          total: total,
          usedCost: usedCost,
          equippedCount: equipped.whereType<Echo>().length,
        ),
        for (final (index, echo) in equipped.indexed)
          _EchoSlot(
            index: index,
            echo: echo,
            score: total.entries[index],
            setNames: setNames,
            preset: preset,
            attr: character.attr,
            choices: [
              for (final item in library.echoes)
                if ((item.id == echo?.id || !slotIds.contains(item.id)) &&
                    usedCost - (echo?.cost ?? 0) + item.cost <= 12)
                  item,
            ],
            canEdit: canEdit,
            onPreview: echo == null
                ? null
                : () => showEchoPreview(
                    context,
                    characterName: character.name,
                    slot: index + 1,
                    echo: echo,
                    score: total.entries[index],
                    setName: setNames[echo.id],
                    effects: [
                      ?echoEffects[echo.id],
                      ?setEffects[encyclopedia.setOf(echo)?.id],
                    ],
                    preset: preset,
                    attr: character.attr,
                  ),
            onEquip: (id) =>
                onMutate((current) => equipEcho(current, _slot(index), id)),
          ),
      ]),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 800) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [characterColumn, const SizedBox(height: 10), echoColumn],
          );
        }
        final characterWidth = (constraints.maxWidth * .38).clamp(310.0, 420.0);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: characterWidth, child: characterColumn),
            const SizedBox(width: 12),
            Expanded(child: echoColumn),
          ],
        );
      },
    );
  }
}

const _loadoutColumns = 3;
const _loadoutCardGap = 8.0;

class _LoadoutGrid extends StatelessWidget {
  const _LoadoutGrid(this.cards);

  final List<Widget> cards;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final textScale = MediaQuery.textScalerOf(context).scale(13) / 13;
      final minimumWidth =
          _loadoutColumns * 144.0 * textScale +
          (_loadoutColumns - 1) * _loadoutCardGap;
      final grid = SizedBox(
        width: math.max(minimumWidth, constraints.maxWidth),
        child: _LoadoutCards(
          minimumCardHeight: 70 + 234 * textScale,
          children: cards,
        ),
      );
      return constraints.maxWidth < minimumWidth
          ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: grid)
          : grid;
    },
  );
}

class _LoadoutCards extends MultiChildRenderObjectWidget {
  const _LoadoutCards({
    required this.minimumCardHeight,
    required super.children,
  });

  final double minimumCardHeight;

  @override
  _RenderLoadoutCards createRenderObject(BuildContext context) =>
      _RenderLoadoutCards(minimumCardHeight);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderLoadoutCards renderObject,
  ) {
    renderObject.minimumCardHeight = minimumCardHeight;
  }
}

class _LoadoutCardParentData extends ContainerBoxParentData<RenderBox> {}

class _RenderLoadoutCards extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _LoadoutCardParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _LoadoutCardParentData> {
  _RenderLoadoutCards(this._minimumCardHeight);

  double _minimumCardHeight;

  set minimumCardHeight(double value) {
    if (_minimumCardHeight == value) return;
    _minimumCardHeight = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _LoadoutCardParentData) {
      child.parentData = _LoadoutCardParentData();
    }
  }

  Size _cardSize(double width) {
    final cardWidth =
        (width - (_loadoutColumns - 1) * _loadoutCardGap) / _loadoutColumns;
    var cardHeight = _minimumCardHeight;
    // 两行使用同一个内容高度，词条换行时整组卡片一起增高。
    for (final child in getChildrenAsList()) {
      cardHeight = math.max(cardHeight, child.getMaxIntrinsicHeight(cardWidth));
    }
    return Size(cardWidth, cardHeight.ceilToDouble());
  }

  Size _gridSize(BoxConstraints constraints, Size card) {
    final rows = (childCount / _loadoutColumns).ceil();
    final height = rows * card.height + math.max(0, rows - 1) * _loadoutCardGap;
    return constraints.constrain(Size(constraints.maxWidth, height));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _gridSize(constraints, _cardSize(constraints.maxWidth));

  @override
  void performLayout() {
    final card = _cardSize(constraints.maxWidth);
    size = _gridSize(constraints, card);
    final cardConstraints = BoxConstraints.tight(card);
    for (final (index, child) in getChildrenAsList().indexed) {
      child.layout(cardConstraints);
      final data = child.parentData! as _LoadoutCardParentData;
      data.offset = Offset(
        (index % _loadoutColumns) * (card.width + _loadoutCardGap),
        (index ~/ _loadoutColumns) * (card.height + _loadoutCardGap),
      );
    }
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class _LoadoutTotal extends StatelessWidget {
  const _LoadoutTotal({
    required this.total,
    required this.usedCost,
    required this.equippedCount,
  });

  final LoadoutScore total;
  final int usedCost;
  final int equippedCount;

  @override
  Widget build(BuildContext context) => _LoadoutCard(
    key: const ValueKey('loadout-summary-card'),
    color: const Color(0xff203832),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('角色总分', style: TextStyle(color: muted)),
        const Spacer(),
        Text(
          total.score.toStringAsFixed(2),
          style: const TextStyle(
            color: accent,
            fontSize: 27,
            fontWeight: FontWeight.w700,
          ),
        ),
        Row(
          children: [
            const Text('/ 250', style: TextStyle(color: muted)),
            const SizedBox(width: 6),
            GradeChip(total.grade),
          ],
        ),
        const Spacer(),
        const Divider(),
        for (final (label, value) in [
          ('COST', '$usedCost / 12'),
          ('已装备', '$equippedCount / 5'),
        ])
          Row(
            children: [
              Expanded(
                child: Text(label, style: const TextStyle(color: muted)),
              ),
              Text(
                value,
                style: const TextStyle(
                  color: accent,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
      ],
    ),
  );
}

class _EchoSlot extends StatelessWidget {
  const _EchoSlot({
    required this.index,
    required this.echo,
    required this.score,
    required this.setNames,
    required this.preset,
    required this.attr,
    required this.choices,
    required this.canEdit,
    required this.onPreview,
    required this.onEquip,
  });

  final int index;
  final Echo? echo;
  final EchoScore? score;
  final Map<String, String?> setNames;
  final ScoringPreset preset;
  final String attr;
  final List<Echo> choices;
  final bool canEdit;
  final VoidCallback? onPreview;
  final ValueChanged<String?> onEquip;

  @override
  Widget build(BuildContext context) {
    final current = echo;
    final rating = score;
    return _LoadoutCard(
      key: ValueKey('loadout-slot-card-$index'),
      color: current == null ? fieldColor : const Color(0xff192b29),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: current == null
                ? Center(
                    child: Text(
                      '槽位 ${index + 1}',
                      style: const TextStyle(color: muted),
                    ),
                  )
                : Align(
                    alignment: Alignment.topCenter,
                    child: Tooltip(
                      message: '预览槽位 ${index + 1} 的声骸',
                      child: InkWell(
                        key: ValueKey('preview-echo-slot-$index'),
                        onTap: onPreview,
                        borderRadius: BorderRadius.circular(4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    echoTitle(current),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                GradeChip('${current.cost}C'),
                              ],
                            ),
                            if (setNames[current.id] case final setName?)
                              Text(
                                setName,
                                style: const TextStyle(
                                  color: accent,
                                  fontSize: 11,
                                ),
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
                            const SizedBox(height: 5),
                            EchoStatDetails(
                              echo: current,
                              preset: preset,
                              attr: attr,
                              compact: true,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
          ),
          const SizedBox(height: 6),
          CompactSelect<String>(
            value: current?.id ?? '',
            choices: {
              '': current == null ? '从声骸库选择' : '卸下声骸',
              for (final item in choices)
                item.id: [
                  '${item.cost}C',
                  echoTitle(item),
                  ?setNames[item.id],
                ].join(' · '),
            },
            onChanged: !canEdit || (current == null && choices.isEmpty)
                ? null
                : (id) => onEquip(id.isEmpty ? null : id),
          ),
        ],
      ),
    );
  }
}

class _LoadoutCard extends StatelessWidget {
  const _LoadoutCard({
    required super.key,
    required this.color,
    required this.child,
  });

  final Color color;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    shape: RoundedRectangleBorder(
      side: const BorderSide(color: lineColor),
      borderRadius: BorderRadius.circular(8),
    ),
    child: Padding(padding: const EdgeInsets.all(8), child: child),
  );
}
