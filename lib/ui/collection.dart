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
import 'echo_inventory.dart';
import 'echo_preview.dart';
import 'weapon_picker.dart';

typedef SlotTarget = ({int characterId, String presetFile, int index});
typedef LibraryMutation = Library Function(Library current);

String _sonataWarning(SonataSlotConflict conflict) {
  final slots = conflict.conflictingSlots.map((slot) => slot + 1).join('、');
  return '与槽位 $slots 的「${conflict.speciesKey}」同种，在「${conflict.set.name}」中只计一件。'
      '异相与本体视为同种，其他前缀不受影响。';
}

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

  Future<void> _pickEchoForSlot(
    BuildContext context, {
    required int index,
    required Echo? current,
    required List<Echo> choices,
    required List<Echo?> equipped,
    required Map<String, String?> setNames,
    required int remainingCost,
  }) async {
    final duplicateWarnings = <String, String>{
      for (final echo in choices)
        if (loadoutEffects.sonataConflictForCandidate(
              echo,
              equipped,
              index,
              encyclopedia,
            )
            case final conflict?)
          echo.id: _sonataWarning(conflict),
    };
    final choice = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('选择槽位 ${index + 1} 声骸'),
        content: SizedBox(
          width: 760,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: context.colors.fieldColor,
                    border: Border.all(color: context.colors.lineColor),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 15,
                        color: context.colors.accent,
                      ),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          '本槽位可用 COST 上限 $remainingCost · 评分基于 ${character.name}（${preset.name}）',
                          style: TextStyle(
                            color: context.colors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                EchoInventoryView(
                  echoes: choices,
                  character: character,
                  preset: preset,
                  setNames: setNames,
                  duplicateWarnings: duplicateWarnings,
                  initialDescending: true,
                  heading: '可选声骸',
                  selectedId: current?.id,
                  onSelect: (echo) => Navigator.pop(context, echo.id),
                ),
              ],
            ),
          ),
        ),
        actions: [
          if (current != null)
            TextButton(
              key: const ValueKey('loadout-slot-clear'),
              onPressed: () => Navigator.pop(context, ''),
              child: const Text('卸下声骸'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('取消'),
          ),
        ],
      ),
    );
    if (!context.mounted || choice == null) return;
    final nextId = choice.isEmpty ? null : choice;
    if (nextId == current?.id) return;
    await onMutate((lib) => equipEcho(lib, _slot(index), nextId));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final loadout = _loadoutFor(library, character.id, preset.file);
    final slotIds = loadout?.slots ?? List<String?>.filled(5, null);
    final weaponType = weapons.characterTypes[character.id];
    final assignedWeapon = weapons.byId[loadout?.weaponId];
    final weapon = assignedWeapon?.type == weaponType ? assignedWeapon : null;
    final byId = {for (final echo in library.echoes) echo.id: echo};
    final equipped = slotIds.map((id) => byId[id]).toList();
    final duplicates = loadoutEffects.sonataDuplicates(equipped, encyclopedia);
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
      style: OutlinedButton.styleFrom(
        backgroundColor: colors.fieldColor,
        minimumSize: const Size(0, 47),
      ),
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
          Icon(Icons.swap_horiz, size: 18, color: colors.muted),
        ],
      ),
    );
    Widget buildCharacterColumn(double? width) {
      final topCard = Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CharacterFields(
              catalog: catalog,
              character: character,
              preset: preset,
              characterKey: const ValueKey('select-loadout-character'),
              availableWidth: width == null ? null : width - 30,
              onChanged: onSelectionChanged,
            ),
            const SizedBox(height: 12),
            Text(
              weaponType == null ? '武器' : '武器 · $weaponType',
              style: TextStyle(color: colors.muted, fontSize: 12.5),
            ),
            const SizedBox(height: 7),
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
      );
      final bottomCard = CharacterPanelView(
        key: ValueKey((character.id, preset.file)),
        character: character,
        preset: preset,
        effects: effects,
        panel: stats == null
            ? null
            : calculateCharacterPanel(stats, equipped, weapon: weapon),
      );
      if (width == null) {
        return Column(
          key: const ValueKey('loadout-character-column'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [topCard, const SizedBox(height: 14), bottomCard],
        );
      }
      return _StretchBottomColumn(
        key: const ValueKey('loadout-character-column'),
        gap: 14,
        top: topCard,
        bottom: bottomCard,
      );
    }

    Widget buildEchoColumn(double? width) => KeyedSubtree(
      key: const ValueKey('loadout-echo-column'),
      child: _LoadoutGrid(availableWidth: width, [
        _LoadoutTotal(
          total: total,
          usedCost: usedCost,
          equippedCount: equipped.whereType<Echo>().length,
          gradeThresholds: preset.gradeThresholds,
        ),
        for (final (index, echo) in equipped.indexed)
          () {
            final remainingCost = 12 - usedCost + (echo?.cost ?? 0);
            final conflict = duplicates[index];
            final sonataWarning = conflict == null
                ? null
                : _sonataWarning(conflict);
            final choices = [
              for (final item in library.echoes)
                if ((item.id == echo?.id || !slotIds.contains(item.id)) &&
                    item.cost <= remainingCost)
                  item,
            ];
            return _EchoSlot(
              index: index,
              echo: echo,
              score: total.entries[index],
              setNames: setNames,
              preset: preset,
              attr: character.attr,
              sonataWarning: sonataWarning,
              hasChoices: choices.isNotEmpty,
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
                      sonataWarning: sonataWarning,
                      effects: [
                        ?echoEffects[echo.id],
                        ?setEffects[encyclopedia.setOf(echo)?.id],
                      ],
                      preset: preset,
                      attr: character.attr,
                    ),
              onPick: () => _pickEchoForSlot(
                context,
                index: index,
                current: echo,
                choices: choices,
                equipped: equipped,
                setNames: setNames,
                remainingCost: remainingCost,
              ),
              onClear: () =>
                  onMutate((current) => equipEcho(current, _slot(index), null)),
            );
          }(),
      ]),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 800) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              buildCharacterColumn(null),
              const SizedBox(height: 10),
              buildEchoColumn(null),
            ],
          );
        }
        const columnGap = 16.0;
        final characterWidth = (constraints.maxWidth * .38).clamp(310.0, 420.0);
        final echoWidth = constraints.maxWidth - characterWidth - columnGap;
        return _EqualHeightRow(
          leftWidth: characterWidth,
          gap: columnGap,
          left: buildCharacterColumn(characterWidth),
          right: buildEchoColumn(echoWidth),
        );
      },
    );
  }
}

