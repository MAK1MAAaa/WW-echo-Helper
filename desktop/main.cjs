const { app, BrowserWindow, dialog, ipcMain, protocol, session } = require('electron');
const { randomUUID } = require('node:crypto');
const fs = require('node:fs/promises');
const path = require('node:path');

const APP_URL = 'echo://app/';
const APP_NAME = 'WW Echo Helper';
const DIST_PATH = path.join(__dirname, '..', 'dist');
const MAX_JSON_BYTES = 2 * 1024 * 1024;
const CONTENT_TYPES = {
  '.css': 'text/css; charset=utf-8',
  '.html': 'text/html; charset=utf-8',
  '.js': 'text/javascript; charset=utf-8',
};
const CONTENT_POLICY = [
  "default-src 'none'",
  "script-src 'self'",
  "style-src 'self'",
  "font-src 'self'",
  "img-src 'self' data:",
  "connect-src 'self'",
  "worker-src 'self'",
  "base-uri 'none'",
  "form-action 'none'",
  "frame-ancestors 'none'",
].join('; ');

protocol.registerSchemesAsPrivileged([
  {
    scheme: 'echo',
    privileges: { standard: true, secure: true, supportFetchAPI: true },
  },
]);

let mainWindow = null;
let saveQueue = Promise.resolve();
let quitting = false;

function isAppUrl(url) {
  return url.protocol === 'echo:' && url.host === 'app' && !url.username && !url.password;
}

async function serveAppFile(request) {
  const url = new URL(request.url);
  if (request.method !== 'GET' || !isAppUrl(url)) {
    return new Response(null, { status: 404 });
  }

  const pathname = url.pathname;
  const filename = pathname === '/'
    ? 'index.html'
    : /^\/assets\/[\w.-]+\.(css|js)$/.test(pathname) ? pathname.slice(1) : null;
  if (!filename) {
    return new Response(null, { status: 404 });
  }

  try {
    const data = await fs.readFile(path.join(DIST_PATH, filename));
    return new Response(data, {
      headers: {
        'Content-Type': CONTENT_TYPES[path.extname(filename)],
        'Content-Security-Policy': CONTENT_POLICY,
        'X-Content-Type-Options': 'nosniff',
      },
    });
  } catch (error) {
    if (error.code === 'ENOENT') {
      return new Response(null, { status: 404 });
    }
    throw error;
  }
}

function assertTrustedSender(event) {
  if (
    event.sender !== mainWindow?.webContents ||
    !event.senderFrame ||
    event.senderFrame !== event.sender.mainFrame ||
    event.senderFrame.url !== APP_URL
  ) {
    throw new Error('拒绝来自非应用页面的文件操作。');
  }
}

function assertJsonSize(text) {
  if (typeof text !== 'string' || Buffer.byteLength(text, 'utf8') > MAX_JSON_BYTES) {
    throw new Error('JSON 文件大小不能超过 2 MB。');
  }
}

async function readJsonText(filename) {
  const handle = await fs.open(filename, 'r');
  try {
    const stats = await handle.stat();
    if (!stats.isFile() || stats.size > MAX_JSON_BYTES) {
      throw new Error('请选择不超过 2 MB 的 JSON 文件。');
    }

    const chunks = [];
    // 即使在读取期间文件变大，也只读取上限加一个字节。
    for await (const chunk of handle.createReadStream({ autoClose: false, end: MAX_JSON_BYTES })) {
      chunks.push(chunk);
    }
    const data = Buffer.concat(chunks);
    if (data.byteLength > MAX_JSON_BYTES) {
      throw new Error('JSON 文件大小不能超过 2 MB。');
    }
    return new TextDecoder('utf-8', { fatal: true }).decode(data);
  } finally {
    await handle.close();
  }
}

async function writeJsonAtomically(filename, text) {
  const temp = path.join(path.dirname(filename), `.${path.basename(filename)}-${randomUUID()}.tmp`);
  try {
    await fs.writeFile(temp, text, { encoding: 'utf8', flag: 'wx', flush: true, mode: 0o600 });
    await fs.rename(temp, filename);
  } finally {
    await fs.rm(temp, { force: true });
  }
}

function registerStorage() {
  const libraryPath = path.join(app.getPath('userData'), 'library.json');
  const jsonFilter = [{ name: 'JSON', extensions: ['json'] }];
  const handle = (channel, operation) => ipcMain.handle(channel, (event, ...args) => {
    assertTrustedSender(event);
    return operation(...args);
  });

  handle('echo:load', async () => {
    await saveQueue;
    try {
      return await readJsonText(libraryPath);
    } catch (error) {
      if (error.code === 'ENOENT') {
        return null;
      }
      throw error;
    }
  });

  handle('echo:save', (text) => {
    assertJsonSize(text);
    const save = saveQueue.then(async () => {
      await fs.mkdir(path.dirname(libraryPath), { recursive: true });
      await writeJsonAtomically(libraryPath, text);
    });
    saveQueue = save.catch(() => {});
    return save;
  });

  handle('echo:import', async () => {
    const result = await dialog.showOpenDialog(mainWindow, {
      title: '导入 JSON',
      properties: ['openFile'],
      filters: jsonFilter,
    });
    return result.canceled ? null : readJsonText(result.filePaths[0]);
  });

  handle('echo:export', async (text) => {
    assertJsonSize(text);
    const result = await dialog.showSaveDialog(mainWindow, {
      title: '导出 JSON',
      defaultPath: 'ww-echo-helper.json',
      filters: jsonFilter,
    });
    if (result.canceled) {
      return false;
    }
    await writeJsonAtomically(result.filePath, text);
    return true;
  });
}

function createWindow() {
  const window = new BrowserWindow({
    title: '声骸助手',
    width: 1280,
    height: 900,
    minWidth: 760,
    minHeight: 620,
    show: false,
    backgroundColor: '#11171b',
    webPreferences: {
      preload: path.join(__dirname, 'preload.cjs'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true,
    },
  });
  mainWindow = window;
  window.webContents.setWindowOpenHandler(() => ({ action: 'deny' }));
  window.webContents.on('will-navigate', (event) => event.preventDefault());
  window.webContents.on('will-frame-navigate', (event) => event.preventDefault());
  window.webContents.on('will-attach-webview', (event) => event.preventDefault());
  window.once('ready-to-show', () => window.show());
  window.on('closed', () => {
    mainWindow = null;
  });
  window.loadURL(APP_URL).catch((error) => {
    dialog.showErrorBox('无法打开声骸助手', error.message);
    app.quit();
  });
}

app.setName(APP_NAME);
if (!app.requestSingleInstanceLock()) {
  app.quit();
} else {
  app.on('second-instance', () => {
    if (mainWindow) {
      if (mainWindow.isMinimized()) {
        mainWindow.restore();
      }
      mainWindow.focus();
    }
  });

  app.whenReady().then(() => {
    session.defaultSession.setPermissionRequestHandler((_contents, _permission, respond) => respond(false));
    session.defaultSession.setPermissionCheckHandler(() => false);
    protocol.handle('echo', serveAppFile);
    registerStorage();
    createWindow();
    app.on('activate', () => {
      if (!mainWindow) {
        createWindow();
      }
    });
  });

  app.on('window-all-closed', () => {
    if (process.platform !== 'darwin') {
      app.quit();
    }
  });

  app.on('before-quit', (event) => {
    if (!quitting) {
      event.preventDefault();
      quitting = true;
      saveQueue.then(() => app.quit());
    }
  });
}
