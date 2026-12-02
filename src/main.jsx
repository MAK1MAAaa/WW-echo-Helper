import React, { useEffect, useId, useRef, useState } from 'react';
import { createRoot } from 'react-dom/client';
import Calculator from './calculator.jsx';
import Collection, { emptySlots, updateLoadout } from './collection.jsx';
import { draftToEcho, EchoFields, newDraft } from './echo-form.jsx';
import { assertEcho, EMPTY_LIBRARY, mergeLibraries, parseLibrary, serializeLibrary } from './library.js';
import { DEFAULT_RESOURCE_MODE, RESOURCE_CHOICES, isResourceMode } from './resource-preference.js';
import './styles.css';

const webStorageKey = 'ww-echo-helper-library-v1';
const desktopStorage = window.echoStorage;

async function loadLibrary() {
  const text = desktopStorage ? await desktopStorage.load() : localStorage.getItem(webStorageKey);
  return text === null ? EMPTY_LIBRARY : parseLibrary(text);
}

async function saveLibrary(text) {
  if (desktopStorage) await desktopStorage.save(text);
  else localStorage.setItem(webStorageKey, text);
}

function showDownload(text) {
  const url = URL.createObjectURL(new Blob([text], { type: 'application/json' }));
  const anchor = document.createElement('a');
  anchor.download = 'ww-echo-helper.json';
  anchor.href = url;
  anchor.click();
  window.setTimeout(() => URL.revokeObjectURL(url), 1000);
}

function Modal({ title, busy, onClose, children }) {
  const ref = useRef(null);
  const titleId = useId();
  useEffect(() => {
    ref.current.showModal();
  }, []);
  return (
    <dialog className="modal" ref={ref} aria-labelledby={titleId}
      onCancel={(event) => { event.preventDefault(); if (!busy) onClose(); }}>
      <div className="modal-heading">
        <h2 id={titleId}>{title}</h2>
        <button type="button" className="icon-button" aria-label="关闭" disabled={busy} onClick={onClose}>×</button>
      </div>
      {children}
    </dialog>
  );
}

function EchoEditor({ modal, busy, error, onClose, onSubmit, onRemove }) {
  const [name, setName] = useState(modal.echo?.name ?? '');
  const [deleting, setDeleting] = useState(false);
  const [draft, setDraft] = useState(() => modal.echo ? {
    ...modal.echo,
    mainValue: String(modal.echo.mainValue),
    secondaryValue: String(modal.echo.secondaryValue),
  } : newDraft(modal.equip?.remainingCost < 4 ? 1 : 4, modal.equip?.attr));
  const title = modal.edit ? '编辑声骸' : modal.equip ? '新建并装备声骸' : '新建声骸';

  return (
    <Modal title={title} busy={busy} onClose={onClose}>
      <form onSubmit={(event) => {
        event.preventDefault();
        onSubmit({ ...draftToEcho(draft), id: modal.edit ? modal.echo.id : crypto.randomUUID(), name }, modal.equip);
      }}>
        <label className="field">
          <span>声骸名称</span>
          <input value={name} placeholder="选填" maxLength={80} autoFocus
            onChange={(event) => setName(event.target.value)} />
        </label>
        <div className="divider" />
        <EchoFields draft={draft} onChange={setDraft} attr={modal.equip?.attr ?? '冷凝'}
          maxCost={modal.equip?.remainingCost} />
        {error && <p className="form-error" role="alert">{error}</p>}
        {deleting && <p className="form-error">删除后会从所有配装中卸下这件声骸。</p>}
        <div className="modal-actions">
          {modal.edit && (
            <button className="button danger" type="button" disabled={busy}
              onClick={() => deleting ? onRemove(modal.echo.id) : setDeleting(true)}>
              {deleting ? '确认删除' : '删除声骸'}
            </button>
          )}
          <button className="button primary" type="submit" disabled={busy}>{modal.equip ? '保存并装备' : '保存声骸'}</button>
        </div>
      </form>
    </Modal>
  );
}