class _BoxParentData extends ContainerBoxParentData<RenderBox> {}

class _StretchBottomColumn extends MultiChildRenderObjectWidget {
  _StretchBottomColumn({
    super.key,
    required this.gap,
    required Widget top,
    required Widget bottom,
  }) : super(children: [top, bottom]);

  final double gap;

  @override
  _RenderStretchBottomColumn createRenderObject(BuildContext context) =>
      _RenderStretchBottomColumn(gap);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderStretchBottomColumn renderObject,
  ) {
    renderObject.gap = gap;
  }
}

class _RenderStretchBottomColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _BoxParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _BoxParentData> {
  _RenderStretchBottomColumn(this._gap);

  double _gap;

  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _BoxParentData) {
      child.parentData = _BoxParentData();
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final top = firstChild!;
    final bottom = lastChild!;
    final widthConstraints = BoxConstraints.tightFor(
      width: constraints.maxWidth,
    );
    final topSize = top.getDryLayout(widthConstraints);
    final bottomSize = bottom.getDryLayout(widthConstraints);
    final height = topSize.height + _gap + bottomSize.height;
    return Size(constraints.maxWidth, constraints.constrainHeight(height));
  }

  @override
  void performLayout() {
    final top = firstChild!;
    final bottom = lastChild!;
    final widthConstraints = BoxConstraints.tightFor(
      width: constraints.maxWidth,
    );
    top.layout(widthConstraints, parentUsesSize: true);
    final bottomStart = top.size.height + _gap;
    bottom.layout(
      constraints.deflate(EdgeInsets.only(top: bottomStart)),
      parentUsesSize: true,
    );
    (top.parentData! as _BoxParentData).offset = Offset.zero;
    (bottom.parentData! as _BoxParentData).offset = Offset(0, bottomStart);
    size = constraints.constrain(
      Size(constraints.maxWidth, bottomStart + bottom.size.height),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

class _EqualHeightRow extends MultiChildRenderObjectWidget {
  _EqualHeightRow({
    required this.leftWidth,
    required this.gap,
    required Widget left,
    required Widget right,
  }) : super(children: [left, right]);

  final double leftWidth;
  final double gap;

  @override
  _RenderEqualHeightRow createRenderObject(BuildContext context) =>
      _RenderEqualHeightRow(leftWidth, gap);

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderEqualHeightRow renderObject,
  ) {
    renderObject
      ..leftWidth = leftWidth
      ..gap = gap;
  }
}

class _RenderEqualHeightRow extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _BoxParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _BoxParentData> {
  _RenderEqualHeightRow(this._leftWidth, this._gap);

  double _leftWidth;
  double _gap;

  set leftWidth(double value) {
    if (_leftWidth == value) return;
    _leftWidth = value;
    markNeedsLayout();
  }

  set gap(double value) {
    if (_gap == value) return;
    _gap = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _BoxParentData) {
      child.parentData = _BoxParentData();
    }
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final left = firstChild!;
    final right = lastChild!;
    final rightWidth = math.max(0.0, constraints.maxWidth - _leftWidth - _gap);
    final leftH = left
        .getDryLayout(BoxConstraints.tightFor(width: _leftWidth))
        .height;
    final rightH = right
        .getDryLayout(BoxConstraints.tightFor(width: rightWidth))
        .height;
    return Size(constraints.maxWidth, math.max(leftH, rightH));
  }

  @override
  void performLayout() {
    final left = firstChild!;
    final right = lastChild!;
    final rightWidth = math.max(0.0, constraints.maxWidth - _leftWidth - _gap);
    final rightH = right
        .getDryLayout(BoxConstraints.tightFor(width: rightWidth))
        .height;
    // 用卡片网格给出最小高度，左栏允许因字体取整或更换武器而继续增高。
    left.layout(
      BoxConstraints(
        minWidth: _leftWidth,
        maxWidth: _leftWidth,
        minHeight: rightH,
      ),
      parentUsesSize: true,
    );
    final height = left.size.height;
    right.layout(
      BoxConstraints.tightFor(width: rightWidth, height: height),
      parentUsesSize: true,
    );
    (left.parentData! as _BoxParentData).offset = Offset.zero;
    (right.parentData! as _BoxParentData).offset = Offset(_leftWidth + _gap, 0);
    size = Size(constraints.maxWidth, height);
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}

const _loadoutColumns = 3;
const _loadoutCardGap = 12.0;

class _LoadoutGrid extends StatelessWidget {
  const _LoadoutGrid(this.cards, {this.availableWidth});

  final List<Widget> cards;
  final double? availableWidth;

  Widget _buildForWidth(BuildContext context, double maxWidth) {
    final textScale = MediaQuery.textScalerOf(context).scale(13) / 13;
    final minimumWidth =
        _loadoutColumns * 144.0 * textScale +
        (_loadoutColumns - 1) * _loadoutCardGap;
    final grid = SizedBox(
      width: math.max(minimumWidth, maxWidth),
      child: _LoadoutCards(
        minimumCardHeight: 70 + 234 * textScale,
        children: cards,
      ),
    );
    return maxWidth < minimumWidth
        ? SingleChildScrollView(scrollDirection: Axis.horizontal, child: grid)
        : grid;
  }

  @override
  Widget build(BuildContext context) {
    if (availableWidth case final width?) {
      return _buildForWidth(context, width);
    }
    return LayoutBuilder(
      builder: (context, constraints) =>
          _buildForWidth(context, constraints.maxWidth),
    );
  }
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

  Size _cardSize(BoxConstraints constraints) {
    final cardWidth =
        (constraints.maxWidth - (_loadoutColumns - 1) * _loadoutCardGap) /
        _loadoutColumns;
    var cardHeight = _minimumCardHeight;
    // 两行使用同一个内容高度，词条换行或左栏更高时整组卡片一起增高。
    for (final child in getChildrenAsList()) {
      cardHeight = math.max(cardHeight, child.getMaxIntrinsicHeight(cardWidth));
    }
    final naturalHeight = cardHeight.ceilToDouble();
    final rows = (childCount / _loadoutColumns).ceil();
    if (constraints.hasTightHeight && rows > 0) {
      final totalGap = math.max(0, rows - 1) * _loadoutCardGap;
      final naturalGridHeight = rows * naturalHeight + totalGap;
      if (constraints.maxHeight > naturalGridHeight) {
        return Size(cardWidth, (constraints.maxHeight - totalGap) / rows);
      }
    }
    return Size(cardWidth, naturalHeight);
  }

  Size _gridSize(BoxConstraints constraints, Size card) {
    final rows = (childCount / _loadoutColumns).ceil();
    final height = rows * card.height + math.max(0, rows - 1) * _loadoutCardGap;
    return constraints.constrain(Size(constraints.maxWidth, height));
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) =>
      _gridSize(constraints, _cardSize(constraints));

  @override
  void performLayout() {
    final card = _cardSize(constraints);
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

String _nextGradeHint(
  LoadoutScore total,
  List<MapEntry<String, double>> thresholds,
) {
  for (final entry in thresholds.reversed) {
    final needed = entry.value * 250;
    if (total.score < needed) {
      final diff = needed - total.score;
      return total.score == 0
          ? '距 ${entry.key} 需 ${needed.toStringAsFixed(0)}'
          : '距 ${entry.key} 差 ${diff.toStringAsFixed(1)}';
    }
  }
  return '已达最高评级';
}

class _LoadoutTotal extends StatelessWidget {
  const _LoadoutTotal({
    required this.total,
    required this.usedCost,
    required this.equippedCount,
    required this.gradeThresholds,
  });

  final LoadoutScore total;
  final int usedCost;
  final int equippedCount;
  final List<MapEntry<String, double>> gradeThresholds;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final average = equippedCount == 0 ? 0.0 : total.score / equippedCount;
    final nextHint = _nextGradeHint(total, gradeThresholds);
    final totalRatio = (total.score / 250).clamp(0.0, 1.0);
    return _LoadoutCard(
      key: const ValueKey('loadout-summary-card'),
      color: colors.panelElevated,
      borderColor: colors.accentBorder,
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [colors.accentSoftBg, colors.panelColor],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '角色总分',
                  style: TextStyle(
                    color: colors.primaryText,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              GradeChip(total.grade),
            ],
          ),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.only(top: 2, bottom: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: [
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        alignment: Alignment.centerLeft,
                        child: Text(
                          total.score.toStringAsFixed(2),
                          style: TextStyle(
                            color: colors.accent,
                            fontSize: 31,
                            fontWeight: FontWeight.w700,
                            height: 1.05,
                            fontFeatures: tabularFigures,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '/ 250',
                      style: TextStyle(color: colors.muted, fontSize: 11.5),
                    ),
                  ],
                ),
                const SizedBox(height: 5),
                LinearProgressIndicator(
                  value: totalRatio,
                  minHeight: 4,
                  color: colors.accent,
                  backgroundColor: colors.lineColor,
                  borderRadius: BorderRadius.circular(3),
                ),
                const SizedBox(height: 4),
                Text(
                  nextHint,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: colors.muted,
                    fontSize: 10.5,
                    fontFeatures: tabularFigures,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text('槽位构成', style: TextStyle(color: colors.muted, fontSize: 11)),
              const Spacer(),
              Text(
                '均分 ${average.toStringAsFixed(1)}',
                style: TextStyle(
                  color: colors.primaryText,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  fontFeatures: tabularFigures,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (index, entry) in total.entries.indexed)
                  Expanded(
                    child: _SlotBar(slotIndex: index, score: entry),
                  ),
              ],
            ),
          ),
          const Divider(height: 14),
          _SummaryProgress(
            label: 'COST',
            valueText: '$usedCost / 12',
            progress: (usedCost / 12).clamp(0.0, 1.0),
          ),
          const SizedBox(height: 5),
          _SummaryProgress(
            label: '已装备',
            valueText: '$equippedCount / 5',
            progress: (equippedCount / 5).clamp(0.0, 1.0),
          ),
        ],
      ),
    );
  }
}

