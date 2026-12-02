import { SUBSTAT_ROLLS } from './echo-rolls.js';
import { isResourceMode } from './resource-preference.js';
import { CHARACTERS, COSTS, getMainMax, getMainStats } from './scoring.js';

export const EMPTY_LIBRARY = { format: 'ww-echo-helper', version: 1, echoes: [], loadouts: [] };

const maxLibraryBytes = 2 * 1024 * 1024;
const charactersById = new Map(CHARACTERS.map(character => [character.id, character]));

function isRecord(value) {
  return value !== null && typeof value === 'object' && !Array.isArray(value);
}

function isNonnegativeNumber(value) {
  return Number.isFinite(value) && value >= 0;
}

function assertSize(text) {
  if (text.length > maxLibraryBytes || new TextEncoder().encode(text).length > maxLibraryBytes) {
    throw new Error('声骸库 JSON 超过 2 MiB');
  }
}

export function serializeLibrary(library) {
  const text = JSON.stringify(library);
  assertSize(text);
  return text;
}

function assertResourceInventory(inventory) {
  if (!isRecord(inventory)) {
    throw new Error('背包资源库存必须包含经验和调谐器数量');
  }
  const { experience, tuners } = inventory;
  for (const value of [experience, tuners]) {
    if (value !== null && (!Number.isSafeInteger(value) || value < 0)) {
      throw new Error('背包经验和调谐器数量必须为非负安全整数或空值');
    }
  }
  return { experience, tuners };
}

export function assertEcho(echo) {
  if (!isRecord(echo) || typeof echo.id !== 'string' || !echo.id.trim() || typeof echo.name !== 'string') {
    throw new Error('声骸必须含有有效 ID 和名称字段');
  }
  const { id, name, cost, primary, mainValue, secondaryValue, sub } = echo;
  const label = name.trim() || id;
  if (!COSTS.includes(cost) || typeof primary !== 'string' || getMainMax(cost, primary) === undefined) {
    throw new Error(`声骸「${label}」的 COST 或主词条无效`);
  }
  if (!isNonnegativeNumber(mainValue) || !isNonnegativeNumber(secondaryValue)) {
    throw new Error(`声骸「${label}」的主词条数值必须为非负有限数`);
  }
  const [first, second] = getMainStats(cost, primary);
  if (mainValue > first.value || secondaryValue > second.value) {
    throw new Error(`声骸「${label}」的主词条数值超过该 COST 的满级值`);
  }
  if (!Array.isArray(sub) || sub.length > 5) {
    throw new Error(`声骸「${label}」的副词条必须为 0 至 5 条`);
  }
  const used = new Set();
  const substats = Array.from(sub, prop => {
    if (!isRecord(prop) || typeof prop.stat !== 'string' || !Object.hasOwn(SUBSTAT_ROLLS, prop.stat)) {
      throw new Error(`声骸「${label}」含有未知副词条`);
    }
    const { stat, value } = prop;
    if (used.has(stat)) {
      throw new Error(`声骸「${label}」的副词条「${stat}」重复`);
    }
    if (!SUBSTAT_ROLLS[stat].some(roll => roll.value === value)) {
      throw new Error(`声骸「${label}」的副词条「${stat}」数值不在有效档位内`);
    }
    used.add(stat);
    return { stat, value };
  });
  return { id, name: name.trim(), cost, primary, mainValue, secondaryValue, sub: substats };
}

function loadoutKey(loadout) {
  return `${loadout.characterId}/${loadout.presetFile}`;
}

function assertLoadout(loadout, echoesById) {
  if (!isRecord(loadout) || !Array.isArray(loadout.slots) || loadout.slots.length !== 5) {
    throw new Error('角色配装必须包含五个槽位，空槽用 null 表示');
  }
  const { characterId, presetFile } = loadout;
  const character = charactersById.get(characterId);
  if (!character || !character.presets.some(preset => preset.file === presetFile)) {
    throw new Error('角色配装包含未知角色或预设');
  }
  const used = new Set();
  let totalCost = 0;
  const slots = Array.from(loadout.slots, id => {
    if (id === null) return null;
    const echo = echoesById.get(id);
    if (!echo) {
      throw new Error(`${character.name}的配装引用了不存在的声骸`);
    }
    if (used.has(id)) {
      throw new Error(`${character.name}的配装重复装备同一个声骸`);
    }
    used.add(id);
    totalCost += echo.cost;
    return id;
  });
  if (totalCost > 12) {
    throw new Error(`${character.name}的配装合计 COST ${totalCost}，超过上限 12`);
  }
  return { characterId, presetFile, slots };
}

function assertLibrary(library) {
  if (!isRecord(library) || library.format !== EMPTY_LIBRARY.format || library.version !== EMPTY_LIBRARY.version) {
    throw new Error('文件格式或版本与声骸库不兼容');
  }
  if (!Array.isArray(library.echoes) || !Array.isArray(library.loadouts)) {
    throw new Error('声骸库必须包含声骸和角色配装列表');
  }
  const echoesById = new Map();
  const echoes = Array.from(library.echoes, echo => {
    const normalized = assertEcho(echo);
    if (echoesById.has(normalized.id)) {
      throw new Error(`声骸 ID「${normalized.id}」重复`);
    }
    echoesById.set(normalized.id, normalized);
    return normalized;
  });
  const seen = new Set();
  const loadouts = Array.from(library.loadouts, loadout => {
    const normalized = assertLoadout(loadout, echoesById);
    const key = loadoutKey(normalized);
    if (seen.has(key)) {
      throw new Error('同一个角色预设有多份配装');
    }
    seen.add(key);
    return normalized;
  });
  const normalized = { format: EMPTY_LIBRARY.format, version: EMPTY_LIBRARY.version, echoes, loadouts };
  if (Object.hasOwn(library, 'resourceInventory')) {
    normalized.resourceInventory = assertResourceInventory(library.resourceInventory);
  }
  if (Object.hasOwn(library, 'resourceMode')) {
    if (!isResourceMode(library.resourceMode)) throw new Error('资源倾向档位无效');
    normalized.resourceMode = library.resourceMode;
  }
  return normalized;
}

export function parseLibrary(text) {
  if (typeof text !== 'string') {
    throw new Error('请提供 JSON 文本');
  }
  assertSize(text);
  let library;
  try {
    library = JSON.parse(text.replace(/^\uFEFF/, ''));
  } catch {
    throw new Error('文件内容不是有效的 JSON');
  }
  return assertLibrary(library);
}

export function mergeLibraries(local, incoming) {
  const base = assertLibrary(local);
  const added = assertLibrary(incoming);
  const echoesById = new Map([...base.echoes, ...added.echoes].map(echo => [echo.id, echo]));
  const loadoutsByKey = new Map([...base.loadouts, ...added.loadouts].map(loadout => [loadoutKey(loadout), loadout]));
  const merged = assertLibrary({
    format: EMPTY_LIBRARY.format,
    version: EMPTY_LIBRARY.version,
    echoes: [...echoesById.values()],
    loadouts: [...loadoutsByKey.values()],
  });
  const resourceInventory = added.resourceInventory ?? base.resourceInventory;
  if (resourceInventory !== undefined) merged.resourceInventory = resourceInventory;
  const resourceMode = added.resourceMode ?? base.resourceMode;
  if (resourceMode !== undefined) merged.resourceMode = resourceMode;
  serializeLibrary(merged);
  return merged;
}