function App() {
  const [tab, setTab] = useState('calculator');
  const [library, setLibrary] = useState(EMPTY_LIBRARY);
  const [status, setStatus] = useState(null);
  const [ready, setReady] = useState(false);
  const [busy, setBusy] = useState(false);
  const [loadFailed, setLoadFailed] = useState(false);
  const [modal, setModal] = useState(null);
  const [modalError, setModalError] = useState('');
  const browserInput = useRef(null);
  const saving = useRef(false);
  const currentLibrary = useRef(EMPTY_LIBRARY);
  const savedLibrary = useRef(EMPTY_LIBRARY);

  useEffect(() => {
    loadLibrary().then((loaded) => {
      savedLibrary.current = loaded;
      publishLibrary(loaded);
    }).catch((error) => {
      setLoadFailed(true);
      setStatus({ error: true, text: `本地声骸库读取失败。可通过 JSON 恢复。 ${error.message}` });
    }).finally(() => setReady(true));
  }, []);

  function openEditor(echo = null, equip = null, edit = false) {
    if (!ready || busy) return;
    if (equip && equip.remainingCost <= 0) {
      setStatus({ error: true, text: '已用满 12 COST，请先卸下一件声骸。' });
      return;
    }
    setModalError('');
    setModal({ type: 'editor', echo, edit, equip });
  }

  function closeModal() {
    setModal(null);
    setModalError('');
  }

  function publishLibrary(next) {
    currentLibrary.current = next;
    setLibrary(next);
  }

  async function storeLibrary(next, optimistic = false) {
    const text = serializeLibrary(next);
    if (optimistic) publishLibrary(next);
    try {
      // Send each accepted edit immediately so the desktop save queue can finish it on quit.
      await saveLibrary(text);
      savedLibrary.current = next;
      if (!optimistic) publishLibrary(next);
    } catch (error) {
      if (!optimistic || currentLibrary.current === next) publishLibrary(savedLibrary.current);
      throw error;
    }
  }

  function changeResourceSettings(update) {
    if (!ready || loadFailed || saving.current) return;
    const current = currentLibrary.current;
    const next = update(current);
    if (next === current) return;
    void storeLibrary(next, true)
      .catch((error) => setStatus({ error: true, text: `资源设置保存失败。 ${error.message}` }));
  }

  function changeResourceInventory(key, text) {
    const quantity = text === '' ? null : Number(text);
    if (quantity !== null && (!Number.isSafeInteger(quantity) || quantity < 0)) return;
    changeResourceSettings((current) => {
      const inventory = current.resourceInventory ?? { experience: null, tuners: null };
      return inventory[key] === quantity ? current : {
        ...current,
        resourceInventory: { ...inventory, [key]: quantity },
      };
    });
  }

  function changeResourceMode(resourceMode) {
    if (!isResourceMode(resourceMode)) return;
    changeResourceSettings((current) => current.resourceMode === resourceMode ? current : { ...current, resourceMode });
  }

  async function persist(update, { message, inModal = false, restore = false } = {}) {
    const reportError = (error) => {
      if (inModal) setModalError(error.message);
      else setStatus({ error: true, text: error.message });
    };
    if (!ready || saving.current) return false;
    if (loadFailed && !restore) {
      reportError(new Error('请先从 JSON 恢复本地声骸库。'));
      return false;
    }
    saving.current = true;
    setBusy(true);
    try {
      const validated = parseLibrary(serializeLibrary(update(currentLibrary.current)));
      await storeLibrary(validated);
      setLoadFailed(false);
      if (message) setStatus({ text: message });
      return true;
    } catch (error) {
      reportError(error);
      return false;
    } finally {
      saving.current = false;
      setBusy(false);
    }
  }

  async function submitEcho(echo, equip) {
    setModalError('');
    try {
      const validated = assertEcho(echo);
      const saved = await persist((current) => {
        const exists = current.echoes.some(({ id }) => id === validated.id);
        const echoes = exists ? current.echoes.map((item) => item.id === validated.id ? validated : item)
          : [validated, ...current.echoes];
        const next = { ...current, echoes };
        if (!equip) return next;
        const { selection, index } = equip;
        const equipped = current.loadouts.find((item) => (
          item.characterId === selection.characterId && item.presetFile === selection.presetFile
        ));
        const slots = (equipped?.slots ?? emptySlots).map((id, position) => position === index ? validated.id : id);
        return updateLoadout(next, selection, slots);
      }, { inModal: true, message: equip ? '声骸已装备' : '声骸已保存' });
      if (saved) closeModal();
    } catch (error) {
      setModalError(error.message);
    }
  }

  async function removeEcho(id) {
    const saved = await persist((current) => ({
      ...current,
      loadouts: current.loadouts.map((loadout) => ({
        ...loadout,
        slots: loadout.slots.map((slot) => slot === id ? null : slot),
      })).filter((loadout) => loadout.slots.some(Boolean)),
      echoes: current.echoes.filter((echo) => echo.id !== id),
    }), { inModal: true, message: '声骸已删除' });
    if (saved) closeModal();
  }

  function previewImport(text) {
    if (text === null) return;
    const incoming = parseLibrary(text);
    setModalError('');
    setModal({ type: 'import', incoming });
  }

  async function importData() {
    try {
      if (desktopStorage) previewImport(await desktopStorage.importJson());
      else browserInput.current.click();
    } catch (error) {
      setStatus({ error: true, text: error.message });
    }
  }

  async function importFromBrowser(event) {
    const file = event.target.files[0];
    event.target.value = '';
    if (!file) return;
    try {
      if (file.size > 2 * 1024 * 1024) throw new Error('声骸库 JSON 超过 2 MiB');
      previewImport(await file.text());
    } catch (error) {
      setStatus({ error: true, text: error.message });
    }
  }

  async function applyImport(replace) {
    const saved = await persist((current) => replace ? modal.incoming : mergeLibraries(current, modal.incoming),
      { inModal: true, restore: replace, message: '声骸库已导入' });
    if (saved) closeModal();
  }

  async function exportData() {
    try {
      const snapshot = currentLibrary.current;
      const text = serializeLibrary({ ...snapshot, resourceMode: snapshot.resourceMode ?? DEFAULT_RESOURCE_MODE });
      if (desktopStorage) {
        if (!await desktopStorage.exportJson(text)) return;
      } else {
        showDownload(text);
      }
      setStatus({ text: '声骸库已导出' });
    } catch (error) {
      setStatus({ error: true, text: error.message });
    }
  }

  return (
    <>
      <header className="app-header">
        <div className="topbar">
          <div className="brand">
            <span className="brand-mark" aria-hidden="true"><i /><i /><i /></span>
            <span>声骸助手</span>
          </div>
          <nav className="navigation" aria-label="工作区">
            <button type="button" aria-current={tab === 'calculator' ? 'page' : undefined}
              onClick={() => setTab('calculator')}>止损计算</button>
            <button type="button" aria-current={tab === 'collection' ? 'page' : undefined}
              onClick={() => setTab('collection')}>角色配装</button>
          </nav>
          <div className="file-actions">
            <button type="button" className="button compact" onClick={importData} disabled={!ready || busy}>导入 JSON</button>
            <button type="button" className="button compact" onClick={exportData} disabled={!ready || busy || loadFailed}>导出 JSON</button>
            <input ref={browserInput} type="file" accept=".json,application/json" hidden onChange={importFromBrowser} />
          </div>
        </div>
      </header>
      <main className="workspace">
        <div className="page-heading">
          <h1>{tab === 'calculator' ? '声骸止损' : '角色配装'}</h1>
        </div>
        {status && (
          <div className={`notice ${status.error ? 'error' : ''}`} role={status.error ? 'alert' : 'status'}>
            {status.text}
            <button type="button" className="icon-button" aria-label="关闭提示" onClick={() => setStatus(null)}>×</button>
          </div>
        )}
        <div hidden={tab !== 'calculator'}>
          <Calculator echoes={library.echoes} savedInventory={library.resourceInventory}
            resourceMode={library.resourceMode ?? DEFAULT_RESOURCE_MODE} onResourceModeChange={changeResourceMode}
            canEditResources={ready && !busy && !loadFailed} onInventoryChange={changeResourceInventory}
            onCreateEcho={openEditor} />
        </div>
        <div hidden={tab !== 'collection'}>
          <Collection library={library} persist={persist}
            onCreateEcho={openEditor} onEditEcho={(echo) => openEditor(echo, null, true)} />
        </div>
      </main>
      {modal?.type === 'editor' && (
        <EchoEditor modal={modal} error={modalError} busy={busy} onClose={closeModal}
          onSubmit={submitEcho} onRemove={removeEcho} />
      )}
      {modal?.type === 'import' && (
        <Modal title="导入声骸库" busy={busy} onClose={closeModal}>
          <p className="import-summary">文件包含 {modal.incoming.echoes.length} 件声骸和 {modal.incoming.loadouts.length} 份配装。</p>
          {modal.incoming.resourceInventory && (
            <p className="import-summary">
              背包余量 {modal.incoming.resourceInventory.experience ?? '—'} 经验 · {modal.incoming.resourceInventory.tuners ?? '—'} 调谐器
            </p>
          )}
          {modal.incoming.resourceMode && (
            <p className="import-summary">
              资源倾向 {modal.incoming.resourceMode === 'auto' ? '自动'
                : RESOURCE_CHOICES.find(({ id }) => id === modal.incoming.resourceMode).title}
            </p>
          )}
          <p className="import-summary">合并时，同 ID 声骸和同角色预设配装以导入文件为准。替换会覆盖本地档案。</p>
          {modalError && <p className="form-error" role="alert">{modalError}</p>}
          <div className="modal-actions">
            <button type="button" className="button" disabled={busy} onClick={() => applyImport(true)}>替换本地</button>
            <button type="button" className="button primary" disabled={busy || loadFailed} onClick={() => applyImport(false)}>合并导入</button>
          </div>
        </Modal>
      )}
    </>
  );
}

createRoot(document.getElementById('root')).render(<App />);