class _SlotBar extends StatelessWidget {
  const _SlotBar({required this.slotIndex, required this.score});

  final int slotIndex;
  final EchoScore? score;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final entry = score;
    final ratio = entry == null ? 0.0 : (entry.score / 50).clamp(0.0, 1.0);
    final gradeColor = entry == null
        ? null
        : colors.gradePalette(entry.grade).fg;
    final points = entry?.score.toStringAsFixed(2);
    // 柱顶线可能穿过标签，用与柱底相同的描边隔开文字和线条。
    final labelOutline = [
      Shadow(color: colors.fieldColor, offset: const Offset(-1, 0)),
      Shadow(color: colors.fieldColor, offset: const Offset(1, 0)),
      Shadow(color: colors.fieldColor, offset: const Offset(0, -1)),
      Shadow(color: colors.fieldColor, offset: const Offset(0, 1)),
    ];
    return Tooltip(
      message: entry == null
          ? '槽位 ${slotIndex + 1} · 未装备'
          : '槽位 ${slotIndex + 1} · $points 分 (${entry.grade})',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: ConstrainedBox(
              key: ValueKey('loadout-slot-bar-$slotIndex'),
              constraints: const BoxConstraints(minHeight: 72),
              child: Container(
                margin: const EdgeInsets.symmetric(horizontal: 2),
                clipBehavior: Clip.antiAlias,
                decoration: BoxDecoration(
                  color: colors.fieldColor,
                  border: Border.all(
                    color: entry == null ? colors.lineColor : colors.lineStrong,
                  ),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    if (gradeColor != null && ratio > 0)
                      FractionallySizedBox(
                        alignment: Alignment.bottomCenter,
                        heightFactor: ratio,
                        widthFactor: 1,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                gradeColor.withValues(alpha: 0.26),
                                gradeColor.withValues(alpha: 0.14),
                              ],
                            ),
                            border: Border(
                              top: BorderSide(color: gradeColor, width: 2),
                            ),
                          ),
                        ),
                      ),
                    Align(
                      alignment: entry == null
                          ? Alignment.center
                          : Alignment.bottomCenter,
                      child: Padding(
                        padding: EdgeInsets.fromLTRB(
                          1,
                          0,
                          1,
                          entry == null ? 0 : 3,
                        ),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: entry == null
                              ? Text(
                                  '—',
                                  style: TextStyle(color: colors.subtleText),
                                )
                              : Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      points!,
                                      style: TextStyle(
                                        color: colors.primaryText,
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: tabularFigures,
                                        shadows: labelOutline,
                                      ),
                                    ),
                                    Text(
                                      entry.grade,
                                      style: TextStyle(
                                        color: gradeColor,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                        shadows: labelOutline,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${slotIndex + 1}',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: entry == null ? colors.subtleText : colors.muted,
              fontSize: 10,
              fontFeatures: tabularFigures,
            ),
          ),
        ],
      ),
    );
  }
}

