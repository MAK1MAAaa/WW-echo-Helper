import { SUBSTAT_ROLLS } from './echo-rolls.js'
import { displayScore } from './scoring.js'

export const EXPERIENCE_LEVELS = [0, 4_400, 16_500, 39_600, 79_100, 142_600]
const SLOTS = 5
const TUNERS_PER_SLOT = 10
const EXPERIENCE_REFUND = 0.75
const TUNER_REFUND = 0.30
const STATS = Object.keys(SUBSTAT_ROLLS)

function checkNumber(value, label) {
  if (!Number.isFinite(value) || value < 0) {
    throw new RangeError(`${label}必须是非负有限数值`)
  }
}

function contribution(weight, value) {
  const raw = weight * value
  if (!Number.isFinite(raw) || raw > Number.MAX_VALUE / SLOTS) {
    throw new RangeError('副词条分值超出计算范围')
  }
  return raw
}

function distribution(stat, weight) {
  const byScore = new Map()
  let total = 0
  for (const { value, probability } of SUBSTAT_ROLLS[stat]) {
    if (!probability) continue
    const raw = contribution(weight, value)
    byScore.set(raw, (byScore.get(raw) ?? 0) + probability)
    total += probability
  }

  return [...byScore.entries()]
    .sort(([a], [b]) => a - b)
    .map(([raw, mass]) => ({ raw, probability: mass / total }))
}

function addTailMass(sets) {
  const options = sets.flat().sort((a, b) => a.raw - b.raw)
  let mass = 0
  for (let i = options.length - 1; i >= 0; i--) {
    mass += options[i].probability / sets.length
    options[i] = { raw: options[i].raw, tail: Math.min(1, mass) }
  }
  return options
}

function tailProbability(options, raw, passes) {
  let low = 0
  let high = options.length
  while (low < high) {
    const middle = Math.floor((low + high) / 2)
    if (passes(raw + options[middle].raw)) {
      high = middle
    } else {
      low = middle + 1
    }
  }
  return options[low]?.tail ?? 0
}

function buildTree(weights) {
  const rolls = STATS.map(stat => distribution(stat, weights[stat] ?? 0))
  const states = new Map()

  function getState(mask) {
    const existing = states.get(mask)
    if (existing) return existing

    const remaining = []
    for (let index = 0; index < STATS.length; index++) {
      if (!(mask & (1 << index))) remaining.push(index)
    }
    const count = STATS.length - remaining.length
    const needed = SLOTS - count
    const min = remaining.map(index => rolls[index][0].raw).sort((a, b) => a - b).slice(0, needed)
    const max = remaining.map(index => rolls[index].at(-1).raw).sort((a, b) => b - a).slice(0, needed)
    const state = {
      count,
      remaining,
      low: min.reduce((sum, raw) => sum + raw, 0),
      high: max.reduce((sum, raw) => sum + raw, 0),
      max,
      tail: needed === 1 ? addTailMass(remaining.map(index => rolls[index])) : null,
    }
    states.set(mask, state)
    return state
  }

  function newTraversal(passes) {
    const probabilityCache = new Map()

    function getOutcome(state, raw) {
      if (state.count === SLOTS) return passes(raw) ? 1 : -1

      // Allow for rounding in the grouped bounds. Close calls go through the
      // original draw order and the same display rounding as current scoring.
      const high = raw + state.high
      const margin = state.tail ? 0 : high * Number.EPSILON * (SLOTS + 2)
      if (!passes(high + margin)) return -1
      if (passes(Math.max(0, raw + state.low - margin))) return 1
      return 0
    }

    function probability(mask, raw) {
      const state = getState(mask)
      const outcome = getOutcome(state, raw)
      if (outcome) return outcome > 0 ? 1 : 0
      if (state.tail) return tailProbability(state.tail, raw, passes)

      let cache = probabilityCache.get(mask)
      if (!cache) {
        cache = new Map()
        probabilityCache.set(mask, cache)
      }
      if (cache.has(raw)) return cache.get(raw)

      let mass = 0
      for (const index of state.remaining) {
        const nextMask = mask | (1 << index)
        for (const option of rolls[index]) {
          mass += option.probability * probability(nextMask, raw + option.raw)
        }
      }
      const result = Math.min(1, mass / state.remaining.length)
      cache.set(raw, result)
      return result
    }

    function policy(benefit, netCosts) {
      const cacheByMask = new Map()
      const abandon = { net: 0, success: 0 }

      function keepOpening(mask, raw, state = getState(mask), outcome = getOutcome(state, raw)) {
        const nextCost = netCosts[state.count + 1] - netCosts[state.count]
        if (outcome > 0) {
          return { net: netCosts[SLOTS] - netCosts[state.count], success: 1 }
        }
        if (outcome < 0) return { net: nextCost, success: 0 }
        if (state.tail) {
          return { net: nextCost, success: tailProbability(state.tail, raw, passes) }
        }

        let net = 0
        let success = 0
        for (const index of state.remaining) {
          const nextMask = mask | (1 << index)
          for (const option of rolls[index]) {
            const next = decide(nextMask, raw + option.raw)
            net += next.net * option.probability
            success += next.success * option.probability
          }
        }
        return {
          net: nextCost + net / state.remaining.length,
          success: Math.min(1, success / state.remaining.length),
        }
      }

      function decide(mask, raw) {
        const state = getState(mask)
        const outcome = getOutcome(state, raw)
        if (outcome < 0) return abandon

        // One remaining opening is evaluated with a precomputed tail distribution.
        if (state.tail || outcome > 0) {
          const continuation = keepOpening(mask, raw, state, outcome)
          return continuation.net < benefit * continuation.success ? continuation : abandon
        }

        let cache = cacheByMask.get(mask)
        if (!cache) {
          cache = new Map()
          cacheByMask.set(mask, cache)
        }
        const known = cache.get(raw)
        if (known) return known
        const continuation = keepOpening(mask, raw, state, outcome)
        const optimal = continuation.net < benefit * continuation.success ? continuation : abandon
        cache.set(raw, optimal)
        return optimal
      }

      return keepOpening
    }

    return { probability, policy }
  }

  return { getState, newTraversal }
}

