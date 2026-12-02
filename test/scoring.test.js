import assert from 'node:assert/strict';
import test from 'node:test';
import { CHARACTERS, displayScore, getMainMax, getMainStats, scoreEcho, scoreLoadout } from '../src/scoring.js';

const sanhua = CHARACTERS.find(character => character.id === 1102);
const preset = sanhua.presets[0];
const critEcho = {
  cost: 4,
  main: getMainStats(4, '暴击'),
  sub: [
    { stat: '暴击', value: 8.1 },
    { stat: '暴击伤害', value: 16.2 },
    { stat: '攻击%', value: 9.4 },
    { stat: '攻击', value: 40 },
    { stat: '共鸣技能伤害加成', value: 9.4 },
  ],
};

test('单件评分复算散华 4C 样例，使用固定值与百分点', () => {
  const result = scoreEcho(preset, critEcho, sanhua.attr);
  assert.equal(result.score, 40.67);
  assert.equal(result.grade, 'SS');
  assert.equal(result.mainRaw, 14.75);
  assert.ok(Math.abs(result.raw - 66.143) < 1e-10);

  const untuned = scoreEcho(preset, { ...critEcho, sub: [] }, sanhua.attr);
  assert.equal(untuned.score, 9.06);
  assert.equal(untuned.grade, 'C');
});

test('五件装配使用各件显示分相加，空槽计零', () => {
  const idealSub = [
    { stat: '暴击', value: 10.5 },
    { stat: '暴击伤害', value: 21 },
    { stat: '攻击%', value: 11.6 },
    { stat: '攻击', value: 60 },
    { stat: '共鸣解放伤害加成', value: 11.6 },
  ];
  const ideal3 = { cost: 3, main: getMainStats(3, '冷凝伤害加成'), sub: idealSub };
  const ideal1 = { cost: 1, main: getMainStats(1, '攻击%'), sub: idealSub };
  const full = scoreLoadout(preset, [critEcho, ideal3, ideal3, ideal1, ideal1], sanhua.attr);
  assert.deepEqual(full.entries.map(entry => entry.score), [40.67, 50, 50, 50, 50]);
  assert.equal(full.score, 240.67);
  assert.equal(full.grade, 'SSS');

  const partial = scoreLoadout(preset, [null, critEcho], sanhua.attr);
  assert.equal(partial.entries[0], null);
  assert.equal(partial.score, 40.67);
  assert.equal(partial.grade, 'C');
});

test('元素伤害仅在匹配时套用角色的属性伤害权重', () => {
  const echo = { cost: 3, main: getMainStats(3, '冷凝伤害加成', 20, 50) };
  assert.equal(getMainMax(3, '冷凝伤害加成'), 30);
  assert.equal(scoreEcho(preset, echo, '冷凝').mainRaw, 6.75);
  assert.equal(scoreEcho(preset, echo, '热熔').mainRaw, 1.25);
  assert.throws(() => getMainStats(1, '冷凝伤害加成'), RangeError);
});

test('保留公开预设精度与网页分数舍入边界', () => {
  const feixue = CHARACTERS.find(character => character.id === 1108);
  assert.equal(feixue.presets[0].main_props[1]['攻击%'], 0.528947);
  assert.equal(displayScore(49.95, 50), 49.95);
  assert.equal(displayScore(49.96, 50), 50);
  assert.equal(displayScore(83, 50), 50);
});
