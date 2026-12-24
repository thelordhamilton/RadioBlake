const { app, BrowserWindow, ipcMain, shell, dialog, protocol, net } = require('electron');
const path = require('path');
const fs = require('fs');
const { pathToFileURL } = require('url');
const crypto = require('crypto');

const AUDIO_EXTENSIONS = new Set(['.mp3', '.m4a', '.aac', '.wav', '.flac', '.ogg']);
const VIDEO_EXTENSIONS = new Set(['.mp4', '.mov', '.m4v', '.webm', '.mkv']);
const SUPPORTED_EXTENSIONS = new Set([...AUDIO_EXTENSIONS, ...VIDEO_EXTENSIONS]);
const COVER_FILENAMES = ['cover.jpg', 'cover.jpeg', 'cover.png', 'folder.jpg', 'folder.jpeg', 'folder.png', 'album.jpg', 'album.png', 'front.jpg', 'front.png', 'artwork.jpg', 'artwork.png'];
const MAX_COVER_BYTES = 10 * 1024 * 1024; // Support high-res embedded album art cleanly

protocol.registerSchemesAsPrivileged([
  {
    scheme: 'rb-media',
    privileges: {
      standard: true,
      secure: true,
      supportFetchAPI: true,
      stream: true,
      corsEnabled: true
    }
  }
]);

let mainWindow = null;
let widgetWindow = null;
let widgetVisible = true;
let watchFolder = null;
let watcher = null;
let scanDebounce = null;
let mmPromise = null;
let latestPlaybackState = {
  title: 'Radio Blake',
  artist: 'Place media in your Radio Blake folder',
  artwork: null,
  isPlaying: false,
  progress: 0
};

// In-memory metadata cache keyed by absolute file path -> { signature, track }
const metadataCache = new Map();
// Safe lookup map: id -> absolute path (prevents arbitrary filesystem reads via protocol)
const trackPaths = new Map();
// Embedded/sidecar album art cache: id -> { data: Buffer, mime: string }
const coverCache = new Map();

function findSidecarCover(audioFilePath) {
  const dir = path.dirname(audioFilePath);
  // Don't treat a loose cover in the root Radio Blake folder as every track's cover unless only one album sits there
  if (watchFolder && path.resolve(dir).toLowerCase() === path.resolve(watchFolder).toLowerCase()) {
    return null;
  }
  try {
    const entries = fs.readdirSync(dir);
    const byLower = new Map(entries.map((n) => [n.toLowerCase(), n]));
    for (const candidate of COVER_FILENAMES) {
      const hit = byLower.get(candidate);
      if (hit) {
        const full = path.join(dir, hit);
        const st = fs.statSync(full);
        if (st.isFile() && st.size <= MAX_COVER_BYTES) {
          const ext = path.extname(hit).toLowerCase();
          return {
            path: full,
            mime: ext === '.png' ? 'image/png' : 'image/jpeg'
          };
        }
      }
    }
  } catch {
    // Non-fatal
  }
  return null;
}

function getConfigPath() {
  return path.join(app.getPath('userData'), 'config.json');
}

function loadConfig() {
  const defaultFolder = path.join(app.getPath('music'), 'Radio Blake');
  try {
    const raw = fs.readFileSync(getConfigPath(), 'utf-8');
    const cfg = JSON.parse(raw);
    return {
      watchFolder: (cfg && typeof cfg.watchFolder === 'string' && cfg.watchFolder.trim()) ? cfg.watchFolder : defaultFolder,
      showWidget: typeof cfg?.showWidget === 'boolean' ? cfg.showWidget : true,
      widgetBounds: cfg?.widgetBounds || null
    };
  } catch {
    return { watchFolder: defaultFolder, showWidget: true, widgetBounds: null };
  }
}

function loadWatchFolder() {
  return loadConfig().watchFolder;
}

function saveConfig(patch = {}) {
  try {
    const cur = loadConfig();
    const next = { ...cur, ...patch };
    fs.mkdirSync(path.dirname(getConfigPath()), { recursive: true });
    fs.writeFileSync(getConfigPath(), JSON.stringify(next, null, 2), 'utf-8');
  } catch (err) {
    console.error('Failed to save config:', err);
  }
}

