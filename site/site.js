// The website's own part. site/build.mjs joins it with the logo, the colours and the buttons from the app's panel.js.
const $ = id => document.getElementById(id), all = (q, from = document) => [...from.querySelectorAll(q)];
const reduced = matchMedia('(prefers-reduced-motion: reduce)'), calm = { get matches() { return reduced.matches; } };
const S = { auto: !reduced.matches }; // the name the app's buttons know
const EVERY = () => moving ? 14 : 7; // seconds a scene stays, moving or as a picture
const kept = { get(k) { try { return localStorage.getItem(k); } catch { return null; } }, set(k, v) { try { localStorage.setItem(k, v); } catch { /* private windows may refuse */ } } };

// ---- The version for this device. Everything else keeps the page's own words, which are for Windows. ----
const agent = navigator.userAgent, SYSTEM = {
  Android: { name: 'Android', get: 'Download for Android', needs: 'An early test version, for Android 13 or later on a 64-bit phone with Vulkan 1.3.' },
  Mac: { name: 'macOS', get: 'Download for macOS', needs: 'An early test version, for Apple silicon and macOS 15 or later.' },
  Linux: { name: 'Linux', get: 'Download for Linux', needs: 'An early test version, for 64-bit Intel or AMD, Ubuntu 24.04 or as new, with Vulkan 1.3.' },
}[/Android/.test(agent) ? 'Android' : /Linux x86_64/.test(agent) ? 'Linux' : /Macintosh/.test(agent) && navigator.maxTouchPoints < 2 ? 'Mac' : '']; // an iPad says it is a Mac, but has a touch screen
if (SYSTEM) for (const n of all('[data-for]')) n.textContent = SYSTEM[n.dataset.for];

// ---- Pages ----
let open = '';
function go() {
  const pages = all('.page'), at = Math.max(0, pages.findIndex(p => '#' + p.id === location.hash)), was = pages.findIndex(p => p.id === open), page = pages[at], here = $('here');
  const link = all('#tabs a')[at], from = { transform: getComputedStyle(here).transform, height: getComputedStyle(here).height }, to = { transform: `translateY(${link.offsetTop}px)`, height: link.offsetHeight + 'px' };
  Object.assign(here.style, to);
  if (matchMedia('(max-width: 560px)').matches) $('tabs').scrollLeft = link.offsetLeft - ($('tabs').clientWidth - link.offsetWidth) / 2; // along the bottom on a phone
  if (page.id === open) return;
  pages.forEach(p => p.classList.toggle('open', p === page));
  all('#tabs a').forEach(a => a === link ? a.setAttribute('aria-current', 'page') : a.removeAttribute('aria-current'));
  document.title = at ? `${page.dataset.page}, Bloodmilk` : 'Bloodmilk, a music visualiser for Windows';
  $('page').scrollTop = 0;
  if (open && !calm.matches) {
    here.getAnimations().forEach(a => a.cancel());
    here.animate([from, to], { duration: 320, easing: 'cubic-bezier(.3, 1.25, .5, 1)' });
    page.animate([{ opacity: 0, transform: `translateY(${at > was ? 18 : -18}px)` }, { opacity: 1, transform: 'none' }], { duration: 220, easing: 'ease-out' });
  }
  open = page.id; settle();
}

// ---- The scenes in motion, see live.js. The pictures stay below, for browsers that cannot do it ----
let live = null, moving = false; const canvas = el('canvas', { className: 'live', 'aria-hidden': 'true' });
function settle() { const s = document.fullscreenElement || all('.stage').find(s => s.offsetParent); if (s && canvas.parentNode !== s) s.append(canvas); if (live) live.wake(); } // one canvas serves both pages
function move(on) {
  if (on && !live) { settle(); live = makeLive(canvas, given); if (live) live.colours(SCHEMES[scheme].colors); }
  moving = on && !!live; due = EVERY(); count();
  document.body.classList.toggle('moving', moving);
  $('motion').textContent = moving ? 'Stop the motion' : 'Start the motion';
  $('how').textContent = moving ? 'Drawn live by your graphics card, to made-up music. In Bloodmilk it moves with your own.' : 'In Bloodmilk it moves with your music.';
  if (moving) act(plays()[current]); else { canvas.classList.remove('on'); if (live) live.stop(); }
}
function given(all) { canvas.classList.remove('on'); if (all) { move(false); $('motion').hidden = true; } } // too slow, or the graphics card went away
async function act(b) {
  const id = b.dataset.scene, mine = turn, wait = setTimeout(() => { if (mine === turn) canvas.classList.remove('on'); }, 600); // a new shader can take a moment: show the picture
  const good = await live.show(id, () => !canvas.classList.contains('on')); clearTimeout(wait);
  if (mine !== turn || !moving) return;
  canvas.classList.toggle('on', good); due = EVERY(); count();
  setTimeout(() => { if (mine === turn && moving) live.ready(near(1).dataset.scene); }, 2500);
}

