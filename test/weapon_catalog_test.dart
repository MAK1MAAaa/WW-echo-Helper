import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/domain/scoring.dart';
import 'package:ww_echo_helper/domain/weapon_catalog.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('内置武器图鉴覆盖所有可选角色，并按武器类型提供候选', () async {
    final catalog = WeaponCatalog.fromJson(
      jsonDecode(await rootBundle.loadString('data/weapon_catalog.json')),
    );
    final scoring = EchoCatalog.fromJson(
      jsonDecode(
        await rootBundle.loadString('data/loping151_builtin_weights.json'),
      ),
    );
    final rarityCounts = <int, int>{};
    for (final weapon in catalog.byId.values) {
      rarityCounts.update(
        weapon.rarity,
        (count) => count + 1,
        ifAbsent: () => 1,
      );
    }
    expect(rarityCounts, {4: 43, 5: 51});
    for (final role in scoring.characters) {
      final compatible = catalog.forCharacter(role.id);
      expect(compatible, isNotEmpty, reason: '角色 ${role.id} 缺少武器');
      expect(compatible.map((weapon) => weapon.type).toSet(), {
        catalog.characterTypes[role.id],
      });
    }

    final signature = catalog.byId['21050116']!;
    expect(signature.name, '玉阙玄华');
    expect(signature.type, '音感仪');
    expect(signature.attack, 587.5);
    expect(signature.secondary?.stat, '暴击');
    expect(signature.secondary?.value, 24.3);
    final characterNames = {
      for (final role in scoring.characters) role.id: role.name,
    };
    final signatures = catalog.byId.values.where(
      (weapon) => weapon.signatureCharacterId != null,
    );
    expect(signatures, hasLength(41));
    expect(
      signatures.every(
        (weapon) => characterNames.containsKey(weapon.signatureCharacterId),
      ),
      isTrue,
    );
    expect(characterNames[signature.signatureCharacterId], '心');
    expect(
      characterNames[catalog.byId['21030076']!.signatureCharacterId],
      '莉莉',
    );
    expect(
      characterNames[catalog.byId['21050016']!.signatureCharacterId],
      '吟霖',
    );
    expect(catalog.byId['21020015']!.signatureCharacterId, isNull);
  });
}
