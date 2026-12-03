import 'package:material_ui/material_ui.dart';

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
        style: const TextStyle(color: lightText, fontWeight: FontWeight.w600),
      ),
      if (signatureOwner case final owner?)
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
          decoration: BoxDecoration(
            color: accentSoftBg,
            border: Border.all(color: accentBorder),
            borderRadius: BorderRadius.circular(5),
          ),
          child: Text(
            '${owner}专武',
            style: const TextStyle(
              color: accent,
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
    final starColor = weapon.rarity >= 5 ? accent : const Color(0xFFC99BFF);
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
          style: const TextStyle(
            color: muted,
            fontSize: 11.5,
            fontFeatures: tabularFigures,
          ),
        ),
        if (weapon.secondary case final secondary?)
          Text(
            '${statTitle(secondary.stat)} ${statText(secondary)}',
            style: const TextStyle(
              color: lightText,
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
    textStyle: const TextStyle(color: lightText, fontSize: 12, height: 1.4),
    richMessage: WidgetSpan(
      child: DefaultTextStyle(
        style: const TextStyle(color: lightText, fontSize: 12, height: 1.4),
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
                style: const TextStyle(color: muted, fontSize: 11),
              ),
              const SizedBox(height: 2),
              WeaponStatsLine(weapon: weapon),
              for (final skill in skills) ...[
                const SizedBox(height: 8),
                Text(
                  '${skill.name} · 谐振 1 阶',
                  style: const TextStyle(
                    color: accent,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  skill.description,
                  style: const TextStyle(color: lightText, fontSize: 12),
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
    decoration: BoxDecoration(
      color: panelElevated,
      border: Border.all(color: lineStrong),
      borderRadius: BorderRadius.circular(9),
      boxShadow: [
        BoxShadow(
          color: Colors.black.withValues(alpha: 0.55),
          blurRadius: 14,
          offset: const Offset(0, 6),
        ),
      ],
    ),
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
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim().toLowerCase();
    final matching = [
      for (final weapon in widget.weapons)
        if (widget.signatureOwner(weapon) case final owner
            when weapon.name.toLowerCase().contains(query) ||
                (owner != null && '${owner}专武'.toLowerCase().contains(query)))
          (weapon: weapon, owner: owner),
    ];
    return AlertDialog(
      title: const Text('选择武器'),
      content: SizedBox(
        width: 470,
        height: (MediaQuery.sizeOf(context).height * .56).clamp(128, 410),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('loadout-weapon-search'),
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '搜索武器或专武角色',
                prefixIcon: Icon(Icons.search, size: 16),
              ),
              onChanged: (value) => setState(() => _query = value),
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
      actions: [
        if (widget.selectedId != null)
          TextButton(
            key: const ValueKey('loadout-weapon-clear'),
            onPressed: () => Navigator.pop(context, ''),
            child: const Text('卸下武器'),
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
      ],
    );
  }
}