function getBestRaw(raw, remaining) {
  // There are at most five remaining values. Test all their possible addition
  // orders so the projected maximum also matches the display at rounding ties.
  if (!remaining.length) return raw
  let best = raw
  for (let index = 0; index < remaining.length; index++) {
    const next = remaining.slice()
    const [value] = next.splice(index, 1)
    best = Math.max(best, getBestRaw(raw + value, next))
  }
  return best
}

function findRestartBenefit(traversal, mainRaw, netCosts, replacementCost, probability) {
  // Failed attempts recover resources. A successful attempt forfeits its refund,
  // so that refund adds the same constant to every policy's cost per success.
  // For each trial benefit, the Bellman policy minimizes net - benefit * success.
  // Updating benefit to the chosen policy's net / success solves the renewal cost.
  let benefit = (replacementCost + netCosts[SLOTS]) / probability
  for (let iteration = 0; iteration < 64; iteration++) {
    if (!Number.isFinite(benefit)) throw new RangeError('新胚子的期望成本超出计算范围')
    const fresh = traversal.policy(benefit, netCosts)(0, mainRaw)
    const next = (replacementCost + fresh.net) / fresh.success
    if (Math.abs(benefit - next) <= Math.max(1, benefit) * 1e-11) return next
    benefit = next
  }
  throw new Error('止损模型未能收敛')
}

function prepareDraw(mainRaw, maxScore, weights, opened) {
  checkNumber(mainRaw, '满级主词条分')
  checkNumber(maxScore, '归一化基准')
  if (!maxScore) throw new RangeError('归一化基准须大于 0')
  if (opened.length > SLOTS) throw new RangeError('声骸最多有五条副词条')

  for (const stat of STATS) checkNumber(weights[stat] ?? 0, `${stat}权重`)
  let mask = 0
  let raw = mainRaw
  for (const { stat, value } of opened) {
    const index = STATS.indexOf(stat)
    if (index < 0) throw new RangeError(`未知副词条 ${stat}`)
    if (mask & (1 << index)) throw new RangeError(`重复副词条 ${stat}`)
    checkNumber(value, `${stat}数值`)
    mask |= 1 << index
    raw += contribution(weights[stat] ?? 0, value)
  }
  return { mask, raw, score: value => displayScore(value, maxScore), tree: buildTree(weights) }
}

