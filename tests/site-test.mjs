// Tries the website in Edge: every scene must run, and the controls must work. Run: node site/build.mjs, then node tests/site-test.mjs
// With an address after it, it tests that site instead: node tests/site-test.mjs https://bloodmilk.lukeharper.co.uk/
import { spawn } from 'node:child_process';
import { createServer } from 'node:http';
import { readFileSync, rmSync, mkdirSync } from 'node:fs';
import { join, resolve, extname } from 'node:path';

const root = resolve(import.meta.dirname, '..'), TYPES = { '.html': 'text/html', '.js': 'text/javascript', '.css': 'text/css', '.jpg': 'image/jpeg', '.svg': 'image/svg+xml' };
const sleep = ms => new Promise(r => setTimeout(r, ms)), port = 9300 + Math.floor(Math.random() * 600), profile = join(root, 'build/site-test');
const tidy = () => { try { rmSync(profile, { recursive: true, force: true, maxRetries: 20, retryDelay: 200 }); } catch { console.log('could not remove ' + profile); } };
tidy(); mkdirSync(profile, { recursive: true });

const server = createServer((q, r) => { const p = q.url.split('?')[0]; try { r.setHeader('content-type', TYPES[extname(p)] || (p === '/' ? 'text/html' : 'text/plain')); r.end(readFileSync(join(root, 'build/site', p === '/' ? 'index.html' : p))); } catch { r.statusCode = 404; r.end(); } });
await new Promise(r => server.listen(0, '127.0.0.1', r));
const url = process.argv[2] || `http://127.0.0.1:${server.address().port}/`;
const edge = spawn(join(process.env['ProgramFiles(x86)'], 'Microsoft/Edge/Application/msedge.exe'), ['--headless=new', `--remote-debugging-port=${port}`, `--user-data-dir=${profile}`, '--window-size=1500,950', '--no-first-run', 'about:blank']);

let failed = 0, n = 0, ws; const wait = new Map(), errors = [];
const check = (what, good, more = '') => { console.log(`${good ? 'ok  ' : 'FAIL'} ${what}${good ? '' : ' ' + more}`); if (!good) failed++; };
const cdp = (method, params = {}) => new Promise(r => { wait.set(++n, r); ws.send(JSON.stringify({ id: n, method, params })); });
const js = async code => { const r = (await cdp('Runtime.evaluate', { expression: code, awaitPromise: true, returnByValue: true })).result; if (r.exceptionDetails) errors.push(r.exceptionDetails.exception?.description); return r.result?.value; };
try {
  let page; for (let i = 0; i < 100 && !page; i++) { await sleep(150); try { page = (await (await fetch(`http://127.0.0.1:${port}/json`)).json()).find(t => t.type === 'page'); } catch { /* not open yet */ } }
  ws = new WebSocket(page.webSocketDebuggerUrl); await new Promise(r => { ws.onopen = r; });
  ws.onmessage = e => { const m = JSON.parse(e.data); if (m.id) wait.get(m.id)(m); if (m.method === 'Runtime.exceptionThrown') errors.push(m.params.exceptionDetails.exception?.description); };
  await cdp('Runtime.enable'); await cdp('Page.enable'); await cdp('Emulation.setFocusEmulationEnabled', { enabled: true }); const front = setInterval(() => cdp('Page.bringToFront'), 1000);
  await cdp('Page.navigate', { url }); for (let i = 0; i < 40 && !await js(`typeof canvas !== 'undefined' && canvas.classList.contains('on')`); i++) await sleep(250);
  check('the first scene moves', await js(`moving && canvas.classList.contains('on')`)); await js('S.auto = false');
  for (const id of await js('plays().map(b => b.dataset.scene)')) check(id, await js(`(turn++, live.show('${id}', () => true))`));

  const spot = q => js(`(() => { const s = document.fullscreenElement || all('.stage').find(s => s.offsetParent), r = (${JSON.stringify(q)} ? s.querySelector(${JSON.stringify(q)}) : s).getBoundingClientRect(); return [r.x + r.width / 2, r.y + r.height / 2]; })()`);
  const mouse = (type, [x, y]) => cdp('Input.dispatchMouseEvent', { type, x, y, button: type === 'mouseMoved' ? 'none' : 'left', clickCount: 1 });
  const click = async q => { const at = await spot(q); await mouse('mouseMoved', at); await sleep(350); await mouse('mousePressed', at); await mouse('mouseReleased', at); await sleep(500); };
  const shown = () => js(`getComputedStyle(document.querySelector('.stage .over')).visibility === 'visible'`);
  check('the controls are hidden at first', !await shown()); await mouse('mouseMoved', await spot('')); await sleep(400); check('they show under the mouse', await shown());
  const was = await js(`$('scene').textContent`); await click('[aria-label="Next scene"]'); check('next', await js(`$('scene').textContent`) !== was); await click('[aria-label="Previous scene"]'); check('previous', await js(`$('scene').textContent`) === was);
  await click('.tint'); await click('[data-ink="4"]'); check('colours', await js('scheme') === 4); await click('.tint');
  await click('[aria-label="Full screen"]'); await sleep(900); check('full screen', await js('!!document.fullscreenElement')); await click('[aria-label="Leave full screen"]'); await sleep(600); check('and back', !await js('!!document.fullscreenElement'));
  await js(`$('motion').click()`); check('the motion stops', !await js('moving')); await js(`$('motion').click()`); await sleep(1200); check('and starts', await js(`moving && canvas.classList.contains('on')`));
  const says = () => js(`all('.hero [data-for], .hero .row').map(n => n.textContent).join(' / ')`); check('offers Windows on Windows', /Download for Windows.*Other versions/.test(await says()), await says());
  for (const [name, agent, touch] of [['Android', 'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 Chrome/140.0 Mobile Safari/537.36', 5], ['macOS', 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 Version/18.0 Safari/605.1.15', 0], ['Linux', 'Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36 Chrome/140.0 Safari/537.36', 0], ['Windows', 'Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 Version/18.0 Mobile/15E148 Safari/604.1', 5]]) {
    await cdp('Emulation.setUserAgentOverride', { userAgent: agent }); await cdp('Emulation.setTouchEmulationEnabled', { enabled: !!touch, maxTouchPoints: touch || 1 }); await cdp('Page.reload'); await sleep(1500);
    let t = ''; for (let i = 0; i < 40 && !t; i++) t = await js(`document.readyState === 'complete' && typeof all === 'function' ? all('.hero [data-for], .hero .row').map(n => n.textContent).join(' / ') : ''`) || await sleep(250) || ''; check(`offers ${name} to ${agent.match(/Android|Macintosh|X11|iPhone/)[0]}`, t.includes(`Download for ${name}`) && t.includes('Other versions'), t);
  }
  check('no errors on the page', !errors.length, errors.join('\n')); clearInterval(front);
} catch (e) { check('the test ran', false, e.stack); }
if (ws) await Promise.race([cdp('Browser.close'), sleep(2000)]);
edge.kill(); server.close(); await sleep(800); tidy(); // a browser profile is hundreds of megabytes
console.log(failed ? `${failed} failed` : 'the website works'); process.exit(failed ? 1 : 0);
