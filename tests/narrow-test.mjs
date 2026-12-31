// Tries every page of the settings at the width of a folded phone, and in very narrow windows.
// Run: node tests/narrow-test.mjs   (needs tools/build.ps1 first; takes under half a minute)
// Pictures land in build/narrow-test/pictures. With --wide FILE it also writes where everything is in
// large windows: run it before and after a change to the narrow layout, and the files must be the same.
import { spawn } from 'node:child_process';
import { mkdirSync, rmSync, writeFileSync } from 'node:fs';
import { join, resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..'), out = join(root, 'build/narrow-test'), data = join(out, 'data'), pics = join(out, 'pictures'), port = 9335;
rmSync(out, { recursive: true, force: true }); mkdirSync(data, { recursive: true }); mkdirSync(pics);
const sleep = ms => new Promise(r => setTimeout(r, ms));
let failed = 0;
const ok = (name, good, extra = '') => { if (!good) failed++; console.log(`${good ? 'pass' : 'FAIL'}  ${name}${extra !== '' ? '  ' + extra : ''}`); };
async function until(f, ms = 5000) { const end = Date.now() + ms; let v; while (Date.now() < end) { try { v = await f(); if (v) return v; } catch {} await sleep(100); } return v; }
writeFileSync(join(data, 'settings.json'), JSON.stringify({ updates: { check: false }, auto: false, ui: { hint: false, motion: false, mode: 'dark' }, layer: { when_loud: true }, audio: { layer: { on: true, kind: 0 } }, texts: [{ text: 'BLOODMILK LIVE', size: .15, y: .8 }], browsers: [{ name: 'A page with a rather long name', url: '' }] }));
const app = spawn(join(process.env.BLOODMILK_APP || join(root, 'build/app'), 'Bloodmilk.exe'), ['--data', data, '--scene', 'plasma_veins', '--demo', '--panel'], { env: { ...process.env, WEBVIEW2_ADDITIONAL_BROWSER_ARGUMENTS: `--remote-debugging-port=${port}` }, stdio: 'inherit' });

try {
  const target = await until(async () => (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.url.includes('panel.bloodmilk.example')), 60000);
  if (!target) throw new Error('the panel did not open');
  const ws = new WebSocket(target.webSocketDebuggerUrl); await new Promise(r => ws.onopen = r);
  let n = 0; const wait = new Map(), errors = [];
  ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id) wait.get(m.id)(m); if (m.method === 'Runtime.exceptionThrown') errors.push(m.params.exceptionDetails.exception?.description || m.params.exceptionDetails.text); };
  const cdp = (method, params = {}) => new Promise(r => { wait.set(++n, r); ws.send(JSON.stringify({ id: n, method, params })); });
  const js = async code => { const r = await cdp('Runtime.evaluate', { expression: code, awaitPromise: true, returnByValue: true }); if (r.result.exceptionDetails) throw new Error(r.result.exceptionDetails.exception?.description); return r.result.result.value; };
  const size = async (width, height, deviceScaleFactor = 1) => { await cdp('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor, mobile: false }); await sleep(350); };
  const picture = async name => writeFileSync(join(pics, name + '.png'), Buffer.from((await cdp('Page.captureScreenshot')).result.data, 'base64'));
  await cdp('Runtime.enable'); await until(() => js('!!full && !!live.scene && full.fonts.length > 0')); await sleep(500);
  const pages = await js('Object.keys(pages)'), show = async (t, more = '') => { await js(`tab = '${t}'; sel = ${t === 'Overlays' ? `{ kind: 'text', i: 0 }` : 'null'}; ${more}; draw(); $('page').scrollTop = 0`); await sleep(250); };

  const file = process.argv[process.argv.indexOf('--wide') + 1];
  if (process.argv.includes('--wide')) {
    await js(`S.audio.layer.on = false; again()`); await sleep(500);
    const all = [];
    for (const [w, h] of [[1900, 1000], [1200, 800], [900, 700], [700, 800], [600, 700]]) { await size(w, h); for (const t of pages) { await show(t);
      all.push(`# ${w} ${t}`, ...await js(`[...document.querySelectorAll('body *')].filter(n => !n.closest('footer, .now, #stage, progress, #toast, #moo, defs')).map(n => { const r = n.getBoundingClientRect(), c = getComputedStyle(n); return [n.tagName, n.id, r.x, r.y, r.width, r.height].map(v => typeof v === 'number' ? Math.round(v * 10) / 10 : v).join(' ') + ' ' + [c.fontSize, c.display, c.padding, c.margin, c.borderRadius, c.visibility].join(' '); })`)); } }
    writeFileSync(file, all.join('\n')); console.log(all.length + ' places written');
  }

  for (const [name, w, h] of [['folded', 344, 780], ['tiny', 300, 480], ['half', 480, 900]]) {
    await size(w, h, name === 'folded' ? 2 : 1);
    for (const t of pages) {
      await show(t); if (name !== 'half') await picture(`${name}-${t}`);
      if (name === 'folded') for (let k = 1; k < 4; k++) { const more = await js(`(() => { const p = $('page'), was = p.scrollTop; p.scrollTop += p.clientHeight - 40; return p.scrollTop > was + 20; })()`); if (!more) break; await picture(`${name}-${t}-${k}`); }
      const bad = await js(`(() => { const p = $('page'), out = []; if (p.scrollWidth > p.clientWidth) out.push('scrolls sideways by ' + (p.scrollWidth - p.clientWidth) + ', from ' + [...p.querySelectorAll('*')].filter(n => n.getBoundingClientRect().right > p.getBoundingClientRect().left + p.clientWidth).map(n => n.tagName + '.' + n.className + ' ' + Math.round(n.getBoundingClientRect().right)).slice(0, 6));
        for (const n of p.querySelectorAll('button, input, select, textarea, label, small, p, output, h2')) { const r = n.getBoundingClientRect(); if (r.width && !n.closest('.around') && (r.right > innerWidth + 1 || r.left < -1)) out.push(n.tagName + ' ' + n.textContent.slice(0, 20) + ' leaves the window'); }
        for (const n of p.querySelectorAll('button, select, input:not([type=checkbox])')) { const r = n.getBoundingClientRect(); if (r.width && (r.height < 44 || r.width < 44)) out.push(n.tagName + ' ' + (n.textContent || n.ariaLabel || n.type).slice(0, 20) + ' is only ' + Math.round(r.width) + ' by ' + Math.round(r.height)); }
        for (const n of p.querySelectorAll('input[type=range], select, input[type=text]')) { const r = n.getBoundingClientRect(); if (r.width && r.width < 120) out.push((n.type) + ' is only ' + Math.round(r.width) + ' wide'); }
        return [...new Set(out)].slice(0, 6); })()`);
      ok(`${name} ${t}`, !bad.length, bad.join(', '));
    }
    ok(name + ': the top bar fits', await js(`[...document.querySelectorAll('header button, #scene')].every(n => { const r = n.getBoundingClientRect(); return !r.width || r.left >= 0 && r.right <= innerWidth + 1; }) && $('scene').getBoundingClientRect().width > 40 && getComputedStyle($('scene').parentNode).visibility === 'visible'`));
    ok(name + ': the open section can be seen', await js(`(() => { const r = document.querySelector('#tabs [aria-selected=true]').getBoundingClientRect(); return r.left >= -1 && r.right <= innerWidth + 1 && r.bottom <= innerHeight + 1; })()`));
  }
  await show('Audio'); ok('the loudness bar moves', await until(() => js(`$('loud').value > .05 && $('loud-state').textContent !== ''`)));
  ok('no errors in the panel', !errors.length, errors.join('\n'));
} catch (e) { failed++; console.log('FAIL  ' + e.message); } finally { app.kill(); }
await sleep(1000); console.log(failed ? failed + ' failed' : 'all passed'); process.exit(failed ? 1 : 0);