class _SummaryProgress extends StatelessWidget {
  const _SummaryProgress({
    required this.label,
    required this.valueText,
    required this.progress,
  });

  final String label;
  final String valueText;
  final double progress;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(color: context.colors.muted, fontSize: 11.5),
            ),
          ),
          Text(
            valueText,
            style: TextStyle(
              color: context.colors.accent,
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              fontFeatures: tabularFigures,
            ),
          ),
        ],
      ),
      const SizedBox(height: 3),
      LinearProgressIndicator(
        value: progress,
        minHeight: 3,
        color: context.colors.accent,
        backgroundColor: context.colors.lineColor,
        borderRadius: BorderRadius.circular(2),
      ),
    ],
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
    required this.sonataWarning,
    required this.hasChoices,
    required this.canEdit,
    required this.onPreview,
    required this.onPick,
    required this.onClear,
  });

  final int index;
  final Echo? echo;
  final EchoScore? score;
  final Map<String, String?> setNames;
  final ScoringPreset preset;
  final String attr;
  final String? sonataWarning;
  final bool hasChoices;
  final bool canEdit;
  final VoidCallback? onPreview;
  final VoidCallback onPick;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final current = echo;
    final rating = score;
    final setName = setNames[current?.id];
    final buttonStyle = OutlinedButton.styleFrom(
      minimumSize: const Size(0, 34),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    );
    return _LoadoutCard(
      key: ValueKey('loadout-slot-card-$index'),
      color: colors.panelColor,
      borderColor: sonataWarning != null
          ? colors.warningBorder
          : current == null
          ? colors.lineColor
          : colors.lineStrong,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: current == null
                ? InkWell(
                    onTap: canEdit && hasChoices ? onPick : null,
                    borderRadius: BorderRadius.circular(8),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Transform.rotate(
                            angle: math.pi / 4,
                            child: Container(
                              width: 40,
                              height: 40,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: hasChoices
                                    ? colors.accentSoftBg
                                    : colors.panelInset,
                                border: Border.all(
                                  color: hasChoices
                                      ? colors.accentBorder
                                      : colors.lineStrong,
                                ),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Transform.rotate(
                                angle: -math.pi / 4,
                                child: Icon(
                                  Icons.add_rounded,
                                  size: 22,
                                  color: hasChoices
                                      ? colors.accent
                                      : colors.subtleText,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 17),
                          Text(
                            '槽位 ${index + 1}',
                            style: TextStyle(
                              color: colors.primaryText,
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          if (index == 0) ...[
                            const SizedBox(height: 3),
                            Text(
                              '首位触发技能',
                              style: TextStyle(
                                color: colors.subtleText,
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                : Align(
                    alignment: Alignment.topCenter,
                    child: Tooltip(
                      message: sonataWarning ?? '预览槽位 ${index + 1} 的声骸',
                      child: InkWell(
                        key: ValueKey('preview-echo-slot-$index'),
                        onTap: onPreview,
                        borderRadius: BorderRadius.circular(6),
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
                                    style: TextStyle(
                                      color: colors.primaryText,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                GradeChip('${current.cost}C'),
                              ],
                            ),
                            if (setName != null || sonataWarning != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Wrap(
                                  spacing: 4,
                                  runSpacing: 3,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    if (setName != null)
                                      Text(
                                        setName,
                                        style: TextStyle(
                                          color: colors.accent,
                                          fontSize: 11,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    if (sonataWarning != null)
                                      Container(
                                        key: ValueKey(
                                          'loadout-slot-duplicate-$index',
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                          vertical: 1,
                                        ),
                                        decoration: BoxDecoration(
                                          color: colors.warningBg,
                                          border: Border.all(
                                            color: colors.warningBorder,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          '同种不计套装',
                                          style: TextStyle(
                                            color: colors.warningText,
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            if (rating != null)
                              Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Row(
                                  children: [
                                    Flexible(
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          rating.score.toStringAsFixed(2),
                                          style: TextStyle(
                                            color: colors.primaryText,
                                            fontSize: 19,
                                            fontWeight: FontWeight.w700,
                                            fontFeatures: tabularFigures,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    GradeChip(rating.grade),
                                  ],
                                ),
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
          if (current == null)
            OutlinedButton.icon(
              key: ValueKey('loadout-slot-picker-$index'),
              style: buttonStyle,
              onPressed: !canEdit || !hasChoices ? null : onPick,
              icon: const Icon(Icons.search, size: 14),
              label: const Text(
                '从声骸库选择',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: ValueKey('loadout-slot-picker-$index'),
                    style: buttonStyle,
                    onPressed: !canEdit ? null : onPick,
                    child: const Text(
                      '更换声骸',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                IconButton(
                  key: ValueKey('loadout-slot-clear-$index'),
                  tooltip: '卸下声骸',
                  icon: const Icon(Icons.close, size: 16),
                  constraints: const BoxConstraints.tightFor(
                    width: 32,
                    height: 34,
                  ),
                  padding: EdgeInsets.zero,
                  style: IconButton.styleFrom(
                    foregroundColor: colors.muted,
                    side: BorderSide(color: colors.lineStrong),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                  onPressed: !canEdit ? null : onClear,
                ),
              ],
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
    required this.borderColor,
    this.gradient,
  });

  final Color color;
  final Color borderColor;
  final Gradient? gradient;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: gradient == null ? color : Colors.transparent,
    elevation: 2,
    shadowColor: context.colors.panelShadow,
    shape: RoundedRectangleBorder(
      side: BorderSide(color: borderColor),
      borderRadius: BorderRadius.circular(13),
    ),
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: gradient == null ? null : color,
        gradient: gradient,
        borderRadius: BorderRadius.circular(13),
      ),
      child: Padding(padding: const EdgeInsets.all(12), child: child),
    ),
  );
}