// ---- The controls over the picture. They fade when the mouse rests, and a tap brings them up on a phone ----
const ICON = { back: 'M12.5 4.5 7 10 12.5 15.5', next: 'M7.5 4.5 13 10 7.5 15.5', tint: 'M10 2.8C7 6.7 5 9.2 5 12A5 5 0 0 0 15 12C15 9.2 13 6.7 10 2.8Z', full: 'M3.5 7.5V3.5H7.5M12.5 3.5H16.5V7.5M16.5 12.5V16.5H12.5M7.5 16.5H3.5V12.5', less: 'M7.5 3.5V7.5H3.5M16.5 7.5H12.5V3.5M12.5 16.5V12.5H16.5M3.5 12.5H7.5V16.5' };
const whole = s => document.fullscreenElement ? document.exitFullscreen() : s.requestFullscreen && s.requestFullscreen().catch(() => {}); // a browser may refuse
function controls(s) {
  const face = (b, icon, label) => { b.innerHTML = `<svg viewBox="0 0 20 20" aria-hidden="true"><path d="${ICON[icon]}"/></svg>`; b.title = label; b.setAttribute('aria-label', label); };
  const button = (icon, label, run) => { const b = el('button', { type: 'button', onclick: run }); face(b, icon, label); return b; };
  let rest = 0; const awake = (on = true) => { clearTimeout(rest); s.classList.toggle('awake', on); if (on) rest = setTimeout(() => { if (inks.hidden && !bar.matches(':hover')) s.classList.remove('awake'); else awake(); }, 2500); };
  const open = on => { inks.hidden = !on; tint.setAttribute('aria-expanded', on); };
  const inks = el('div', { className: 'inks', role: 'group', 'aria-label': 'Colour schemes', hidden: true }, SCHEMES.map((c, i) => { const b = el('button', { type: 'button', title: c.name, 'aria-label': c.name, 'data-ink': i, onclick: () => wear(i) }); b.style.background = `conic-gradient(${[...c.colors, c.colors[0]].join(', ')})`; return b; }));
  const tint = button('tint', 'Change the colours', () => open(inks.hidden)), full = button('full', 'Full screen', () => whole(s)); tint.className = 'tint'; tint.setAttribute('aria-expanded', 'false'); full.hidden = !document.fullscreenEnabled;
  const bar = el('div', { className: 'over' }, inks, el('div', { className: 'keys' }, button('back', 'Previous scene', () => step(-1)), button('next', 'Next scene', () => step(1)), el('b', { className: 'caption' }, $('scene').textContent), tint, full));
  s.append(bar); bar.ondblclick = e => e.stopPropagation(); s.ondblclick = () => whole(s);
  s.addEventListener('pointermove', e => { if (e.pointerType === 'mouse') awake(); });
  s.addEventListener('pointerleave', e => { if (e.pointerType === 'mouse') { open(false); awake(false); } });
  s.addEventListener('click', e => { if (bar.contains(e.target)) awake(); else if (!inks.hidden) open(false); else if (e.pointerType !== 'mouse') awake(!s.classList.contains('awake')); });
  s.addEventListener('keydown', e => { if (e.key === 'Escape' && !inks.hidden) { open(false); tint.focus(); } });
  document.addEventListener('fullscreenchange', () => { const on = document.fullscreenElement === s; face(full, on ? 'less' : 'full', on ? 'Leave full screen' : 'Full screen'); });
}

// ---- The picture ----
let current = 0, due = 7, turn = 0;
const plays = () => all('.play'), shown = () => { const s = plays().filter(b => !b.closest('.item').hidden); return s.length ? s : plays(); };
async function show(b) {
  const mine = ++turn, id = b.dataset.scene, name = b.dataset.name, src = `pictures/${id}.jpg`, ready = new Image();
  current = plays().indexOf(b); due = EVERY();
  plays().forEach(p => p.classList.toggle('on', p === b));
  $('scene').textContent = name; all('.on-screen, .caption').forEach(n => { n.textContent = name; }); count();
  if (moving) act(b);
  ready.src = src; try { await ready.decode(); } catch { return; }
  if (mine !== turn) return; // another scene was asked for meanwhile
  for (const s of all('.stage')) {
    const old = all('img', s), img = el('img', { src, alt: `The ${name} scene` }); s.insertBefore(img, s.querySelector('canvas'));
    const clear = () => old.forEach(o => o.remove());
    if (calm.matches || !s.offsetParent) clear(); else img.animate([{ opacity: 0, transform: 'scale(1.06)' }, { opacity: 1, transform: 'none' }], { duration: 900, easing: 'ease-out' }).onfinish = clear;
  }
}
const near = way => { const list = shown(), at = list.indexOf(plays()[current]); return list[(at + way + list.length) % list.length]; }, step = way => show(near(way));
function count() { $('left').textContent = S.auto ? `next in ${due} s` : 'paused'; }
function setAuto(on) { S.auto = on; due = EVERY(); showAuto(); count(); }

