import 'package:material_ui/material_ui.dart';

import '../data/echo_encyclopedia.dart';
import '../domain/scoring.dart' show costs;
import 'components.dart';

Future<({EchoSpecies species, String? setId})?> showEchoCatalogPicker(
  BuildContext context, {
  required EchoEncyclopedia encyclopedia,
  required int maxCost,
  EchoSpecies? selected,
}) => showDialog<({EchoSpecies species, String? setId})>(
  context: context,
  builder: (_) => _EchoCatalogPicker(
    encyclopedia: encyclopedia,
    maxCost: maxCost,
    selected: selected,
  ),
);

class _EchoCatalogPicker extends StatefulWidget {
  const _EchoCatalogPicker({
    required this.encyclopedia,
    required this.maxCost,
    required this.selected,
  });

  final EchoEncyclopedia encyclopedia;
  final int maxCost;
  final EchoSpecies? selected;

  @override
  State<_EchoCatalogPicker> createState() => _EchoCatalogPickerState();
}

class _EchoCatalogPickerState extends State<_EchoCatalogPicker> {
  final _search = TextEditingController();
  final _scroll = ScrollController();
  int _cost = 0;
  String _set = '';

  @override
  void dispose() {
    _search.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _filter(VoidCallback update) {
    if (_scroll.hasClients) _scroll.jumpTo(0);
    setState(update);
  }

  void _select(EchoSpecies echo) {
    final setId = _set.isNotEmpty && echo.setIds.contains(_set) ? _set : null;
    Navigator.pop(context, (species: echo, setId: setId));
  }

  @override
  Widget build(BuildContext context) {
    final sets = widget.encyclopedia.sets;
    final query = _search.text.trim().toLowerCase();
    final results = widget.encyclopedia.echoes
        .where(
          (echo) =>
              echo.cost <= widget.maxCost &&
              (_cost == 0 || echo.cost == _cost) &&
              (_set.isEmpty || echo.setIds.contains(_set)) &&
              echo.name.toLowerCase().contains(query),
        )
        .toList(growable: false);

    return AlertDialog(
      title: const Text('声骸图鉴'),
      content: SizedBox(
        width: 540,
        height: (MediaQuery.sizeOf(context).height * .55).clamp(160, 440),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const Key('echo-catalog-search'),
              controller: _search,
              autofocus: true,
              onChanged: (_) => _filter(() {}),
              onSubmitted: (_) {
                if (results.length == 1) _select(results.single);
              },
              decoration: InputDecoration(
                labelText: '搜索声骸名称',
                prefixIcon: const Icon(Icons.search, size: 17),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '清除搜索',
                        icon: const Icon(Icons.close, size: 16),
                        onPressed: () => _filter(_search.clear),
                      ),
              ),
            ),
            const SizedBox(height: 8),
            GridFields([
              FieldLabel(
                'COST',
                CompactSelect<int>(
                  key: const Key('echo-catalog-cost'),
                  value: _cost,
                  choices: {
                    0: '全部 COST',
                    for (final cost in costs)
                      if (cost <= widget.maxCost) cost: '${cost}C',
                  },
                  onChanged: (cost) => _filter(() => _cost = cost),
                ),
              ),
              FieldLabel(
                '合鸣套装',
                CompactSelect<String>(
                  key: const Key('echo-catalog-set'),
                  value: _set,
                  choices: {
                    '': '全部套装',
                    for (final entry in sets.entries)
                      entry.key: entry.value.name,
                  },
                  onChanged: (set) => _filter(() => _set = set),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Expanded(
              child: results.isEmpty
                  ? const Center(child: Text('没有符合条件的声骸'))
                  : ListView.builder(
                      key: const Key('echo-catalog-results'),
                      controller: _scroll,
                      itemCount: results.length,
                      itemBuilder: (context, index) {
                        final echo = results[index];
                        final setNames = [
                          for (final id in echo.setIds)
                            if (sets[id] case final set?) set.name,
                        ];
                        final selected = echo.id == widget.selected?.id;
                        return ListTile(
                          key: Key('echo-catalog-${echo.id}'),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 9,
                          ),
                          title: Text(
                            echo.name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: setNames.isEmpty
                              ? null
                              : Text(
                                  setNames.join(' · '),
                                  style: TextStyle(
                                    color: context.colors.muted,
                                    fontSize: 11.5,
                                  ),
                                ),
                          trailing: GradeChip('${echo.cost}C'),
                          selected: selected,
                          onTap: () => _select(echo),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('取消'),
        ),
      ],
    );
  }
}
