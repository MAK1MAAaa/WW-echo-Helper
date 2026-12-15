import 'package:material_ui/material_ui.dart';

import '../domain/echo_text.dart';
import '../domain/loadout_effects.dart';
import '../domain/weapon_catalog.dart';
import 'components.dart';

Future<String?> showWeaponPicker(
  BuildContext context, {
  required List<Weapon> weapons,
  required String? selectedId,
  required String? Function(Weapon) signatureOwner,
  required Map<String, List<LoadoutEffect>> skills,
}) => showDialog<String>(
  context: context,
  builder: (_) => _WeaponPicker(
    weapons: weapons,
    selectedId: selectedId,
    signatureOwner: signatureOwner,
    skills: skills,
  ),
);

class WeaponName extends StatelessWidget {
  const WeaponName({
    super.key,
    required this.weapon,
    required this.signatureOwner,
  });

  final Weapon weapon;
  final String? signatureOwner;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 7,
    runSpacing: 2,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      Text(
        weapon.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: context.colors.primaryText,
          fontWeight: FontWeight.w600,
        ),
      ),
      if (signatureOwner case final owner?)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
          decoration: BoxDecoration(
            color: context.colors.accentSoftBg,
            border: Border.all(color: context.colors.accentBorder),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            '${owner}专武',
            style: TextStyle(
              color: context.colors.accent,
              fontSize: 10.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
    ],
  );
}

class WeaponStatsLine extends StatelessWidget {
  const WeaponStatsLine({super.key, required this.weapon});

  final Weapon weapon;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final starColor = weapon.rarity >= 5
        ? colors.statTierSFg
        : colors.statTierAFg;
    return Wrap(
      spacing: 8,
      runSpacing: 2,
      children: [
        Text(
          '${weapon.rarity}★ · Lv.90',
          style: TextStyle(
            color: starColor,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            fontFeatures: tabularFigures,
          ),
        ),
        Text(
          '基础攻击力 ${numericText(weapon.attack)}',
          style: TextStyle(
            color: colors.muted,
            fontSize: 11.5,
            fontFeatures: tabularFigures,
          ),
        ),
        if (weapon.secondary case final secondary?)
          Text(
            '${statTitle(secondary.stat)} ${statText(secondary)}',
            style: TextStyle(
              color: colors.primaryText,
              fontSize: 11.5,
              fontFeatures: tabularFigures,
            ),
          ),
      ],
    );
  }
}

class WeaponHoverPreview extends StatelessWidget {
  const WeaponHoverPreview({
    super.key,
    required this.weapon,
    required this.signatureOwner,
    required this.skills,
    required this.child,
  });

  final Weapon weapon;
  final String? signatureOwner;
  final List<LoadoutEffect> skills;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
    richMessage: WidgetSpan(
      child: DefaultTextStyle(
        style:
            TooltipTheme.of(context).textStyle ??
            DefaultTextStyle.of(context).style,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 330),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              DefaultTextStyle.merge(
                style: const TextStyle(fontWeight: FontWeight.w700),
                child: WeaponName(
                  weapon: weapon,
                  signatureOwner: signatureOwner,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                weapon.type,
                style: TextStyle(color: context.colors.muted, fontSize: 11),
              ),
              const SizedBox(height: 2),
              WeaponStatsLine(weapon: weapon),
              for (final skill in skills) ...[
                const SizedBox(height: 8),
                Text(
                  '${skill.name} · 谐振 1 阶',
                  style: TextStyle(
                    color: context.colors.accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  skill.description,
                  style: TextStyle(
                    color: context.colors.primaryText,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    waitDuration: const Duration(milliseconds: 300),
    margin: const EdgeInsets.all(8),
    padding: const EdgeInsets.all(11),
    verticalOffset: 20,
    excludeFromSemantics: true,
    ignorePointer: true,
    child: child,
  );
}

class _WeaponPicker extends StatefulWidget {
  const _WeaponPicker({
    required this.weapons,
    required this.selectedId,
    required this.signatureOwner,
    required this.skills,
  });

  final List<Weapon> weapons;
  final String? selectedId;
  final String? Function(Weapon) signatureOwner;
  final Map<String, List<LoadoutEffect>> skills;

  @override
  State<_WeaponPicker> createState() => _WeaponPickerState();
}

class _WeaponPickerState extends State<_WeaponPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = echoNameKey(_search.text);
    final matching = [
      for (final weapon in widget.weapons)
        if (widget.signatureOwner(weapon) case final owner
            when echoNameKey(weapon.name).contains(query) ||
                (owner != null && echoNameKey('${owner}专武').contains(query)))
          (weapon: weapon, owner: owner),
    ];
    return PickerDialog(
      title: '选择武器',
      content: SizedBox(
        width: 470,
        height: (MediaQuery.sizeOf(context).height * .56).clamp(180, 410),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('loadout-weapon-search'),
              autofocus: true,
              controller: _search,
              decoration: InputDecoration(
                labelText: '搜索武器或专武角色',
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
              onSubmitted: (_) {
                if (matching.length == 1)
                  Navigator.pop(context, matching.single.weapon.id);
              },
            ),
            const SizedBox(height: 6),
            Expanded(
              child: matching.isEmpty
                  ? const Center(child: Text('暂无匹配的武器'))
                  : ListView.builder(
                      key: ValueKey(query),
                      itemCount: matching.length,
                      itemBuilder: (context, index) {
                        final (weapon: weapon, owner: owner) = matching[index];
                        return WeaponHoverPreview(
                          weapon: weapon,
                          signatureOwner: owner,
                          skills: widget.skills[weapon.id] ?? const [],
                          child: ListTile(
                            key: ValueKey('loadout-weapon-${weapon.id}'),
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 8,
                            ),
                            selected: weapon.id == widget.selectedId,
                            title: WeaponName(
                              weapon: weapon,
                              signatureOwner: owner,
                            ),
                            subtitle: WeaponStatsLine(weapon: weapon),
                            onTap: () => Navigator.pop(context, weapon.id),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      extraAction: widget.selectedId != null
          ? TextButton(
              key: const ValueKey('loadout-weapon-clear'),
              onPressed: () => Navigator.pop(context, ''),
              child: const Text('卸下武器'),
            )
          : null,
    );
  }
}