function saveWatchFolder(folder) {
  saveConfig({ watchFolder: folder });
}

function ensureWatchFolder(folder) {
  const existed = fs.existsSync(folder);
  fs.mkdirSync(folder, { recursive: true });
  if (!existed) {
    const readme = [
      'RADIO BLAKE — MEDIA FOLDER',
      '',
      'Drop your audio (.mp3, .m4a, .wav, .flac, .aac, .ogg)',
      'or video (.mp4, .mov, .m4v, .webm, .mkv) files into this folder.',
      '',
      'Radio Blake watches this folder automatically and updates your library in real time.',
      'Subfolders are scanned too.'
    ].join('\r\n');
    try {
      fs.writeFileSync(path.join(folder, 'PUT MEDIA FILES HERE.txt'), readme, 'utf-8');
    } catch {
      // Non-fatal
    }
  }
}

function getMusicMetadata() {
  if (!mmPromise) {
    mmPromise = import('music-metadata');
  }
  return mmPromise;
}

function walkAudioFiles(dir, results = []) {
  let entries = [];
  try {
    entries = fs.readdirSync(dir, { withFileTypes: true });
  } catch {
    return results;
  }
  for (const entry of entries) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      walkAudioFiles(full, results);
    } else if (entry.isFile()) {
      const ext = path.extname(entry.name).toLowerCase();
      if (SUPPORTED_EXTENSIONS.has(ext)) {
        results.push(full);
      }
    }
  }
  return results;
}

function parseFilenameFallback(filePath) {
  const base = path.basename(filePath, path.extname(filePath)).trim();
  const dashSplit = base.split(/\s+[-–—]\s+/);
  if (dashSplit.length >= 2) {
    return {
      artist: dashSplit[0].trim() || 'Unknown Artist',
      title: dashSplit.slice(1).join(' - ').trim() || base
    };
  }
  return { artist: 'Unknown Artist', title: base || 'Untitled' };
}

function makeTrackId(filePath) {
  return crypto.createHash('sha1').update(filePath.toLowerCase()).digest('hex').slice(0, 16);
}

async function parseTrack(filePath) {
  const stat = fs.statSync(filePath);
  const signature = `${stat.size}:${Math.floor(stat.mtimeMs)}`;
  const cached = metadataCache.get(filePath);
  if (cached && cached.signature === signature) {
    return cached.track;
  }

  const fallback = parseFilenameFallback(filePath);
  let title = fallback.title;
  let artist = fallback.artist;
  let album = '';
  let duration = 0;
  let artwork = null;
  const rawExt = path.extname(filePath).toLowerCase();
  const ext = rawExt.replace('.', '').toUpperCase();
  const mediaType = VIDEO_EXTENSIONS.has(rawExt) ? 'video' : 'audio';

  const id = makeTrackId(filePath);
  let hasCover = false;

  try {
    const mm = await getMusicMetadata();
    const meta = await mm.parseFile(filePath, { duration: true, skipCovers: false });
    if (meta.common.title && meta.common.title.trim()) {
      title = meta.common.title.trim();
    }
    if (meta.common.artist && meta.common.artist.trim()) {
      artist = meta.common.artist.trim();
    } else if (meta.common.albumartist && meta.common.albumartist.trim()) {
      artist = meta.common.albumartist.trim();
    } else if (mediaType === 'video' && fallback.artist === 'Unknown Artist') {
      artist = 'Video';
    }
    if (meta.common.album && meta.common.album.trim()) {
      album = meta.common.album.trim();
    }
    if (typeof meta.format.duration === 'number' && Number.isFinite(meta.format.duration)) {
      duration = meta.format.duration;
    }
    const picture = mm.selectCover ? mm.selectCover(meta.common.picture) : meta.common.picture?.[0];
    if (picture && picture.data && picture.data.length <= MAX_COVER_BYTES) {
      coverCache.set(id, {
        data: Buffer.from(picture.data),
        mime: picture.format || 'image/jpeg'
      });
      hasCover = true;
    }
  } catch (err) {
    if (mediaType === 'video' && fallback.artist === 'Unknown Artist') {
      artist = 'Video';
    }
    console.warn(`Metadata fallback for ${path.basename(filePath)}:`, err.message);
  }

  // Fallback to sidecar cover.jpg / folder.jpg inside album subfolder
  if (!hasCover && mediaType === 'audio') {
    const sidecar = findSidecarCover(filePath);
    if (sidecar) {
      try {
        coverCache.set(id, {
          data: fs.readFileSync(sidecar.path),
          mime: sidecar.mime
        });
        hasCover = true;
      } catch {
        // Non-fatal
      }
    }
  }

  if (hasCover) {
    artwork = `rb-media://cover/${id}?v=${Math.floor(stat.mtimeMs)}`;
  } else {
    coverCache.delete(id);
  }

  const track = {
    id,
    mediaType,
    title,
    artist,
    album: album || (mediaType === 'video' ? 'Videos' : 'Single'),
    duration,
    artwork,
    format: ext,
    filename: path.basename(filePath),
    sizeBytes: stat.size,
    addedAt: stat.birthtimeMs || stat.mtimeMs,
    mediaUrl: `rb-media://item/${id}`
  };

  metadataCache.set(filePath, { signature, track });
  return track;
}