export function compareCompletion({ mainRaw, maxScore, weights, opened = [], benchmarkScores }) {
  if (!Array.isArray(benchmarkScores) || benchmarkScores.length < 1 || benchmarkScores.length > 2) {
    throw new RangeError('请选择一到两件声骸作为对比')
  }
  for (const benchmark of benchmarkScores) {
    checkNumber(benchmark, '对比分数')
    if (benchmark > 50) throw new RangeError('对比分数须为 0 到 50')
  }
  const { mask, raw, score, tree } = prepareDraw(mainRaw, maxScore, weights, opened)
  return benchmarkScores.map(benchmark => tree
    .newTraversal(value => score(value) > benchmark)
    .probability(mask, raw))
}

export function analyzeStop({
  mainRaw, maxScore, weights, opened = [], target, strictTarget = false,
  experienceWeight = 1, tunerWeight = 1_200, replacementCost = 0, enhancedStage = opened.length,
}) {
  checkNumber(target, '目标分数')
  checkNumber(experienceWeight, '经验权重')
  checkNumber(tunerWeight, '调谐器权重')
  checkNumber(replacementCost, '胚子成本')
  if (target > 50) throw new RangeError('目标分数须为 0 到 50')
  if (!experienceWeight && !tunerWeight) throw new RangeError('至少有一种材料权重须大于 0')
  const { mask, raw, score, tree } = prepareDraw(mainRaw, maxScore, weights, opened)
  if (!Number.isInteger(enhancedStage) || enhancedStage < opened.length || enhancedStage > SLOTS) {
    throw new RangeError('强化阶段须为已调谐条数到 5 之间的整数')
  }

  const state = tree.getState(mask)
  const bestPossibleScore = score(getBestRaw(raw, state.max))
  const meetsTarget = strictTarget ? value => value > target : value => value >= target
  const stage = opened.length
  const result = {
    probability: 0,
    bestPossibleScore,
    nextExperience: stage < SLOTS
      ? Math.max(0, EXPERIENCE_LEVELS[stage + 1] - EXPERIENCE_LEVELS[enhancedStage])
      : 0,
    nextTuners: stage < SLOTS ? TUNERS_PER_SLOT : 0,
    recoverExperience: EXPERIENCE_LEVELS[enhancedStage] * EXPERIENCE_REFUND,
    recoverTuners: stage * TUNERS_PER_SLOT * TUNER_REFUND,
    restartCost: null,
    continueCost: null,
    stopCost: null,
  }

  if (!meetsTarget(bestPossibleScore)) {
    return { ...result, action: 'stop', reason: 'target-impossible' }
  }
  if (stage === SLOTS) {
    return { ...result, probability: 1, action: 'complete', reason: 'fully-tuned' }
  }

  const traversal = tree.newTraversal(value => meetsTarget(score(value)))
  result.probability = traversal.probability(mask, raw)
  const freshProbability = traversal.probability(0, mainRaw)
  if (!freshProbability) {
    return { ...result, action: 'continue', reason: 'no-replacement-path' }
  }

  const refund = (level, count) => EXPERIENCE_LEVELS[level] * EXPERIENCE_REFUND * experienceWeight
    + count * TUNERS_PER_SLOT * TUNER_REFUND * tunerWeight
  // Already invested XP follows the enhancement level. Tuner spending follows
  // the number of revealed substats, even when all XP was paid up front.
  const netCostsAt = minLevel => EXPERIENCE_LEVELS.map((_, count) => {
    const level = Math.max(minLevel, count)
    const cost = EXPERIENCE_LEVELS[level] * experienceWeight + count * TUNERS_PER_SLOT * tunerWeight
    return cost - refund(level, count)
  })
  const freshNetCosts = netCostsAt(0)
  const benefit = findRestartBenefit(traversal, mainRaw, freshNetCosts, replacementCost, freshProbability)
  const currentNetCosts = enhancedStage === stage ? freshNetCosts : netCostsAt(enhancedStage)
  const continuation = traversal.policy(benefit, currentNetCosts)(mask, raw)
  const difference = continuation.net - benefit * continuation.success

  result.restartCost = benefit + refund(SLOTS, SLOTS)
  result.stopCost = result.restartCost - refund(enhancedStage, stage)
  result.continueCost = result.stopCost + difference
  const starting = !stage && !enhancedStage && !replacementCost
  const shouldContinue = starting || difference < 0
  return {
    ...result,
    action: shouldContinue ? 'continue' : 'stop',
    reason: starting ? 'start-tuning' : shouldContinue ? 'continue-cheaper' : 'replace-cheaper',
  }
}
