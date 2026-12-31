// Tries text, images and web pages on top of the visuals, and arranging them with the mouse, in the real app.
// Run: node tests/overlay-test.mjs   (needs tools/build.ps1 first; takes about half a minute)
// Pictures of every step land in build/overlay-test/pictures.
import { spawn } from 'node:child_process';
import { mkdirSync, rmSync, writeFileSync, readFileSync, renameSync } from 'node:fs';
import { join, resolve } from 'node:path';
import { pathToFileURL } from 'node:url';
import { crc32, deflateSync } from 'node:zlib';

const root = resolve(import.meta.dirname, '..'), out = join(root, 'build/overlay-test'), data = join(out, 'data'), pics = join(out, 'pictures');
rmSync(out, { recursive: true, force: true }); mkdirSync(data, { recursive: true }); mkdirSync(pics);
const sleep = ms => new Promise(r => setTimeout(r, ms)), port = 9334;
let failed = 0;
const ok = (name, good, extra = '') => { if (!good) failed++; console.log(`${good ? 'pass' : 'FAIL'}  ${name}${extra !== '' ? '  ' + extra : ''}`); };
async function until(f, ms = 5000) { const end = Date.now() + ms; let v; while (Date.now() < end) { try { v = await f(); if (v) return v; } catch {} await sleep(100); } return v; }
function png(file, w, h, at) {
  const raw = Buffer.alloc(h * (w * 4 + 1)); for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) raw.set(at(x, y), y * (w * 4 + 1) + 1 + x * 4);
  const part = (t, d) => { const b = Buffer.alloc(d.length + 12); b.writeUInt32BE(d.length); b.write(t, 4, 'latin1'); d.copy(b, 8); b.writeUInt32BE(crc32(b.subarray(4, d.length + 8)), d.length + 8); return b; };
  const head = Buffer.alloc(13); head.writeUInt32BE(w); head.writeUInt32BE(h, 4); head.set([8, 6, 0, 0, 0], 8);
  writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), part('IHDR', head), part('IDAT', deflateSync(raw)), part('IEND', Buffer.alloc(0))]));
}
const disc = (x, y, w, h, r) => Math.hypot(x - w / 2, y - h / 2) < r;
const green = join(out, 'green one.png'), clear = join(out, 'clear.png'), old = join(out, 'old.png');
png(green, 600, 400, (x, y) => disc(x, y, 600, 400, 150) ? [255, 140, 0, 255] : [0, 255, 0, 255]);
png(clear, 500, 500, (x, y) => disc(x, y, 500, 500, 90) ? [255, 255, 255, 255] : disc(x, y, 500, 500, 230) ? [0, 170, 255, 255] : [0, 0, 0, 0]);
png(old, 300, 100, () => [255, 0, 255, 255]);
// The settings of an older version, with a logo among the texts.
writeFileSync(join(data, 'settings.json'), JSON.stringify({ updates: { check: false }, auto: false, events: [], ui: { hint: false }, texts: [{ text: '', image: `"${old}"`, size: .2, x: .2, y: .2, glow: 0 }] }));
const app = spawn(join(process.env.BLOODMILK_APP || join(root, 'build/app'), 'Bloodmilk.exe'), ['--data', data, '--scene', 'lava_cells', '--demo', '--panel'], { env: { ...process.env, WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS: `--remote-debugging-port=${port}` }, stdio: 'inherit' });
let exited = null; app.on('exit', c => exited = c);

