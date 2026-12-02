import weightData from '../data/loping151_builtin_weights.json' with { type: 'json' };

export const COSTS = [1, 3, 4];

const mainMax = {
  1: { '攻击%': 18, '生命%': 22.8, '防御%': 18 },
  3: { '属性伤害加成': 30, '攻击%': 30, '生命%': 30, '防御%': 38, '共鸣效率': 32 },
  4: { '暴击': 22, '暴击伤害': 44, '攻击%': 33, '生命%': 33, '防御%': 41.8, '治疗效果加成': 26.4 },
};

const fixedMain = {
  1: { stat: '生命', value: 2280 },
  3: { stat: '攻击', value: 100 },
  4: { stat: '攻击', value: 150 },
};

export const MAIN_STATS = Object.fromEntries(COSTS.map(cost => [cost, Object.keys(mainMax[cost])]));

// Restore the full precision of the CDN calc.json values documented in the scoring rules.
const mainPrecision = {
  1108: {
    1: { '攻击%': 0.528947 },
    3: { '攻击': 0.020629, '攻击%': 0.248605, '属性伤害加成': 0.248605 },
    4: { '攻击': 0.016186, '攻击%': 0.214945, '暴击': 0.241813, '暴击伤害': 0.161209 },
  },
  1206: {
    3: { '共鸣效率': 0.25782 },
  },
  1312: {
    1: { '攻击%': 0.570461 },
    3: { '攻击': 0.025329, '攻击%': 0.257848, '属性伤害加成': 0.257848 },
    4: { '攻击': 0.018712, '攻击%': 0.186541, '暴击': 0.339166, '暴击伤害': 0.169583 },
  },
  1413: {
    1: { '攻击%': 0.490854 },
    3: { '攻击': 0.026654, '攻击%': 0.205668, '属性伤害加成': 0.205668 },
    4: { '攻击%': 0.16051, '暴击': 0.291836, '暴击伤害': 0.145918 },
  },
  1512: {
    1: { '生命%': 0.147614 },
    3: { '生命%': 0.179314, '共鸣效率': 0.168107, '属性伤害加成': 0.179314 },
    4: { '生命%': 0.163013, '暴击': 0.203765, '暴击伤害': 0.12226, '治疗效果加成': 0.203766 },
  },
  1610: {
    1: { '攻击%': 0.536727 },
    3: { '攻击': 0.022382, '攻击%': 0.247431, '属性伤害加成': 0.247431 },
    4: { '攻击': 0.01578, '攻击%': 0.182354, '暴击': 0.265242, '暴击伤害': 0.165776 },
  },
};

const skillStats = ['普攻伤害加成', '重击伤害加成', '共鸣技能伤害加成', '共鸣解放伤害加成'];
const elementStats = new Set(['冷凝', '热熔', '导电', '气动', '衍射', '湮灭'].map(attr => `${attr}伤害加成`));
const grades = Object.entries(weightData.meta.scoring_grades)
  .sort((a, b) => b[1] - a[1])
  .map(([grade, total]) => [grade, total / 250]);

function getScoringPreset(preset, overrides) {
  const subProps = { ...preset.effective_sub_props };
  skillStats.forEach((stat, index) => {
    subProps[stat] = (preset.sub_props['技能伤害加成'] ?? 0) * (preset.skill_weight[index] ?? 0);
  });
  const mainProps = Object.fromEntries(COSTS.map(cost => [
    cost,
    { ...preset.main_props[cost], ...overrides?.[cost] },
  ]));
  return { ...preset, main_props: mainProps, effective_sub_props: subProps };
}

export const CHARACTERS = weightData.characters.map(character => ({
  ...character,
  presets: character.presets.map(preset =>
    getScoringPreset(preset, preset.file === 'calc.json' ? mainPrecision[character.id] : undefined),
  ),
}));

export function getMainMax(cost, stat) {
  const key = elementStats.has(stat) ? '属性伤害加成' : stat;
  const values = mainMax[cost];
  return values && Object.hasOwn(values, key) ? values[key] : undefined;
}

export function getMainStats(cost, stat, value = getMainMax(cost, stat), secondaryValue) {
  if (getMainMax(cost, stat) === undefined) {
    throw new RangeError('此 COST 没有该主词条');
  }
  const fixed = fixedMain[cost];
  return [{ stat, value }, { stat: fixed.stat, value: secondaryValue ?? fixed.value }];
}

function subScore(weights, { stat, value }) {
  return (Object.hasOwn(weights, stat) ? weights[stat] : 0) * value;
}

function mainScore(weights, prop, attr) {
  const { stat, value } = prop;
  const key = elementStats.has(stat) && (!attr || stat === `${attr}伤害加成`)
    ? '属性伤害加成'
    : stat;
  return subScore(weights, { stat: key, value });
}

function rate(ratio) {
  return grades.find(([, minimum]) => ratio >= minimum)?.[0] ?? 'C';
}

export function displayScore(raw, maxScore) {
  const truncated = Math.floor((raw / maxScore) * 50 * 100) / 100;
  return truncated > 49.95 ? 50 : truncated;
}

export function scoreEcho(preset, { cost, main = [], sub = [] }, attr = '') {
  const maxScore = preset.max_score[`${cost}c`];
  if (!(maxScore > 0)) {
    throw new RangeError('该预设没有这个 COST 的评分基准');
  }
  const mainRaw = main.reduce((sum, prop) => sum + mainScore(preset.main_props[cost], prop, attr), 0);
  let raw = mainRaw;
  let subRaw = 0;
  for (const prop of sub) {
    const contribution = subScore(preset.effective_sub_props, prop);
    raw += contribution;
    subRaw += contribution;
  }
  const ratio = raw / maxScore;
  return { score: displayScore(raw, maxScore), grade: rate(ratio), raw, ratio, mainRaw, subRaw, maxScore };
}

export function scoreLoadout(preset, echoes, attr = '') {
  const entries = echoes.map(echo => echo ? scoreEcho(preset, echo, attr) : null);
  const total = entries.reduce((sum, entry) => sum + (entry?.score ?? 0), 0);
  const score = Math.min(250, Math.round(total * 100) / 100);
  return { score, grade: rate(score / 250), entries };
}
