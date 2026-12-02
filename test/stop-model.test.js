import assert from 'node:assert/strict'
import test from 'node:test'
import { SUBSTAT_ROLLS } from '../src/echo-rolls.js'
import { CHARACTERS, getMainStats, scoreEcho } from '../src/scoring.js'
import { analyzeStop, compareCompletion } from '../src/stop-model.js'

const near = (actual, expected, error = 1e-10) => {
  assert.ok(Math.abs(actual - expected) < error, `${actual} ≠ ${expected}`)
}

const neutral = ['攻击', '生命', '防御', '共鸣效率'].map(stat => ({
  stat,
  value: SUBSTAT_ROLLS[stat][0].value,
}))

const critOnly = {
  mainRaw: 0,
  maxScore: 100,
  weights: { 暴击: 1 },
  target: 3,
}

test('指定一种副词条在五个无放回槽位出现的概率为 5/13', () => {
  const result = analyzeStop(critOnly)
  near(result.probability, 5 / 13)
  assert.equal(result.action, 'continue')
  assert.equal(result.reason, 'start-tuning')
  assert.equal(result.nextExperience, 4_400)
  assert.equal(result.nextTuners, 10)
})

test('目标要求同时出现两种指定词条时按无放回概率计算', () => {
  const result = analyzeStop({
    mainRaw: 0,
    maxScore: 20,
    weights: { 暴击: 1, 暴击伤害: 0.5 },
    target: 31,
  })
  near(result.probability, 5 * 4 / (13 * 12))
})

test('最后一槽同时考虑剩余种类和所需的数值档位', () => {
  const result = analyzeStop({ ...critOnly, opened: neutral, target: 4 })
  const highMass = SUBSTAT_ROLLS.暴击.filter(roll => roll.value >= 8.1)
    .reduce((sum, roll) => sum + roll.probability, 0)
  const critMass = SUBSTAT_ROLLS.暴击.reduce((sum, roll) => sum + roll.probability, 0)
  near(result.probability, highMass / critMass / 9)
  assert.equal(result.bestPossibleScore, 5.25)
  assert.equal(result.recoverExperience, 59_325)
  assert.equal(result.recoverTuners, 12)
})

test('同一条件下，偏重经验和偏重调谐器可得到不同建议', () => {
  const input = { ...critOnly, opened: neutral }
  const experience = analyzeStop({ ...input, experienceWeight: 1, tunerWeight: 0 })
  const tuners = analyzeStop({ ...input, experienceWeight: 0, tunerWeight: 1 })
  near(experience.probability, 1 / 9)
  near(tuners.probability, experience.probability)
  assert.equal(experience.action, 'stop')
  assert.ok(experience.stopCost < experience.continueCost)
  assert.equal(tuners.action, 'continue')
  assert.ok(tuners.continueCost < tuners.stopCost)
})

test('当前必定达标时，续开只需支付尚未投入的资源', () => {
  const replacementCost = 8_000
  const result = analyzeStop({ ...critOnly, mainRaw: 10, opened: neutral, replacementCost })
  near(result.probability, 1)
  assert.equal(result.action, 'continue')
  near(result.restartCost, 142_600 + 50 * 1_200 + replacementCost)
  near(result.continueCost, 63_500 + 10 * 1_200)
})

test('先强化到 +25 时保留实际经验回收并且只需补调谐器', () => {
  const result = analyzeStop({ ...critOnly, mainRaw: 10, opened: neutral, enhancedStage: 5 })
  assert.equal(result.action, 'continue')
  assert.equal(result.nextExperience, 0)
  assert.equal(result.nextTuners, 10)
  assert.equal(result.recoverExperience, 106_950)
  assert.equal(result.recoverTuners, 12)
  near(result.restartCost, 142_600 + 50 * 1_200)
  near(result.continueCost, 10 * 1_200)
  assert.throws(() => analyzeStop({ ...critOnly, opened: neutral, enhancedStage: 3 }), /强化阶段/)
})

test('昂贵的新胚子可以把经验型止损切换为继续', () => {
  const input = { ...critOnly, opened: neutral, experienceWeight: 1, tunerWeight: 0 }
  assert.equal(analyzeStop({ ...input, replacementCost: 0 }).action, 'stop')
  assert.equal(analyzeStop({ ...input, replacementCost: 200_000 }).action, 'continue')
})

test('已出现的低档有效词条无法再次抽中以弥补缺口', () => {
  const result = analyzeStop({
    ...critOnly,
    opened: [{ stat: '暴击', value: 6.3 }],
    target: 4,
  })
  assert.equal(result.probability, 0)
  assert.equal(result.action, 'stop')
  assert.equal(result.reason, 'target-impossible')
})

test('已开完的声骸只有达标或止损两种结果', () => {
  const opened = [...neutral, { stat: '暴击', value: 8.1 }]
  const success = analyzeStop({ ...critOnly, opened, target: 4 })
  assert.equal(success.probability, 1)
  assert.equal(success.action, 'complete')
  assert.equal(success.nextExperience, 0)
  assert.equal(success.nextTuners, 0)
  const failure = analyzeStop({ ...critOnly, opened, target: 5 })
  assert.equal(failure.probability, 0)
  assert.equal(failure.action, 'stop')
})

