// Drives the real app and its control panel through the WebView2 debugging port.
// Run: node tests/app-test.mjs   (needs tools/build.ps1 first; takes under a minute)
// Pictures of every step land in build/app-test/pictures.
import { spawn } from 'node:child_process';
import { mkdirSync, rmSync, writeFileSync, readFileSync, readdirSync, copyFileSync, existsSync, cpSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { inflateSync } from 'node:zlib';

const root = resolve(import.meta.dirname, '..'), out = join(root, 'build/app-test'), data = join(out, 'data'), pics = join(out, 'pictures');
rmSync(out, { recursive: true, force: true });
mkdirSync(data, { recursive: true }); mkdirSync(pics);
// Shaders are cached by their source, so an earlier check saves compiling them all again.
const cache = join(root, 'build/check-data/cache'); if (existsSync(cache)) cpSync(cache, join(data, 'cache'), { recursive: true, filter: f => !/input\.\w+$/.test(f) });
writeFileSync(join(data, 'settings.json'), JSON.stringify({ updates: { check: false }, auto: false, events: [] }));
const sleep = ms => new Promise(r => setTimeout(r, ms));
const port = 9333;
const start = (...more) => spawn(join(process.env.BLOODMILK_APP || join(root, 'build/app'), 'Bloodmilk.exe'), ['--data', data, '--scene', 'plasma_veins', '--demo', ...more], { env: { ...process.env, WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS: `--remote-debugging-port=${port}` }, stdio: 'inherit' });
const app = start('--panel');
let exited = null; app.on('exit', c => exited = c);

let failed = 0;
const ok = (name, good, extra = '') => { if (!good) failed++; console.log(`${good ? 'pass' : 'FAIL'}  ${name}${extra !== '' ? '  ' + extra : ''}`); };
async function until(f, ms = 5000) { const end = Date.now() + ms; let v; while (Date.now() < end) { try { v = await f(); if (v) return v; } catch {} await sleep(100); } return v; }

try {
  const target = await until(async () => (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.url.includes('panel.bloodmilk.example')), 60000);
  if (!target) throw new Error('the panel did not open');
  const ws = new WebSocket(target.webSocketDebuggerUrl);
  await new Promise(r => ws.onopen = r);
  let n = 0; const wait = new Map(), errors = [];
  ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id) wait.get(m.id)(m); if (m.method === 'Runtime.exceptionThrown') errors.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text); };
  const cdp = (method, params = {}) => new Promise(r => { wait.set(++n, r); ws.send(JSON.stringify({ id: n, method, params })); });
  const js = async code => { const r = await cdp('Runtime.evaluate', { expression: code, awaitPromise: true, returnByValue: true }); if (r.result.exceptionDetails) throw new Error(r.result.exceptionDetails.exception?.description); return r.result.result.value; };
  const picture = async name => writeFileSync(join(pics, name + '.png'), Buffer.from((await cdp('Page.captureScreenshot')).result.data, 'base64'));
  const saved = () => JSON.parse(readFileSync(join(data, 'settings.json'), 'utf8'));
  const set = code => js(`(() => { ${code}; send('settings', { settings: S }); draw(); })()`);
  const shot = async name => { const dir = join(data, 'screenshots'), had = existsSync(dir) ? readdirSync(dir) : []; await js(`send('screenshot')`); const f = await until(() => existsSync(dir) && readdirSync(dir).find(x => !had.includes(x))); await sleep(500); if (f) copyFileSync(join(dir, f), join(pics, name + '.png')); ok('screenshot ' + name, !!f); await sleep(700); };
  // Pixels of one colour in a picture, to see that a card is really drawn. Reads our own 24-bit PNG files.
  const count = (name, r, g, b) => {
    const f = readFileSync(join(pics, name + '.png')), w = f.readUInt32BE(16), h = f.readUInt32BE(20), parts = [];
    for (let i = 8; i < f.length; i += f.readUInt32BE(i) + 12) if (f.toString('latin1', i + 4, i + 8) === 'IDAT') parts.push(f.subarray(i + 8, i + 8 + f.readUInt32BE(i)));
    const raw = inflateSync(Buffer.concat(parts)), row = w * 3; let found = 0, up = Buffer.alloc(row);
    for (let y = 0; y < h; y++) {
      const kind = raw[y * (row + 1)], line = raw.subarray(y * (row + 1) + 1, (y + 1) * (row + 1));
      for (let x = 0; x < row; x++) { const a = x > 2 ? line[x - 3] : 0, u = up[x], c = x > 2 ? up[x - 3] : 0, p = a + u - c, pa = Math.abs(p - a), pb = Math.abs(p - u), pc = Math.abs(p - c);
        line[x] += [0, a, u, (a + u) >> 1, pa <= pb && pa <= pc ? a : pb <= pc ? u : c][kind]; }
      for (let x = 0; x < row; x += 3) if (Math.abs(line[x] - r) < 4 && Math.abs(line[x + 1] - g) < 4 && Math.abs(line[x + 2] - b) < 4) found++;
      up = line;
    }
    return found;
  };
  const HEAD = [255, 107, 102], WORDS = [237, 224, 224]; // colours in bm_card_texture
  await cdp('Runtime.enable');

  ok('panel has the app state', await until(() => js('!!full && !!live.scene')));
  await shot('welcome'); ok('the start says how to open the settings', count('welcome', ...WORDS) > 100, count('welcome', ...WORDS));
  ok('the controls first open at 70% of the screen', await js(`Math.abs(innerWidth / screen.availWidth - .7) < .02 && Math.abs(innerHeight / screen.availHeight - .7) < .02 && !document.body.classList.contains('big')`), await js('innerWidth + "x" + innerHeight + " of " + screen.availWidth + "x" + screen.availHeight'));
  ok('scenes listed', await js('full.scenes.length') >= 45, await js('full.scenes.length'));
  for (const t of await js('Object.keys(pages)')) { await js(`tab = '${t}'; draw()`); await sleep(150); await picture('panel-' + t); ok('tab ' + t, await js(`document.querySelectorAll('#page h2').length > 0`)); }

  ok('a new copy plays the Default playlist', await js(`S.playlist === 'Default' && S.playlists.map(p => p.name).join() === 'All scenes,Default' && S.playlists[1].without.join() === 'fuzzy_friends,jump_quest'`));
  await js(`S.playlists[1].without = ofKind('scene').map(s => s.id).filter(id => id !== 'silk_flow' && id !== 'glass_cells'); again(); send('play', { id: 'silk_flow' })`); await until(() => js(`live.scene === 'silk_flow'`)); await sleep(400); await js(`send('next')`); ok('a playlist skips what it is without', await until(() => js(`live.scene === 'glass_cells'`)), await js('live.scene')); await js(`S.playlists[1].without = ['fuzzy_friends', 'jump_quest']; again()`);
  await js(`tab = 'Scenes'; draw(); document.querySelector('[data-scene=neon_highway]').click()`);
  ok('clicking a scene plays it', await until(() => js(`live.scene === 'neon_highway'`)));
  ok('every scene has a small picture', await until(() => js(`document.querySelectorAll('#library .item').length === document.querySelectorAll('#library img').length`)));
  await js(`(() => { const f = document.getElementById('find'); f.value = 'neon'; f.dispatchEvent(new Event('input')); })()`);
  ok('find narrows the list', await js(`document.querySelectorAll('#library .item').length`) === 2);
  await js(`filter = ''; draw(); document.querySelector('#tags [data-tag=calm]').click(); document.querySelector('#tags [data-tag=retro]').click()`);
  ok('tags narrow the list', await js(`picked.join() === 'calm,retro' && document.querySelectorAll('#library .item').length === tagged(picked).length && tagged(picked).length > 5 && tagged(picked).length < 20`)); await picture('panel-tags');
  await js(`document.getElementById('play-mix').click()`);
  ok('tags make a playlist that plays', await until(() => { const s = saved(), p = s.playlists.find(p => p.name === 'Calm, Retro'); return s.auto && s.playlist === 'Calm, Retro' && p.tags.join() === 'calm,retro' && !p.scenes.length; }));
  const inMix = `full.scenes.find(s => s.id === live.scene).tags.some(t => ['calm', 'retro'].includes(t))`;
  ok('and starts at once', await until(() => js(inMix))); let kept = true; for (let i = 0; i < 6; i++) { const was = await js('live.scene'); await js(`send('next')`); await until(() => js(`live.scene !== '${was}'`), 3000); kept = kept && await js(inMix); } ok('it only plays scenes with its tags', kept);
  await js(`tab = 'Playlists'; draw(); document.querySelector('[data-tag=retro]').click()`); ok('its tags can be changed later', await until(() => { const s = saved(); return s.playlist === 'Calm' && s.playlists.find(p => p.name === 'Calm').tags.join() === 'calm'; })); await picture('panel-playlist-tags');
  await js(`picked = []; tab = 'Scenes'; draw()`);
  ok('every scene shows its tags', await js(`full.scenes.filter(s => s.kind === 'scene' && !s.user).every(s => s.tags.length > 1 && document.querySelectorAll('[data-scene=' + s.id + '] .has i').length === s.tags.length)`));
  ok('every tag has a few scenes', await js(`allTags().filter(t => t !== 'yours').every(t => full.scenes.filter(s => s.tags.includes(t)).length >= 3)`));
  const face = () => js(`document.getElementById('auto').textContent.trim() + ' ' + getComputedStyle(document.querySelector('#auto .one')).d`), playing = await face();
  await js(`document.getElementById('auto').click()`); await sleep(230); await picture('panel-pausing'); ok('the button itself moves', await js(`calm.matches || document.querySelector('#auto .ripple') && document.querySelector('#auto svg').getAnimations().length > 0 && getComputedStyle(document.getElementById('auto')).overflow === 'hidden'`)); await sleep(700);
  const paused = await face(); ok('the button turns into play', playing.startsWith('Pause') && paused.startsWith('Play') && playing.slice(6) !== paused.slice(5) && await until(() => saved().auto === false), playing + ' / ' + paused);
  await js(`document.getElementById('auto').click()`); await sleep(230); await picture('panel-playing'); await sleep(800); for (const c of ['prev', 'next']) { await js(`document.querySelector('[data-cmd=${c}]').click()`); await sleep(120); await picture('panel-' + c); ok(c + ' is animated', await js(`calm.matches || document.querySelector('[data-cmd=${c}] svg').getAnimations().length > 0`)); await sleep(900); }
  ok('and it all comes to rest', await js(`document.querySelectorAll('.ripple').length === 0`) && await face() === playing);
  await js(`document.getElementById('auto').click(); S.playlist = 'All scenes'; again(); send('play', { id: 'neon_highway' })`); await until(() => js(`live.scene === 'neon_highway' && !S.auto`)); await sleep(500);
  const whole = `[...document.querySelectorAll('#library .has i')].every(n => n.getBoundingClientRect().right <= n.closest('.play').getBoundingClientRect().right)`; ok('no tag is cut off', await js(whole));
  for (const [name, width, height] of [['small', 900, 640], ['narrow', 600, 640]]) { await cdp('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1.25, mobile: false }); await sleep(400); await picture('panel-' + name); ok(name + ' windows need no sideways scrolling', await js(`['page', 'tabs', 'library'].every(i => document.getElementById(i).scrollWidth <= document.getElementById(i).clientWidth) && [...document.querySelectorAll('#page input[type=range]')].every(n => n.offsetWidth > 150) && document.querySelector('.window').getBoundingClientRect().right <= innerWidth + 1 && ${whole}`)); }
  await cdp('Emulation.clearDeviceMetricsOverride'); await sleep(400);
  ok('sliders are not too wide', await js(`[...document.querySelectorAll('input[type=range]')].every(n => n.offsetWidth <= 345)`), await js(`Math.max(...[...document.querySelectorAll('input[type=range]')].map(n => n.offsetWidth))`));
  ok('every section has an icon', await js(`[...document.querySelectorAll('#tabs button')].every(b => b.querySelector('svg path') && b.textContent)`));

  // Real mouse drags. The browser hands us the drag data, and we drop it.
  await cdp('Input.setInterceptDrags', { enabled: true });
  let dragged = null; ws.addEventListener('message', e => { const m = JSON.parse(e.data); if (m.method === 'Input.dragIntercepted') dragged = m.params.data; });
  const middle = q => js(`(() => { const n = document.querySelector(${JSON.stringify(q)}); n.scrollIntoView({ block: 'nearest' }); const r = n.getBoundingClientRect(); return { x: r.x + r.width / 2, y: r.y + r.height / 2, h: r.height }; })()`);
  const mouse = (type, p) => cdp('Input.dispatchMouseEvent', { type, x: p.x, y: p.y, button: 'left', buttons: type === 'mouseReleased' ? 0 : 1, clickCount: 1 });
  const dragTo = async (from, to, dy = 0) => {
    dragged = null;
    for (let go = 1; !dragged; go++) { // the real mouse over the window can end a pretend one
      if (go > 3) throw new Error('no drag started from ' + from);
      const a = await middle(from); await mouse('mousePressed', a); await mouse('mouseMoved', { x: a.x + 6, y: a.y + 6 }); await mouse('mouseMoved', { x: a.x + 20, y: a.y + 12 });
      if (!await until(() => dragged, 2000)) { console.log('note  drag ' + go + ' did not start from ' + from); await mouse('mouseReleased', a); await sleep(500); }
    }
    const b = await middle(to), at = { x: b.x, y: b.y + dy * b.h, data: dragged, modifiers: 0 };
    for (const type of ['dragEnter', 'dragOver', 'drop']) await cdp('Input.dispatchDragEvent', { type, ...at });
    await mouse('mouseReleased', b); await sleep(100);
  };
  const row = id => `#library .item:has([data-scene=${id}]) .play`, picked = () => js(`draft.scenes.join()`);
  await sleep(600); // a redraw would end the drag
  await dragTo(row('glass_cells'), '#zone'); await dragTo(row('vinyl_groove'), '#zone', .4); await dragTo(row('aurora_curtain'), '[data-pick=glass_cells]', -.4);
  ok('scenes drag into the playlist', await picked() === 'aurora_curtain,glass_cells,vinyl_groove', await picked());
  await dragTo('[data-pick=vinyl_groove] .grow', '[data-pick=aurora_curtain]', -.4);
  ok('dragging changes the order', await picked() === 'vinyl_groove,aurora_curtain,glass_cells', await picked()); await picture('panel-playlist');
  await js(`drag = { id: 'x' }; window.keep = document.querySelector('#library .item'); draw()`); ok('a redraw waits for the drag to end', await js(`keep.isConnected`) && await js(`dropped(); !keep.isConnected && !drag`));
  await cdp('Input.setInterceptDrags', { enabled: false });
  await js(`(() => { const f = document.getElementById('draft-name'); f.value = 'Late night'; f.dispatchEvent(new Event('input')); document.getElementById('draft-save').click(); })()`);
  ok('the playlist is saved', await until(() => { const s = saved(); return s.playlist === 'Late night' && s.playlists.find(p => p.name === 'Late night').scenes.join() === 'vinyl_groove,aurora_curtain,glass_cells'; }));

  // Hotkeys. 'key' takes the same path as a key in the picture window.
  const press = k => js(`send('key', { id: '${k}' })`);
  await press('P'); ok('P resumes automatic changes', await until(() => js(`S.auto === true`))); await press('P'); ok('P pauses them', await until(() => js(`S.auto === false`)));
  await js(`send('play', { id: 'spiral_galaxy' })`); await until(() => js(`live.scene === 'spiral_galaxy'`));
  await press('Down'); await press('Right'); await press('Right');
  ok('arrow keys move a slider', await until(() => js(`Math.abs((S.params.find(p => p.scene === 'spiral_galaxy') || { values: [] }).values[1] - .6) < .001`)));
  await shot('slider-card'); ok('the slider message is visible', count('slider-card', ...WORDS) > 100, count('slider-card', ...WORDS));
  await press('F1'); await sleep(300); await shot('help'); ok('F1 shows the hotkeys', count('help', ...HEAD) > 200, count('help', ...HEAD));
  await press('F1'); await sleep(300); await shot('help-closed'); ok('F1 hides them again', count('help-closed', ...HEAD) < 50, count('help-closed', ...HEAD));
  await js(`tab = 'Keys'; draw(); document.querySelector('[data-action=next]').click()`);
  await cdp('Input.dispatchKeyEvent', { type: 'rawKeyDown', key: 'p', code: 'KeyP', windowsVirtualKeyCode: 80, modifiers: 0 }); await cdp('Input.dispatchKeyEvent', { type: 'keyUp', key: 'p', code: 'KeyP', windowsVirtualKeyCode: 80 });
  ok('a hotkey can be changed, and a shared key moves', await until(() => js(`keyFor(full.actions.find(a => a.id === 'next')) === 'P' && keyFor(full.actions.find(a => a.id === 'auto')) === ''`)) && await until(() => saved().keys?.length === 2)); await picture('panel-keys-changed');
  const was = await js('live.scene'); await press('P'); ok('the new key works', await until(() => js(`live.scene !== '${was}'`)));
  await js(`S.keys = []; again()`);
  ok('the frame rate follows the display', await js(`S.perf.fps === -1 && full.refresh > 20`), await js('full.refresh + " Hz, driver limit " + full.driver_limit'));
  // The settings window's own look.
  const paint = () => js(`(() => { const s = getComputedStyle(document.body); return s.backgroundColor + ' ' + s.color; })()`), mode = async m => { await js(`S.ui.mode = '${m}'; again(); paint()`); await sleep(1000); return paint(); };
  ok('every heading has its own box', await js(`TABS.flat().every(t => { tab = t; draw(); return [...document.querySelectorAll('#page h2')].every(h => h.parentNode.classList.contains('box') && h === h.parentNode.firstChild); }) && TABS.flat().sort().join() === Object.keys(pages).sort().join()`));
  await js(`tab = 'UI'; draw()`); ok('the window follows Windows at first', await js(`S.ui.mode === 'system' && !S.ui.match_colors && !S.ui.show_at_start && S.ui.hint`));
  await cdp('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: 'light' }] }); await sleep(1000); const day = await paint();
  await cdp('Emulation.setEmulatedMedia', { features: [{ name: 'prefers-color-scheme', value: 'dark' }] }); await sleep(1000); const night = await paint(); await cdp('Emulation.setEmulatedMedia', { features: [] });
  ok('light and dark follow Windows', day.startsWith('rgb(241') && night.startsWith('rgb(20,'), day + ' / ' + night);
  ok('light can be fixed', await mode('light') === day); await picture('panel-light-ui'); for (const t of ['Scenes', 'Playlists', 'Colours', 'Performance']) { await js(`tab = '${t}'; draw()`); await sleep(300); await picture('panel-light-' + t); }
  ok('dark can be fixed', await mode('dark') === night);
  const reads = `[...full.themes].every(t => [true, false].every(d => { const c = matched(t.colors, d); return contrast(c.text, c.panel) > 7 && contrast(c.text, c.raise) > 7 && contrast(c.soft, c.raise) > 4.5 && contrast(c.red, c.raise) >= 3 && contrast(c.on, c.red) > 4 && contrast(c.hot, c.raise) >= 3; }))`;
  ok('matched colours stay readable in every scheme', await js(reads), await js(`full.themes.flatMap(t => [true, false].map(d => { const c = matched(t.colors, d); return t.name + ' ' + [contrast(c.text, c.raise), contrast(c.soft, c.raise), contrast(c.red, c.raise), contrast(c.on, c.red)].map(x => x.toFixed(1)).join('/'); })).join('; ')`));
  ok('the light and dark sets are readable', await js(`Object.values(OWN).every(c => contrast(c.text, c.raise) > 7 && contrast(c.soft, c.raise) > 4.5 && contrast(c.soft, c.bg) > 4.5 && contrast(c.on, c.red) > 4)`));
  const wasTheme = await js('S.look.theme'), wasList = await js('playingList().colors'); await js(`S.ui.match_colors = true; playingList().colors = 'keep'; S.look.theme = 'Synthwave'; again()`); await until(() => js(`live.theme === 'Synthwave'`)); await sleep(1200); const synth = await paint(); await js(`tab = 'Playlists'; draw()`); await picture('panel-match-synthwave');
  await js(`S.look.theme = 'Forest'; again()`); await until(() => js(`live.theme === 'Forest'`)); await sleep(1200); ok('the window can match the visuals', synth !== night && await paint() !== synth, synth + ' / ' + await paint()); await js(`tab = 'Scenes'; draw()`); await picture('panel-match-forest'); await mode('light'); await picture('panel-match-forest-light');
  await js(`S.ui.match_colors = false; S.ui.motion = false; S.look.theme = '${wasTheme}'; playingList().colors = '${wasList}'; again(); paint()`); ok('animations can be switched off', await js(`calm.matches && document.body.classList.contains('still')`));
  const wide = await js('innerWidth'); await js(`S.ui.motion = true; S.ui.mode = 'system'; S.ui.size = 1.25; again()`); ok('everything can be made larger', await until(() => js(`Math.abs(innerWidth * 1.25 - ${wide}) < 3`)), await js('innerWidth') + ' from ' + wide); await js(`tab = 'UI'; draw()`); await sleep(300); await picture('panel-large');
  await js(`S.ui.size = 1; again()`); ok('and normal again', await until(() => js(`innerWidth === ${wide}`)));
  await js(`tab = 'About'; draw()`); ok('About links to GitHub', await js(`document.getElementById('website').textContent`) === 'github.com/FlukieL/bloodmilk');

  await js(`tab = 'Colours'; draw(); [...document.querySelectorAll('.themes button')].find(b => b.textContent !== 'Bloodmilk').click()`);
  ok('settings are saved', await until(() => saved().look?.theme !== 'Bloodmilk' && saved().look?.theme), saved().look?.theme);

  const page = f => pathToFileURL(join(root, 'tests/pages', f)).href;
  const base = await js(`(pages.Overlays().length, tab = 'Overlays', draw(), [...document.querySelectorAll('button')].find(b => b.textContent === 'Add a web page').click(), S.browsers.length)`);
  ok('add web page button', base === 1);
  await set(`const b = S.browsers[0]; Object.assign(b, { url: '${page('clear.html')}', width: 800, height: 300, scale: .45, x: .25, y: .2 });
    S.browsers.push({ ...b, name: 'Green', url: '${page('green.html')}', x: .75, y: .2, key: 'color' }, { ...b, name: 'Not keyed', url: '${page('green.html')}', x: .75, y: .75 })`);
  await js(`tab = 'Overlays'; draw(); [...document.querySelectorAll('button')].find(b => b.textContent === 'Add text').click()`);
  await set(`S.texts[0].text = 'BLOODMILK LIVE'; S.texts[0].x = .3; S.texts[0].scheme = true; S.texts[0].glow = 1; S.audio.layer.on = true; S.audio.layer.kind = 0; S.layer.scene = 'layer_halo'`);
  await sleep(2500); await shot('overlays'); await picture('panel-text-open');
  ok('cards draw their fields', await js(`['page','text'].every(kind => { tab = 'Overlays'; sel = { kind, i: 0 }; draw(); return !document.body.textContent.includes('[object') && document.querySelectorAll('.card .field').length > 10; })`)); await picture('panel-overlay-open');
  ok('second layer listens', await until(() => js('live.layer.some(x => x > 0.05)')));

  // Second layer only when loud. The demo beat is loud enough for a low mark and never for the top.
  await set(`S.browsers = []; S.layer.when_loud = true; S.layer.threshold = 1`); ok('the second layer hides while it is quiet', await until(() => js(`live.layer_shown < .02`)), await js('live.loud.toFixed(2)'));
  await set(`S.layer.threshold = .2`); ok('and appears when it is loud', await until(() => js(`live.layer_shown > .9`)));
  await set(`S.layer.when_loud = false; S.audio.layer.on = false`);

  // Text on the scene's shape, also while one scene turns into another.
  await set(`S.transition.seconds = 3; Object.assign(S.texts[0], { follow: 'scene', size: .1, travel: .1 })`);
  await js(`send('play', { id: 'vinyl_groove' })`); await sleep(1500); await shot('text-between-scenes'); await sleep(2500); await shot('text-on-vinyl');
  await js(`tab = 'Overlays'; sel = { kind: 'text', i: 0 }; draw()`); ok('text shape settings show', await js(`document.body.textContent.includes('Repeat along the line')`)); await picture('panel-text-shape');

  // Fonts and the marquee.
  ok('installed fonts are listed', await js(`full.fonts.length > 20 && full.fonts.includes('Segoe UI') && full.fonts.includes('Arial')`), await js('full.fonts.length'));
  await js(`S.texts[0].follow = ''; draw(); document.querySelector('.font-now').click()`); await sleep(300); await picture('panel-fonts');
  ok('the font list opens, ready to type in', await js(`document.activeElement.id === 'font-find' && document.querySelectorAll('#fonts [data-font]').length >= full.fonts.length`));
  await js(`(() => { const f = document.getElementById('font-find'); f.value = 'georg'; f.dispatchEvent(new Event('input')); })()`); await picture('panel-fonts-found');
  ok('typing narrows it', await js(`[...document.querySelectorAll('#fonts [data-font]')].every(b => /georg/i.test(b.dataset.font)) && !!document.querySelector('#fonts [data-font=Georgia]')`));
  ok('names are drawn in their own font', await js(`getComputedStyle(document.querySelector('#fonts [data-font=Georgia]')).fontFamily.includes('Georgia')`));
  await js(`document.querySelector('#fonts [data-font=Georgia]').click()`); ok('a font is chosen', await until(() => saved().texts[0].font === 'Georgia') && await js(`!document.getElementById('fonts')`));
  await set(`S.texts[0].font = 'No Such Font'`); ok('a missing font is explained', await js(`document.body.textContent.includes('This font is not installed')`));
  await set(`Object.assign(S.texts[0], { font: 'Georgia', scroll: 'left', repeat: true, scroll_speed: .3, size: .12, x: .5, y: .5 })`); await sleep(1500); await shot('marquee'); await picture('panel-marquee');
  ok('marquee settings show and are saved', await js(`document.body.textContent.includes('Repeat without a break')`) && await until(() => saved().texts[0].scroll === 'left'));

  await set(`Object.assign(S.texts[0], { follow: 'scene', repeat: false })`); await sleep(1500); await shot('marquee-on-scene'); await picture('panel-marquee-shape');
  ok('the marquee can follow the scene', await js(`document.body.textContent.includes('Loops along the shape') && !document.body.textContent.includes('Repeat along the line')`));

  // Colours that belong to the playlist.
  const scheme = () => js('live.theme');
  await js(`S.look.theme = 'Mono'; playingList().colors = 'list'; playingList().themes = ['Neon', 'Ember']; playingList().color_seconds = 0; tab = 'Playlists'; again()`);
  await sleep(400);
  ok('the playlist sets the colours', await until(async () => ['Neon', 'Ember'].includes(await scheme()))); const before = await scheme();
  await js(`send('play', { id: 'glass_cells' })`); ok('and changes them with the scene', await until(async () => await scheme() !== before && ['Neon', 'Ember'].includes(await scheme()))); await picture('panel-playlist-colours');
  await js(`playingList().colors = 'random'; playingList().themes = []; playingList().color_seconds = 2; again()`); await sleep(300); const seen = new Set(); for (let i = 0; i < 12; i++) { seen.add(await scheme()); await sleep(500); }
  ok('random colours change on a timer', seen.size > 1, [...seen].join(', '));
  await js(`playingList().colors = 'invent'; again()`); ok('new colours can be made up', await until(async () => await scheme() === 'Random'));
  await js(`playingList().pins = [{ scene: 'heart_core', theme: 'Gold' }]; again(); send('play', { id: 'heart_core' })`); ok('a scene can bring its own colours', await until(async () => await scheme() === 'Gold'));
  await js(`playingList().colors = 'keep'; playingList().pins = []; again()`); ok('and they can stay the same', await until(async () => await scheme() === 'Mono'));
  await press('V'); ok('V makes new colours', await until(async () => await scheme() === 'Random'));

  const at = new Date(Date.now() + 7000), hms = [at.getHours(), at.getMinutes(), at.getSeconds()].map(x => String(x).padStart(2, '0')).join(':');
  await set(`S.browsers = []; S.texts = []; S.audio.layer.on = false; S.events = [{ on: true, name: 'Party', scene: 'event_fireworks', repeat: 'daily', date: '', time: '${hms}', seconds: 6, countdown: 5, text: 'Happy New Year!', theme: 'Gold' }]`);
  ok('event is counted down to', await until(() => js(`live.upcoming === 'Party'`)));
  await sleep(3000); await shot('countdown');
  ok('timed event starts', await until(() => js(`live.event === 'Party'`), 8000)); await sleep(2500); await shot('event');
  ok('timed event ends', await until(() => js(`live.event === ''`), 9000));
  await js(`send('event', { index: 0 })`); ok('event starts by hand', await until(() => js(`live.event === 'Party'`)));
  await js(`send('stop_event')`); ok('event stops by hand', await until(() => js(`live.event === ''`)));

  const mine = join(data, 'scenes/my_test.glsl'), good = readFileSync(join(root, 'assets/scenes/lava_cells.glsl'), 'utf8').replace(/name: .*/, 'name: My test');
  mkdirSync(join(data, 'scenes'), { recursive: true }); writeFileSync(mine, good);
  ok('a new scene file appears', await until(() => js(`full.scenes.some(s => s.id === 'my_test' && s.user && !s.error)`), 8000));
  writeFileSync(mine, good + '\nbroken here\n');
  ok('a mistake is explained', await until(() => js(`(full.scenes.find(s => s.id === 'my_test') || {}).error`), 8000));
  writeFileSync(mine, good); ok('fixing the file clears it', await until(() => js(`full.scenes.some(s => s.id === 'my_test' && !s.error)`), 8000));

  await set(`S.perf.scale = .5`); ok('render size changes', await until(() => js('live.width > 0 && live.scale === .5')), await js('live.width + "x" + live.height'));
  await set(`S.perf.scale = 1; S.output.fullscreen = true`); const small = await js('live.width'); ok('full screen', await until(() => js(`live.width > 1500`)), await js('live.width + "x" + live.height'));
  await set(`S.output.fullscreen = false`); ok('back to a window', await until(() => js(`live.width < 1500`)));
  for (const d of (await js('full.devices')).filter(d => d.kind === 0)) { await set(`S.audio.main = { on: true, kind: 0, id: ${JSON.stringify(d.id)}, gain: 1 }`); const st = await until(async () => { const s = await js('live.main_state'); return s === 2 && s; }, 2500); ok('listen to an output device', st === 2, 'state ' + await js('live.main_state')); }
  // The left bar's highlight slides, and the page has only the new section.
  await js(`tab = 'Scenes'; draw()`); await sleep(500);
  const bar = () => js(`(() => { const h = document.getElementById('here').getBoundingClientRect(), b = document.querySelector('#tabs [aria-selected=true]').getBoundingClientRect(); return Math.abs(h.top - b.top) + Math.abs(h.height - b.height); })()`);
  ok('the highlight sits on the open section', await bar() < 2, await bar());
  const gaps = await js(`(async () => { [...document.querySelectorAll('#tabs button')].find(b => b.textContent === 'Audio').click(); const out = [], b = document.querySelector('#tabs [aria-selected=true]'); for (const end = performance.now() + 700; performance.now() < end;) { await new Promise(requestAnimationFrame); out.push(Math.round(document.getElementById('here').getBoundingClientRect().top - b.getBoundingClientRect().top)); } return out; })()`);
  ok('and slides to the next one', new Set(gaps).size > 5 && Math.abs(gaps[gaps.length - 1]) < 2 || await js('calm.matches'), gaps.slice(0, 12).join(' '));

  // Title bar, logo and updates.
  ok('the version is only in About', !await js(`document.querySelector('header').textContent.includes(full.version)`) && await js(`tab = 'About'; draw(); document.getElementById('page').textContent.includes(full.version)`));
  ok('automatic updates start switched off', await js(`S.updates.auto === false && document.getElementById('page').textContent.includes('Update automatically')`)); await sleep(400); await picture('panel-about');
  ok('Blood and milk stand on one line', await js(`(() => { const foot = q => { const n = document.querySelector(q), m = document.createElement('span'); m.style.cssText = 'display:inline-block;width:0;height:0'; n.append(m); const y = m.getBoundingClientRect().bottom; m.remove(); return y; }; return Math.abs(foot('.blood') - foot('.milk')) < .6; })()`));
  const drops = [], said = []; for (let i = 0; i < 5; i++) { await js(`streams = []; document.getElementById('brand').click()`); said.push(await js(`document.getElementById('moo').textContent`)); drops.push(await js(`Math.round(streams.reduce((n, s) => n + s.long * s.r, 0))`)); await sleep(650); if (i < 4) await picture('panel-pour-' + (i + 1)); }
  ok('each click pours more', drops.every((d, i) => !i || d > drops[i - 1]) && drops[0] * 100 < drops[4], drops.join(' ')); await sleep(700); await picture('panel-pour'); await sleep(1500); await picture('panel-flood');
  ok('only the third and fourth clicks speak', said.map(w => w ? 1 : 0).join('') === '00110', said.join('|'));
  ok('blood and milk are mixed', await js(`(() => { const c = document.getElementById('pour'), d = c.getContext('2d').getImageData(0, c.height * .6 | 0, c.width, c.height * .3 | 0).data; let red = 0, milk = 0, n = 0; for (let i = 0; i < d.length; i += 404) if (d[i + 3] > 200) { n++; if (d[i + 1] > 180) milk++; else if (d[i] > 90 && d[i + 1] < 90) red++; } return n && red / n > .25 && milk / n > .25 || red + ' ' + milk + ' ' + n; })()`) === true);
  ok('the logo pours', await js('pouring || calm.matches')); ok('and cleans up', await until(() => js(`!pouring && getComputedStyle(document.getElementById('pour')).display === 'none'`), 8000));
  await js(`document.getElementById('maximize').click()`); ok('the title bar maximizes', await until(() => js(`document.body.classList.contains('big')`)) && await until(() => saved().controls?.maximized)); await picture('panel-maximized');
  await js(`document.getElementById('maximize').click()`); ok('and restores', await until(() => js(`!document.body.classList.contains('big')`)) && await until(() => saved().controls?.maximized === false));

  // Settings in a file. The button would also open the folder, so only its command is sent.
  const out = join(data, 'exports'), files = () => existsSync(out) ? readdirSync(out) : [];
  await js(`S.look.theme = 'Mono'; tab = 'About'; draw(); send('settings', { settings: S }); send('export')`); await until(() => files().length === 1); const file = join(out, files()[0]), sent = JSON.parse(readFileSync(file, 'utf8')); await sleep(600); await picture('panel-export');
  ok('settings are exported', /^Bloodmilk settings \d{4}-\d\d-\d\d \d\d\.\d\d\.\d\d\.json$/.test(files()[0]) && sent.look.theme === 'Mono' && sent.playlists.length === saved().playlists.length, files()[0]);
  const choose = async path => { await js(`(() => { const n = document.createElement('input'); n.type = 'file'; n.id = 'import-test'; n.onchange = () => { host.postMessageWithAdditionalObjects('files', n.files); n.remove(); }; document.body.append(n); })()`); const { result: { result: { objectId } } } = await cdp('Runtime.evaluate', { expression: `document.getElementById('import-test')` }); await cdp('DOM.setFileInputFiles', { files: [path], objectId }); };
  sent.look.theme = 'Synthwave'; sent.playlist = 'Imported'; sent.playlists.push({ ...sent.playlists[0], name: 'Imported' }); sent.updates.repo = 'someone/else'; writeFileSync(file, JSON.stringify(sent)); await choose(file);
  ok('and imported', await until(() => js(`S.look.theme === 'Synthwave' && S.playlist === 'Imported' && S.updates.repo !== 'someone/else'`))); const oldOne = files().find(f => f.startsWith('Before import')); ok('the ones from before are kept', !!oldOne && JSON.parse(readFileSync(join(out, oldOne), 'utf8')).look.theme === 'Mono', oldOne);
  const odd = join(data, 'odd.json'); writeFileSync(odd, '{"a":1}'); await choose(odd); await sleep(700); ok('other files change nothing', await js(`S.look.theme === 'Synthwave'`) && files().length === 2);
  await js(`send('reset')`); ok('reset', await until(() => js(`S.look.theme === 'Bloodmilk' && S.events.length === 4`)));
  await js(`tab = 'Events'; openCards.add('e0'); draw()`); await sleep(200); await picture('panel-events-open');
  ok('no script errors in the panel', errors.length === 0, errors.join('\n'));
  const rate = Math.min(await js('full.refresh'), await js('full.driver_limit') || 1e4);
  await sleep(3000); const fps = await js('live.fps'); ok('the frame rate is the display\'s own', fps > .97 * rate && fps < 1.005 * rate, fps.toFixed(2) + ' of ' + rate);
} catch (e) { ok('run', false, e.stack); }
ok('app still running', exited === null);
app.kill();

// The controls open where they were last time.
try {
  await sleep(1500); const file = join(data, 'settings.json'), set = JSON.parse(readFileSync(file, 'utf8')); set.controls = { ...set.controls, x: set.controls.x - 60, y: set.controls.y + 25, width: set.controls.width - 90, height: set.controls.height - 40 }; set.ui = { ...set.ui, show_at_start: true, prepare: false, size: 1.25 }; writeFileSync(file, JSON.stringify(set));
  const second = start(); const t = await until(async () => (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.url.includes('panel.bloodmilk.example')), 60000);
  await until(() => new Promise((yes, no) => { const w = new WebSocket(t.webSocketDebuggerUrl); w.onopen = () => { w.close(); yes(true); }; w.onerror = no; })); await sleep(1500);
  const now = JSON.parse(readFileSync(file, 'utf8')).controls; ok('the controls open where they were', ['x', 'y', 'width', 'height'].every(k => now[k] === set.controls[k]), JSON.stringify(now));
  ok('the settings open at startup when asked', !!t);
  const w2 = new WebSocket(t.webSocketDebuggerUrl); await new Promise(r => w2.onopen = r); const size = await new Promise(r => { w2.onmessage = e => r(JSON.parse(e.data).result.result.value); w2.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression: 'innerWidth * devicePixelRatio + " " + devicePixelRatio' } })); }); w2.close();
  ok('at the chosen size', +size.split(' ')[1] > 1.2, size);
  // Killed, not closed: the next start must still get its page, ready before anyone opens it.
  set.ui = { ...set.ui, show_at_start: false, prepare: true }; second.kill(); await sleep(300); writeFileSync(file, JSON.stringify(set));
  const began = Date.now(), third = start(), eval3 = async code => { const p = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.url.includes('panel.bloodmilk.example')), w = new WebSocket(p.webSocketDebuggerUrl); await new Promise((y, n) => { w.onopen = y; w.onerror = n; });
    const v = await new Promise(r => { w.onmessage = e => r(JSON.parse(e.data).result.result.value); w.send(JSON.stringify({ id: 1, method: 'Runtime.evaluate', params: { expression: code } })); }); w.close(); return v; };
  ok('the controls get ready in the background, also after a crash', await until(() => eval3(`!!full && full.fonts.length > 5 && document.hidden && document.querySelectorAll('#library img').length > 10`), 8000), Date.now() - began + ' ms');
  third.kill(); await sleep(1000);
} catch (e) { ok('second start', false, e.stack); }
console.log(failed ? `${failed} failed` : 'all passed');
process.exit(failed ? 1 : 0);
