import React from 'react';
import { CHARACTERS, COSTS, getMainMax, getMainStats, MAIN_STATS } from './scoring.js';
import { SUBSTAT_ROLLS } from './echo-rolls.js';

const elements = ['冷凝', '热熔', '导电', '气动', '衍射', '湮灭'];
const flatStats = new Set(['攻击', '生命', '防御']);
const statLabels = {
  '暴击': '暴击率',
  '攻击%': '攻击力%',
  '攻击': '固定攻击',
  '生命': '固定生命',
  '防御': '固定防御',
};

export const statLabel = (stat) => statLabels[stat] ?? stat;
const statUnit = (stat) => flatStats.has(stat) ? '' : '%';
export const formatStat = (stat, value) => `${value}${statUnit(stat)}`;
export const echoName = (echo) => echo.name || `${echo.cost}C ${statLabel(echo.primary)}`;

const characterChoices = [...CHARACTERS].sort((left, right) => left.name.localeCompare(right.name, 'zh-CN'));

export function CharacterFields({ character, preset, onChange }) {
  return (
    <div className="field-grid character-fields">
      <label className="field">
        <span>角色</span>
        <select value={character.id} onChange={(event) => {
          const next = CHARACTERS.find(({ id }) => id === Number(event.target.value));
          onChange(next.id, next.presets[0].file);
        }}>
          {characterChoices.map((item) => (
            <option key={item.id} value={item.id}>{item.name} · {item.attr}</option>
          ))}
        </select>
      </label>
      <label className="field">
        <span>评分预设</span>
        <select value={preset.file} onChange={(event) => onChange(character.id, event.target.value)}>
          {character.presets.map((item) => (
            <option key={item.file} value={item.file}>{item.name}</option>
          ))}
        </select>
      </label>
    </div>
  );
}

function primaryOptions(cost, chosen) {
  const allowed = MAIN_STATS[cost].flatMap((stat) => (
    stat === '属性伤害加成' ? elements.map((element) => `${element}伤害加成`) : stat
  ));
  return chosen === '属性伤害加成' ? [...allowed, chosen] : allowed;
}

export function newDraft(cost = 4, attr = '冷凝') {
  return {
    cost,
    primary: cost === 3 ? `${attr}伤害加成` : cost === 4 ? '暴击' : '攻击%',
    mainValue: '',
    secondaryValue: '',
    sub: [],
  };
}

export function draftToEcho(draft) {
  const maxMain = getMainStats(draft.cost, draft.primary);
  return {
    cost: draft.cost,
    primary: draft.primary,
    mainValue: draft.mainValue === '' ? maxMain[0].value : Number(draft.mainValue),
    secondaryValue: draft.secondaryValue === '' ? maxMain[1].value : Number(draft.secondaryValue),
    sub: draft.sub,
  };
}

export function scoreInput(echo) {
  return {
    cost: echo.cost,
    main: getMainStats(echo.cost, echo.primary, echo.mainValue, echo.secondaryValue),
    sub: echo.sub,
  };
}

function MainValue({ label, stat, value, maximum, onChange }) {
  return (
    <label className="field">
      <span>{label}</span>
      <span className="number-field">
        <input type="number" min="0" max={maximum} step="any" value={value}
          placeholder={`满级 ${maximum}`} onChange={(event) => onChange(event.target.value)} />
        {statUnit(stat) && <span aria-hidden="true">%</span>}
      </span>
    </label>
  );
}

export function EchoFields({ draft, onChange, attr, maxCost = 4 }) {
  const fixedMain = getMainStats(draft.cost, draft.primary)[1];
  const used = new Set(draft.sub.map(({ stat }) => stat));
  const available = Object.keys(SUBSTAT_ROLLS).filter((stat) => !used.has(stat));
  const changeSub = (index, replacement) => {
    onChange({ ...draft, sub: draft.sub.map((row, position) => position === index ? replacement : row) });
  };
  const addSub = () => {
    const stat = available[0];
    onChange({ ...draft, sub: [...draft.sub, { stat, value: SUBSTAT_ROLLS[stat][0].value }] });
  };

  return (
    <>
      <div className="section-heading">
        <h2>主词条</h2>
        <div className="segmented" role="group" aria-label="COST">
          {COSTS.map((cost) => (
            <button type="button" key={cost} aria-pressed={draft.cost === cost} disabled={cost > maxCost} onClick={() => {
              if (draft.cost !== cost) onChange({ ...draft, ...newDraft(cost, attr), sub: draft.sub });
            }}>{cost}C</button>
          ))}
        </div>
      </div>
      <div className="field-grid main-fields">
        <label className="field">
          <span>第一主词条</span>
          <select value={draft.primary} onChange={(event) => onChange({ ...draft, primary: event.target.value, mainValue: '' })}>
            {primaryOptions(draft.cost, draft.primary).map((stat) => (
              <option key={stat} value={stat}>{statLabel(stat)}</option>
            ))}
          </select>
        </label>
        <MainValue label="第一条当前数值" stat={draft.primary} value={draft.mainValue}
          maximum={getMainMax(draft.cost, draft.primary)}
          onChange={(mainValue) => onChange({ ...draft, mainValue })} />
        <MainValue label={`第二条 · ${statLabel(fixedMain.stat)}`} stat={fixedMain.stat}
          value={draft.secondaryValue} maximum={fixedMain.value}
          onChange={(secondaryValue) => onChange({ ...draft, secondaryValue })} />
      </div>

      <div className="section-heading sub-heading">
        <h2>已开副词条</h2>
        <span className="mono sub-count">{draft.sub.length} / 5</span>
      </div>
      <div className="sub-rows">
        {draft.sub.map(({ stat, value }, index) => (
          <div className="sub-row" key={index}>
            <span className="mono slot-index">+{5 * (index + 1)}</span>
            <select value={stat} aria-label={`第 ${index + 1} 条副词条`} onChange={(event) => {
              const next = event.target.value;
              changeSub(index, { stat: next, value: SUBSTAT_ROLLS[next][0].value });
            }}>
              {Object.keys(SUBSTAT_ROLLS).filter((key) => key === stat || !used.has(key)).map((key) => (
                <option value={key} key={key}>{statLabel(key)}</option>
              ))}
            </select>
            <select value={value} aria-label={`第 ${index + 1} 条副词条数值`}
              onChange={(event) => changeSub(index, { stat, value: Number(event.target.value) })}>
              {SUBSTAT_ROLLS[stat].map(({ value: tier }) => (
                <option key={tier} value={tier}>{formatStat(stat, tier)}</option>
              ))}
            </select>
            <button className="icon-button" type="button" aria-label={`移除第 ${index + 1} 条副词条`}
              onClick={() => onChange({ ...draft, sub: draft.sub.filter((_, position) => position !== index) })}>×</button>
          </div>
        ))}
        {draft.sub.length < 5 && (
          <button className="add-row" type="button" onClick={addSub}>
            <span aria-hidden="true">+</span> 添加副词条
          </button>
        )}
      </div>
    </>
  );
}
