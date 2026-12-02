import React, { useEffect, useMemo, useState } from 'react';
import { CHARACTERS, getMainStats, scoreEcho } from './scoring.js';
import { CharacterFields, EchoFields, draftToEcho, echoName, newDraft, scoreInput } from './echo-form.jsx';
import { RESOURCE_CHOICES, TUNER_EXPERIENCE_RATE, estimateResourcePreference } from './resource-preference.js';

const reasonText = {
  'target-impossible': '剩余词条即使全部抽到最高贡献，也无法达到目标分。',
  'fully-tuned': '五条副词条已开完，声骸达到目标分。',
  'continue-cheaper': '再开一条的期望成本较低，开出后可以重新判断。',
  'replace-cheaper': '当前阶段回收并换同主词条新胚子的期望成本较低。',
  'no-replacement-path': '眼下这件仍有达标路线，同主词条的新胚子无法达到目标。',
  'start-tuning': '从当前同主词条胚子开始调谐。',
};

const actionText = { continue: '继续开', stop: '止损', complete: '已达标' };
const numberFormat = new Intl.NumberFormat('zh-CN');

function probabilityLabel(probability) {
  const percent = probability * 100;
  if (percent === 0 || percent === 100) return `${percent}%`;
  if (percent < 0.01) return '<0.01%';
  if (percent > 99.99) return '>99.99%';
  return `${percent.toFixed(2)}%`;
}

function useCalculation(kind, input) {
  const [response, setResponse] = useState(null);
  useEffect(() => {
    if (!input) return;
    let worker;
    const timer = setTimeout(() => {
      worker = new Worker(new URL('./calculation.worker.js', import.meta.url), { type: 'module' });
      worker.onmessage = ({ data }) => setResponse({ input, ...data });
      worker.onerror = () => setResponse({ input, error: '无法完成止损计算' });
      worker.postMessage({ kind, input });
    }, 120);
    return () => {
      clearTimeout(timer);
      worker?.terminate();
    };
  }, [kind, input]);
  return response?.input === input ? response : null;
}

function EchoComparison({ options, selected, response, onSelect, useReferenceTarget, onToggleTarget, referenceRule, onRuleChange }) {
  const probabilities = response?.result;
  const selectedOptions = selected.filter(Boolean);
  const probabilityById = new Map(selectedOptions.map((option, index) => [option.echo.id, probabilities?.[index]]));

  return (
    <section className="panel echo-comparison comparison-panel" aria-labelledby="comparison-heading">
      <div className="section-heading">
        <h2 id="comparison-heading">已有声骸对比</h2>
        <label className="comparison-target-toggle">
          <input className="comparison-target-checkbox" type="checkbox" checked={useReferenceTarget}
            disabled={!options.length && !useReferenceTarget} onChange={(event) => onToggleTarget(event.target.checked)} />
          用参考声骸作目标
        </label>
      </div>
      {options.length === 0 ? (
        <p className="comparison-empty">声骸库为空</p>
      ) : (
        <>
          <div className="field-grid comparison-grid">
            {selected.map((option, index) => {
              const otherId = selected[1 - index]?.echo.id;
              const probability = probabilityById.get(option?.echo.id);
              return (
                <div className="comparison-entry" key={index}>
                  <label className="field">
                    <span>参考声骸 {index + 1}</span>
                    <select value={option?.echo.id ?? ''} onChange={(event) => onSelect(index, event.target.value)}>
                      <option value="">不选择</option>
                      {options.map(({ echo, score }) => (
                        <option key={echo.id} value={echo.id} disabled={echo.id === otherId}>
                          {echoName(echo)}{echo.name && ` · ${echo.cost}C`} · {score.toFixed(2)} 分
                        </option>
                      ))}
                    </select>
                  </label>
                  {option && (
                    <dl className="comparison-metrics" aria-live="polite">
                      <div><dt>参考分</dt><dd>{option.score.toFixed(2)}</dd></div>
                      <div><dt>拉满后超过</dt><dd>{probability === undefined ? '—' : probabilityLabel(probability)}</dd></div>
                    </dl>
                  )}
                </div>
              );
            })}
          </div>
          {selectedOptions.length === 2 && (
            <div className="comparison-combined" aria-live="polite">
              <span>拉满后同时超过两件</span>
              <strong className="mono">{probabilities ? probabilityLabel(Math.min(...probabilities)) : '—'}</strong>
            </div>
          )}
          {useReferenceTarget && selectedOptions.length === 2 && (
            <div className="segmented comparison-rule" role="group" aria-label="参考目标条件">
              <button type="button" aria-pressed={referenceRule === 'any'}
                onClick={() => onRuleChange('any')}>超过任意一件</button>
              <button type="button" aria-pressed={referenceRule === 'both'}
                onClick={() => onRuleChange('both')}>同时超过两件</button>
            </div>
          )}
          {selectedOptions.length > 0 && !probabilities && (
            <p className={response?.error ? 'form-error' : 'comparison-empty'} role="status">
              {response?.error ?? '正在计算超过概率…'}
            </p>
          )}
        </>
      )}
    </section>
  );
}

