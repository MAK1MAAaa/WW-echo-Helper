import 'package:material_ui/material_ui.dart';

import '../domain/loadout_effects.dart';
import 'components.dart';

extension EffectSourceStyle on EffectSource {
  String get label => switch (this) {
    EffectSource.inherent => '固有技能',
    EffectSource.weapon => '武器技能',
    EffectSource.sonata => '合鸣套装',
    EffectSource.echo => '声骸技能',
  };

  Color get color => switch (this) {
    EffectSource.inherent => const Color(0xFFF6C270),
    EffectSource.weapon => const Color(0xFF6DD5FA),
    EffectSource.sonata => const Color(0xFFC99BFF),
    EffectSource.echo => const Color(0xFFFF8EA8),
  };
}

Future<Set<EffectTrigger>?> showLoadoutEffects(
  BuildContext context, {
  required String characterName,
  required List<LoadoutEffectOwner> owners,
  required Set<EffectTrigger> selected,
}) => showDialog<Set<EffectTrigger>>(
  context: context,
  builder: (context) => _EffectsDialog(characterName, owners, selected),
);

class _EffectsDialog extends StatefulWidget {
  const _EffectsDialog(this.characterName, this.owners, this.selected);

  final String characterName;
  final List<LoadoutEffectOwner> owners;
  final Set<EffectTrigger> selected;

  @override
  State<_EffectsDialog> createState() => _EffectsDialogState();
}

class _EffectsDialogState extends State<_EffectsDialog> {
  late final _selected = {...widget.selected};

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
    final hasTriggers = widget.owners.any((owner) => owner.triggers.isNotEmpty);
    return DefaultTabController(
      length: EffectSource.values.length,
      child: AlertDialog(
        title: Text('${widget.characterName} · 技能与套装'),
        contentPadding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
        content: SizedBox(
          width: 620,
          height: (MediaQuery.sizeOf(context).height * .63).clamp(140.0, 520.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  for (final source in EffectSource.values)
                    Tab(
                      key: ValueKey('loadout-effects-tab-${source.name}'),
                      child: Text(
                        source.label,
                        style: TextStyle(color: source.color),
                      ),
                    ),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    for (final source in EffectSource.values) _tab(source),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          if (hasTriggers && _selected.isNotEmpty)
            TextButton(
              onPressed: () => setState(_selected.clear),
              child: const Text('清除选择'),
            ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
          if (hasTriggers)
            FilledButton(
              onPressed: () => Navigator.pop(context, _selected.toSet()),
              child: const Text('应用条件加成'),
            ),
        ],
      ),
    );
  }

  Widget _tab(EffectSource source) {
    final owners = widget.owners
        .where((owner) => owner.source == source)
        .toList();
    if (owners.isEmpty) {
      final empty = switch (source) {
        EffectSource.inherent => '暂无固有技能资料',
        EffectSource.weapon => '未装备武器',
        EffectSource.sonata => '暂无已识别的合鸣套装',
        EffectSource.echo => '未装备声骸',
      };
      return Center(child: Text(empty));
    }
    return ListView.separated(
      key: PageStorageKey(source),
      padding: const EdgeInsets.symmetric(vertical: 10),
      itemCount: owners.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) => LoadoutEffectDetails(
        owner: owners[index],
        selected: _selected,
        onToggle: _toggle,
      ),
    );
  }
}

class LoadoutEffectDetails extends StatelessWidget {
  const LoadoutEffectDetails({
    super.key,
    required this.owner,
    this.selected = const {},
    this.onToggle,
  });

  final LoadoutEffectOwner owner;
  final Set<EffectTrigger> selected;
  final void Function(EffectTrigger, bool)? onToggle;

  @override
  Widget build(BuildContext context) {
    final status = switch (owner.source) {
      EffectSource.weapon => '谐振 1 阶',
      EffectSource.sonata => '已装备 ${owner.setCount} 件',
      EffectSource.echo => owner.slot == 0 ? '首位声骸' : '槽位 ${owner.slot! + 1}',
      _ => null,
    };
    return Panel(
      tint: fieldColor,
      borderColor: lineColor,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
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
                      color: panelColor,
                      border: Border.all(color: lineColor),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      status,
                      style: const TextStyle(color: muted, fontSize: 11),
                    ),
                  ),
          ),
          if (owner.effects.isEmpty)
            const Text('暂无图鉴说明', style: TextStyle(color: muted)),
          for (final (index, effect) in owner.effects.indexed) ...[
            if (index > 0) const Divider(),
            _effect(effect),
          ],
        ],
      ),
    );
  }

  Widget _effect(LoadoutEffect effect) {
    final applies = owner.applies(effect);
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
              effect.name,
              style: TextStyle(
                color: owner.source.color,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (owner.source == EffectSource.sonata)
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 1.5,
                ),
                decoration: BoxDecoration(
                  color: applies ? positiveBg : panelColor,
                  border: Border.all(
                    color: applies ? positiveBorder : lineColor,
                  ),
                  borderRadius: BorderRadius.circular(5),
                ),
                child: Text(
                  applies ? '件数达标' : '件数不足',
                  style: TextStyle(
                    color: applies ? positiveColor : muted,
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
          style: const TextStyle(
            color: lightText,
            fontSize: 12.5,
            height: 1.45,
          ),
        ),
        if (applies && permanent.isNotEmpty && onToggle != null) ...[
          const SizedBox(height: 6),
          Text(
            _bonusLabel(permanent),
            style: TextStyle(color: owner.source.color),
          ),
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
                style: TextStyle(color: owner.source.color),
              ),
            ),
      ],
    );
  }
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
