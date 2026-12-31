// The website's own part. site/build.mjs joins it with the logo, the colours and the buttons from the app's panel.js.
const $ = id => document.getElementById(id), all = (q, from = document) => [...from.querySelectorAll(q)];
const reduced = matchMedia('(prefers-reduced-motion: reduce)'), calm = { get matches() { return reduced.matches; } };
const S = { auto: !reduced.matches }; // the name the app's buttons know
const EVERY = () => moving ? 14 : 7; // seconds a scene stays, moving or as a picture
const kept = { get(k) { try { return localStorage.getItem(k); } catch { return null; } }, set(k, v) { try { localStorage.setItem(k, v); } catch { /* private windows may refuse */ } } };

// ---- Pages ----
let open = '';
function go() {
  const pages = all('.page'), at = Math.max(0, pages.findIndex(p => '#' + p.id === location.hash)), was = pages.findIndex(p => p.id === open), page = pages[at], here = $('here');
  const link = all('#tabs a')[at], from = { transform: getComputedStyle(here).transform, height: getComputedStyle(here).height }, to = { transform: `translateY(${link.offsetTop}px)`, height: link.offsetHeight + 'px' };
  Object.assign(here.style, to);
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
function settle() { const s = all('.stage').find(s => s.offsetParent); if (s && canvas.parentNode !== s) s.append(canvas); if (live) live.wake(); } // one canvas serves both pages
function move(on) {
  if (on && !live) { settle(); live = makeLive(canvas, given); if (live) live.colours(SCHEMES[scheme].colors); }
  moving = on && !!live; due = EVERY(); count();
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

// ---- The picture ----
let current = 0, due = 7, turn = 0;
const plays = () => all('.play'), shown = () => { const s = plays().filter(b => !b.closest('.item').hidden); return s.length ? s : plays(); };
async function show(b) {
  const mine = ++turn, id = b.dataset.scene, name = b.dataset.name, src = `pictures/${id}.jpg`, ready = new Image();
  current = plays().indexOf(b); due = EVERY();
  plays().forEach(p => p.classList.toggle('on', p === b));
  $('scene').textContent = name; all('.on-screen').forEach(n => { n.textContent = name; }); count();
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
  all('[data-scheme]').forEach((b, i) => b.setAttribute('aria-pressed', i === scheme));
}
const night = matchMedia('(prefers-color-scheme: dark)');
function wear(n) { scheme = (n + SCHEMES.length) % SCHEMES.length; kept.set('scheme', SCHEMES[scheme].name); dress(); }

function begin() {
  document.documentElement.classList.add('js');
  $('mode').value = ['dark', 'light'].includes(kept.get('mode')) ? kept.get('mode') : 'system';
  scheme = Math.max(0, SCHEMES.findIndex(s => s.name === kept.get('scheme')));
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
  all('.stage').forEach(s => { s.ondblclick = () => document.fullscreenElement ? document.exitFullscreen() : s.requestFullscreen && s.requestFullscreen(); });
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