function StopResult({ current, response, pendingStatus, opened, enhancedStage, estimated, inventory, onSave }) {
  const result = response?.result;
  const status = response?.error ?? pendingStatus;
  const missing = [];
  if (result?.action === 'continue' && inventory) {
    const experienceShortfall = result.nextExperience - inventory.experience;
    const tunerShortfall = result.nextTuners - inventory.tuners;
    if (experienceShortfall > 0) missing.push(`${numberFormat.format(experienceShortfall)} 经验`);
    if (tunerShortfall > 0) missing.push(`${numberFormat.format(tunerShortfall)} 调谐器`);
  }
  const waitingForMaterials = missing.length > 0;
  return (
    <aside className="panel result-panel">
      <div className="result-top">
        <h2>止损结果</h2>
        <span className="stage-tag mono">+{enhancedStage * 5}</span>
      </div>
      <div className="score-hero">
        <span className="result-label">{estimated ? '当前评分 · 未填主词条按满级' : '当前评分'}</span>
        <div className="big-score">
          <strong>{current ? current.score.toFixed(2) : '—'}</strong>
          <small>/ 50</small>
          {current && <span className={`grade grade-${current.grade.toLowerCase()}`}>{current.grade}</span>}
        </div>
      </div>
      <div className="metrics">
        <div>
          <span>拉满达标率</span>
          <strong>{result ? probabilityLabel(result.probability) : '—'}</strong>
        </div>
        <div>
          <span>最终最高分</span>
          <strong>{result ? result.bestPossibleScore.toFixed(2) : '—'}</strong>
        </div>
      </div>
      <progress className="probability-track" aria-label="拉满达标率" max="1" value={result?.probability ?? 0} />
      <div className={`advice ${waitingForMaterials ? 'waiting' : result?.action ?? 'pending'}`} aria-live="polite">
        <span className="advice-icon" aria-hidden="true">{waitingForMaterials ? '‖' : result?.action === 'stop' ? '↘' : '↗'}</span>
        <div>
          <strong>{waitingForMaterials ? '材料不足，暂缓' : result ? actionText[result.action] : status}</strong>
          {waitingForMaterials ? <p>下一条还缺 {missing.join('、')}。补足后继续开。</p>
            : result && <p>{reasonText[result.reason]}</p>}
        </div>
      </div>
      {result && (
        <dl className="cost-list">
          {opened < 5 && (
            <div>
              <dt>下一条消耗</dt>
              <dd>{numberFormat.format(result.nextExperience)} 经验 · {result.nextTuners} 调谐器</dd>
            </div>
          )}
          {enhancedStage > 0 && (
            <div>
              <dt>当前回收估算</dt>
              <dd>{numberFormat.format(result.recoverExperience)} 经验 · {result.recoverTuners} 调谐器</dd>
            </div>
          )}
        </dl>
      )}
      <button type="button" className="button wide" onClick={onSave} disabled={!current}>加入声骸库</button>
      <details className="model-details">
        <summary>模型假设</summary>
        <p>概率按当前胚子开完五条计算。词条类型无放回，各档位按库洛韩服公布的条件概率独立抽取。</p>
        <p>目标按 +25 主词条评分。经验从所选强化阶段起算，回收按 75% 经验和 30% 调谐器估算。换胚子时沿用角色、COST 和主词条。</p>
      </details>
    </aside>
  );
}

