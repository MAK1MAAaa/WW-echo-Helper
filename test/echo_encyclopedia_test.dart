import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ww_echo_helper/data/echo_encyclopedia.dart';
import 'package:ww_echo_helper/domain/scoring.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('客户端资源包含可装备声骸和合鸣套装，引用完整', () async {
    final data = await rootBundle.loadString('data/echo_catalog.json');
    final encyclopedia = EchoEncyclopedia.fromJson(jsonDecode(data));
    expect(encyclopedia.echoes.length, greaterThanOrEqualTo(200));
    expect(encyclopedia.sets.length, greaterThanOrEqualTo(37));
    expect(encyclopedia.echoes.map((echo) => echo.cost).toSet(), {1, 3, 4});

    final bell = encyclopedia.echoes.firstWhere((echo) => echo.name == '鸣钟之龟');
    final bellSets = bell.setIds.map((id) => encyclopedia.sets[id]!.name);
    expect(bell.cost, 4);
    expect(bellSets, containsAll(['隐世回光', '轻云出月']));
  });

  test('寂寞小姐与巨布偶采用普通装备物品的合鸣套装', () async {
    final data = await rootBundle.loadString('data/echo_catalog.json');
    final encyclopedia = EchoEncyclopedia.fromJson(jsonDecode(data));

    expect(encyclopedia.echoesById['6000070']!.setIds, ['10', '14']);
    expect(encyclopedia.echoesById['6000081']!.setIds, ['10', '12']);
  });

  test('从图鉴补全单套装声骸，按图鉴 ID 区分变体，旧档按原名和 COST 匹配', () async {
    final data = await rootBundle.loadString('data/echo_catalog.json');
    final encyclopedia = EchoEncyclopedia.fromJson(jsonDecode(data));

    expect(encyclopedia.defaultSetName(_savedEcho('无常凶鹭')), '轻云出月');
    expect(encyclopedia.defaultSetName(_savedEcho('梦魇·无常凶鹭')), '幽夜隐匿之帷');
    expect(
      encyclopedia.defaultSetName(_savedEcho('自定义名称', catalogId: '6000087')),
      '幽夜隐匿之帷',
    );
    expect(encyclopedia.defaultSetName(_savedEcho('鸣钟之龟')), isNull);
    expect(encyclopedia.defaultSetName(_savedEcho('无常凶鹭', cost: 3)), isNull);
    expect(encyclopedia.defaultSetName(_savedEcho('自定义名称')), isNull);
  });

  test('套装重名时保留旧档显示名，只有明确且可装备的 ID 参与计算', () {
    final encyclopedia = EchoEncyclopedia.fromJson({
      'sets': [
        for (final id in ['1', '2', '3']) {'id': id, 'name': '同名套装'},
        {'id': '4', 'name': '另一套装'},
      ],
      'echoes': [
        {
          'id': '10',
          'name': '样例',
          'cost': 4,
          'setIds': ['1', '4'],
        },
      ],
    });
    final ambiguous = _savedEcho('样例', setName: '同名套装');
    expect(encyclopedia.displaySetName(ambiguous), '同名套装');
    expect(encyclopedia.setOf(ambiguous), isNull);
    expect(encyclopedia.setOf(_savedEcho('样例', setId: '1'))?.id, '1');
    expect(encyclopedia.setOf(_savedEcho('样例', setId: '2')), isNull);
    expect(encyclopedia.setOf(_savedEcho('样例', setName: '另一套装'))?.id, '4');
  });

  test('旧档同名同 COST 有歧义时只接受图鉴 ID，其他 COST 独立匹配', () {
    final encyclopedia = EchoEncyclopedia.fromJson({
      'sets': [
        {'id': '1', 'name': '轻云出月'},
        {'id': '2', 'name': '隐世回光'},
      ],
      'echoes': [
        {
          'id': '10',
          'name': '样例',
          'cost': 4,
          'setIds': ['1'],
        },
        {
          'id': '11',
          'name': '样例',
          'cost': 4,
          'setIds': ['2'],
        },
        {
          'id': '12',
          'name': '样例',
          'cost': 3,
          'setIds': ['2'],
        },
      ],
    });

    expect(encyclopedia.defaultSetName(_savedEcho('样例')), isNull);
    expect(
      encyclopedia.defaultSetName(_savedEcho('样例', catalogId: '10')),
      '轻云出月',
    );
    expect(encyclopedia.defaultSetName(_savedEcho('样例', cost: 3)), '隐世回光');
  });
}

Echo _savedEcho(
  String name, {
  int cost = 4,
  String? catalogId,
  String? setId,
  String? setName,
}) => Echo(
  id: 'saved-echo',
  name: name,
  cost: cost,
  primary: '攻击%',
  mainValue: 0,
  secondaryValue: 0,
  sub: const [],
  catalogId: catalogId,
  setId: setId,
  setName: setName,
);
