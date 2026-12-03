import 'package:material_ui/material_ui.dart';

import '../domain/weapon_catalog.dart';
import 'components.dart';

Future<String?> showWeaponPicker(
  BuildContext context, {
  required List<Weapon> weapons,
  required String? selectedId,
}) => showDialog<String>(
  context: context,
  builder: (_) => _WeaponPicker(weapons: weapons, selectedId: selectedId),
);

class WeaponStatsLine extends StatelessWidget {
  const WeaponStatsLine({super.key, required this.weapon});

  final Weapon weapon;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: 8,
    runSpacing: 2,
    children: [
      Text('${weapon.rarity}★ · Lv.90'),
      Text('基础攻击力 ${numericText(weapon.attack)}'),
      if (weapon.secondary case final secondary?)
        Text('${statTitle(secondary.stat)} ${statText(secondary)}'),
    ],
  );
}

class _WeaponPicker extends StatefulWidget {
  const _WeaponPicker({required this.weapons, required this.selectedId});

  final List<Weapon> weapons;
  final String? selectedId;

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
        if (weapon.name.toLowerCase().contains(query)) weapon,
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
                labelText: '搜索武器',
                prefixIcon: Icon(Icons.search, size: 16),
              ),
              onChanged: (value) => setState(() => _query = value),
              onSubmitted: (_) {
                if (matching.length == 1)
                  Navigator.pop(context, matching.single.id);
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
                        final weapon = matching[index];
                        return ListTile(
                          key: ValueKey('loadout-weapon-${weapon.id}'),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 8,
                          ),
                          selected: weapon.id == widget.selectedId,
                          title: Text(weapon.name),
                          subtitle: WeaponStatsLine(weapon: weapon),
                          onTap: () => Navigator.pop(context, weapon.id),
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