// ---- Find and tags ----
function narrow() {
  const words = $('find').value.trim().toLowerCase(), picked = all('#tags [aria-pressed=true]').map(b => b.dataset.tag); let n = 0;
  for (const b of plays()) {
    const tags = b.dataset.tags.split(' '), good = (!picked.length || picked.some(t => tags.includes(t))) && (!words || (b.dataset.name + ' ' + b.dataset.tags).toLowerCase().includes(words));
    b.closest('.item').hidden = !good; n += good;
    all('.has i', b).forEach((i, at) => i.classList.toggle('on', picked.includes(tags[at])));
  }
  $('none').hidden = n > 0;
}

// ---- Colours ----
let scheme = 0;
function dress() {
  const mode = $('mode').value, dark = mode === 'dark' || mode === 'system' && night.matches, style = document.documentElement.style;
  const c = scheme ? matched(SCHEMES[scheme].colors, dark) : OWN[dark ? 'dark' : 'light']; // the first scheme is the app's own look
  for (const [k, v] of Object.entries(c)) style.setProperty('--' + k, v);
  style.colorScheme = dark ? 'dark' : 'light'; document.body.classList.toggle('light', !dark);
  document.querySelector('meta[name=theme-color]').content = c.panel; if (live) live.colours(SCHEMES[scheme].colors);
  all('[data-scheme]').forEach((b, i) => b.setAttribute('aria-pressed', i === scheme)); all('[data-ink]').forEach(b => b.setAttribute('aria-pressed', +b.dataset.ink === scheme));
}
const night = matchMedia('(prefers-color-scheme: dark)');
function wear(n) { scheme = (n + SCHEMES.length) % SCHEMES.length; kept.set('scheme', SCHEMES[scheme].name); dress(); }

function begin() {
  document.documentElement.classList.add('js');
  $('mode').value = ['dark', 'light'].includes(kept.get('mode')) ? kept.get('mode') : 'system';
  scheme = Math.max(0, SCHEMES.findIndex(s => s.name === kept.get('scheme')));
  all('.stage').forEach(controls);
  document.documentElement.style.transition = 'none'; dress(); setTimeout(() => { document.documentElement.style.transition = ''; }, 100);
  all('[data-scheme]').forEach((b, i) => { const c = SCHEMES[i].colors; b.querySelector('.swatch').style.background = `linear-gradient(90deg, ${c.join(', ')})`; b.onclick = () => wear(i); });
  $('mode').onchange = () => { kept.set('mode', $('mode').value); dress(); };
  night.addEventListener('change', dress);

  current = Math.max(0, plays().findIndex(b => b.dataset.name === $('scene').textContent)); plays()[current].classList.add('on');
  plays().forEach(b => { b.onclick = () => show(b); });
  $('find').oninput = narrow;
  all('#tags button').forEach(b => { b.onclick = () => { b.setAttribute('aria-pressed', b.getAttribute('aria-pressed') !== 'true'); narrow(); }; });
  const back = document.querySelector('[data-cmd=prev]'), next = document.querySelector('[data-cmd=next]');
  back.onclick = () => { fly(back, -1); step(-1); }; next.onclick = () => { fly(next, 1); step(1); };
  back.setAttribute('aria-label', 'Previous scene'); next.setAttribute('aria-label', 'Next scene');
  $('auto').onclick = () => setAuto(!S.auto); $('brand').onclick = pour;
  showAuto(); count();
  setInterval(() => { if (!S.auto || document.hidden) return; if (--due <= 0) step(1); else count(); }, 1000);

  // The app's own keys, unless something on the page is using them.
  addEventListener('keydown', e => {
    if (e.ctrlKey || e.altKey || e.metaKey || e.target.closest('input, select, button, a, pre')) return;
    const act = { ' ': () => next.click(), Backspace: () => back.click(), p: () => $('auto').click(), c: () => wear(scheme + (e.shiftKey ? -1 : 1)) }[e.key.length > 1 ? e.key : e.key.toLowerCase()];
    if (act) { e.preventDefault(); act(); }
  });
  addEventListener('hashchange', go); addEventListener('resize', go); go();
  $('motion').hidden = !window.WebGL2RenderingContext; $('motion').onclick = () => { kept.set('motion', moving ? 'off' : 'on'); move(!moving); if (!live) $('motion').hidden = true; };
  if ((kept.get('motion') || (reduced.matches ? 'off' : 'on')) === 'on') { move(true); if (!live) $('motion').hidden = true; } else $('motion').textContent = 'Start the motion';
}