async function scanLibrary() {
  ensureWatchFolder(watchFolder);
  const files = walkAudioFiles(watchFolder);
  const activeSet = new Set(files);

  // Evict removed files from cache
  for (const cachedPath of metadataCache.keys()) {
    if (!activeSet.has(cachedPath)) {
      const evictedId = metadataCache.get(cachedPath)?.track?.id;
      if (evictedId) coverCache.delete(evictedId);
      metadataCache.delete(cachedPath);
    }
  }

  trackPaths.clear();
  const tracks = [];
  for (const filePath of files) {
    try {
      const track = await parseTrack(filePath);
      trackPaths.set(track.id, filePath);
      tracks.push(track);
    } catch (err) {
      console.warn('Skipping unreadable track:', filePath, err.message);
    }
  }

  return { folderPath: watchFolder, tracks };
}

function startWatching() {
  if (watcher) {
    try {
      watcher.close();
    } catch {
      // ignore
    }
    watcher = null;
  }

  ensureWatchFolder(watchFolder);
  try {
    watcher = fs.watch(watchFolder, { recursive: true }, () => {
      if (scanDebounce) clearTimeout(scanDebounce);
      scanDebounce = setTimeout(async () => {
        const snapshot = await scanLibrary();
        if (mainWindow && !mainWindow.isDestroyed()) {
          mainWindow.webContents.send('library:updated', snapshot);
        }
      }, 350);
    });
  } catch (err) {
    console.error('Folder watch failed:', err);
  }
}

function copyIntoWatchFolder(sourcePaths) {
  ensureWatchFolder(watchFolder);
  let copied = 0;
  for (const src of sourcePaths) {
    try {
      if (!fs.existsSync(src)) continue;
      const stat = fs.statSync(src);
      if (!stat.isFile()) continue;
      const ext = path.extname(src).toLowerCase();
      if (!SUPPORTED_EXTENSIONS.has(ext)) continue;

      const baseName = path.basename(src);
      let dest = path.join(watchFolder, baseName);
      if (path.resolve(src).toLowerCase() === path.resolve(dest).toLowerCase()) {
        continue;
      }
      if (fs.existsSync(dest)) {
        const stem = path.basename(src, ext);
        let n = 2;
        while (fs.existsSync(path.join(watchFolder, `${stem} (${n})${ext}`))) {
          n += 1;
        }
        dest = path.join(watchFolder, `${stem} (${n})${ext}`);
      }
      fs.copyFileSync(src, dest);
      copied += 1;
    } catch (err) {
      console.warn('Failed importing file:', src, err.message);
    }
  }
  return copied;
}