export default function Calculator({
  echoes, savedInventory, resourceMode, onResourceModeChange, canEditResources, onInventoryChange, onCreateEcho,
}) {
  const [characterId, setCharacterId] = useState(1102);
  const [presetFile, setPresetFile] = useState('calc.json');
  const [draft, setDraft] = useState(() => newDraft());
  const [paidStage, setPaidStage] = useState(null);
  const [target, setTarget] = useState('39');
  const [replacementCost, setReplacementCost] = useState('0');
  const [comparisonIds, setComparisonIds] = useState(['', '']);
  const [useReferenceTarget, setUseReferenceTarget] = useState(false);
  const [referenceRule, setReferenceRule] = useState('any');
  const character = CHARACTERS.find(({ id }) => id === characterId);
  const preset = character.presets.find(({ file }) => file === presetFile);
  const enhancedStage = Math.max(paidStage ?? 0, draft.sub.length);
  const values = useMemo(() => {
    const echo = draftToEcho(draft);
    const fullMain = getMainStats(echo.cost, echo.primary);
    const validMain = [echo.mainValue, echo.secondaryValue].every((value, index) => (
      Number.isFinite(value) && value >= 0 && value <= fullMain[index].value
    ));
    const full = scoreEcho(preset, { cost: echo.cost, main: fullMain }, character.attr);
    const current = validMain ? scoreEcho(preset, scoreInput(echo), character.attr) : null;
    return { echo, full, current };
  }, [draft, character, preset]);
  const draws = useMemo(() => ({
    mainRaw: values.full.mainRaw,
    maxScore: values.full.maxScore,
    weights: preset.effective_sub_props,
    opened: values.echo.sub,
  }), [values.full.mainRaw, values.full.maxScore, preset, values.echo.sub]);
  const comparisonOptions = useMemo(() => echoes.map((echo) => ({
    echo,
    score: scoreEcho(preset, scoreInput(echo), character.attr).score,
  })), [echoes, preset, character.attr]);
  const selected = useMemo(() => comparisonIds.map((id) => (
    comparisonOptions.find((option) => option.echo.id === id) ?? null
  )), [comparisonIds, comparisonOptions]);
  const benchmarkScores = useMemo(() => selected.filter(Boolean).map((option) => option.score), [selected]);
  const referenceThreshold = benchmarkScores.length
    ? (referenceRule === 'both' ? Math.max(...benchmarkScores) : Math.min(...benchmarkScores))
    : null;
  const targetScore = useReferenceTarget ? referenceThreshold : target === '' ? null : Number(target);
  const validMain = values.current !== null;
  const automaticPreference = savedInventory
    ? estimateResourcePreference(savedInventory.experience, savedInventory.tuners)
    : null;
  const automaticResources = resourceMode === 'auto';
  const tunerWeight = automaticResources
    ? automaticPreference?.tunerWeight
    : RESOURCE_CHOICES.find(({ id }) => id === resourceMode).tunerWeight;
  const inventory = automaticResources && automaticPreference ? savedInventory : null;
  const command = useMemo(() => {
    if (!Number.isFinite(targetScore) || targetScore < 0 || targetScore > 50
        || !Number.isFinite(+replacementCost) || +replacementCost < 0 || !validMain
        || tunerWeight === undefined) return null;
    return {
      ...draws,
      enhancedStage,
      target: targetScore,
      strictTarget: useReferenceTarget,
      experienceWeight: 1,
      tunerWeight,
      replacementCost: Number(replacementCost),
    };
  }, [targetScore, useReferenceTarget, replacementCost, validMain, draws, tunerWeight, enhancedStage]);
  const response = useCalculation('stop', command);
  let pendingStatus = '请检查目标与词条数值';
  if (command) pendingStatus = '计算中…';
  else if (useReferenceTarget && referenceThreshold === null) pendingStatus = '请选择参考声骸';
  else if (automaticResources && !inventory) pendingStatus = '请填写背包经验和调谐器数量';
  const comparisonCommand = useMemo(() => benchmarkScores.length
    ? { ...draws, benchmarkScores }
    : null, [draws, benchmarkScores]);
  const comparisonResponse = useCalculation('comparison', comparisonCommand);

  return (
    <div className="calculator-layout">
      <section className="panel settings-panel">
        <CharacterFields character={character} preset={preset} onChange={(id, file) => {
          setCharacterId(id);
          setPresetFile(file);
        }} />
        <div className="divider" />
        <EchoFields draft={draft} onChange={setDraft} attr={character.attr} />
        <div className="divider" />
        <div className="section-heading"><h2>目标与资源</h2></div>
        <div className="field-grid target-fields">
          {useReferenceTarget ? (
            <div className="field">
              <span>目标分数</span>
              <output className="target-threshold mono" aria-label="参考止损门槛">
                {referenceThreshold === null ? '—' : `> ${referenceThreshold.toFixed(2)} 分`}
              </output>
            </div>
          ) : (
            <label className="field">
              <span>目标分数</span>
              <span className="number-field">
                <input type="number" min="0" max="50" step="0.01" value={target}
                  onChange={(event) => setTarget(event.target.value)} />
                <span aria-hidden="true">/ 50</span>
              </span>
            </label>
          )}
          <label className="field">
            <span>同主词条新胚子估价</span>
            <span className="number-field">
              <input type="number" min="0" step="1" value={replacementCost}
                onChange={(event) => setReplacementCost(event.target.value)} />
              <span>经验</span>
            </span>
          </label>
          <label className="field">
            <span>当前强化阶段</span>
            <select value={enhancedStage} onChange={(event) => {
              const stage = Number(event.target.value);
              setPaidStage(stage === draft.sub.length ? null : stage);
            }}>
              {[0, 1, 2, 3, 4, 5].slice(draft.sub.length).map((stage) => (
                <option key={stage} value={stage}>+{stage * 5}</option>
              ))}
            </select>
          </label>
        </div>
        <div className="resource-field">
          <span className="field-label">资源紧缺</span>
          <div className="segmented resource-options" role="group" aria-label="资源紧缺">
            <button type="button" aria-pressed={automaticResources} disabled={!canEditResources}
              onClick={() => onResourceModeChange('auto')}>自动</button>
            {RESOURCE_CHOICES.map((choice) => (
              <button type="button" key={choice.id} aria-pressed={choice.id === resourceMode} disabled={!canEditResources}
                onClick={() => onResourceModeChange(choice.id)}>{choice.title}</button>
            ))}
          </div>
          <span className="rate-hint">1 调谐器 ≈ {numberFormat.format(automaticResources ? TUNER_EXPERIENCE_RATE : tunerWeight)} 经验</span>
        </div>
        {automaticResources && (
          <div className="field-grid inventory-fields">
            <label className="field">
              <span>剩余声骸经验</span>
              <input type="number" min="0" step="1" inputMode="numeric" value={savedInventory?.experience ?? ''}
                disabled={!canEditResources} onChange={(event) => {
                  if (!event.target.validity.badInput) onInventoryChange('experience', event.target.value);
                }} />
            </label>
            <label className="field">
              <span>剩余调谐器</span>
              <input type="number" min="0" step="1" inputMode="numeric" value={savedInventory?.tuners ?? ''}
                disabled={!canEditResources} onChange={(event) => {
                  if (!event.target.validity.badInput) onInventoryChange('tuners', event.target.value);
                }} />
            </label>
            <div className="field">
              <span>自动判断</span>
              <output className="inventory-diagnosis" aria-label="自动资源判断">{automaticPreference?.title ?? '—'}</output>
            </div>
          </div>
        )}
      </section>
      <div className="calculator-side">
        <StopResult current={values.current} response={response} pendingStatus={pendingStatus}
          opened={draft.sub.length} enhancedStage={enhancedStage}
          inventory={inventory}
          estimated={enhancedStage < 5 && (!draft.mainValue || !draft.secondaryValue)}
          onSave={() => onCreateEcho(values.echo)} />
        <EchoComparison options={comparisonOptions} selected={selected} response={comparisonResponse}
          useReferenceTarget={useReferenceTarget} onToggleTarget={setUseReferenceTarget}
          referenceRule={referenceRule} onRuleChange={setReferenceRule}
          onSelect={(index, id) => setComparisonIds((ids) => ids.map((current, position) => position === index ? id : current))} />
      </div>
    </div>
  );
}
