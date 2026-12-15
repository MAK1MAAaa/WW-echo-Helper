import 'package:material_ui/material_ui.dart';

import '../domain/loadout_effects.dart';
import 'components.dart';

extension EffectSourceStyle on EffectSource {
  String get label => switch (this) {
    EffectSource.inherent => '固有技能',
    EffectSource.weapon => '武器技能',
    EffectSource.sonata => '合鸣套装',
    EffectSource.echo => '声骸技能',
    EffectSource.resonanceChain => '共鸣链',
  };

  String get tabLabel => switch (this) {
    EffectSource.inherent => '固有',
    EffectSource.weapon => '武器',
    EffectSource.sonata => '合鸣',
    EffectSource.echo => '声骸',
    EffectSource.resonanceChain => '共鸣链',
  };

  Color color(EchoPalette colors) => switch (this) {
    EffectSource.inherent => colors.statTierSFg,
    EffectSource.weapon =>
      colors.isDark ? const Color(0xFF6DD5FA) : const Color(0xFF006694),
    EffectSource.sonata => colors.statTierAFg,
    EffectSource.echo =>
      colors.isDark ? const Color(0xFFFF8EA8) : const Color(0xFFB02361),
    EffectSource.resonanceChain => colors.positiveColor,
  };
}

Future<({int resonanceLevel, Set<EffectTrigger> selected})?> showLoadoutEffects(
  BuildContext context, {
  required String characterName,
  required List<LoadoutEffectOwner> owners,
  required Set<EffectTrigger> selected,
  required int resonanceLevel,
}) => showDialog<({int resonanceLevel, Set<EffectTrigger> selected})>(
  context: context,
  builder: (context) =>
      _EffectsDialog(characterName, owners, selected, resonanceLevel),
);

class _EffectsDialog extends StatefulWidget {
  const _EffectsDialog(
    this.characterName,
    this.owners,
    this.selected,
    this.resonanceLevel,
  );

  final String characterName;
  final List<LoadoutEffectOwner> owners;
  final Set<EffectTrigger> selected;
  final int resonanceLevel;

  @override
  State<_EffectsDialog> createState() => _EffectsDialogState();
}

class _EffectsDialogState extends State<_EffectsDialog> {
  late final _selected = {...widget.selected};
  late int _resonanceLevel = widget.resonanceLevel;

  void _chooseResonanceLevel(int level) => setState(() {
    _resonanceLevel = level;
    _selected.retainAll({
      for (final owner in loadoutEffectsAtResonanceLevel(widget.owners, level))
        ...owner.triggersAtResonanceLevel(level),
    });
  });

  void _toggle(EffectTrigger trigger, bool value) => setState(() {
    if (!value) {
      _selected.remove(trigger);
      return;
    }
    if (trigger.exclusiveGroup != null) {
      _selected.removeWhere(
        (candidate) =>
            candidate.source == trigger.source &&
            candidate.ownerId == trigger.ownerId &&
            candidate.exclusiveGroup == trigger.exclusiveGroup,
      );
    }
    _selected.add(trigger);
  });