function createWindow() {
  mainWindow = new BrowserWindow({
    width: 430,
    height: 874,
    minWidth: 380,
    minHeight: 700,
    frame: false,
    icon: path.join(__dirname, '..', 'build', 'icon.ico'),
    backgroundColor: '#111318',
    title: 'Radio Blake',
    autoHideMenuBar: true,
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true
    }
  });

  mainWindow.loadFile(path.join(__dirname, '..', 'app', 'index.html'));
  mainWindow.on('maximize', () => mainWindow?.webContents.send('window:maximized', true));
  mainWindow.on('unmaximize', () => mainWindow?.webContents.send('window:maximized', false));
  mainWindow.on('closed', () => {
    mainWindow = null;
    if (widgetWindow && !widgetWindow.isDestroyed()) widgetWindow.close();
  });
}

function createWidgetWindow(savedBounds = null) {
  if (widgetWindow && !widgetWindow.isDestroyed()) {
    widgetWindow.show();
    return;
  }
  const { screen } = require('electron');
  const display = screen.getPrimaryDisplay().workArea;
  const w = 312;
  const h = 76;
  const defaultX = display.x + display.width - w - 20;
  const defaultY = display.y + display.height - h - 20;

  widgetWindow = new BrowserWindow({
    width: w,
    height: h,
    x: typeof savedBounds?.x === 'number' ? savedBounds.x : defaultX,
    y: typeof savedBounds?.y === 'number' ? savedBounds.y : defaultY,
    frame: false,
    transparent: true,
    resizable: false,
    alwaysOnTop: true,
    skipTaskbar: true,
    hasShadow: false,
    show: widgetVisible,
    backgroundColor: '#00000000',
    webPreferences: {
      preload: path.join(__dirname, 'preload.js'),
      contextIsolation: true,
      nodeIntegration: false,
      sandbox: true
    }
  });

  widgetWindow.loadFile(path.join(__dirname, '..', 'app', 'widget.html'));
  widgetWindow.on('moved', () => {
    if (!widgetWindow || widgetWindow.isDestroyed()) return;
    const [x, y] = widgetWindow.getPosition();
    saveConfig({ widgetBounds: { x, y } });
  });
  widgetWindow.on('closed', () => {
    widgetWindow = null;
  });
  widgetWindow.webContents.on('did-finish-load', () => {
    widgetWindow?.webContents.send('playback:state', latestPlaybackState);
  });
}

