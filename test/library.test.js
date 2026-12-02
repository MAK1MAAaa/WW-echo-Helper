import assert from 'node:assert/strict';
import test from 'node:test';
import { EMPTY_LIBRARY, assertEcho, mergeLibraries, parseLibrary, serializeLibrary } from '../src/library.js';

function echo(id, cost = 3, updates = {}) {
  return {
    id,
    name: id,
    cost,
    primary: cost === 4 ? '暴击' : '攻击%',
    mainValue: cost === 4 ? 22 : 30,
    secondaryValue: cost === 4 ? 150 : 100,
    sub: [{ stat: '暴击', value: 8.1 }],
    ...updates,
  };
}

function library(echoes = [], loadouts = []) {
  return { ...EMPTY_LIBRARY, echoes, loadouts };
}

function loadout(slots) {
  return { characterId: 1102, presetFile: 'calc.json', slots };
}

test('读回有效备份，保留五个槽位与有效数据', () => {
  const input = library(
    [echo('a', 3, { primary: '冷凝伤害加成', name: ' 极限样例 ', ignored: true })],
    [loadout([null, 'a', null, null, null])],
  );
  assert.deepEqual(parseLibrary('\uFEFF' + JSON.stringify(input)), library(
    [echo('a', 3, { primary: '冷凝伤害加成', name: '极限样例' })],
    input.loadouts,
  ));
});

test('拒绝非法主词条、非法副词条档位和重复副词条', () => {
  assert.throws(() => assertEcho(echo('a', 4, { primary: '属性伤害加成' })), /COST 或主词条无效/);
  assert.throws(() => assertEcho(echo('a', 3, { secondaryValue: Infinity })), /非负有限数/);
  assert.throws(() => assertEcho(echo('a', 3, { sub: [{ stat: '暴击', value: 9 }] })), /有效档位/);
  assert.throws(() => assertEcho(echo('a', 3, {
    sub: [{ stat: '暴击', value: 8.1 }, { stat: '暴击', value: 8.1 }],
  })), /重复/);
});

test('拒绝版本不兼容和 UTF-8 大小超限的备份', () => {
  assert.throws(() => parseLibrary(JSON.stringify({ ...EMPTY_LIBRARY, version: 2 })), /版本/);
  assert.throws(() => parseLibrary(JSON.stringify(library([echo('a', 3, { name: '声'.repeat(700_000) })]))), /2 MiB/);
});

test('拒绝缺失或重复的装备引用', () => {
  assert.throws(() => parseLibrary(JSON.stringify(library(
    [echo('a')], [loadout(['missing', null, null, null, null])],
  ))), /不存在的声骸/);
  assert.throws(() => parseLibrary(JSON.stringify(library(
    [echo('a')], [loadout(['a', 'a', null, null, null])],
  ))), /重复装备/);
});

test('按 ID 和角色预设覆盖合并，其他声骸保留', () => {
  const current = library([echo('a'), echo('b')], [loadout(['a', null, null, null, null])]);
  const incoming = library(
    [echo('b', 4, { name: '已更新' }), echo('c')],
    [loadout(['b', 'c', null, null, null])],
  );
  assert.deepEqual(mergeLibraries(current, incoming), library(
    [current.echoes[0], ...incoming.echoes], incoming.loadouts,
  ));
  assert.equal(current.echoes[1].cost, 3);
});

test('导入更新造成已有配装超出 COST 时拒绝合并并保留输入', () => {
  const current = library(
    ['a', 'b', 'c', 'd'].map(id => echo(id)),
    [loadout(['a', 'b', 'c', 'd', null])],
  );
  const original = JSON.stringify(current);
  assert.throws(() => mergeLibraries(current, library([echo('a', 4)])), /超过上限 12/);
  assert.equal(JSON.stringify(current), original);
});

test('JSON 保留旧版库存缺省和新版库存的正数、零及空值', () => {
  const oldBackup = library([echo('a')], [loadout(['a', null, null, null, null])]);
  assert.equal(Object.hasOwn(parseLibrary(serializeLibrary(oldBackup)), 'resourceInventory'), false);
  for (const resourceInventory of [
    { experience: 150_000, tuners: 40 },
    { experience: 0, tuners: null },
    { experience: null, tuners: 0 },
  ]) {
    const backup = { ...oldBackup, resourceInventory };
    assert.deepEqual(parseLibrary(serializeLibrary(backup)), backup);
  }
});

test('合并时以随备份提供的库存为准，旧备份保留本地库存', () => {
  const current = { ...library([echo('a')]), resourceInventory: { experience: 12_000, tuners: 5 } };
  const oldBackup = library([echo('b')]);
  const next = { ...oldBackup, resourceInventory: { experience: null, tuners: 0 } };
  assert.deepEqual(mergeLibraries(current, oldBackup).resourceInventory, current.resourceInventory);
  assert.deepEqual(mergeLibraries(current, next).resourceInventory, next.resourceInventory);
  assert.deepEqual(mergeLibraries(oldBackup, next).resourceInventory, next.resourceInventory);
});

test('拒绝缺键、非法值及非法库存结构', () => {
  for (const resourceInventory of [
    null,
    [],
    { experience: 1 },
    { tuners: 1 },
    { experience: -1, tuners: 0 },
    { experience: 0, tuners: 0.5 },
    { experience: '1', tuners: 0 },
    { experience: 0, tuners: Number.MAX_SAFE_INTEGER + 1 },
  ]) {
    assert.throws(() => parseLibrary(JSON.stringify({ ...EMPTY_LIBRARY, resourceInventory })), /背包/);
  }
});

test('旧备份可省略资源档位，四种档位可与库存一起往返', () => {
  const previous = { ...library([echo('a')]), resourceInventory: { experience: null, tuners: 0 } };
  assert.deepEqual(parseLibrary(serializeLibrary(previous)), previous);
  for (const resourceMode of ['auto', 'experience', 'balanced', 'tuners']) {
    const backup = { ...previous, resourceMode };
    assert.deepEqual(parseLibrary(serializeLibrary(backup)), backup);
  }
});

test('资源档位独立合并，旧备份保留本地档位', () => {
  const local = {
    ...library([echo('a')]), resourceMode: 'auto', resourceInventory: { experience: 12_000, tuners: 5 },
  };
  const incomingInventory = { experience: null, tuners: 0 };
  const inventoryOnly = mergeLibraries(local, { ...library(), resourceInventory: incomingInventory });
  assert.equal(inventoryOnly.resourceMode, 'auto');
  assert.deepEqual(inventoryOnly.resourceInventory, incomingInventory);

  const modeOnly = mergeLibraries(local, { ...library(), resourceMode: 'balanced' });
  assert.equal(modeOnly.resourceMode, 'balanced');
  assert.deepEqual(modeOnly.resourceInventory, local.resourceInventory);
  assert.equal(mergeLibraries(library(), { ...library(), resourceMode: 'tuners' }).resourceMode, 'tuners');
  assert.equal(Object.hasOwn(mergeLibraries(library(), library()), 'resourceMode'), false);
});

test('拒绝不受支持的资源档位', () => {
  for (const resourceMode of [null, 1200, '', 'manual', 'AUTO', {}]) {
    const backup = { ...library(), resourceMode };
    assert.throws(() => parseLibrary(serializeLibrary(backup)), /资源倾向/);
    assert.throws(() => mergeLibraries(library(), backup), /资源倾向/);
  }
});

test('序列化限制 UTF-8 字节大小', () => {
  assert.throws(() => serializeLibrary(library([echo('a', 3, { name: '声'.repeat(700_000) })])), /2 MiB/);
});