test('尾槽概率和已满结果与当前评分使用相同的分值截断', () => {
  const character = CHARACTERS.find(({ name }) => name === '洛瑟菈')
  const preset = character.presets.find(({ name }) => name === '洛瑟菈-声骸-羽落')
  const main = getMainStats(3, '属性伤害加成')
  const sub = [
    { stat: '生命%', value: 10.9 },
    { stat: '防御%', value: 13.8 },
    { stat: '暴击', value: 8.7 },
    { stat: '攻击%', value: 6.4 },
    { stat: '攻击', value: 40 },
  ]
  const { score, mainRaw, maxScore } = scoreEcho(preset, { cost: 3, main, sub }, character.attr)
  const inputs = { mainRaw, maxScore, weights: preset.effective_sub_props, target: 26.5 }
  assert.equal(score, 26.49)
  const completed = analyzeStop({ ...inputs, opened: sub })
  assert.equal(completed.probability, 0)
  assert.equal(completed.bestPossibleScore, score)

  const opened = sub.slice(0, 4)
  const remaining = Object.entries(SUBSTAT_ROLLS).filter(([stat]) =>
    !opened.some(prop => prop.stat === stat))
  let exact = 0
  for (const [stat, tiers] of remaining) {
    for (const { value, probability } of tiers) {
      const echo = { cost: 3, main, sub: [...opened, { stat, value }] }
      if (scoreEcho(preset, echo, character.attr).score >= inputs.target) {
        exact += probability / remaining.length
      }
    }
  }
  near(analyzeStop({ ...inputs, opened }).probability, exact)
})

test('显示 49.95 分时尚未达到 50 分，下一显示档直接为 50 分', () => {
  const input = { ...critOnly, maxScore: 50, weights: {}, target: 50 }
  assert.equal(analyzeStop({ ...input, mainRaw: 49.95 }).probability, 0)
  const capped = analyzeStop({ ...input, mainRaw: 49.96 })
  assert.equal(capped.bestPossibleScore, 50)
  assert.equal(capped.probability, 1)
})

test('比较两个基准时按选择顺序返回严格超分概率', () => {
  const scores = [4.05, 3.15]
  const probabilities = compareCompletion({ ...critOnly, opened: neutral, benchmarkScores: scores })
  for (const [index, minimum] of [8.7, 6.9].entries()) {
    const tierProbability = SUBSTAT_ROLLS.暴击.filter(({ value }) => value >= minimum)
      .reduce((sum, tier) => sum + tier.probability, 0)
    near(probabilities[index], tierProbability / 9)
  }
  assert.ok(probabilities[0] > 0 && probabilities[0] < probabilities[1])
})

test('未调谐时按全池无放回计算超分概率', () => {
  const [probability] = compareCompletion({ ...critOnly, benchmarkScores: [0] })
  near(probability, 5 / 13)
})

test('已开完时同分不算超越，显示封顶后无法超越 50 分', () => {
  const opened = [...neutral, { stat: '暴击', value: 8.1 }]
  assert.deepEqual(compareCompletion({ ...critOnly, opened, benchmarkScores: [4.05, 4.04] }), [0, 1])
  const capped = { mainRaw: 49.96, maxScore: 50, weights: {}, benchmarkScores: [49.95, 50] }
  assert.deepEqual(compareCompletion(capped), [1, 0])
})

test('严格目标下，最高可达分或已开完分数与目标同分时止损', () => {
  const opened = [...neutral, { stat: '暴击', value: 8.1 }]
  const input = { ...critOnly, opened, target: 4.05 }
  assert.equal(analyzeStop(input).action, 'complete')
  const tied = analyzeStop({ ...input, strictTarget: true })
  assert.equal(tied.action, 'stop')
  assert.equal(tied.reason, 'target-impossible')
  assert.equal(tied.probability, 0)

  const maximum = analyzeStop({ ...input, opened: neutral, target: 5.25, strictTarget: true })
  assert.equal(maximum.bestPossibleScore, 5.25)
  assert.equal(maximum.reason, 'target-impossible')
})

test('严格超分达标率与声骸对比一致，并正确处理 50 分封顶', () => {
  const input = { ...critOnly, opened: neutral, target: 4.05, strictTarget: true }
  const [expected] = compareCompletion({ ...input, benchmarkScores: [input.target] })
  assert.ok(expected > 0 && expected < analyzeStop({ ...input, strictTarget: false }).probability)
  near(analyzeStop(input).probability, expected)

  const capped = { ...input, mainRaw: 49.96, maxScore: 50, weights: {}, target: 49.95 }
  assert.equal(analyzeStop({ ...capped, mainRaw: 49.95 }).probability, 0)
  assert.equal(analyzeStop(capped).probability, 1)
  assert.equal(analyzeStop({ ...capped, target: 50 }).reason, 'target-impossible')
})

test('同一实际声骸严格超分目标下，资源权重可改变止损建议', () => {
  const character = CHARACTERS.find(({ id }) => id === 1102)
  const preset = character.presets[0]
  const cost = 4
  const main = getMainStats(cost, '暴击')
  const reference = [
    { stat: '重击伤害加成', value: 10.9 },
    { stat: '普攻伤害加成', value: 9.4 },
    { stat: '暴击', value: 9.3 },
    { stat: '共鸣解放伤害加成', value: 10.9 },
    { stat: '防御%', value: 10 },
  ]
  const { score: target, mainRaw, maxScore } = scoreEcho(preset, { cost, main, sub: reference }, character.attr)
  const opened = [
    { stat: '暴击', value: 6.9 },
    { stat: '普攻伤害加成', value: 9.4 },
    { stat: '防御%', value: 10.9 },
    { stat: '生命', value: 360 },
  ]
  const input = { mainRaw, maxScore, opened, weights: preset.effective_sub_props, target, strictTarget: true }
  const experience = analyzeStop({ ...input, tunerWeight: 600 })
  const tuners = analyzeStop({ ...input, tunerWeight: 2_400 })
  near(experience.probability, 0.11434733980579075)
  near(experience.probability, tuners.probability)
  assert.equal(experience.action, 'stop')
  assert.equal(tuners.action, 'continue')
})
