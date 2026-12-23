// City Run 3D desktop app: its own window, GPU turned fully on, and the game updates itself from the server.
const { app, BrowserWindow, protocol, net, session, shell, screen } = require('electron');
const fs = require('fs'), path = require('path'), os = require('os'), crypto = require('crypto');

const SERVER = 'https://neon-run-multiplayer.onrender.com';
const CDN = /https:\/\/(cdn\.jsdelivr\.net\/npm|unpkg\.com)\/three@0\.160\.1\/build\/three\.module\.js/g;
const SMOKE = process.argv.includes('--smoke');
const HOME = 'app://game/index.html';

// Use the real graphics card (the fast one on laptops) and keep the game at full speed.
app.commandLine.appendSwitch('ignore-gpu-blocklist');
app.commandLine.appendSwitch('force_high_performance_gpu');
app.commandLine.appendSwitch('enable-gpu-rasterization');
app.commandLine.appendSwitch('enable-zero-copy');
app.commandLine.appendSwitch('autoplay-policy', 'no-user-gesture-required');
if (SMOKE) { app.commandLine.appendSwitch('enable-unsafe-swiftshader'); app.setPath('userData', path.join(os.tmpdir(), 'cityrun-smoke-' + process.pid)); }

protocol.registerSchemesAsPrivileged([{ scheme: 'app', privileges: { standard: true, secure: true, supportFetchAPI: true, stream: true } }]);

let win = null, splash = null;
const bundled = name => path.join(__dirname, 'app', name);
const saved = name => path.join(app.getPath('userData'), name);
const sha = data => crypto.createHash('sha256').update(data).digest('hex');
const newer = (a, b) => a.localeCompare(b, undefined, { numeric: true });

// The newest good copy of the game: a downloaded update, or the one that came with the installer.
function currentGame() {
  const base = { ...JSON.parse(fs.readFileSync(bundled('game.json'), 'utf8')), file: bundled('game.html') };
  try {
    const info = JSON.parse(fs.readFileSync(saved('game.json'), 'utf8'));
    if (newer(info.version, base.version) >= 0 && sha(fs.readFileSync(saved('game.html'))) === info.sha256) return { ...info, file: saved('game.html') };
  } catch { /* no update downloaded yet */ }
  return base;
}

async function get(url, ms) {
  const response = await net.fetch(url + '?t=' + Date.now(), { cache: 'no-store', credentials: 'omit', signal: AbortSignal.timeout(ms) });
  if (!response.ok) throw new Error('The server answered ' + response.status);
  return response;
}

let checking = null;
function checkForUpdate(onStep = () => {}) {
  checking ??= (async () => {
    const info = await (await get(SERVER + '/game/version.json', 90000)).json();
    const now = currentGame();
    if (info.sha256 === now.sha256 || newer(String(info.version), now.version) < 0) return null;
    onStep('Downloading update ' + info.version + '…');
    const data = Buffer.from(await (await get(SERVER + '/game/latest.html', 180000)).arrayBuffer());
    if (data.length !== info.size || sha(data) !== info.sha256) throw new Error('The download was incomplete');
    fs.writeFileSync(saved('game.html.tmp'), data);
    fs.renameSync(saved('game.html.tmp'), saved('game.html'));
    fs.writeFileSync(saved('game.json'), JSON.stringify({ version: String(info.version), sha256: info.sha256 }));
    return String(info.version);
  })().finally(() => { checking = null; });
  return checking;
}

// Like Chrome: the update is already downloaded, a small button offers to restart into it.
function offerRestart(version) {
  if (!win || win.isDestroyed()) return;
  const label = JSON.stringify('⟳  Update ' + version + ' ready · Restart');
  win.webContents.executeJavaScript(`(()=>{document.getElementById('deskUpdate')?.remove();const b=document.createElement('button');b.id='deskUpdate';b.textContent=${label};
    b.style.cssText='position:fixed;left:50%;bottom:14px;transform:translateX(-50%);z-index:2147483647;padding:9px 16px;border-radius:999px;border:1px solid #6fe6dc;background:#0d2a3cf2;color:#fff;font:700 13px system-ui;cursor:pointer';
    b.onclick=()=>location.reload();document.body.appendChild(b);})()`).catch(() => {});
}

function serve(request) {
  const { pathname } = new URL(request.url);
  if (pathname === '/three.module.js')
    return new Response(fs.readFileSync(bundled('three.module.js')), { headers: { 'content-type': 'text/javascript; charset=utf-8' } });
  if (pathname === '/' || pathname === '/index.html') {
    // the 3D engine is inside the app, so nothing has to be fetched from the internet to start
    const html = fs.readFileSync(currentGame().file, 'utf8').replace(CDN, 'app://game/three.module.js');
    return new Response(html, { headers: { 'content-type': 'text/html; charset=utf-8', 'cache-control': 'no-store' } });
  }
  return new Response('Not found', { status: 404 });
}