app.whenReady().then(() => {
  const cfg = loadConfig();
  watchFolder = cfg.watchFolder;
  widgetVisible = cfg.showWidget;
  ensureWatchFolder(watchFolder);

  // Serve indexed audio/video files AND embedded/sidecar album covers with CORS headers
  // so both real Web Audio FFT analysis and album-art color sampling work reliably.
  protocol.handle('rb-media', async (request) => {
    try {
      const url = new URL(request.url);
      const id = url.pathname.replace(/^\/+/, '');
      if (url.host === 'cover') {
        const entry = coverCache.get(id);
        if (!entry) return new Response('Cover not found', { status: 404 });
        return new Response(entry.data, {
          status: 200,
          headers: {
            'Content-Type': entry.mime,
            'Cache-Control': 'public, max-age=3600',
            'Access-Control-Allow-Origin': '*'
          }
        });
      }
      const filePath = trackPaths.get(id);
      if (!filePath || !fs.existsSync(filePath)) {
        return new Response('Media not found', { status: 404 });
      }
      const headers = new Headers();
      const range = request.headers.get('range');
      if (range) headers.set('range', range);
      const upstream = await net.fetch(pathToFileURL(filePath).href, { headers });
      const resHeaders = new Headers(upstream.headers);
      resHeaders.set('Access-Control-Allow-Origin', '*');
      return new Response(upstream.body, {
        status: upstream.status,
        statusText: upstream.statusText,
        headers: resHeaders
      });
    } catch {
      return new Response('Invalid media request', { status: 400 });
    }
  });

  ipcMain.handle('library:get', async () => scanLibrary());
  ipcMain.handle('library:rescan', async () => scanLibrary());

  ipcMain.handle('library:openFolder', async () => {
    ensureWatchFolder(watchFolder);
    await shell.openPath(watchFolder);
    return watchFolder;
  });

  ipcMain.handle('library:importFiles', async () => {
    const result = await dialog.showOpenDialog(mainWindow, {
      title: 'Add audio or video to Radio Blake',
      properties: ['openFile', 'multiSelections'],
      filters: [
        { name: 'All Media', extensions: ['mp3', 'm4a', 'wav', 'flac', 'aac', 'ogg', 'mp4', 'mov', 'm4v', 'webm', 'mkv'] },
        { name: 'Audio Files', extensions: ['mp3', 'm4a', 'wav', 'flac', 'aac', 'ogg'] },
        { name: 'Video Files', extensions: ['mp4', 'mov', 'm4v', 'webm', 'mkv'] }
      ]
    });
    if (result.canceled || !result.filePaths.length) {
      return { copied: 0 };
    }
    const copied = copyIntoWatchFolder(result.filePaths);
    const snapshot = await scanLibrary();
    return { copied, ...snapshot };
  });

  ipcMain.handle('library:importDropped', async (_event, filePaths) => {
    if (!Array.isArray(filePaths)) return { copied: 0 };
    const copied = copyIntoWatchFolder(filePaths);
    const snapshot = await scanLibrary();
    return { copied, ...snapshot };
  });

  ipcMain.handle('library:chooseFolder', async () => {
    const result = await dialog.showOpenDialog(mainWindow, {
      title: 'Choose Radio Blake Music Folder',
      defaultPath: watchFolder,
      properties: ['openDirectory', 'createDirectory']
    });
    if (result.canceled || !result.filePaths.length) {
      return null;
    }
    watchFolder = result.filePaths[0];
    saveWatchFolder(watchFolder);
    metadataCache.clear();
    coverCache.clear();
    startWatching();
    return scanLibrary();
  });

  ipcMain.on('window:control', (_event, action) => {
    if (!mainWindow || mainWindow.isDestroyed()) return;
    if (action === 'minimize') mainWindow.minimize();
    else if (action === 'maximize') {
      if (mainWindow.isMaximized()) mainWindow.unmaximize();
      else mainWindow.maximize();
    } else if (action === 'close') {
      mainWindow.close();
    }
  });

  ipcMain.on('playback:update', (_event, payload) => {
    if (!payload || typeof payload !== 'object') return;
    latestPlaybackState = { ...latestPlaybackState, ...payload };
    if (widgetWindow && !widgetWindow.isDestroyed()) {
      widgetWindow.webContents.send('playback:state', latestPlaybackState);
    }
  });

  ipcMain.on('widget:command', (_event, cmd) => {
    if (cmd === 'focus') {
      if (mainWindow && !mainWindow.isDestroyed()) {
        if (mainWindow.isMinimized()) mainWindow.restore();
        mainWindow.show();
        mainWindow.focus();
      }
      return;
    }
    if (mainWindow && !mainWindow.isDestroyed()) {
      mainWindow.webContents.send('widget:command', cmd);
    }
  });

  ipcMain.handle('widget:getVisible', async () => widgetVisible);
  ipcMain.handle('widget:setVisible', async (_event, visible) => {
    widgetVisible = Boolean(visible);
    saveConfig({ showWidget: widgetVisible });
    if (widgetVisible) {
      createWidgetWindow(loadConfig().widgetBounds);
      widgetWindow?.show();
    } else if (widgetWindow && !widgetWindow.isDestroyed()) {
      widgetWindow.hide();
    }
    return widgetVisible;
  });

  createWindow();
  createWidgetWindow(cfg.widgetBounds);
  startWatching();

  app.on('activate', () => {
    if (BrowserWindow.getAllWindows().length === 0) createWindow();
  });
});

app.on('window-all-closed', () => {
  if (watcher) {
    try {
      watcher.close();
    } catch {
      // ignore
    }
  }
  if (process.platform !== 'darwin') app.quit();
});
