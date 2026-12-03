import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/domain/character_stats.dart';
import 'package:ww_echo_helper/domain/scoring.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('内置属性覆盖可选角色并包含独立的双暴节点和常驻固有技能', () async {
    final profiles = CharacterStatsCatalog.fromJson(
      jsonDecode(await rootBundle.loadString('data/character_stats.json')),
    );
    final scoring = EchoCatalog.fromJson(
      jsonDecode(
        await rootBundle.loadString('data/loping151_builtin_weights.json'),
      ),
    );
    expect(
      profiles.byId.keys,
      containsAll(scoring.characters.map((role) => role.id)),
    );

    final yinlin = calculateCharacterPanel(profiles.byId[1302]!, []);
    expect(yinlin.base['暴击'], 5);
    expect(yinlin.nodes['暴击'], 8);
    expect(yinlin.total['暴击'], 13);

    final camellya = calculateCharacterPanel(profiles.byId[1603]!, []);
    expect(camellya.base['暴击伤害'], 150);
    expect(camellya.nodes['暴击伤害'], 16);
    expect(camellya.total['暴击伤害'], 166);
    expect(camellya.total['湮灭伤害加成'], 15);

    final mornye = calculateCharacterPanel(profiles.byId[1209]!, []);
    expect(mornye.total['共鸣效率'], 110);
  });
}
