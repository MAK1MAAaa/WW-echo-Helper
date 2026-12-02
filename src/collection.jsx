import React, { useState } from 'react';
import { CHARACTERS, scoreEcho, scoreLoadout } from './scoring.js';
import { CharacterFields, echoName, formatStat, scoreInput, statLabel } from './echo-form.jsx';

export const emptySlots = [null, null, null, null, null];

export function updateLoadout(library, selection, slots) {
  const matches = ({ characterId, presetFile }) => (
    characterId === selection.characterId && presetFile === selection.presetFile
  );
  const otherLoadouts = library.loadouts.filter((loadout) => !matches(loadout));
  const loadouts = slots.some(Boolean) ? [...otherLoadouts, { ...selection, slots }] : otherLoadouts;
  return { ...library, loadouts };
}

function EchoSlot({ echo, entry, index, choices, onEquip, onNew }) {
  return (
    <article className={`equip-slot ${echo ? 'filled' : ''}`}>
      <div className="slot-top">
        <span className="slot-label mono">槽位 {index + 1}</span>
        {echo && <span className="cost-tag mono">{echo.cost}C</span>}
      </div>
      {echo ? (
        <div className="slot-content">
          <h3 title={echoName(echo)}>{echoName(echo)}</h3>
          <p>{statLabel(echo.primary)} {formatStat(echo.primary, echo.mainValue)}</p>
          <div className="slot-score">
            <strong className="mono">{entry.score.toFixed(2)}</strong>
            <span className={`grade grade-${entry.grade.toLowerCase()}`}>{entry.grade}</span>
          </div>
        </div>
      ) : (
        <button type="button" className="empty-slot" onClick={onNew} aria-label={`新建声骸并装备到槽位 ${index + 1}`}>
          <span aria-hidden="true">+</span>
          新建并装备
        </button>
      )}
      <select aria-label={`槽位 ${index + 1} 装备声骸`} value={echo?.id ?? ''}
        onChange={(event) => onEquip(event.target.value || null)}>
        <option value="">{echo ? '卸下声骸' : '从声骸库选择'}</option>
        {choices.map((item) => <option key={item.id} value={item.id}>{item.cost}C · {echoName(item)}</option>)}
      </select>
    </article>
  );
}

export default function Collection({ library, persist, onCreateEcho, onEditEcho }) {
  const [selection, setSelection] = useState({ characterId: 1102, presetFile: 'calc.json' });
  const { characterId, presetFile } = selection;
  const character = CHARACTERS.find(({ id }) => id === characterId);
  const preset = character.presets.find(({ file }) => file === presetFile);
  const loadout = library.loadouts.find((item) => (
    item.characterId === characterId && item.presetFile === presetFile
  ));
  const slotIds = loadout?.slots ?? emptySlots;
  const echoesById = new Map(library.echoes.map((echo) => [echo.id, echo]));
  const equipped = slotIds.map((id) => echoesById.get(id) ?? null);
  const totalCost = equipped.reduce((sum, echo) => sum + (echo?.cost ?? 0), 0);
  const total = scoreLoadout(preset, equipped.map((echo) => echo ? scoreInput(echo) : null), character.attr);

  return (
    <div className="collection-layout">
      <section className="panel loadout-panel">
        <div className="loadout-header">
          <CharacterFields character={character} preset={preset}
            onChange={(id, file) => setSelection({ characterId: id, presetFile: file })} />
          <div className="loadout-score">
            <div>
              <span className="result-label">角色总分</span>
              <div className="big-score">
                <strong>{total.score.toFixed(2)}</strong>
                <small>/ 250</small>
                <span className={`grade grade-${total.grade.toLowerCase()}`}>{total.grade}</span>
              </div>
            </div>
            <div className="cost-meter">
              <span>COST</span>
              <strong className="mono">{totalCost}<small> / 12</small></strong>
            </div>
          </div>
        </div>
        <div className="equip-grid">
          {equipped.map((echo, index) => {
            const choices = library.echoes.filter((item) => (
              (item.id === echo?.id || !slotIds.includes(item.id))
              && totalCost - (echo?.cost ?? 0) + item.cost <= 12
            ));
            return (
              <EchoSlot echo={echo} entry={total.entries[index]} index={index} choices={choices} key={index}
                onNew={() => onCreateEcho(null, { selection, index, remainingCost: 12 - totalCost, attr: character.attr })}
                onEquip={(id) => {
                  const slots = slotIds.map((current, position) => position === index ? id : current);
                  void persist((current) => updateLoadout(current, selection, slots));
                }} />
            );
          })}
        </div>
      </section>
      <section className="panel library-panel">
        <div className="section-heading">
          <h2>声骸库 <span className="count">{library.echoes.length}</span></h2>
          <button type="button" className="button primary" onClick={() => onCreateEcho()}>＋ 新建声骸</button>
        </div>
        {library.echoes.length === 0 ? (
          <div className="empty-library">声骸库为空</div>
        ) : (
          <div className="library-items">
            {library.echoes.map((echo) => {
              const rating = scoreEcho(preset, scoreInput(echo), character.attr);
              return (
                <article className="library-item" key={echo.id}>
                  <span className="cost-tag mono">{echo.cost}C</span>
                  <div className="item-main">
                    <h3>{echoName(echo)}</h3>
                    <p>{statLabel(echo.primary)} {formatStat(echo.primary, echo.mainValue)} · {echo.sub.length} 条副词条</p>
                  </div>
                  <span className="mono item-score">{rating.score.toFixed(2)}</span>
                  <span className={`grade grade-${rating.grade.toLowerCase()}`}>{rating.grade}</span>
                  <button type="button" className="button compact" onClick={() => onEditEcho(echo)}>编辑</button>
                </article>
              );
            })}
          </div>
        )}
      </section>
    </div>
  );
}