async function hardware() {
  let gpu = 'Graphics card';
  try {
    const info = await Promise.race([app.getGPUInfo('complete'), new Promise((_, no) => setTimeout(no, 4000))]);
    const name = info.auxAttributes?.glRenderer || '';
    gpu = (/ANGLE \([^,]+,\s*([^,(]+)/.exec(name)?.[1] || name || gpu).replace(/ Direct3D.*$/, '').trim();
  } catch { /* keep the plain label */ }
  const cpu = os.cpus();
  return `GPU ${gpu}  ·  CPU ${cpu[0].model.replace(/\s+/g, ' ').trim()} (${cpu.length} threads)  ·  RAM ${Math.round(os.totalmem() / 1073741824)} GB`;
}

const say = (...args) => splash && !splash.isDestroyed() && splash.webContents.executeJavaScript(`window.splash?.(...${JSON.stringify(args)})`).catch(() => {});

function createGameWindow() {
  win = new BrowserWindow({
    width: 1600, height: 900, minWidth: 800, minHeight: 500, show: false, fullscreen: !SMOKE,
    backgroundColor: '#070d1c', title: 'City Run 3D', autoHideMenuBar: true, icon: path.join(__dirname, 'build', 'icon.ico'),
    webPreferences: { contextIsolation: true, sandbox: true, nodeIntegration: false, backgroundThrottling: false, spellcheck: false },
  });
  win.removeMenu();
  win.webContents.on('before-input-event', (event, input) => {
    if (input.type === 'keyDown' && (input.key === 'F11' || (input.alt && input.key === 'Enter'))) { win.setFullScreen(!win.isFullScreen()); event.preventDefault(); }
  });
  win.webContents.setWindowOpenHandler(({ url }) => { if (url.startsWith('https://')) shell.openExternal(url); return { action: 'deny' }; });
  win.webContents.on('will-navigate', (event, url) => { if (!url.startsWith('app://game/')) event.preventDefault(); });
  return win.loadURL(HOME);
}

// lets the game talk to a PlayStation controller (lights and rumble), and nothing else
function allowDevices() {
  const ses = session.defaultSession;
  const allowed = ['fullscreen', 'hid', 'clipboard-sanitized-write', 'pointerLock'];
  ses.setPermissionRequestHandler((wc, permission, done) => done(allowed.includes(permission)));
  ses.setPermissionCheckHandler((wc, permission) => allowed.includes(permission));
  ses.setDevicePermissionHandler(details => details.deviceType === 'hid' && details.device.vendorId === 0x054c);
  ses.on('select-hid-device', (event, details, done) => { event.preventDefault(); done(details.deviceList.find(d => d.vendorId === 0x054c)?.deviceId || ''); });
}

async function start() {
  protocol.handle('app', serve);
  allowDevices();
  if (SMOKE) return smoke();
  splash = new BrowserWindow({ width: 720, height: 405, frame: false, resizable: false, center: true, backgroundColor: '#070d1c', icon: path.join(__dirname, 'build', 'icon.ico') });
  await splash.loadFile(path.join(__dirname, 'splash.html'));
  const shown = Date.now();
  say('Checking for updates…', 15, null, 'v' + currentGame().version);
  hardware().then(line => say(null, null, line));
  // never make the player wait for a sleeping server: after 8 seconds start anyway and finish updating behind the game
  const update = checkForUpdate(text => say(text, 45)).catch(() => null);
  let started = false;
  const early = await Promise.race([update, new Promise(ok => setTimeout(() => ok('slow'), 8000))]);
  say('Loading the city…', 75, null, 'v' + currentGame().version);
  await createGameWindow();
  say('Ready', 100);
  await new Promise(ok => setTimeout(ok, Math.max(400, 2200 - (Date.now() - shown))));
  win.show(); win.focus(); started = true;
  splash.destroy(); splash = null;
  if (early === 'slow') update.then(v => v && started && offerRestart(v));
  setInterval(() => checkForUpdate().then(v => v && offerRestart(v)).catch(() => {}), 20 * 60 * 1000);
}

// Used by the build machine: open the game, press start, report what happened, quit.
async function smoke() {
  const report = { errors: [] };
  const wait = ms => new Promise(ok => setTimeout(ok, ms));
  try {
    win = new BrowserWindow({ width: 1280, height: 720, show: true, webPreferences: { contextIsolation: true, sandbox: true, backgroundThrottling: false } });
    win.webContents.on('console-message', event => { if (event.level === 'error') report.errors.push(String(event.message).slice(0, 300)); });
    await win.loadURL(HOME);
    await wait(15000);
    const look = `({title:document.title, start:document.querySelector('#startbutton')?.textContent.trim(), canvas:!!document.querySelector('canvas'), origin:location.origin})`;
    report.menu = await win.webContents.executeJavaScript(look);
    await win.webContents.executeJavaScript(`document.querySelector('#startbutton').click()`);
    await wait(12000);
    report.playing = await win.webContents.executeJavaScript(`({speed:document.body.innerText.includes('MPH'), webgl:!!document.querySelector('canvas').getContext('webgl2')})`);
    report.game = currentGame().version;
    report.hardware = await hardware();
    try { report.update = (await checkForUpdate()) || 'already newest'; } catch (error) { report.update = 'check failed: ' + error.message; }
    offerRestart('9.9.9');
    await wait(1000);
    report.updateButton = await win.webContents.executeJavaScript(`document.getElementById('deskUpdate')?.textContent || null`);
    report.ok = report.updateButton !== null && report.menu.title.startsWith('CITY RUN') && report.menu.canvas && !/COULD NOT LOAD/.test(report.menu.start || '') && report.playing.webgl && !report.errors.some(e => /Uncaught/.test(e));
  } catch (error) { report.ok = false; report.failure = String(error.stack || error); }
  fs.writeFileSync(process.env.SMOKE_OUT || 'smoke.json', JSON.stringify(report, null, 1));
  app.exit(report.ok ? 0 : 1);
}

if (!SMOKE && !app.requestSingleInstanceLock()) app.quit();
else {
  app.on('second-instance', () => { if (win) { if (win.isMinimized()) win.restore(); win.focus(); } });
  app.whenReady().then(start);
  app.on('window-all-closed', () => app.quit());
}
