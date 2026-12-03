import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/domain/character_stats.dart';
import 'package:ww_echo_helper/domain/scoring.dart';
import 'package:ww_echo_helper/domain/weapon_catalog.dart';

const _base = {
  '生命': 10000,
  '攻击': 400,
  '防御': 1000,
  '暴击': 5,
  '暴击伤害': 150,
  '共鸣效率': 100,
};

CharacterStatsCatalog _catalogWith(
  Map<String, Object?> base,
  Map<String, Object?> nodes,
) => CharacterStatsCatalog.fromJson({
  'characters': {
    '1102': {'base': base, 'nodes': nodes},
  },
});

void main() {
  test('读取角色数据时保留技能节点并拒绝缺少基础属性的记录', () {
    final catalog = _catalogWith(_base, {'气动伤害加成': 12});
    expect(catalog.byId[1103], isNull);
    final character = catalog.byId[1102]!;
    expect(character.base, _base);
    expect(character.nodes, {'气动伤害加成': 12});
    expect(() => _catalogWith({'生命': 10000}, {}), throwsFormatException);
    expect(() => _catalogWith(_base, {'暴击': '8%'}), throwsFormatException);
  });

  test('没有装备时，面板包含 90 级属性和点满的常驻节点', () {
    final character = _catalogWith(_base, {
      '暴击': 8,
      '暴击伤害': 16,
      '防御%': 12,
      '导电伤害加成': 12,
    }).byId[1102]!;
    final panel = calculateCharacterPanel(character, [null, null]);

    expect(panel.base['暴击'], 5);
    expect(panel.nodes['暴击'], 8);
    expect(panel.echoes, isEmpty);
    expect(panel.total['暴击'], 13);
    expect(panel.total['暴击伤害'], 166);
    expect(panel.total['防御'], 1120);
    expect(panel.total['导电伤害加成'], 12);
  });

  test('武器基础攻击计入百分比基数，武器副属性与声骸叠加', () {
    final character = _catalogWith(_base, {'攻击%': 12, '暴击': 8}).byId[1102]!;
    const echo = Echo(
      id: 'sample',
      name: '',
      cost: 4,
      primary: '暴击',
      mainValue: 22,
      secondaryValue: 150,
      sub: [StatValue('攻击%', 9.4), StatValue('攻击', 40)],
    );
    const weapon = Weapon(
      id: 'sword',
      name: '迅刀样例',
      type: '迅刀',
      rarity: 5,
      attack: 500,
      secondary: StatValue('攻击%', 20),
    );
    final panel = calculateCharacterPanel(character, [echo], weapon: weapon);
    expect(panel.weapon, {'攻击': 500, '攻击%': 20});
    expect(panel.total['攻击'], closeTo((400 + 500) * 1.414 + 190, 1e-9));
    expect(panel.total['暴击'], 35);
  });

  test('装备的两条实际主词条和副词条累加到当前角色', () {
    final character = _catalogWith(_base, {
      '生命%': 10,
      '攻击%': 12,
      '防御%': 14,
      '暴击': 8,
      '冷凝伤害加成': 12,
    }).byId[1102]!;
    const capped = Echo(
      id: 'boss',
      name: '鸣钟之龟',
      cost: 4,
      primary: '暴击',
      mainValue: 18,
      secondaryValue: 112,
      sub: [
        StatValue('暴击', 8.1),
        StatValue('暴击伤害', 16.2),
        StatValue('攻击', 40),
        StatValue('攻击%', 9.4),
        StatValue('防御', 50),
      ],
    );
    const elemental = Echo(
      id: 'elemental',
      name: '巨布偶',
      cost: 3,
      primary: '冷凝伤害加成',
      mainValue: 24,
      secondaryValue: 0,
      sub: [StatValue('共鸣效率', 6.8)],
    );
    const old = Echo(
      id: 'old',
      name: '未标元素的旧声骸',
      cost: 3,
      primary: '属性伤害加成',
      mainValue: 21,
      secondaryValue: 60,
      sub: [],
    );
    const common = Echo(
      id: 'common',
      name: '霜鬃狼',
      cost: 1,
      primary: '生命%',
      mainValue: 20,
      secondaryValue: 2000,
      sub: [StatValue('生命', 360), StatValue('防御%', 10.9)],
    );
    final panel = calculateCharacterPanel(character, [
      capped,
      elemental,
      old,
      common,
      null,
    ]);

    expect(panel.echoes['暴击'], closeTo(26.1, 1e-9));
    expect(panel.echoes['攻击'], 212);
    expect(panel.echoes['生命'], 2360);
    expect(panel.total['生命'], 15360);
    expect(panel.total['攻击'], closeTo(697.6, 1e-9));
    expect(panel.total['防御'], 1299);
    expect(panel.total['共鸣效率'], closeTo(106.8, 1e-9));
    expect(panel.total['暴击'], closeTo(39.1, 1e-9));
    expect(panel.total['暴击伤害'], closeTo(166.2, 1e-9));
    expect(panel.total['冷凝伤害加成'], 36);
    expect(panel.total['属性伤害加成'], 21);
  });
}