  @override
  Widget build(BuildContext context) {
    final owners = loadoutEffectsAtResonanceLevel(
      widget.owners,
      _resonanceLevel,
    ).toList();
    final canApply = owners.any(
      (owner) =>
          owner.source == EffectSource.resonanceChain ||
          owner.triggersAtResonanceLevel(_resonanceLevel).isNotEmpty,
    );
    final size = MediaQuery.sizeOf(context);
    final narrow = size.width < 520;
    final compact = size.height - MediaQuery.paddingOf(context).vertical < 420;
    final iconActions =
        size.width <
        (compact ? 190 : 150) +
            150 * MediaQuery.textScalerOf(context).scale(13) / 13;
    void clear() => setState(() {
      _selected.clear();
      _resonanceLevel = 0;
    });
    void close() => Navigator.pop(context);
    final actions = <Widget>[
      if (_selected.isNotEmpty || _resonanceLevel > 0)
        if (iconActions)
          IconButton(
            tooltip: '清除选择',
            onPressed: clear,
            icon: const Icon(Icons.restart_alt, size: 20),
          )
        else
          TextButton(onPressed: clear, child: const Text('清除选择')),
      if (iconActions)
        IconButton(
          tooltip: '关闭',
          onPressed: close,
          icon: const Icon(Icons.close, size: 18),
        )
      else
        TextButton(onPressed: close, child: const Text('关闭')),
      if (canApply)
        FilledButton(
          onPressed: () => Navigator.pop(context, (
            resonanceLevel: _resonanceLevel,
            selected: _selected.toSet(),
          )),
          child: const Text('应用加成'),
        ),
    ];
    final title = Text(
      narrow || compact
          ? widget.characterName
          : '${widget.characterName} · 技能、套装、共鸣链',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return DefaultTabController(
      length: EffectSource.values.length,
      child: AlertDialog(
        insetPadding: EdgeInsets.symmetric(
          horizontal: narrow ? 8 : 16,
          vertical: compact ? 6 : 16,
        ),
        titlePadding: compact ? const EdgeInsets.fromLTRB(16, 8, 12, 0) : null,
        title: compact
            ? Row(
                children: [
                  Expanded(child: title),
                  ...actions,
                ],
              )
            : title,
        contentPadding: EdgeInsets.symmetric(
          horizontal: narrow ? 12 : 20,
          vertical: 8,
        ),
        content: SizedBox(
          width: 620,
          height: (size.height * .63).clamp(160.0, 520.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TabBar(
                isScrollable: !narrow,
                tabAlignment: narrow ? TabAlignment.fill : TabAlignment.start,
                labelPadding: narrow
                    ? const EdgeInsets.symmetric(horizontal: 2)
                    : null,
                tabs: [
                  for (final source in EffectSource.values)
                    Tab(
                      key: ValueKey('loadout-effects-tab-${source.name}'),
                      height: compact ? 36 : 46,
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          narrow ? source.tabLabel : source.label,
                          semanticsLabel: source.label,
                          maxLines: 1,
                          style: TextStyle(color: source.color(context.colors)),
                        ),
                      ),
                    ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    for (final source in EffectSource.values)
                      _tab(source, owners, compact),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: compact ? null : actions,
      ),
    );
  }

  Widget _tab(
    EffectSource source,
    List<LoadoutEffectOwner> available,
    bool compact,
  ) {
    final owners = available.where((owner) => owner.source == source).toList();
    if (owners.isEmpty) {
      final empty = switch (source) {
        EffectSource.inherent => '暂无固有技能资料',
        EffectSource.weapon => '未装备武器',
        EffectSource.sonata => '暂无已识别的合鸣套装',
        EffectSource.echo => '未装备声骸',
        EffectSource.resonanceChain => '暂无共鸣链资料',
      };
      return Center(child: Text(empty));
    }
    final selector = source == EffectSource.resonanceChain
        ? Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 5,
              runSpacing: 4,
              children: [
                for (
                  var level = 0;
                  level <= owners.single.effects.length;
                  level++
                )
                  ChoiceChip(
                    key: ValueKey('resonance-level-$level'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 6,
                    ),
                    label: Text('$level 链'),
                    selected: _resonanceLevel == level,
                    onSelected: (_) => _chooseResonanceLevel(level),
                  ),
              ],
            ),
          )
        : null;
    final inlineSelector = compact && selector != null;
    final list = ListView(
      key: PageStorageKey(source),
      padding: EdgeInsets.only(top: inlineSelector ? 0 : 10, bottom: 10),
      children: [
        if (inlineSelector) ...[selector, const SizedBox(height: 8)],
        for (final (index, owner) in owners.indexed) ...[
          if (index > 0) const SizedBox(height: 8),
          LoadoutEffectDetails(
            owner: owner,
            resonanceLevel: _resonanceLevel,
            selected: _selected,
            onToggle: _toggle,
          ),
        ],
      ],
    );
    if (selector == null || compact) return list;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        selector,
        Expanded(child: list),
      ],
    );
  }
}

class LoadoutEffectDetails extends StatelessWidget {
  const LoadoutEffectDetails({
    super.key,
    required this.owner,
    this.resonanceLevel = 0,
    this.selected = const {},
    this.onToggle,
  });

