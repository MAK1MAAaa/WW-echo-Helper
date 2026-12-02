import assert from 'node:assert/strict';
import test from 'node:test';
import { estimateResourcePreference, RESOURCE_CHOICES, TUNER_EXPERIENCE_RATE } from '../src/resource-preference.js';

const [experienceScarce, balanced, tunersScarce] = RESOURCE_CHOICES;

test('按一个调谐器折合 1200 经验判断两类资源的相对短缺', () => {
  assert.equal(TUNER_EXPERIENCE_RATE, 1200);
  assert.equal(estimateResourcePreference(11_999, 10), experienceScarce);
  assert.equal(estimateResourcePreference(12_000, 10), balanced);
  assert.equal(estimateResourcePreference(12_001, 10), tunersScarce);
});

test('正确处理一种或两种资源用完的情况', () => {
  assert.equal(estimateResourcePreference(0, 1), experienceScarce);
  assert.equal(estimateResourcePreference(1, 0), tunersScarce);
  assert.equal(estimateResourcePreference(0, 0), balanced);
});

test('忽略缺失、负数、非整数及超出精度的库存输入', () => {
  for (const invalid of [null, undefined, '', '10', -1, 1.5, NaN, Infinity, Number.MAX_SAFE_INTEGER + 1]) {
    assert.equal(estimateResourcePreference(invalid, 0), null);
    assert.equal(estimateResourcePreference(0, invalid), null);
  }
});

test('库存很大时仍能区分刚好均衡和相差一点经验', () => {
  const tuners = Math.floor(Number.MAX_SAFE_INTEGER / TUNER_EXPERIENCE_RATE);
  const experience = tuners * TUNER_EXPERIENCE_RATE;
  assert.equal(estimateResourcePreference(experience - 1, tuners), experienceScarce);
  assert.equal(estimateResourcePreference(experience, tuners), balanced);
  assert.equal(estimateResourcePreference(experience + 1, tuners), tunersScarce);
  assert.equal(estimateResourcePreference(Number.MAX_SAFE_INTEGER, tuners + 1), experienceScarce);
});