try {
  const target = await until(async () => (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.url.includes('panel.bloodmilk.example')), 60000);
  if (!target) throw new Error('the panel did not open');
  const ws = new WebSocket(target.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
  let n = 0; const wait = new Map(), errors = [];
  ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id) wait.get(m.id)(m); if (m.method === 'Runtime.exceptionThrown') errors.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text); };
  const cdp = (method, params = {}) => new Promise(r => { wait.set(++n, r); ws.send(JSON.stringify({ id: n, method, params })); });
  const js = async code => { const r = await cdp('Runtime.evaluate', { expression: code, awaitPromise: true, returnByValue: true }); if (r.result.exceptionDetails) throw new Error(r.result.exceptionDetails.exception?.description); return r.result.result.value; };
  const picture = async name => { await sleep(350); writeFileSync(join(pics, name + '.png'), Buffer.from((await cdp('Page.captureScreenshot')).result.data, 'base64')); };
  const saved = () => JSON.parse(readFileSync(join(data, 'settings.json'), 'utf8'));
  const press = name => js(`[...document.querySelectorAll('#page button')].find(b => b.textContent === '${name}').click()`);
  // The average colour of a small square of the preview, x and y in shares of it.
  const at = (x, y) => js(`(() => { const i = stage.children[0], c = document.createElement('canvas'); c.width = i.naturalWidth; c.height = i.naturalHeight; const g = c.getContext('2d'); g.drawImage(i, 0, 0); const d = g.getImageData(${x} * c.width - 2, ${y} * c.height - 2, 4, 4).data; return [0, 1, 2].map(k => { let s = 0; for (let i = k; i < 64; i += 4) s += d[i]; return Math.round(s / 16); }); })()`);
  const near = (c, r, g, b, by = 45) => Math.abs(c[0] - r) < by && Math.abs(c[1] - g) < by && Math.abs(c[2] - b) < by;
  const files = async list => { await cdp('Page.setInterceptFileChooserDialog', { enabled: true }); const asked = new Promise(r => ws.addEventListener('message', function on(e) { const m = JSON.parse(e.data); if (m.method === 'Page.fileChooserOpened') { ws.removeEventListener('message', on); r(m.params); } })); await cdp('Runtime.evaluate', { expression: `[...document.querySelectorAll('#page button')].find(b => /^(Add an image|Choose another picture)$/.test(b.textContent) && (${list.replace ? 'true' : 'false'}) === b.textContent.startsWith('Choose')).click()`, userGesture: true }); const { backendNodeId } = await Promise.race([asked, sleep(4000).then(() => { throw new Error('no file window opened'); })]); await cdp('DOM.setFileInputFiles', { files: list.files, backendNodeId }); };
  const frame = q => js(`(() => { const r = document.querySelector(${JSON.stringify(q)}).getBoundingClientRect(); return { x: r.x + r.width / 2, y: r.y + r.height / 2, w: r.width, h: r.height }; })()`);
  // The window is on a real desktop, where the real mouse would join in with a drag. Only what is sent from here counts.
  await js(`window.sent = []; window.strays = []; for (const t of ['pointerdown', 'pointermove', 'pointerup', 'pointercancel', 'lostpointercapture']) addEventListener(t, e => { if (t === 'pointercancel' || t === 'lostpointercapture') { if (t === 'pointercancel') strays.push(t); return; } if (!sent.some(p => Math.hypot(p[0] - e.clientX, p[1] - e.clientY) < 1.5)) { strays.push([t, Math.round(e.clientX), Math.round(e.clientY)].join(' ')); e.stopImmediatePropagation(); } }, true)`);
  const mouse = async (type, x, y, modifiers = 0) => { await js(`sent.push([${x}, ${y}]); sent.splice(0, sent.length - 3)`); return cdp('Input.dispatchMouseEvent', { type, x, y, button: 'left', buttons: type === 'mouseReleased' ? 0 : 1, clickCount: 1, modifiers }); };
  const pull = async (from, dx, dy, modifiers = 0) => { await mouse('mousePressed', from.x, from.y); for (let i = 1; i <= 6; i++) { await mouse('mouseMoved', from.x + dx * i / 6, from.y + dy * i / 6, modifiers); await sleep(30); } await mouse('mouseReleased', from.x + dx, from.y + dy, modifiers); await sleep(700); };
  await cdp('Runtime.enable'); await cdp('Page.enable');

  await until(() => js('!!full && !!live.scene')); await js(`tab = 'Overlays'; draw()`);
  ok('the preview is live', await until(() => js(`stage.children[0].naturalWidth > 200`)));
  ok('a logo from older settings is now an image, without its quotes', await js(`S.images.length === 1 && !S.texts.length && S.images[0].file.endsWith('old.png') && S.images[0].file[0] !== '"'`) && await until(async () => near(await at(.2, .2), 255, 0, 255)), await at(.2, .2));
  const frames = await js(`new Promise(r => { let k = 0; const f = () => k++; stage.children[0].addEventListener('load', f); setTimeout(() => { stage.children[0].removeEventListener('load', f); r(k); }, 2000); })`); ok('and moves', frames > 12, frames / 2 + ' a second');
  await picture('old-logo');

  await files({ files: [green] });
  ok('Add an image opens a file', await until(() => js(`S.images.length === 2 && S.images[1].file.endsWith('green one.png') && sel.i === 1`)));
  ok('and shows it', await until(async () => near(await at(.5, .5), 255, 140, 0) && near(await at(.41, .4), 0, 255, 0))); await picture('image-added');
  await js(`S.images[1].key = 'color'; S.images[1].key_color = '#00ff00'; again()`);
  ok('its background can be removed', await until(async () => near(await at(.5, .5), 255, 140, 0) && !near(await at(.41, .4), 0, 255, 0, 90)), await at(.41, .4)); await picture('image-keyed');
  await js(`S.images[1].opacity = .3; again()`); ok('it can be see-through', await until(async () => !near(await at(.5, .5), 255, 140, 0)), await at(.5, .5)); await js(`S.images[1].opacity = 1; again()`);

  const stageBox = await frame('#stage'), share = async () => js(`(({ x, y, size, turn }) => ({ x, y, size, turn }))(S.images[1])`); let was = await share();
  await pull(await frame('.thing.on'), stageBox.w * .2, stageBox.h * .17, 1);
  let now = await share(); ok('dragging moves it', Math.abs(now.x - .7) < .01 && Math.abs(now.y - .67) < .01 && now.size === was.size, JSON.stringify(now)); ok('and the picture follows', await until(async () => near(await at(now.x, now.y), 255, 140, 0)));
  const opposite = async () => { const r = await js(`(() => { const r = document.querySelector('.frame').getBoundingClientRect(); return [r.left, r.top]; })()`); return r; }, corner = await opposite();
  was = now; await pull(await frame('[data-grip="1,1"]'), 30, 20); now = await share(); const after = await opposite();
  ok('a corner resizes it and the opposite one stays', now.size > was.size * 1.1 && Math.hypot(after[0] - corner[0], after[1] - corner[1]) < 2, was.size + ' to ' + now.size);
  const knob = await frame('.turn'), mid = await frame('.frame'); await pull(knob, mid.y - knob.y, mid.y - knob.y); now = await share();
  ok('the round handle turns it', now.turn === 90, now.turn); await picture('image-turned');
  await pull(await frame('.thing.on'), (.5 - now.x) * stageBox.w + 4, (.5 - now.y) * stageBox.h - 4); now = await share(); ok('it snaps to the middle', now.x === .5 && now.y === .5, now.x + ' ' + now.y);
  await cdp('Input.dispatchKeyEvent', { type: 'keyDown', key: 'ArrowRight', code: 'ArrowRight', windowsVirtualKeyCode: 39 }); ok('arrow keys nudge it', (await share()).x === .505, (await share()).x);
  await js('undo()'); ok('undo takes it back', (await share()).x === .5); ok('it is all saved', await until(() => saved().images[1].turn === 90 && saved().images[1].x === .5));

  await files({ files: [clear], replace: true }); ok('another picture can take its place', await until(() => js(`S.images.length === 2 && S.images[1].file.endsWith('clear.png')`)));
  await js(`S.images[1].key = 'none'; again()`); ok('a transparent picture keeps its transparency', await until(async () => near(await at(.5, .5), 255, 255, 255))); await picture('image-clear');

  const spot = { x: stageBox.x + stageBox.w * .3, y: stageBox.y + stageBox.h * .3, data: { items: [], files: [old], dragOperationsMask: 1 } };
  for (const type of ['dragEnter', 'dragOver', 'drop']) await cdp('Input.dispatchDragEvent', { type, ...spot });
  ok('a picture dropped on the preview lands there', await until(() => js(`S.images.length === 3 && Math.abs(S.images[2].x - .8) < .02 && Math.abs(S.images[2].y - .8) < .02`)), await js('JSON.stringify(S.images[2])')); await js(`remove({ kind: 'image', i: 2 })`);
  await press('Add text'); await js(`S.texts[0].text = 'BLOODMILK LIVE'; S.texts[0].y = .85; S.texts[0].turn = -8; again()`); await sleep(900); await picture('text');
  const tight = await js(`(() => { const b = boxOf(sel); return b.w / b.h; })()`); ok('its frame fits the words', tight > 4 && tight < 9, tight.toFixed(2));
  const size = await js('S.texts[0].size'); await pull(await frame('[data-grip="1,1"]'), 60, 0); ok('text resizes', await js('S.texts[0].size') > size, await js('S.texts[0].size'));
  for (const [name, code] of [['circle', `t.follow = 'circle'`], ['wave', `t.follow = 'wave'`], ['marquee', `t.follow = ''; t.scroll = 'left'`]]) { await js(`(() => { const t = S.texts[0]; ${code}; again(); })()`); await sleep(500); await picture('text-' + name); }
  await js(`Object.keys(KINDS).forEach(k => ['crop','time','letters','edge','shape','music','place','page'].forEach(c => openCards.add(k + c))); draw()`); await picture('text-open');
  ok('text shape settings show', await js(`document.body.textContent.includes('Repeat without a break')`));
  await press('Add a web page'); await js(`S.browsers[0].url = '${pathToFileURL(join(root, 'tests/pages/green.html')).href}'; S.browsers[0].turn = 45; S.browsers[0].scale = .3; S.browsers[0].x = .8; S.browsers[0].y = .3; again()`);
  ok('a web page shows, turned', await until(async () => near(await at(.75, .2), 0, 255, 0, 60) && !near(await at(.67, .4), 0, 255, 0, 90), 15000), await at(.75, .2)); await picture('page');
  const shows = async () => near(await at(.75, .2), 0, 255, 0, 60); await js(`Object.assign(S.browsers[0], { timed: true, every: 6, stay: 2.5, fade: 0 }); openCards.add('pagetime'); again()`); await sleep(400); await picture('page-timed');
  ok('a web page comes and goes', await until(shows, 8000) && await until(async () => !await shows(), 8000) && await until(shows, 9000)); await js(`S.browsers[0].timed = false; again()`); ok('and stays when that is off', await until(shows) && (await sleep(3500), await shows()));
  // The second layer is arranged the same way. The meters are bright and solid, so they are easy to find.
  const kept = await js(`JSON.stringify([S.texts, S.browsers, S.images])`); await js(`S.texts = []; S.browsers = []; S.images = []; S.audio.layer.kind = 0; again()`); await press('Second layer'); await js(`S.layer.additive = false; S.layer.opacity = 1; S.layer.scene = 'layer_meters'; again()`);
  const lamp = async (x, y) => { const c = await at(x, y); return Math.min(...c) > 90; };
  ok('the second layer shows in the preview', await until(() => lamp(.5 - .52 / 3.556 - .03, .5 + .03)), await at(.32, .53)); await picture('layer');
  const lay = () => js(`(({ x, y, size, turn }) => ({ x, y, size, turn }))(S.layer)`), full0 = await frame('.frame'); ok('its frame fits the visual', Math.abs(full0.w / full0.h - 2.1 / .8) < .05, full0.w / full0.h);
  await pull(await frame('.thing.on'), stageBox.w * .15, -stageBox.h * .2, 1); let put = await lay(); ok('dragging moves the second layer', Math.abs(put.x - .65) < .01 && Math.abs(put.y - .3) < .01, JSON.stringify(put));
  await pull(await frame('[data-grip="1,1"]'), -60, -20); const small = await lay(); ok('a corner resizes it', small.size < .95 && small.size > .3, small.size);
  const k2 = await frame('.turn'), m2 = await frame('.frame'); await pull(k2, m2.y - k2.y, m2.y - k2.y); ok('and it turns', Math.abs(Math.abs((await lay()).turn) - 90) < 1, (await lay()).turn);
  const seen = await js(`(() => { const o = S.layer, d = turned(.52 * o.size / 2 , .05 * o.size, o.turn); return [o.x + d[0] / wideness(), o.y + d[1]]; })()`); ok('the picture follows', await until(() => lamp(...seen)), await at(...seen)); await picture('layer-turned');
  ok('it is saved', await until(() => Math.abs(saved().layer.turn) === 90 && saved().audio.layer.on)); await press('Undo'); ok('undo works for it', (await lay()).turn === 0);
  await js(`document.querySelector('.visuals [title="Beating Heart"]').click()`); ok('another visual takes its place', await until(() => saved().layer.scene === 'layer_heart') && (await lay()).x === small.x); await picture('layer-heart');
  await press('Back to the middle'); ok('back to the middle', await js(`S.layer.x === .5 && S.layer.size === 1`)); await js(`document.querySelector('[aria-label^="Hide: "]').click()`); ok('and hidden', await until(() => !saved().audio.layer.on));
  await js(`tab = 'Audio'; draw()`); await picture('layer-audio'); ok('the sound page leads to it', await js(`(() => { [...document.querySelectorAll('#page button')].find(b => b.textContent.startsWith('Move, resize')).click(); return tab === 'Overlays' && sel.kind === 'layer'; })()`));
  // Cropping with the right button held, on a green picture with an orange disc, .4 high and .6 wide.
  await js(`(() => { const base = JSON.parse(${JSON.stringify(kept)})[2][0]; S.images = [{ ...base, on: true, file: ${JSON.stringify(green)}, key: 'none', size: .4, x: .5, y: .5, turn: 0, opacity: 1, pulse: 0, crop: [0, 0, 0, 0] }]; sel = { kind: 'image', i: 0 }; again(); })()`); await sleep(900);
  const right = async (x0, y0, x1, y1, pause) => { const go = async (type, x, y) => { await js(`sent.push([${x}, ${y}]); sent.splice(0, sent.length - 3)`); return cdp('Input.dispatchMouseEvent', { type, x, y, button: 'right', buttons: type === 'mouseReleased' ? 0 : 2, clickCount: 1 }); }; await go('mousePressed', x0, y0); for (let i = 1; i <= 6; i++) { await go('mouseMoved', x0 + (x1 - x0) * i / 6, y0 + (y1 - y0) * i / 6); await sleep(30); } if (pause) await picture(pause); await go('mouseReleased', x1, y1); await sleep(600); };
  const pic = () => js(`(({ x, y, crop, size }) => ({ x, y, crop, size }))(S.images[0])`), sb = await frame('#stage'), close = (a, b, by = .015) => a.every((v, i) => Math.abs(v - b[i]) < by);
  let f0 = await frame('.frame'); await right(f0.x + f0.w / 2 - 4, f0.y, f0.x + f0.w * .25 - 4, f0.y, 'crop-edge'); let c = await pic();
  ok('the right button pulls an edge in', close(c.crop, [0, 0, .25, 0]), JSON.stringify(c)); ok('and the rest stays where it was', await until(async () => near(await at(.5, .5), 255, 140, 0) && near(await at(.36, .4), 0, 255, 0) && !near(await at(.655, .4), 0, 255, 0, 90)), [await at(.36, .4), await at(.655, .4)].join(' '));
  let f1 = await frame('.frame'); await right(f1.x + f1.w / 2 - 4, f1.y, f1.x + f1.w / 2 + f0.w * .5, f1.y); ok('and back out again', close((await pic()).crop, [0, 0, 0, 0]) && close([(await pic()).x], [.5]), JSON.stringify(await pic()));
  await right(f0.x - f0.w * .2, f0.y - f0.h * .25, f0.x + f0.w * .3, f0.y + f0.h * .15, 'crop-part'); c = await pic(); ok('from the middle it draws the part to keep', close(c.crop, [.3, .25, .2, .35], .02), JSON.stringify(c)); ok('and only that is left', await until(async () => near(await at(.5, .5), 255, 140, 0) && !near(await at(.36, .4), 0, 255, 0, 90)));
  await press('Undo'); ok('undo brings the rest back', close((await pic()).crop, [0, 0, 0, 0]));
  await js(`S.images[0].turn = 90; again()`); await sleep(500); f0 = await frame('.frame'); await right(f0.x, f0.y + f0.h / 2 - 4, f0.x, f0.y + f0.h * .25 - 4); c = await pic(); ok('it follows a turned picture', close(c.crop, [0, 0, .25, 0]) && close([c.y], [.5 - .6 * .125]), JSON.stringify(c)); ok('it is saved like that', await until(() => saved().images[0].crop[2] > .2));
  // Shapes and a marquee, with the crop and the green taken out.
  await js(`Object.assign(S.images[0], { x: .5, y: .5, size: .2, turn: 0, crop: [.2, .1, .2, .1], key: 'color', key_color: '#00ff00' }); again()`);
  const orange = () => js(`(() => { const i = stage.children[0], c = document.createElement('canvas'); c.width = i.naturalWidth; c.height = i.naturalHeight; const g = c.getContext('2d'); g.drawImage(i, 0, 0); const d = g.getImageData(0, 0, c.width, c.height).data; let n = 0, x = 0, green = 0, lo = 1, hi = 0; for (let k = 0; k < d.length; k += 4) { if (d[k] > 230 && Math.abs(d[k + 1] - 140) < 22 && d[k + 2] < 40) { n++; const at = (k / 4 % c.width) / c.width; x += at; lo = Math.min(lo, at); hi = Math.max(hi, at); } if (d[k] < 60 && d[k + 1] > 230 && d[k + 2] < 60) green++; } return { n: n / (d.length / 4), x: x / n, wide: hi - lo, green }; })()`);
  await sleep(600); const calm = await orange();
  await js(`Object.assign(S.images[0], { follow: 'circle', repeat: true, offset: 0, radius: .6 }); again()`); await sleep(900); const round = await orange(); await picture('image-circle'); ok('images go round a circle', round.n > calm.n * 4 && round.wide > .3 && round.green < 20, JSON.stringify([calm, round]));
  await js(`Object.assign(S.images[0], { follow: 'wave' }); again()`); await sleep(700); ok('and along a wave', (await orange()).wide > .7); await picture('image-wave');
  await js(`Object.assign(S.images[0], { follow: '', scroll: 'left', scroll_speed: .1, repeat: true, scroll_gap: 2 }); again()`); await sleep(900); const seenAt = []; for (let i = 0; i < 12; i++) { const o = await orange(); if (o.n > calm.n * .7 && o.wide < .3) seenAt.push(o.x); await sleep(900); } ok('and run as a marquee', seenAt.length > 1 && seenAt.some((v, i) => i && v < seenAt[i - 1] - .03), seenAt.map(v => v.toFixed(2)).join(' ')); await js(`S.images[0].scroll_gap = .1; openCards.add('imageshape'); again()`); await sleep(600); await picture('image-marquee');
  await js(`[S.texts, S.browsers, S.images] = ${kept}; again()`);
  ok('nothing is drawn as an object', await js(`!document.body.textContent.includes('[object')`));

  await js(`send('key', { id: 'T' })`); ok('a hotkey that hides them is explained', await until(() => js(`document.querySelector('.warn')?.textContent.includes('text and images')`))); await press('Show them'); ok('and undone', await until(() => js(`!document.querySelector('.warn')`)));
  renameSync(clear, clear + '.gone'); await js(`S.images[1].file += 'x'; sel = { kind: 'image', i: 1 }; again()`); ok('a missing file is explained', await until(() => js(`document.querySelector('.warn')?.textContent.includes('could not be opened')`))); await picture('missing');
  await js(`document.querySelector('[aria-label^="Remove: clear"]').click()`); ok('remove', await until(() => saved().images.length === 1)); await press('Undo'); ok('and back', await until(() => saved().images.length === 2));
  for (const [name, width, height] of [['small', 900, 640], ['narrow', 600, 640]]) { await cdp('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor: 1.25, mobile: false }); await picture(name); ok(name + ' windows need no sideways scrolling', await js(`document.getElementById('page').scrollWidth <= document.getElementById('page').clientWidth`)); }
  const strays = await js('strays'); if (strays.length) console.log(`note  ignored ${strays.length} events from the real mouse, such as ${strays.slice(0, 4).join(', ')}`);
  ok('no errors in the panel', !errors.length, errors.join('\n')); ok('the app still runs', exited === null); console.log('gpu ' + await js('live.gpu_ms.toFixed(2)') + ' ms, ' + await js('Math.round(live.fps)') + ' fps');
} catch (e) { failed++; console.log('FAIL  ' + e.message); } finally { app.kill(); }
await sleep(1000); console.log(failed ? failed + ' failed' : 'all passed'); process.exit(failed ? 1 : 0);