  final LoadoutEffectOwner owner;
  final int resonanceLevel;
  final Set<EffectTrigger> selected;
  final void Function(EffectTrigger, bool)? onToggle;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final hasDuplicateSpecies =
        owner.source == EffectSource.sonata &&
        owner.duplicateSpecies.isNotEmpty;
    final status = switch (owner.source) {
      EffectSource.weapon => '谐振 1 阶',
      EffectSource.sonata when hasDuplicateSpecies =>
        '有效 ${owner.setCount} 件 / 已装 ${owner.equippedSetCount} 件',
      EffectSource.sonata => '已装备 ${owner.setCount} 件',
      EffectSource.echo => owner.slot == 0 ? '首位声骸' : '槽位 ${owner.slot! + 1}',
      _ => null,
    };
    return Panel(
      tint: colors.fieldColor,
      borderColor: colors.lineColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (owner.source != EffectSource.resonanceChain)
            SectionHeading(
              owner.name,
              trailing: status == null
                  ? null
                  : Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: hasDuplicateSpecies
                            ? colors.warningBg
                            : colors.panelColor,
                        border: Border.all(
                          color: hasDuplicateSpecies
                              ? colors.warningBorder
                              : colors.lineColor,
                        ),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Text(
                        status,
                        style: TextStyle(
                          color: hasDuplicateSpecies
                              ? colors.warningText
                              : colors.muted,
                          fontSize: 11,
                        ),
                      ),
                    ),
            ),
          if (hasDuplicateSpecies) ...[
            SonataDuplicateWarning(
              '同种声骸不重复计入套装（异相与本体视为同种）：${owner.duplicateSpecies.join('、')}',
            ),
            const SizedBox(height: 8),
          ],
          if (owner.effects.isEmpty)
            Text('暂无图鉴说明', style: TextStyle(color: colors.muted)),
          for (final (index, effect) in owner.effects.indexed) ...[
            if (index > 0) const Divider(),
            _effect(effect, colors),
          ],
        ],
      ),
    );
  }

  Widget _effect(LoadoutEffect effect, EchoPalette colors) {
    final sourceColor = owner.source.color(colors);
    final applies = owner.applies(effect, resonanceLevel: resonanceLevel);
    final permanent = <EffectBonus>[];
    final triggers = <EffectTrigger, List<EffectBonus>>{};
    for (final bonus in owner.bonuses(effect)) {
      if (bonus.condition == null) {
        permanent.add(bonus);
      } else {
        (triggers[owner.trigger(effect, bonus)] ??= []).add(bonus);
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              effect.resonanceLevel == null
                  ? effect.name
                  : '${effect.resonanceLevel} 链 · ${effect.name}',
              style: TextStyle(color: sourceColor, fontWeight: FontWeight.w700),
            ),
            if (owner.source == EffectSource.sonata)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: applies ? colors.positiveBg : colors.panelColor,
                  border: Border.all(
                    color: applies ? colors.positiveBorder : colors.lineColor,
                  ),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  applies ? '件数达标' : '件数不足',
                  style: TextStyle(
                    color: applies ? colors.positiveColor : colors.muted,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 5),
        Text(
          effect.description,
          style: TextStyle(
            color: colors.primaryText,
            fontSize: 12.5,
            height: 1.45,
          ),
        ),
        if (applies && permanent.isNotEmpty && onToggle != null) ...[
          const SizedBox(height: 6),
          Text(_bonusLabel(permanent), style: TextStyle(color: sourceColor)),
        ],
        if (applies && onToggle != null)
          for (final MapEntry(key: trigger, value: bonuses) in triggers.entries)
            CheckboxListTile(
              key: ValueKey(trigger),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              value: selected.contains(trigger),
              onChanged: (value) => onToggle!(trigger, value ?? false),
              title: Text(trigger.condition),
              subtitle: Text(
                _bonusLabel(bonuses),
                style: TextStyle(color: sourceColor),
              ),
            ),
      ],
    );
  }
}

class SonataDuplicateWarning extends StatelessWidget {
  const SonataDuplicateWarning(this.message, {super.key});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
    decoration: BoxDecoration(
      color: context.colors.warningBg,
      border: Border.all(color: context.colors.warningBorder),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Row(
      children: [
        Icon(
          Icons.warning_amber_rounded,
          color: context.colors.warningText,
          size: 16,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            message,
            style: TextStyle(color: context.colors.warningText, fontSize: 11),
          ),
        ),
      ],
    ),
  );
}

String _bonusLabel(Iterable<EffectBonus> bonuses) => bonuses
    .map((bonus) {
      final value = _signedValue(bonus.value);
      final suffix = isFlatStat(bonus.stat) || bonus.stat == '谐度破坏增幅'
          ? ''
          : '%';
      return '${statTitle(bonus.stat)} $value$suffix';
    })
    .join(' · ');

String _signedValue(double value) =>
    '${value >= 0 ? '+' : ''}${numericText(value)}';
