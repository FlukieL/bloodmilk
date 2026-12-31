'use strict';
// The control panel. It edits a copy of the app's settings (src/config.blood)
// and sends the whole document back after each change. Scene names and errors
// come from shared files, so everything is added as text, never as HTML.
const host = window.chrome && chrome.webview;
const send = (cmd, extra) => host && host.postMessage(JSON.stringify({ cmd, ...extra }));
const phone = !!window.bloodmilkHost; // Android, whose MainActivity.java adds this
const $ = id => document.getElementById(id);
let full = null, S = null, live = {}, tab = 'Scenes', update = { state: '' }, timer = 0;

function el(tag, props = {}, ...kids) {
  const n = document.createElement(tag);
  for (const [k, v] of Object.entries(props)) {
    if (k.startsWith('on')) n.addEventListener(k.slice(2), v);
    else if (k in n && k !== 'list') n[k] = v;
    else n.setAttribute(k, v);
  }
  n.append(...kids.flat(9).filter(k => k !== null && k !== undefined && k !== false));
  return n;
}
let touched = 0;
const changed = () => { touched = performance.now(); clearTimeout(timer); timer = setTimeout(() => send('settings', { settings: S }), 60); };
let serial = 0;
function field(label, input, note, out) {
  input.id = input.id || 'f' + ++serial;
  return el('div', { className: 'field' }, el('label', { htmlFor: input.id }, label), input, out || el('span'), note && el('small', {}, note));
}
function range(label, o, k, min, max, step = 0.01, note, show = v => step >= 1 ? v : (+v).toFixed(2)) {
  const out = el('output', {}, show(o[k])), fill = n => n.style.setProperty('--at', (n.value - min) / (max - min));
  const bar = el('input', { type: 'range', min, max, step, value: o[k], oninput: e => { o[k] = +e.target.value; out.textContent = show(o[k]); fill(e.target); changed(); } }); fill(bar); bar.sync = () => { bar.value = o[k]; out.textContent = show(o[k]); fill(bar); };
  return field(label, bar, note, out);
}
const percent = (label, o, k, min = 0, max = 1, note) => range(label, o, k, min, max, 0.01, note, v => Math.round(v * 100) + '%');
const check = (label, o, k, note, then) => field(label, el('input', { type: 'checkbox', checked: o[k], onchange: e => { o[k] = e.target.checked; changed(); then && then(); } }), note);
const text = (label, o, k, note, props = {}) => field(label, el('input', { type: 'text', value: o[k], spellcheck: false, onchange: e => { o[k] = e.target.value.trim(); changed(); props.then && props.then(); }, ...(props.placeholder ? { placeholder: props.placeholder } : {}) }), note);
const number = (label, o, k, min, max, note) => field(label, el('input', { type: 'number', min, max, value: o[k], onchange: e => { const v = Math.round(+e.target.value) || min; o[k] = Math.min(max, Math.max(min, v)); e.target.value = o[k]; changed(); } }), note);
const color = (label, o, k) => field(label, el('input', { type: 'color', value: o[k], oninput: e => { o[k] = e.target.value; changed(); } }));
function pick(label, o, k, options, note, then) {
  const s = el('select', { onchange: e => { const v = options[e.target.selectedIndex][0]; o[k] = v; changed(); then && then(v); } }, options.map(([v, t]) => el('option', { selected: v === o[k] }, t)));
  if (!options.some(([v]) => v === o[k])) s.selectedIndex = -1;
  return field(label, s, note);
}
const button = (label, onclick, props = {}) => el('button', { type: 'button', onclick, ...props }, label);
const ofKind = k => full.scenes.filter(s => s.kind === k);
const names = k => ofKind(k).map(s => [s.id, s.name]);
const again = () => { changed(); draw(); };

// Minutes and seconds, kept as seconds.
function duration(label, o, k, note) {
  const part = (get, put, max, name) => el('input', { type: 'number', min: 0, max, value: get(), ariaLabel: label + ', ' + name, onchange: e => { const v = Math.min(max, Math.max(0, Math.round(+e.target.value) || 0)); o[k] = Math.max(1, put(v)); min.value = Math.floor(o[k] / 60); sec.value = Math.round(o[k] % 60); changed(); } });
  const min = part(() => Math.floor(o[k] / 60), v => v * 60 + o[k] % 60, 1439, 'minutes'), sec = part(() => Math.round(o[k] % 60), v => Math.floor(o[k] / 60) * 60 + v, 59, 'seconds');
  return el('div', { className: 'field' }, el('label', {}, label), el('div', { className: 'time' }, min, 'min', sec, 's'), el('span'), note && el('small', {}, note));
}
function sceneParams(id) {
  const s = full.scenes.find(x => x.id === id);
  if (!s || !s.params.length) return el('p', {}, 'This one has no sliders.');
  let p = S.params.find(x => x.scene === id);
  const values = p ? p.values : s.params.map(x => x.value);
  s.params.forEach((x, i) => { if (values[i] === undefined) values[i] = x.value; });
  const store = () => { if (!S.params.includes(p)) { p = { scene: id, values }; S.params.push(p); } };
  return el('div', {}, s.params.map((x, i) => { const r = x.options.length ? pick(x.name, values, i, x.options.map((o, n) => [n, o])) : x.whole ? range(x.name, values, i, x.low, x.high, 1) : percent(x.name, values, i); r.addEventListener('change', store, true); r.addEventListener('input', store); return r; }),
    button('Reset sliders', () => { S.params = S.params.filter(x => x.scene !== id); again(); }, { className: 'quiet' }));
}
const broken = list => list.filter(s => s.error).map(s => el('details', { className: 'card' }, el('summary', {}, s.name, el('small', {}, 'has an error')), el('div', {}, el('pre', {}, s.error))));
// Puts every heading and what follows it in a box of its own.
function boxes(nodes) {
  const out = [];
  for (const n of nodes.flat(9).filter(Boolean)) {
    if (!out.length || n.tagName === 'H2') out.push(el('section', { className: 'box' }));
    out[out.length - 1].append(n);
  }
  return out;
}
const openCards = new Set();
function card(key, title, sub, ...kids) {
  return el('details', { className: 'card', open: openCards.has(key), ontoggle: e => e.target.open ? openCards.add(key) : openCards.delete(key) }, el('summary', {}, title, sub && el('small', {}, sub)), el('div', {}, kids));
}
function listTools(list, i) {
  return el('div', { className: 'row' }, button('Duplicate', () => { list.splice(i + 1, 0, structuredClone(list[i])); again(); }), button('Remove', () => { list.splice(i, 1); again(); }, { className: 'quiet' }));
}

// ---- Font list, each name drawn in its own font ----
let fontOpen = -1, fontFind = '';
const recentFonts = () => [...new Set(S.texts.map(t => t.font))].filter(f => full.fonts.includes(f));
function fontPicker(t, i) {
  const face = (node, f) => { node.style.fontFamily = `"${f.replace(/["\\\\]/g, '')}", "Segoe UI"`; return node; };
  const missing = !full.fonts.includes(t.font);
  const show = face(el('button', { type: 'button', className: 'font-now', 'aria-expanded': fontOpen === i, onclick: () => { fontOpen = fontOpen === i ? -1 : i; fontFind = ''; draw(); if (fontOpen === i) $('font-find').focus(); } }, t.font), t.font);
  const kids = [field('Font', show, missing ? 'This font is not installed, so another one is used.' : null)];
  if (fontOpen !== i) return kids;
  const choose = f => { t.font = f; fontOpen = -1; again(); };
  const row = f => face(el('button', { type: 'button', className: f === t.font ? 'on' : '', 'data-font': f, onclick: () => choose(f) }, f, el('small', {}, (t.text || 'Your text').split('\n')[0].slice(0, 40))), f);
  const list = el('div', { className: 'fonts', id: 'fonts' });
  const fill = () => {
    const want = fontFind.trim().toLowerCase(), found = full.fonts.filter(f => f.toLowerCase().includes(want)), used = want ? [] : recentFonts();
    list.replaceChildren(...(used.length ? [el('b', {}, 'In use'), ...used.map(row), el('b', {}, `All fonts (${full.fonts.length})`)] : []), ...found.map(row), ...(found.length ? [] : [el('p', {}, 'No installed font has that name.')]));
  };
  list.addEventListener('keydown', e => { // arrows move through the list
    const step = { ArrowDown: 1, ArrowUp: -1 }[e.key]; if (!step) return;
    e.preventDefault(); const all = [...list.querySelectorAll('button')], next = all[all.indexOf(document.activeElement) + step]; (next || $('font-find')).focus();
  });
  const find = el('input', { type: 'text', id: 'font-find', placeholder: 'Find a font', 'aria-label': 'Find a font', value: fontFind, spellcheck: false, oninput: e => { fontFind = e.target.value; fill(); },
    onkeydown: e => { const first = list.querySelector('[data-font]'); if (e.key === 'ArrowDown' && first) { e.preventDefault(); first.focus(); } if (e.key === 'Enter' && first) choose(first.dataset.font); if (e.key === 'Escape') { fontOpen = -1; draw(); } } });
  fill();
  return [...kids, el('div', { className: 'font-box' }, find, list, el('small', {}, 'Fonts you install show up here after "Look for new fonts".'), button('Look for new fonts', () => send('refresh'), { className: 'quiet' }))];
}

// ---- Colours of the playing playlist ----
const allThemes = () => [...S.themes, ...full.themes];
const playingList = () => S.playlists.find(x => x.name === S.playlist) || S.playlists[0];
function swatch(t) { const s = el('span', { className: 'swatch' }); s.style.background = `linear-gradient(90deg, ${t.colors.join(', ')})`; return s; }
function colorChoice(p) {
  const every = { v: p.color_seconds > 0 ? 'time' : 'scene' };
  return [el('h2', {}, `Colours in "${p.name}"`),
    pick('Colours', p, 'colors', [['keep', 'Stay the same'], ['list', 'Go through colour schemes in order'], ['random', 'Random colour schemes'], ['invent', 'New random colours every time']], p.colors === 'invent' ? 'Makes up five matching colours at each change.' : null, draw),
    p.colors !== 'keep' && [pick('Change', every, 'v', [['scene', 'With every scene'], ['time', 'On a timer']], null, v => { p.color_seconds = v === 'time' ? 20 : 0; again(); }), p.color_seconds > 0 && range('Every', p, 'color_seconds', 2, 300, 1, null, v => v + ' s')],
    (p.colors === 'list' || p.colors === 'random') && [el('p', {}, 'Tick the schemes to use. With none ticked, all of them are used.'),
      el('div', { className: 'checks', id: 'playlist-themes' }, allThemes().map(t => el('label', {}, el('input', { type: 'checkbox', checked: p.themes.includes(t.name), onchange: e => { p.themes = allThemes().map(x => x.name).filter(n => n === t.name ? e.target.checked : p.themes.includes(n)); changed(); } }), swatch(t), t.name)))]];
}

// ---- Scene list and playlist builder ----
let filter = '', picked = [], list = null, draft = null, drag = null, late = false;
function dropped() { drag = null; if (late) draw(); } // a redraw in the middle would end the drag
const sceneName = id => (full.scenes.find(s => s.id === id) || { name: id }).name;
function thumb(s) {
  const box = el('span', { className: 'thumb' });
  if (s && !s.user) box.append(el('img', { src: `thumbs/${s.id}.jpg`, alt: '', draggable: false, loading: 'lazy', onerror: e => e.target.remove() }));
  return box;
}
const title = t => t[0].toUpperCase() + t.slice(1);
const allTags = () => [...new Set(ofKind('scene').flatMap(s => s.tags))].sort();
const skips = id => S.skipped.includes(id);
const tagged = tags => ofKind('scene').filter(s => !s.error && !skips(s.id) && s.tags.some(t => tags.includes(t)));
const mixName = tags => tags.map(title).join(', ');
const flip = (tags, t) => allTags().filter(x => x === t ? !tags.includes(x) : tags.includes(x));
function chips(tags, choose, atLeast = 0) {
  return el('div', { className: 'tags', role: 'group', 'aria-label': 'Tags' }, allTags().map(t => { const on = tags.includes(t); return el('button', { type: 'button', 'data-tag': t, 'aria-pressed': on, disabled: on && tags.length <= atLeast, onclick: () => choose(flip(tags, t)) }, title(t), el('small', {}, ofKind('scene').filter(s => s.tags.includes(t)).length)); }));
}
// The tags above the scene list. They narrow the list and can become a playlist.
function refind() {
  const had = document.activeElement && document.activeElement.dataset.tag;
  $('tags').replaceChildren(chips(picked, now => { picked = now; refind(); }));
  const n = tagged(picked).length;
  $('mix').replaceChildren(...(picked.length ? [button(`Play these ${n}`, playMix, { className: 'main', id: 'play-mix', disabled: !n }), button('Clear tags', () => { picked = []; refind(); }, { className: 'quiet' }), el('span', {}, 'Scenes you add later with these tags join in.')] : []));
  $('skips').replaceChildren(...skipNote());
  list.replaceChildren(...rows());
  if (had) $('tags').querySelector(`[data-tag="${CSS.escape(had)}"]`).focus();
}
// Leaves a scene out of the playlists that fill themselves, or lets it back in.
function skip(id, out) { S.skipped = S.skipped.filter(x => x !== id); if (out) S.skipped.push(id); changed(); refind(); toast(out ? `${sceneName(id)} is left out of All scenes.` : `${sceneName(id)} is back in All scenes.`); }
function skipNote() {
  const n = ofKind('scene').filter(s => skips(s.id)).length;
  return n ? [el('span', {}, `${n} left out of All scenes and tag playlists.`), button('Bring all back', () => { S.skipped = []; changed(); refind(); }, { className: 'quiet' })] : [];
}
// A small menu at the mouse, or at the button when a key opened it.
function menu(e, items) {
  e.preventDefault(); closeMenu();
  const from = e.currentTarget.querySelector('button'), r = from.getBoundingClientRect(), key = !e.clientX && !e.clientY || e.button !== 2;
  const box = el('div', { id: 'menu', role: 'menu', onkeydown: k => {
    const all = [...box.children], step = { ArrowDown: 1, ArrowUp: -1 }[k.key];
    if (step) { k.preventDefault(); all[(all.indexOf(document.activeElement) + step + all.length) % all.length].focus(); }
    if (k.key === 'Escape' || k.key === 'Tab') { k.preventDefault(); closeMenu(); from.focus(); } } },
    items.map(([label, run]) => el('button', { type: 'button', role: 'menuitem', onclick: () => { closeMenu(); run(); } }, label)));
  document.body.append(box);
  box.style.left = Math.max(4, Math.min(key ? r.left + 20 : e.clientX, innerWidth - box.offsetWidth - 6)) + 'px'; box.style.top = Math.max(4, Math.min(key ? r.bottom - 6 : e.clientY, innerHeight - box.offsetHeight - 6)) + 'px';
  box.firstChild.focus({ focusVisible: key });
}
function closeMenu() { if ($('menu')) $('menu').remove(); }
addEventListener('pointerdown', e => { if ($('menu') && !$('menu').contains(e.target)) closeMenu(); }, true);
for (const k of ['blur', 'resize', 'wheel']) addEventListener(k, closeMenu);
function playMix() {
  const tags = [...picked], name = mixName(tags), old = S.playlists.find(p => p.name === name);
  if (old) Object.assign(old, { tags, scenes: [], without: [], pins: [] }); else S.playlists.push({ ...structuredClone(playingList()), name, tags, scenes: [], without: [], pins: [] });
  S.playlist = name; S.auto = true; draft = null; again(); toast(`Playing "${name}". It is saved under Playlists.`);
}
function rows() {
  const want = filter.trim().toLowerCase();
  const found = ofKind('scene').filter(s => (!picked.length || s.tags.some(t => picked.includes(t))) && (s.name + ' ' + s.tags.join(' ') + ' ' + s.author).toLowerCase().includes(want));
  return found.length ? found.map(s => el('div', { className: 'item' + (skips(s.id) ? ' skipped' : ''), oncontextmenu: e => menu(e, [['Play', () => send('play', { id: s.id })], ['Add to the playlist', () => place(s.id, Infinity)], skips(s.id) ? ['Put back in All scenes', () => skip(s.id, false)] : ['Leave out of All scenes', () => skip(s.id, true)]]), draggable: !phone, ondragstart: e => { drag = { id: s.id }; e.dataTransfer.effectAllowed = 'copy'; e.dataTransfer.setData('text/plain', s.id); }, ondragend: dropped },
    el('button', { type: 'button', 'data-scene': s.id, title: s.author ? 'Play. Made by ' + s.author : 'Play', className: 'play ' + (s.error ? 'bad ' : '') + (s.id === live.scene ? 'on' : ''), onclick: () => send('play', { id: s.id }) }, thumb(s), el('span', {}, s.name, el('span', { className: 'has' }, skips(s.id) && el('i', { className: 'out' }, 'Left out'), s.tags.map(t => el('i', { className: picked.includes(t) ? 'on' : '' }, title(t)))))),
    button('+', () => { place(s.id, Infinity); }, { title: 'Add to the playlist', className: 'quiet', 'aria-label': `Add ${s.name} to the playlist` }))) : [el('p', {}, 'No scene fits.')];
}
function newDraft(p) { draft = { name: p.scenes.length && !p.tags.length ? p.name : '', scenes: [...p.scenes], pins: Object.fromEntries(p.pins.map(x => [x.scene, x.theme])), dirty: false }; }
// Puts a scene at a position. One already in the list moves there.
function place(id, at) {
  const was = draft.scenes.indexOf(id);
  if (was >= 0) { draft.scenes.splice(was, 1); if (was < at) at--; }
  draft.scenes.splice(Math.min(at, draft.scenes.length), 0, id);
  draft.dirty = true; redraft();
}
function redraft() { if ($('builder')) $('builder').replaceChildren(...builder()); }
function saveDraft() {
  let name = draft.name.trim(), n = 1;
  if (!name) do name = 'Playlist ' + ++n; while (S.playlists.some(p => p.name === name));
  const old = S.playlists.find(p => p.name === name), now = S.playlists.find(p => p.name === S.playlist) || S.playlists[0];
  const pins = draft.scenes.filter(id => draft.pins[id]).map(id => ({ scene: id, theme: draft.pins[id] }));
  if (old) Object.assign(old, { scenes: [...draft.scenes], without: [], pins, tags: [] }); else S.playlists.push({ ...structuredClone(now), name, scenes: [...draft.scenes], without: [], pins, tags: [] });
  S.playlist = name; draft = null; again(); toast(`Saved and playing "${name}".`);
}
function builder() {
  const p = S.playlists.find(x => x.name === S.playlist) || S.playlists[0];
  if (!draft) newDraft(p);
  const zone = el('div', { className: 'zone', id: 'zone' });
  const at = e => { const i = [...zone.querySelectorAll('.item')].findIndex(n => { const r = n.getBoundingClientRect(); return e.clientY < r.top + r.height / 2; }); return i < 0 ? draft.scenes.length : i; };
  const mark = i => [...zone.querySelectorAll('.item')].forEach((n, k, all) => { n.classList.toggle('before', k === i); n.classList.toggle('after', i === all.length && k === i - 1); });
  zone.ondragover = e => { if (!drag) return; e.preventDefault(); e.dataTransfer.dropEffect = drag.from ? 'move' : 'copy'; zone.classList.add('over'); mark(at(e)); };
  zone.ondragleave = e => { if (!zone.contains(e.relatedTarget)) { zone.classList.remove('over'); mark(-1); } };
  zone.ondrop = e => { if (!drag) return; e.preventDefault(); const id = drag.id; place(id, at(e)); dropped(); };
  zone.append(...(draft.scenes.length ? draft.scenes.map((id, i) => el('div', { className: 'item', draggable: true, 'data-pick': id, ondragstart: e => { drag = { id, from: true }; e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', id); }, ondragend: dropped },
    el('span', { className: 'num' }, i + 1), thumb(full.scenes.find(s => s.id === id)), el('span', { className: 'grow' }, sceneName(id)),
    el('select', { className: 'pin', title: 'Colours for this scene', 'aria-label': 'Colours for ' + sceneName(id), onchange: e => { draft.pins[id] = e.target.selectedIndex ? allThemes()[e.target.selectedIndex - 1].name : ''; draft.dirty = true; redraft(); } }, el('option', { selected: !draft.pins[id] }, 'Any colours'), allThemes().map(t => el('option', { selected: draft.pins[id] === t.name }, t.name))),
    button('↑', () => place(id, i - 1), { disabled: !i, className: 'quiet', 'aria-label': 'Move up' }), button('↓', () => place(id, i + 2), { disabled: i === draft.scenes.length - 1, className: 'quiet', 'aria-label': 'Move down' }),
    button('×', () => { draft.scenes.splice(i, 1); draft.dirty = true; redraft(); }, { className: 'quiet', 'aria-label': 'Remove ' + sceneName(id) }))) : [el('p', {}, p.tags.length ? `Follows the tags ${mixName(p.tags)}: ${tagged(p.tags).length} scenes. Drag scenes here to make a new playlist by hand.` : (phone ? 'Press + beside a scene to add it here.' : 'Drag scenes here from the list, or press + beside one.'))]));
  return [el('h2', {}, 'Playlist'),
    field('Playing', el('select', { onchange: e => { S.playlist = S.playlists[e.target.selectedIndex].name; draft = null; again(); } }, S.playlists.map(x => el('option', { selected: x === p }, x.name)))),
    zone, el('div', { className: 'row save' }, el('input', { type: 'text', id: 'draft-name', placeholder: 'Playlist name', 'aria-label': 'Playlist name', value: draft.name, oninput: e => { draft.name = e.target.value; draft.dirty = true; $('draft-save').disabled = !draft.scenes.length; } }),
      button('Save playlist', saveDraft, { id: 'draft-save', className: 'main', disabled: !draft.dirty || !draft.scenes.length }), draft.dirty && button('Undo changes', () => { draft = null; redraft(); }, { className: 'quiet' }))];
}

// ---- Hotkeys. Names match key_name in native/src/host_win32.cpp ----
let capture = '';
const keyFor = a => { const b = S.keys.find(x => x.action === a.id); return b ? b.key : a.key; };
const shown = k => k.replace('Up', '↑').replace('Page↑', 'Page Up').replace('PageDown', 'Page Down').replace(/(^|\+)Down$/, '$1↓').replace('Left', '←').replace('Right', '→').replaceAll('+', ' + ');
function keyName(e) {
  const c = e.keyCode, named = { 8: 'Backspace', 9: 'Tab', 13: 'Enter', 19: 'Pause', 32: 'Space', 33: 'PageUp', 34: 'PageDown', 35: 'End', 36: 'Home', 37: 'Left', 38: 'Up', 39: 'Right', 40: 'Down', 45: 'Insert', 46: 'Delete' };
  let k = named[c] || (c >= 112 && c <= 135 ? 'F' + (c - 111) : c >= 96 && c <= 105 ? 'Num' + (c - 96) : (c >= 48 && c <= 57) || (c >= 65 && c <= 90) ? String.fromCharCode(c) : '');
  if (!k && c >= 186 && c <= 226) k = plain[e.code] || (e.shiftKey ? '' : e.key);
  return k && (e.ctrlKey ? 'Ctrl+' : '') + (e.shiftKey ? 'Shift+' : '') + (e.altKey ? 'Alt+' : '') + k;
}
const plain = {}; // each symbol key without Shift, filled in when the browser allows it
if (navigator.keyboard && navigator.keyboard.getLayoutMap) navigator.keyboard.getLayoutMap().then(m => m.forEach((v, k) => { plain[k] = v.toUpperCase(); })).catch(() => {});
function bind(action, key) {
  const set = (id, k) => { S.keys = S.keys.filter(b => b.action !== id); if (k !== full.actions.find(a => a.id === id).key) S.keys.push({ action: id, key: k }); };
  const other = key && full.actions.find(a => a.id !== action && keyFor(a) === key);
  if (other) { set(other.id, ''); toast(`${shown(key)} was "${other.name}", which now has no key.`); }
  set(action, key);
}
window.addEventListener('keydown', e => {
  if (capture) {
    e.preventDefault(); e.stopPropagation();
    if (e.key === 'Escape') { capture = ''; draw(); return; }
    const k = keyName(e);
    if (!k) return;
    if (k === 'Tab' || k === 'Alt+Enter' || k === 'Alt+F4') { toast(`${shown(k)} is always used for something else.`); return; }
    const a = capture; capture = ''; bind(a, k); again();
  } else if (/^F\d+$/.test(e.key) && !e.repeat) { e.preventDefault(); send('key', { id: keyName(e) }); } // F-keys work from here too
}, true);

// ---- Text, images and web pages: arranged by hand on a live picture ----
const KINDS = { layer: ['', 'Second layer'], page: ['browsers', 'Web page'], image: ['images', 'Image'], text: ['texts', 'Text'] }; // in the order they are drawn
let sel = null, stage = null, shapes = {}, past = [], asked = 0, dropAt = null, jump = false;
// There is one second layer, always there and switched on under Audio. Here it looks like the other things.
const second = Object.defineProperties({}, Object.fromEntries(['on', 'scene', 'x', 'y', 'size', 'turn'].map(k => { const at = () => k === 'on' ? S.audio.layer : S.layer; return [k, { enumerable: true, get: () => at()[k], set: v => { at()[k] = v; } }]; })));
const visual = () => full.scenes.find(s => s.id === S.layer.scene) || { name: 'Nothing', frame: [0, 0], params: [] };
const listOf = k => k === 'layer' ? [second] : S[KINDS[k][0]], itemOf = s => s && listOf(s.kind)[s.i], same = (a, b) => !!a && !!b && a.kind === b.kind && a.i === b.i;
const things = () => Object.keys(KINDS).flatMap(kind => listOf(kind).map((o, i) => ({ kind, i })));
const nameOf = s => { const o = itemOf(s); return s.kind === 'layer' ? visual().name : s.kind === 'page' ? o.name || 'Web page' : (s.kind === 'image' ? o.file : o.image || o.text).split(s.kind === 'image' || o.image ? /[\\/]/ : '\n').filter(Boolean)[s.kind === 'image' || o.image ? 'pop' : 'shift']() || 'Empty'; };
const wideness = () => live.width ? live.width / live.height : 16 / 9;
const snapshot = () => JSON.stringify([S.texts, S.images, S.browsers, S.layer, S.audio.layer.on]);
function remember() { const now = snapshot(); if (past[past.length - 1] !== now) past.push(now); if (past.length > 60) past.shift(); }
function undo() {
  const now = snapshot(); while (past.length && past[past.length - 1] === now) past.pop();
  if (!past.length) { toast('Nothing to undo.'); return; }
  [S.texts, S.images, S.browsers, S.layer, S.audio.layer.on] = JSON.parse(past.pop()); if (!itemOf(sel)) sel = null; again();
}
function choose(s, then) { sel = s; fontOpen = -1; draw(); then && then(); }
function add(kind, o) { remember(); listOf(kind).push(o); sel = { kind, i: listOf(kind).length - 1 }; again(); }
function remove(s) { remember(); if (s.kind === 'layer') { second.on = false; sel = null; again(); return; } listOf(s.kind).splice(s.i, 1); sel = null; again(); toast('Removed. Ctrl+Z or Undo brings it back.'); }
function twin(s) { if (s.kind === 'layer') return; remember(); const l = listOf(s.kind), o = structuredClone(l[s.i]); o.x = Math.min(1, o.x + .03); o.y = Math.min(1, o.y + .03); l.splice(s.i + 1, 0, o); sel = { kind: s.kind, i: s.i + 1 }; again(); }
function shift(s, by) { const l = listOf(s.kind), to = s.i + by; if (to < 0 || to >= l.length) return; remember(); [l[s.i], l[to]] = [l[to], l[s.i]]; sel = { kind: s.kind, i: to }; again(); }
function sendFiles(files, replace = -1) {
  if (!files.length) return;
  if (!host || !host.postMessageWithAdditionalObjects) { toast('Drop the picture onto the picture window instead.'); return; }
  jump = replace < 0; send('replace', { index: replace }); host.postMessageWithAdditionalObjects('files', files);
}
function importSettings() {
  if (!host || !host.postMessageWithAdditionalObjects) { toast('Drop the file onto the picture window instead.'); return; }
  const n = el('input', { type: 'file', accept: '.json', id: 'import-file', onchange: () => n.files.length && host.postMessageWithAdditionalObjects('files', n.files) }); n.click();
}
function askFile(replace = -1) { const n = el('input', { type: 'file', accept: '.png,.jpg,.jpeg,.webp,.bmp,.gif,.tif,.tiff', multiple: replace < 0, onchange: () => sendFiles(n.files, replace) }); n.click(); }

// Width and height in shares of the picture's height. `free` can be turned and sized from a corner.
function boxOf(s) {
  const o = itemOf(s), A = wideness();
  if (s.kind === 'layer') { const [w, h] = visual().frame; return { w: o.size * (w ? w / 2 : A), h: o.size * (h ? h / 2 : 1), free: true }; }
  if (s.kind === 'page') { const w = o.scale * A; return { w: w * (1 - o.crop[0] - o.crop[2]), h: w * o.height / o.width * (1 - o.crop[1] - o.crop[3]), free: true }; }
  if (s.kind === 'image') { const p = (live.pictures || [])[s.i], r = p && p.h ? p.w / p.h : 1; const h = o.size * (1 - o.crop[1] - o.crop[3]); return bent(o, o.size * r * (1 - o.crop[0] - o.crop[2]), h, A); }
  const m = shapes[s.i] || { w: Math.max(...o.text.split('\n').map(l => l.length)) * .55, h: 1.3 * o.text.split('\n').length };
  return bent(o, m.w * o.size, m.h * o.size, A);
}
// The same for what can follow a shape or run as a marquee: w and h are its size when it does neither.
function bent(o, w, h, A) {
  if (o.follow === 'circle') return { w: o.radius, h: o.radius, round: true };
  if (o.follow) return { pin: true, w: .05, h: .05 };
  return o.scroll === 'up' || o.scroll === 'down' ? { w, h: 1, band: 'x' } : o.scroll ? { w: A, h, band: 'y' } : { w, h, free: true };
}
// Learns how large each text really is. Not while it changes, as the sizes that arrive are then old.
function learn() {
  if (drag || performance.now() - touched < 400) return;
  shapes = S.texts.map((t, i) => { const m = (live.words || [])[i]; if (!m || !m.h) return shapes[i]; const pad = t.image ? 0 : .7; return t.image ? { w: m.w / m.h, h: 1 } : { w: Math.max(m.w / t.size - pad, .1), h: Math.max(m.h / t.size - pad, .1) }; });
}
const turned = (x, y, deg) => { const a = deg * Math.PI / 180, c = Math.cos(a), n = Math.sin(a); return [x * c - y * n, x * n + y * c]; };
const extent = (b, deg) => { const a = turned(b.w, b.h, deg || 0), c = turned(b.w, -b.h, deg || 0); return [Math.max(Math.abs(a[0]), Math.abs(c[0])), Math.max(Math.abs(a[1]), Math.abs(c[1]))]; };

function makeStage() {
  const n = el('div', { id: 'stage', tabIndex: 0, role: 'application', ariaLabel: 'Arrange what is on screen. Arrow keys move the chosen item.' }, el('img', { alt: '', draggable: false }), el('div', { className: 'things' }), el('div', { className: 'grips' }));
  n.addEventListener('pointerdown', e => {
    if (e.button === 2) { trimming(e); return; }
    if (e.button || !e.isPrimary) return;
    const grip = e.target.closest('[data-grip]'), thing = e.target.closest('[data-kind]'), s = grip ? sel : thing && { kind: thing.dataset.kind, i: +thing.dataset.i };
    n.focus({ preventScroll: true }); e.preventDefault();
    if (!s) { if (sel) choose(null); return; }
    if (!same(s, sel)) choose(s);
    gesture(e, s, grip ? grip.dataset.grip : 'move');
  });
  n.addEventListener('contextmenu', e => e.preventDefault());
  n.addEventListener('dblclick', e => { if (sel && sel.kind === 'text' && $('words')) { $('words').focus(); $('words').select(); } });
  n.addEventListener('keydown', e => {
    if (!sel) return;
    const o = itemOf(sel), by = e.shiftKey ? .05 : .005, step = { ArrowLeft: [-by, 0], ArrowRight: [by, 0], ArrowUp: [0, -by], ArrowDown: [0, by] }[e.key];
    if (step) { if (!e.repeat) remember(); o.x = tidyShare(o.x + step[0]); o.y = tidyShare(o.y + step[1]); changed(); layOut(); refresh(); }
    else if (e.key === 'Delete') remove(sel); else if (e.key === 'Escape') choose(null); else if (e.key.toLowerCase() === 'd' && e.ctrlKey) twin(sel); else return;
    e.preventDefault();
  });
  new ResizeObserver(() => layOut()).observe(n);
  return n;
}
const tidyShare = v => Math.min(1.5, Math.max(-.5, Math.round(v * 1000) / 1000));
function gesture(e, s, grip) {
  const o = itemOf(s), r = stage.getBoundingClientRect(), H = r.height, b = boxOf(s), W = r.width;
  const from = { x: o.x, y: o.y, turn: o.turn || 0 }, key = s.kind === 'page' ? 'scale' : b.round ? 'radius' : 'size', size = o[key], limits = b.round ? [.1, 2] : s.kind === 'text' ? [.01, 1] : s.kind === 'layer' ? [.05, 4] : [.01, 4];
  const cx = from.x * W, cy = from.y * H, px = e.clientX - r.left, py = e.clientY - r.top;
  let moved = false;
  remember(); drag = { stage: true };
  const move = m => {
    const x = m.clientX - r.left, y = m.clientY - r.top;
    if (!moved && Math.hypot(x - px, y - py) < 3) return;
    moved = true; let lines = [];
    const now = itemOf(s); if (!now) return;
    if (grip === 'move') {
      let nx = cx + x - px, ny = cy + y - py; const [ew, eh] = extent(b, from.turn).map(v => v * H / 2), near = 7;
      if (m.shiftKey) Math.abs(x - px) > Math.abs(y - py) ? ny = cy : nx = cx;
      if (!m.altKey) {
        const others = things().filter(t => !same(t, s) && itemOf(t).on).map(itemOf);
        const snap = (v, half, full, own) => { let best = null; for (const [at, line] of [[full / 2, full / 2], ...(b.pin || b.band ? [] : [[half, 0], [full - half, full]]), ...others.map(t => [t[own] * full, t[own] * full])]) if (Math.abs(v - at) < near && (!best || Math.abs(v - at) < Math.abs(v - best[0]))) best = [at, line]; return best; };
        const sx = snap(nx, ew, W, 'x'), sy = snap(ny, eh, H, 'y');
        if (sx) { nx = sx[0]; lines.push(['x', sx[1]]); } if (sy) { ny = sy[0]; lines.push(['y', sy[1]]); }
      }
      if (b.band !== 'y') now.x = tidyShare(nx / W); if (b.band !== 'x') now.y = tidyShare(ny / H);
    } else if (grip === 'turn') {
      let a = Math.round(Math.atan2(y - cy, x - cx) * 180 / Math.PI + 90); if (a > 180) a -= 360;
      const to = Math.round(a / 15) * 15; now.turn = m.shiftKey || !m.altKey && Math.abs(a - to) < 3 ? to : a;
    } else { // a corner: the opposite one stays, or the middle does with Alt
      const [hx, hy] = grip.split(',').map(Number), d = [hx * b.w * H, hy * b.h * H], middle = m.altKey || !b.free, [ax, ay] = middle ? [cx, cy] : (v => [cx + v[0], cy + v[1]])(turned(-d[0] / 2, -d[1] / 2, from.turn));
      const v = turned(x - ax, y - ay, -from.turn), along = b.band === 'y' ? v[1] * 2 / d[1] : b.band === 'x' ? v[0] * 2 / d[0] : (v[0] * d[0] + v[1] * d[1]) / (d[0] ** 2 + d[1] ** 2) * (middle ? 2 : 1);
      const k = Math.min(limits[1], Math.max(limits[0], size * along)) / size; now[key] = Math.round(size * k * 1000) / 1000;
      if (!middle) { const c = turned(d[0] * k / 2, d[1] * k / 2, from.turn); now.x = tidyShare((ax + c[0]) / W); now.y = tidyShare((ay + c[1]) / H); }
    }
    changed(); layOut(lines); refresh();
  };
  const end = () => { removeEventListener('pointermove', move); removeEventListener('pointerup', end); removeEventListener('pointercancel', end); if (moved) late = true; dropped(); layOut(); };
  addEventListener('pointermove', move); addEventListener('pointerup', end); addEventListener('pointercancel', end);
}
// Holding the right button crops. From near an edge it pulls that edge, also back out again, and from the
// middle it draws the part to keep. What is kept stays where it is on the picture.
function trimming(e) {
  e.preventDefault(); if (drag) return; stage.focus({ preventScroll: true });
  const r = stage.getBoundingClientRect(), H = r.height, W = r.width, at = m => [m.clientX - r.left, m.clientY - r.top];
  // The whole picture without its crop: size and middle on the stage, and a point's place in it from 0 to 1.
  const whole = s => { const o = itemOf(s), b = boxOf(s), c = o.crop; if (!b.free) return null; const w = b.w * H / (1 - c[0] - c[2]), h = b.h * H / (1 - c[1] - c[3]), v = turned((c[2] - c[0]) / 2 * w, (c[3] - c[1]) / 2 * h, o.turn); return { w, h, x: o.x * W + v[0], y: o.y * H + v[1], turn: o.turn }; };
  const inside = (f, p) => { const v = turned(p[0] - f.x, p[1] - f.y, -f.turn); return [v[0] / f.w + .5, v[1] / f.h + .5]; };
  const canCrop = s => s && itemOf(s) && itemOf(s).crop, thing = e.target.closest('[data-kind]'), hit = thing && { kind: thing.dataset.kind, i: +thing.dataset.i };
  const near = s => { const f = canCrop(s) && whole(s); if (!f) return false; const u = inside(f, at(e)); return u[0] > -14 / f.w && u[0] < 1 + 14 / f.w && u[1] > -14 / f.h && u[1] < 1 + 14 / f.h; };
  const s = near(sel) ? sel : hit; if (!s) return;
  if (!canCrop(s)) { toast('Images and web pages can be cropped.'); return; }
  const f = whole(s); if (!f) { toast('It cannot be cropped here while it moves or follows a shape. Use the Crop sliders.'); return; }
  if (!same(s, sel)) choose(s);
  const was = [...itemOf(s).crop], from = inside(f, at(e)), px = at(e), sides = [f.w, f.h, f.w, f.h];
  // The nearest edges within reach. A small picture keeps room in its middle.
  const off = [from[0] - was[0], from[1] - was[1], 1 - was[2] - from[0], 1 - was[3] - from[1]].map((v, k) => v * sides[k]), reach = k => Math.min(16, (1 - was[k % 2] - was[k % 2 + 2]) * sides[k] / 4), pulled = [0, 1, 2, 3].filter(k => off[k] < reach(k));
  const ghost = el('div', { className: 'whole' }), keep = el('div', { className: 'keep' }), lay = (n, u) => { const w = (u[2] - u[0]) * f.w, h = (u[3] - u[1]) * f.h, v = turned(((u[0] + u[2]) / 2 - .5) * f.w, ((u[1] + u[3]) / 2 - .5) * f.h, f.turn); n.style.width = w + 'px'; n.style.height = h + 'px'; n.style.transform = `translate(${f.x + v[0] - w / 2}px, ${f.y + v[1] - h / 2}px) rotate(${f.turn}deg)`; };
  lay(ghost, [0, 0, 1, 1]); remember(); drag = { stage: true, extra: [ghost] }; layOut();
  const cut = c => { const o = itemOf(s); if (!o) return; const v = turned((c[0] - c[2]) / 2 * f.w, (c[1] - c[3]) / 2 * f.h, f.turn); c.forEach((x, k) => { o.crop[k] = Math.round(x * 1000) / 1000; }); o.x = tidyShare((f.x + v[0]) / W); o.y = tidyShare((f.y + v[1]) / H); changed(); layOut(); refresh(); };
  let part = null, moved = false;
  const move = m => {
    const p = at(m), u = inside(f, p); if (!moved && Math.hypot(p[0] - px[0], p[1] - px[1]) < 3) return; moved = true;
    if (pulled.length) { const c = [...was]; for (const k of pulled) { const v = was[k] + (k < 2 ? 1 : -1) * (u[k % 2] - from[k % 2]); c[k] = v < 6 / sides[k] ? 0 : Math.min(v, .95 - was[(k + 2) % 4]); } cut(c); return; }
    const inn = v => Math.min(1, Math.max(0, v)), a = from.map(inn), b = u.map(inn); part = [Math.min(a[0], b[0]), Math.min(a[1], b[1]), Math.max(a[0], b[0]), Math.max(a[1], b[1])];
    lay(keep, part); drag.extra = [ghost, keep]; layOut();
  };
  const stop = keepIt => { for (const [k, fn] of ends) removeEventListener(k, fn, true); drag.extra = []; if (keepIt && part && (part[2] - part[0]) * f.w > 8 && (part[3] - part[1]) * f.h > 8) { const w = Math.max(part[2] - part[0], .05), h = Math.max(part[3] - part[1], .05), x = Math.min(part[0], 1 - w), y = Math.min(part[1], 1 - h); cut([x, y, 1 - x - w, 1 - y - h]); } if (moved) late = true; dropped(); draw(); };
  const ends = [['pointermove', move], ['pointerup', m => m.button === 2 && stop(true)], ['pointercancel', () => stop(false)], ['keydown', k => { if (k.key === 'Escape') { k.stopPropagation(); if (pulled.length) cut(was); stop(false); } }]];
  for (const [k, fn] of ends) addEventListener(k, fn, true);
}
// Puts the frames where the things are.
function layOut(lines = []) {
  if (!stage || !stage.isConnected || !S) return;
  stage.style.setProperty('--wide', wideness());
  const H = stage.clientHeight, W = stage.clientWidth, put = (n, b, o) => { const w = Math.max(b.w * H, 16), h = Math.max(b.h * H, 16); n.style.width = w + 'px'; n.style.height = h + 'px'; n.style.transform = `translate(${(b.band === 'y' ? .5 : o.x) * W - w / 2}px, ${(b.band === 'x' ? .5 : o.y) * H - h / 2}px) rotate(${b.free ? o.turn || 0 : 0}deg)`; };
  const shown = things().filter(s => itemOf(s).on || same(s, sel)).map(s => ({ s, b: boxOf(s) })).sort((a, b) => b.b.w * b.b.h - a.b.w * a.b.h); // small ones on top, so they can be reached
  stage.children[1].replaceChildren(...shown.map(({ s, b }) => { const o = itemOf(s), n = el('div', { className: 'thing' + (same(s, sel) ? ' on' : '') + (o.on ? '' : ' off') + (b.round ? ' round' : '') + (b.pin ? ' pin-point' : ''), title: nameOf(s), 'data-kind': s.kind, 'data-i': s.i }); put(n, b, o); return n; }),
    ...lines.map(([way, at]) => { const n = el('i', { className: 'guide ' + way }); n.style[way === 'x' ? 'left' : 'top'] = at + 'px'; return n; }), ...(drag && drag.extra || []));
  const grips = stage.children[2]; grips.replaceChildren(); if (!itemOf(sel)) return;
  const b = boxOf(sel), n = el('div', { className: 'frame' + (b.round ? ' round' : '') }, !b.pin && [[-1, -1], [1, -1], [1, 1], [-1, 1]].map(c => el('span', { 'data-grip': c.join(), className: 'corner ' + (c[0] * c[1] > 0 ? 'down' : 'up') })), b.free && el('span', { 'data-grip': 'turn', className: 'turn', title: 'Turn' }));
  put(n, b, itemOf(sel)); if (b.free && itemOf(sel).y * H - extent(b, itemOf(sel).turn)[1] * H / 2 < 34) n.classList.add('low'); grips.append(n);
}
// Sliders beside the picture follow what the mouse does on it.
const refresh = () => document.querySelectorAll('#chosen input[type=range]').forEach(n => n.sync());
// Asks for the next small picture. A window that is hidden or on another page asks for none.
function look() {
  if (tab !== 'Overlays' || document.hidden || !stage || !stage.isConnected || performance.now() - asked < 1000) return;
  asked = performance.now(); send('preview', { index: Math.round(stage.clientWidth * devicePixelRatio) });
}
addEventListener('dragover', e => { if ([...e.dataTransfer.types].includes('Files')) { e.preventDefault(); e.dataTransfer.dropEffect = 'copy'; } });
addEventListener('drop', e => {
  if (!e.dataTransfer.files.length) return; e.preventDefault();
  const r = stage && stage.isConnected && stage.contains(e.target) && stage.getBoundingClientRect(); dropAt = r ? [(e.clientX - r.left) / r.width, (e.clientY - r.top) / r.height] : null;
  sendFiles(e.dataTransfer.files);
});
addEventListener('keydown', e => { if (tab === 'Overlays' && e.ctrlKey && e.key.toLowerCase() === 'z' && !/^(text|number)/.test(e.target.type || '')) { e.preventDefault(); undo(); } });

function dropper(o) {
  if (!window.EyeDropper) return null;
  return button('Pick it from the preview', async () => { // the background has to be there to be picked
    remember(); const was = o.key; o.key = 'none'; send('settings', { settings: S }); await new Promise(r => setTimeout(r, 500));
    try { o.key_color = (await new EyeDropper().open()).sRGBHex; } catch { /* Escape */ } o.key = was; again();
  }, { className: 'quiet' });
}
const seeThrough = o => [percent('Opacity', o, 'opacity'), pick('Remove background', o, 'key', [['none', 'Off, use its own transparency'], ['color', 'A colour'], ['dark', 'Dark areas'], ['light', 'Light areas']], null, draw),
  o.key === 'color' && [color('Background colour', o, 'key_color'), el('div', { className: 'row' }, dropper(o)), percent('Spill cleanup', o, 'spill', 0, .5)], o.key !== 'none' && [percent('Amount', o, 'similarity', 0, 1), percent('Edge softness', o, 'softness', 0, .5)]];
const cropping = (key, o) => { // a twentieth always stays
  const c = Object.defineProperties({}, Object.fromEntries([0, 1, 2, 3].map(k => [k, { get: () => o.crop[k], set: v => { o.crop[k] = Math.max(0, Math.min(v, .95 - o.crop[(k + 2) % 4])); } }])));
  return card(key + 'crop', 'Crop', o.crop.some(v => v) ? 'on' : '', el('p', { className: 'tip' }, phone ? 'How much to cut off each side.' : 'Or hold the right mouse button on it: drag an edge, or draw round the part to keep.'), ['left', 'top', 'right', 'bottom'].map((n, k) => percent('Crop ' + n, c, k, 0, .95)),
    o.crop.some(v => v) && button('Show all of it again', () => { remember(); o.crop = [0, 0, 0, 0]; again(); }, { className: 'quiet' }));
};
const comeAndGo = (key, t) => card(key + 'time', 'Come and go', t.timed ? 'on' : '', check('Come and go', t, 'timed', 'Fades in for a while, then leaves until next time.', draw), t.timed && [duration('Appears every', t, 'every', 'Counts from now. Changing a time starts it again.'), duration('Stays for', t, 'stay'), range('Fade', t, 'fade', 0, 10, 0.5, null, v => (+v).toFixed(1) + ' s')]);
// Nine places, a little in from the edges.
function places(s) {
  const o = itemOf(s), go = (x, y) => { remember(); const A = wideness(), [w, h] = extent(boxOf(s), o.turn), at = (n, size, full) => n === 1 ? .5 : (n ? full - size / 2 - .04 : size / 2 + .04) / full; o.x = tidyShare(at(x, w, A)); o.y = tidyShare(at(y, h, 1)); again(); };
  return el('div', { className: 'field' }, el('label', {}, 'Put it'), el('div', { className: 'nine' }, ['top', 'middle', 'bottom'].flatMap((v, y) => ['left', 'centre', 'right'].map((h, x) => el('button', { type: 'button', title: `${v} ${h}`, ariaLabel: `${v} ${h}`, onclick: () => go(x, y) })))));
}
const degrees = o => range('Turn', o, 'turn', -180, 180, 1, null, v => Math.round(v) + '°');
const SHAPES = [['', 'Straight'], ['scene', 'Follow the scene'], ['circle', 'Around a circle'], ['wave', 'On a moving wave']];
const shaping = (key, t, thing) => card(key + 'shape', 'Shape and marquee', [t.follow && SHAPES.find(x => x[0] === t.follow)[1].toLowerCase(), t.scroll && 'marquee'].filter(Boolean).join(', '),
  pick('Shape', t, 'follow', SHAPES, t.follow === 'scene' ? 'Bends around the shapes in each scene, such as the edge of a ring. Scenes without one use a gentle wave.' : null, () => { if (t.follow && t.scroll && t.scroll !== 'right') t.scroll = 'left'; draw(); }),
  pick('Marquee', t, 'scroll', [['', 'Off'], ['left', 'Scroll left'], ['right', 'Scroll right'], ...(t.follow ? [] : [['up', 'Scroll up'], ['down', 'Scroll down'], ['bounce', 'Side to side']])], t.follow ? `Loops along the shape at full size, however long the ${thing} is.` : null, draw),
  t.scroll && [percent('Speed', t, 'scroll_speed', 0.01, 1), t.scroll !== 'bounce' && check('Repeat without a break', t, 'repeat', `Off waits until the ${thing} has left before it comes round again.`, draw), t.scroll !== 'bounce' && t.repeat && percent('Space between', t, 'scroll_gap', 0, 1)],
  t.follow === 'circle' && percent('Circle size', t, 'radius', 0.1, 1.5), t.follow && [range('Distance from the line', t, 'offset', -2, 2, 0.05), !t.scroll && [percent('Travel', t, 'travel', -1, 1, `Moves the ${thing} along the line. Below zero goes the other way.`), check('Repeat along the line', t, 'repeat')]]);
const placing = (key, s) => { const t = itemOf(s), still = !t.follow && !t.scroll; return card(key + 'place', 'Exact place', '', still && places(s), percent(t.follow === 'scene' || t.follow === 'wave' ? 'Place along the line' : 'Across', t, 'x'), percent(t.follow === 'scene' ? 'Down, when on a wave' : 'Down', t, 'y'), still && degrees(t)); };
const textFields = (t, i, key) => [
  !t.image ? [field('Text', Object.assign(el('textarea', { rows: 2, value: t.text, oninput: e => { t.text = e.target.value; changed(); } }))), fontPicker(t, i)] : text('Picture file', t, 'image'),
  percent('Size', t, 'size', 0.02, 1), !t.image && [check('Use the colour scheme', t, 'scheme', null, draw), !t.scheme && color('Colour', t, 'color')], percent('Opacity', t, 'opacity'),
  !t.image && card(key + 'letters', 'Letters', '', pick('Weight', t, 'weight', [[100, 'Thin'], [200, 'Extra light'], [300, 'Light'], [400, 'Regular'], [500, 'Medium'], [600, 'Semibold'], [700, 'Bold'], [800, 'Extra bold'], [900, 'Black']], 'A font without this weight uses its nearest one.'), check('Italic', t, 'italic'), percent('Letter spacing', t, 'spacing', -0.1, 1)),
  card(key + 'edge', 'Outline and glow', '', range('Outline', t, 'outline', 0, 12, 0.5), color('Outline colour', t, 'outline_color'), percent('Glow', t, 'glow', 0, 2), color('Glow colour', t, 'glow_color')),
  shaping(key, t, 'text'),
  card(key + 'music', 'Movement', '', percent('Pulse on beats', t, 'pulse'), percent('Wobble', t, 'wobble'), percent('Shimmer', t, 'shimmer'), check('Melt into the scene', t, 'feed', 'The scene drags the text along. Works in scenes with trails.')),
  placing(key, { kind: 'text', i }),
  comeAndGo(key, t)];
const imageFields = (m, i, key) => [
  (live.pictures || [])[i] && live.pictures[i].failed && m.on && el('p', { className: 'warn' }, 'This picture could not be opened. It may have been moved or renamed. Choose it again.'),
  el('div', { className: 'row' }, button('Choose another picture', () => askFile(i))), text('File', m, 'file'), percent('Size', m, 'size', .01, 2), seeThrough(m), cropping(key, m), shaping(key, m, 'image'),
  card(key + 'music', 'Music and colours', '', percent('Pulse on beats', m, 'pulse'), percent('Blend into scheme', m, 'tint')),
  placing(key, { kind: 'image', i }), comeAndGo(key, m)];
const pageFields = (b, i, key) => [
  text('Name', b, 'name', null, { then: draw }), text('Address', b, 'url', 'Starts with https://, http:// or file:///', { placeholder: 'https://' }), percent('Width on screen', b, 'scale', 0.05, 2), seeThrough(b), cropping(key, b),
  card(key + 'page', 'The page itself', `${b.width} × ${b.height}`, number('Page width', b, 'width', 16, 4096), number('Page height', b, 'height', 16, 4096), range('Frames per second', b, 'fps', 1, 60, 1), check('Mute the page', b, 'muted')),
  card(key + 'music', 'Music and colours', '', percent('Pulse on beats', b, 'pulse'), percent('Blend into scheme', b, 'tint')),
  card(key + 'place', 'Exact place', '', places({ kind: 'page', i }), percent('Across', b, 'x'), percent('Down', b, 'y'), degrees(b))];
// The second layer's visuals, each with a small picture.
const visuals = () => el('div', { className: 'visuals', role: 'group', ariaLabel: 'Visual' }, ofKind('layer').map(s => el('button', { type: 'button', 'aria-pressed': s.id === S.layer.scene, title: s.name, onclick: () => { S.layer.scene = s.id; S.layer.additive = !s.solid; again(); } },
  el('span', { className: 'thumb' }, !s.user && el('img', { src: `thumbs/${s.id}.jpg`, alt: '', draggable: false, onerror: e => e.target.remove() })), el('span', {}, s.name))));
const loudOnly = () => S.layer.when_loud && el('p', { className: 'tip' }, 'It only shows while its sound is loud. That is set under Audio.');
const layerFields = (o, i, key) => [
  !o.on && el('div', { className: 'row' }, button('Show it', () => { remember(); o.on = true; again(); }, { className: 'main' })), loudOnly(), visuals(), broken(ofKind('layer')),
  percent('Size', S.layer, 'size', .05, 3), percent('Opacity', S.layer, 'opacity'), check('Add light', S.layer, 'additive', 'Brightens the scene instead of covering it.'), percent('Pulse on beats', S.layer, 'pulse'),
  card(key + 'sliders', 'Sliders', visual().name, sceneParams(S.layer.scene)),
  card(key + 'place', 'Exact place', '', places({ kind: 'layer', i }), percent('Across', S.layer, 'x'), percent('Down', S.layer, 'y'), degrees(S.layer)),
  el('div', { className: 'row' }, button('Back to the middle', () => { remember(); Object.assign(S.layer, { x: .5, y: .5, size: 1, turn: 0 }); again(); }, { className: 'quiet' }), button('Choose its sound', () => { tab = 'Audio'; draw(); }, { className: 'quiet' }))];
const LINES = { layer: 'M10 3 17 7 10 11 3 7ZM3 10.5 10 14.5 17 10.5M3 14 10 18 17 14', text: 'M4 6V4H16V6M10 4V16M7.5 16H12.5', image: 'M3 4H17V16H3ZM3 13 7.5 8.5 11 12 13 10 17 14M13.5 7H13.6', page: 'M2.5 4H17.5V16H2.5ZM2.5 7.5H17.5M5 5.7H5.1', eye: 'M2 10C5 5 15 5 18 10C15 15 5 15 2 10ZM10 8A2 2 0 1 0 10.01 8', shut: 'M2 10C5 15 15 15 18 10M5 13 3.5 15M10 14V16.5M15 13 16.5 15', up: 'M5 12 10 7 15 12', down: 'M5 8 10 13 15 8', copy: 'M7 7H16V16H7ZM4 13V4H13', bin: 'M4 6H16M8 6V4H12V6M6 6 7 16H13L14 6' };
function rowFor(s) {
  const o = itemOf(s), small = (d, name, onclick, off) => el('button', { type: 'button', className: 'tool', title: name, ariaLabel: `${name}: ${nameOf(s)}`, disabled: !!off, onclick }, icon(LINES[d]));
  const bad = s.kind === 'image' && o.on && (live.pictures || [])[s.i]?.failed;
  return el('div', { className: 'layer' + (same(s, sel) ? ' on' : '') + (o.on ? '' : ' off') }, el('button', { type: 'button', className: 'name', 'aria-pressed': same(s, sel), onclick: () => choose(s) }, icon(LINES[s.kind]), el('span', {}, nameOf(s)), el('small', {}, bad ? 'not found' : !o.on ? 'hidden' : s.kind === 'layer' ? 'second layer' : o.timed ? 'comes and goes' : '')),
    small(o.on ? 'eye' : 'shut', o.on ? 'Hide' : 'Show', () => { remember(); o.on = !o.on; again(); }), s.kind !== 'layer' && [small('up', 'Bring forward', () => shift(s, 1), s.i === listOf(s.kind).length - 1), small('down', 'Send back', () => shift(s, -1), !s.i), small('copy', 'Duplicate', () => twin(s), s.kind === 'page' && S.browsers.length >= 8), small('bin', 'Remove', () => remove(s))]);
}
const freshText = () => ({ on: true, text: 'Your text', image: '', font: 'Segoe UI', size: .1, weight: 700, italic: false, color: '#ffffff', scheme: false, opacity: 1, x: .5, y: .5, outline: 0, outline_color: '#000000', glow: .5, glow_color: '#c4122f', pulse: .15, wobble: 0, shimmer: 0, feed: false, follow: '', radius: .6, offset: .6, travel: 0, repeat: false, scroll: '', scroll_speed: .15, scroll_gap: .1, spacing: 0, turn: 0, timed: false, every: 300, stay: 60, fade: 2 });
const freshPage = () => ({ on: true, name: 'Web page', url: '', width: 1280, height: 720, fps: 30, muted: true, x: .5, y: .5, scale: .5, opacity: 1, key: 'none', key_color: '#00ff00', similarity: .12, softness: .08, spill: .1, crop: [0, 0, 0, 0], tint: 0, pulse: 0, turn: 0 });
function overlays() {
  if (!itemOf(sel)) sel = null;
  stage = stage || makeStage(); const all = things().reverse(), o = itemOf(sel), away = [live.texts_hidden && 'text and images', live.pages_hidden && 'web pages'].filter(Boolean);
  const kids = o ? { layer: layerFields, text: textFields, image: imageFields, page: pageFields }[sel.kind](o, sel.i, sel.kind) : [el('p', {}, all.length > 1 || second.on ? 'Click something in the picture or in the list to change it.' : 'Nothing is on top of the visuals yet. Add some text, an image or a web page, or show the second layer, a visual with its own sound.')];
  const side = el('div', { className: 'side', onpointerdown: remember, onfocusin: remember, oninput: () => layOut(), onchange: () => layOut() }, el('section', { className: 'box', id: 'chosen' }, el('h2', {}, o ? `${KINDS[sel.kind][1]}: ${nameOf(sel)}` : 'Settings'), kids));
  const first = side.querySelector('textarea'); if (first) { first.id = 'words'; first.closest('.field').querySelector('label').htmlFor = 'words'; }
  setTimeout(() => { learn(); layOut(); look(); });
  return el('div', { className: 'split editor' }, el('div', { className: 'left' },
    el('section', { className: 'box' }, el('h2', {}, 'On top of the visuals'),
      away.length > 0 && el('p', { className: 'warn' }, `All ${away.join(' and ')} are switched off with a hotkey. `, button('Show them', () => send('unhide'))),
      el('div', { className: 'row adds' }, button('Add text', () => add('text', freshText()), { className: 'main' }), button('Add an image', () => askFile(), { className: 'main' }), !phone && button('Add a web page', () => add('page', freshPage()), { className: 'main', disabled: S.browsers.length >= 8 }), button('Second layer', () => { remember(); second.on = true; sel = { kind: 'layer', i: 0 }; again(); }, { className: 'main' }), button('Undo', undo, { className: 'quiet' })),
      el('div', { className: 'around' }, stage), el('p', { className: 'tip' }, 'Drag to move, corners to resize, the round handle to turn. Things snap into line' + (phone ? '.' : '; hold Alt to stop that. Hold the right button to crop an image or web page. You can also drop pictures here.'))),
    all.length > 0 && el('section', { className: 'box' }, el('h2', {}, 'Everything on top'), el('div', { className: 'layers' }, all.map(rowFor)))), side);
}

const pages = {
  Scenes() {
    const scenes = ofKind('scene');
    return [el('div', { className: 'split' },
      el('section', { className: 'library box' }, el('h2', {}, `Scenes (${scenes.length})`),
        el('input', { type: 'text', id: 'find', placeholder: 'Find a scene', value: filter, spellcheck: false, 'aria-label': 'Find a scene', oninput: e => { filter = e.target.value; list.replaceChildren(...rows()); } }), el('div', { id: 'tags' }), el('div', { className: 'mix', id: 'mix' }), el('div', { className: 'mix', id: 'skips' }, skipNote()),
        list = el('div', { className: 'list', id: 'library' }, rows()), broken(scenes)),
      el('div', { className: 'side' }, boxes([el('h2', {}, 'Sliders for ' + (scenes.find(s => s.id === live.scene) || { name: 'this scene' }).name), sceneParams(live.scene)]), el('section', { id: 'builder', className: 'box' }, builder()),
        !phone && boxes([el('h2', {}, 'Add more'), el('p', {}, 'Drop a .glsl scene or transition file onto the picture window, or put it in one of these folders. Edits show up as soon as you save.'),
        el('div', { className: 'row' }, button('Scenes folder', () => send('folder', { id: 'scenes' })), button('Transitions folder', () => send('folder', { id: 'transitions' })), button('Take screenshot', () => send('screenshot')), button('Screenshots', () => send('folder', { id: 'screenshots' })))])))];
  },
  Playlists() {
    const p = S.playlists.find(x => x.name === S.playlist) || S.playlists[0];
    return [el('h2', {}, 'Playlist'),
      field('Playing', el('select', { id: 'playing', onchange: e => { S.playlist = S.playlists[e.target.selectedIndex].name; draft = null; again(); } }, S.playlists.map(x => el('option', { selected: x === p }, x.name)))),
      p.tags.length ? [el('p', {}, `Plays every scene with one of these tags, ${tagged(p.tags).length} right now. New ones join by themselves.`), chips(p.tags, now => {
        const name = mixName(now), same = p.name === mixName(p.tags) && !S.playlists.some(x => x.name === name);
        p.tags = now; if (same) p.name = S.playlist = name; again();
      }, 1)] :
      el('p', {}, p.scenes.length ? `${p.scenes.length} scenes: ${p.scenes.map(sceneName).join(', ')}.` : p.without.length ? 'The default selection of scenes by the author.' : 'Plays every scene, new ones included.'),
      el('div', { className: 'row' }, button(p.scenes.length && !p.tags.length ? 'Edit its scenes' : 'Build a playlist', () => { draft = null; tab = 'Scenes'; draw(); }), button('Delete', () => { S.playlists = S.playlists.filter(x => x !== p); S.playlist = S.playlists[0].name; draft = null; again(); }, { disabled: S.playlists.length < 2, className: 'quiet' })),
      range('Time per scene', p, 'seconds', 5, 300, 1, null, v => v + ' s'), check('Shuffle', p, 'shuffle', 'Off plays the scenes in the order of the list.'), check('Change on the beat', p, 'on_beat', 'Waits up to four seconds for a beat.'),
      colorChoice(p), el('h2', {}, 'Transitions'), range('Length', S.transition, 'seconds', 0, 15, 0.1, null, v => (+v).toFixed(1) + ' s'),
      el('p', {}, 'Ticked transitions are picked at random. With none ticked, all of them are used.'),
      el('div', { className: 'checks' }, ofKind('transition').map(t => el('label', {}, el('input', { type: 'checkbox', checked: S.transition.modes.includes(t.id), onchange: e => { S.transition.modes = S.transition.modes.filter(x => x !== t.id); if (e.target.checked) S.transition.modes.push(t.id); changed(); } }), t.name))), el('p'),
      ofKind('transition').filter(t => t.params.length).map(t => card('t' + t.id, t.name, 'sliders', sceneParams(t.id))), broken(ofKind('transition'))];
  },
  Keys() {
    const groups = [...new Set(full.actions.map(a => a.group))];
    return [el('h2', {}, 'Hotkeys'), el('p', {}, 'They work in the picture window. Press a key button here, then the new key. Hold Ctrl, Shift or Alt to combine. Esc cancels.'),
      groups.map(g => [el('h2', {}, g), full.actions.filter(a => a.group === g).map(a => {
        const e = /^event_(\d)$/.exec(a.id), named = e && S.events[e[1] - 1], k = keyFor(a);
        return el('div', { className: 'field key' }, el('label', { htmlFor: 'k-' + a.id }, named ? 'Start ' + named.name : a.name),
          el('div', { className: 'row' }, el('button', { type: 'button', id: 'k-' + a.id, 'data-action': a.id, className: capture === a.id ? 'main' : '', onclick: () => { capture = a.id; draw(); $('k-' + a.id).focus(); } }, capture === a.id ? 'Press a key' : shown(k) || 'None'),
            k !== a.key && button('Reset', () => { bind(a.id, a.key); again(); }, { className: 'quiet' }), k && button('Clear', () => { bind(a.id, ''); again(); }, { className: 'quiet' })));
      })]),
      el('p'), button('Reset all hotkeys', () => { S.keys = []; again(); }), el('p', {}, 'Right-click and Tab always open these controls, double-click always toggles full screen, and Esc always leaves it.')];
  },
  Colours() {
    const L = S.look, all = [...S.themes, ...full.themes];
    const p = playingList();
    return [colorChoice(p), el('h2', {}, 'Colour scheme'), p.colors !== 'keep' && el('p', {}, 'Picking one here lasts until the playlist changes the colours again.'),
      el('div', { className: 'themes' }, all.map(t => { const sw = el('span', { className: 'swatch' }); sw.style.background = `linear-gradient(90deg, ${t.colors.join(', ')})`; return el('button', { type: 'button', 'aria-pressed': t.name === L.theme, onclick: () => { L.theme = t.name; again(); } }, sw, t.name); })),
      button('Make my own from this one', () => { const from = all.find(t => t.name === L.theme) || all[0]; let n = 1, name; do name = 'My scheme ' + n++; while (all.some(t => t.name === name)); S.themes.unshift({ name, colors: [...from.colors] }); L.theme = name; openCards.add('th' + name); again(); }),
      S.themes.map((t, i) => card('th' + t.name, t.name, 'yours', el('div', { className: 'row' }, t.colors.map((c, k) => el('input', { type: 'color', value: c, 'aria-label': 'Colour ' + (k + 1), oninput: e => { t.colors[k] = e.target.value; changed(); } }))), button('Remove', () => { S.themes.splice(i, 1); if (L.theme === t.name) L.theme = 'Bloodmilk'; again(); }, { className: 'quiet' }))),
      percent('Unify colours', L, 'strength', 0, 1, 'Repaints every scene with the scheme, even ones that ignore it.'),
      el('h2', {}, 'Picture'), percent('Brightness', L, 'brightness', 0, 2), percent('Contrast', L, 'contrast', 0.5, 2), percent('Saturation', L, 'saturation', 0, 2), percent('Hue shift', L, 'hue'), percent('Glow', L, 'bloom', 0, 2), percent('Dark edges', L, 'vignette'), percent('Film grain', L, 'grain'), percent('Flash on beats', L, 'beat_flash')];
  },
  Overlays() { return [overlays()]; },
  Events() {
    return [el('h2', {}, 'Events'), el('p', {}, 'Start one at any time here or with a hotkey: 1 to 9 start the first nine and 0 stops, unless you change them under Keys.'),
      el('div', { className: 'row' }, S.events.map((e, i) => button(e.name, () => send('event', { index: i }))), button('Stop', () => send('stop_event'), { className: 'quiet' })), el('p'),
      S.events.map((e, i) => card('e' + i, e.name, e.repeat === 'manual' ? 'starts by hand' : !e.on ? 'timer off' : `${e.repeat} ${e.repeat === 'daily' ? '' : e.date} ${e.time}`, text('Name', e, 'name', null, { then: draw }), pick('Effect', e, 'scene', names('event')),
        pick('When', e, 'repeat', [['manual', 'Only when I start it'], ['daily', 'Every day'], ['yearly', 'Every year'], ['once', 'Once']], null, draw),
        e.repeat !== 'manual' && [check('Timer on', e, 'on'), e.repeat !== 'daily' && text('Date', e, 'date', e.repeat === 'yearly' ? 'Month-day, such as 01-01' : 'Year-month-day, such as 2031-06-20'), text('Time', e, 'time', '24-hour, such as 23:59 or 23:59:30'), range('Countdown', e, 'countdown', 0, 60, 1, null, v => v + ' s')],
        range('Lasts', e, 'seconds', 5, 600, 5, null, v => v + ' s'), text('Message', e, 'text'), pick('Colour scheme', e, 'theme', [['', 'Keep the current one'], ...[...S.themes, ...full.themes].map(t => [t.name, t.name])]), card('ep' + i, 'Effect sliders', '', sceneParams(e.scene)), listTools(S.events, i))),
      button('Add event', () => { openCards.add('e' + S.events.length); S.events.push({ on: true, name: 'New event', scene: 'event_fireworks', repeat: 'manual', date: '', time: '20:00', seconds: 45, countdown: 0, text: '', theme: '' }); again(); }), broken(ofKind('event'))];
  },
  Audio() {
    const source = (a, key) => { const o = phone ? [['0|', 'What other apps play'], ['1|', 'Microphone']] : [['0|', 'Whatever this PC is playing'], ...full.devices.filter(d => d.kind === 0).map(d => ['0|' + d.id, 'Playing on ' + d.name]), ['1|', 'Default microphone'], ...full.devices.filter(d => d.kind === 1).map(d => ['1|' + d.id, d.name])]; const box = { v: a.kind + '|' + (phone ? '' : a.id) }; return pick('Source', box, 'v', o, phone && a.kind === 0 ? 'Android asks to share the screen each time, because that is how one app may hear another. Bloodmilk only takes the sound. Many music apps refuse, so if nothing moves, choose the microphone.' : null, v => { a.kind = +v[0]; a.id = v.slice(2); if (phone && a.kind === 0) bloodmilkHost.askForSound(); changed(); if (phone) draw(); }); };
    const meter = k => el('div', { className: 'meter' }, ['Bass', 'Mids', 'Treble', 'Volume'].flatMap((n, i) => [el('span', {}, n), el('progress', { max: 1.2, value: 0, 'data-meter': k + i, 'aria-label': n })]));
    return [el('h2', {}, 'Main visuals'), source(S.audio.main), percent('Sensitivity', S.audio.main, 'gain', 0, 5), meter('m'),
      el('h2', {}, 'Second layer'), el('p', {}, 'An extra visual on top with its own input, such as a microphone.'), check('Show the second layer', S.audio.layer, 'on'), source(S.audio.layer), percent('Sensitivity', S.audio.layer, 'gain', 0, 5), meter('l'),
      check('Only when it is loud', S.layer, 'when_loud', 'Hides the layer until its own input gets loud, such as a drop or a shout.', draw),
      S.layer.when_loud && [field('Loudness now', el('progress', { id: 'loud', max: 1, value: 0 }), null, el('output', { id: 'loud-state' })), percent('Appears above', S.layer, 'threshold', 0, 1, 'Set it just under where the bar above goes in the loud parts.'), range('Stays for', S.layer, 'hold', 0, 10, 0.1, null, v => (+v).toFixed(1) + ' s')],
      visuals(), el('div', { className: 'row' }, button('Move, resize and adjust it', () => { sel = { kind: 'layer', i: 0 }; tab = 'Overlays'; draw(); })), broken(ofKind('layer')), phone ? [el('p', {}, 'If you told Android that Bloodmilk may not listen, let it ask again.'), button('Ask for sound again', () => bloodmilkHost.askForSound(), { className: 'quiet' })] : button('Look for new devices', () => send('refresh'), { className: 'quiet' })];
  },
  Performance() {
    const P = S.perf, O = S.output;
    return [el('h2', {}, 'Speed'), full.driver_limit > 0 && el('p', { className: 'warn', id: 'driver-limit' }, `NVIDIA's driver is set to hold Bloodmilk at ${full.driver_limit} fps, whatever you choose here. To change that, open NVIDIA Control Panel, then Manage 3D settings, and turn off Max Frame Rate.`), pick('Frame rate', P, 'fps', [[-1, `Match the display (${full.refresh} Hz)`], [24, '24'], [30, '30'], [60, '60'], [75, '75'], [90, '90'], [120, '120'], [144, '144'], [165, '165'], [240, '240'], [0, 'No limit']]), check('Match the display (VSync)', P, 'vsync', `Prevents tearing. The frame rate cannot go above the display's ${full.refresh} Hz.`),
      percent('Render size', P, 'scale', 0.25, 2, 'Lower is faster. Above 100% is smoother and slower.'), percent('Trail detail', P, 'trail_scale', 0.25, 1), check('Lower the size when needed', P, 'adaptive', 'Drops the render size when the graphics card cannot keep up, then raises it again.'), percent('Sharpen', P, 'sharpen'), check('Glow pass', P, 'bloom'),
      !phone && [check('NVIDIA Reflex', P, 'nvidia', full.reflex ? 'Active. Keeps the picture closer to the sound.' : 'Needs a recent NVIDIA card. Turning it on may need a restart.'),
      el('h2', {}, 'Window'), check('Full screen', O, 'fullscreen'), pick('Display', O, 'monitor', [[-1, 'The one the window is on'], ...Array.from({ length: full.monitors }, (_, i) => [i, 'Display ' + (i + 1)])]), check('Stay on top', O, 'topmost'), check('Details in the title bar', S.ui, 'title', 'Shows the scene, resolution and frame rate.'),
      number('Start width', O, 'width', 160, 8192), number('Start height', O, 'height', 90, 8192, 'Window size used the next time Bloodmilk starts.'), pick('Graphics card', O, 'adapter', [['', 'Automatic'], ...full.adapters.map(a => [a, a])], 'Changes after a restart.')]];
  },
  UI() {
    const U = S.ui, look = () => { paint(); draw(); };
    return [el('h2', {}, 'Colours of this window'), pick('Mode', U, 'mode', [['system', 'Follow the system'], ['dark', 'Dark'], ['light', 'Light']], null, look),
      check('Match the visuals', U, 'match_colors', 'Uses the colour scheme on screen, and changes with it.', look),
      el('h2', {}, 'When Bloodmilk starts'), check('Open the settings', U, 'show_at_start'), check('Get this window ready', U, 'prepare', 'Loads it in the background, so it opens at once. Uses about 280 MB of memory.'), check('Show the hint', U, 'hint', phone ? 'The line in the picture that says how to show the controls.' : 'The line in the picture that says how to open the settings.'),
      el('h2', {}, 'This window'), pick('Size of everything', U, 'size', [.8, .9, 1, 1.1, 1.25, 1.5].map(v => [v, Math.round(v * 100) + '%']), null, sized),
      !phone && check('Stay on top', U, 'on_top', 'Keeps the settings above the picture and other windows, handy in full screen.'), check('Animations', U, 'motion', 'Off also stops them for the logo and the play button.', look)];
  },
  About() {
    const o = update.offer, m = { '': '', none: 'You have the latest version.', offline: 'GitHub could not be reached.', available: o && `Version ${o.version} is ready to install.`, downloading: 'Downloading.', staged: o && `Version ${o.version} is ready. It installs itself when you close Bloodmilk.`, failed: 'The update did not install. Nothing was changed.' }[update.state];
    return [el('h2', {}, 'Bloodmilk ' + full.version), el('p', {}, `${full.portable ? 'Portable version' : full.updatable ? 'Installed version' : 'Built from source'}, drawing on ${full.gpu}.`),
      el('h2', {}, 'Updates'), check('Check when Bloodmilk starts', S.updates, 'check', S.updates.auto ? 'Automatic updates always check.' : null), check('Update automatically', S.updates, 'auto', full.updatable ? 'Downloads a new version and installs it when you close Bloodmilk, never during a show.' : 'Works in the installed and portable versions. This copy only tells you about new ones.', draw), el('div', { className: 'row' }, button('Check now', () => { update = { state: '' }; send('check_update'); }), o && full.updatable && update.state !== 'downloading' && button('Install and restart', () => send('install_update'), { className: 'main' })), el('p', {}, m || ''), o && o.notes && el('pre', {}, o.notes),
      el('h2', {}, 'GitHub'), el('p', {}, 'Source code, new versions, and the place to report a problem or share a scene.'), button(full.home.replace('https://', ''), () => send('website'), { id: 'website' }),
      !phone && el('h2', {}, 'Hotkeys'), !phone && el('p', {}, 'F1 in the picture window shows them. Change them under Keys.'),
      el('h2', {}, 'Your settings in a file'), el('p', {}, 'Export puts every setting in one file, including playlists, text, overlays and events. Import replaces all your settings with those in a file' + (phone ? ', so export the ones you have first if you want to keep them.' : ', and keeps the ones you had in the exports folder.')),
      el('div', { className: 'row' }, button('Export settings', () => { if (phone) { bloodmilkHost.save(`Bloodmilk settings ${new Date().toISOString().slice(0, 10)}.json`, JSON.stringify(S, null, 2)); return; } send('settings', { settings: S }); send('export'); send('folder', { id: 'exports' }); }, { id: 'export', className: 'main' }), button('Import settings', importSettings, { id: 'import' })), el('p', { className: 'tip' }, 'Pictures and your own scenes are not in the file, only where the pictures are. Web page addresses are, so look for private links before you share it.'),
      el('h2', {}, 'Start again'), el('p', {}, 'Puts every setting back, including text, overlays, events and playlists. Your scene files stay.'), button('Reset all settings', e => { if (e.target.dataset.sure) send('reset'); else { e.target.dataset.sure = 1; e.target.textContent = 'Press again to reset everything'; } })];
  },
};

// ---- The highlight in the left bar slides to the open section, and the page follows it ----
let tabs = null, wasTab = '';
const GROUPS = ['Visuals', 'On top', 'Setup'], TABS = [['Scenes', 'Playlists', 'Colours'], ['Overlays', 'Events'], ['Audio', ...phone ? [] : ['Keys'], 'Performance', 'UI', 'About']];
// Drawn as lines in a 20 by 20 box.
const ICONS = {
  Scenes: 'M3 4H17V16H3ZM3 13 7.5 8.5 11 12 13 10 17 14M13.5 7H13.6', Playlists: 'M3 5H12M3 10H12M3 15H8M12 12.5 17 15 12 17.5Z', Keys: 'M2.5 5H17.5V15H2.5ZM6 8H6.1M10 8H10.1M14 8H14.1M6.5 12H13.5',
  Colours: 'M10 2.5C12 6 15.5 8.5 15.5 12A5.5 5.5 0 0 1 4.5 12C4.5 8.5 8 6 10 2.5ZM10 14.5A2.5 2.5 0 0 0 12.5 12', Text: 'M4 6V4H16V6M10 4V16M7.5 16H12.5', Overlays: 'M10 3 17.5 7 10 11 2.5 7ZM2.5 10.5 10 14.5 17.5 10.5M2.5 13.5 10 17.5 17.5 13.5',
  UI: 'M2.5 4H17.5V16H2.5ZM2.5 7.5H17.5M7 7.5V16M5 5.7H5.1', Events: 'M3 5H17V17H3ZM3 9H17M7 3V6M13 3V6M10 11V13.5H12', Audio: 'M3 8V12M6.5 5V15M10 2.5V17.5M13.5 6V14M17 8.5V11.5', Performance: 'M3.5 15A8 8 0 1 1 16.5 15M10 11 13.5 7', About: 'M10 2.5A7.5 7.5 0 1 1 9.99 2.5ZM10 9V14M10 6H10.1',
};
function icon(d) {
  const make = (tag, props) => { const n = document.createElementNS('http://www.w3.org/2000/svg', tag); for (const [k, v] of Object.entries(props)) n.setAttribute(k, v); return n; };
  const s = make('svg', { viewBox: '0 0 20 20', 'aria-hidden': 'true' }); s.append(make('path', { d })); return s;
}
const reduced = matchMedia('(prefers-reduced-motion: reduce)'), calm = { get matches() { return reduced.matches || !!S && !S.ui.motion; } };
const narrow = matchMedia('(max-width: 560px)'); // the same width as in style.css
function moveHere() {
  const all = TABS.flat(), b = tabs[all.indexOf(tab)], here = $('here'), to = { transform: `translateY(${b.offsetTop}px)`, height: b.offsetHeight + 'px' };
  const from = { transform: getComputedStyle(here).transform, height: getComputedStyle(here).height }; // wherever it is now, even halfway
  if (narrow.matches) { const t = $('tabs'); t.scrollLeft = b.offsetLeft - (t.clientWidth - b.offsetWidth) / 2; } // the sections run along the bottom
  if (wasTab === tab) { if (!here.getAnimations().length) Object.assign(here.style, to); return; }
  here.getAnimations().forEach(a => a.cancel());
  Object.assign(here.style, to);
  if (wasTab) {
    const down = all.indexOf(tab) > all.indexOf(wasTab) ? 1 : -1;
    $('page').scrollTop = 0;
    if (!calm.matches) {
      here.animate([from, to], { duration: 320, easing: 'cubic-bezier(.3, 1.25, .5, 1)' });
      $('page').animate([{ opacity: 0, transform: `translateY(${down * 18}px)` }, { opacity: 1, transform: 'none' }], { duration: 220, easing: 'ease-out' });
    }
  }
  wasTab = tab;
}

// ---- Click the logo ----
let pours = 0, poured = 0, streams = [], flood = 0, pouring = false;
const MOO = ['Moo.', 'Type O-moo negative.', 'Best served loud.', 'Do not refrigerate.', 'Slightly curdled.'];
// The third and fourth clicks get a word. It fades in under the logo and out again.
function moo(words) {
  const n = $('moo'), drop = document.querySelector('#brand svg').getBoundingClientRect();
  n.getAnimations().forEach(a => a.cancel()); n.textContent = words;
  if (!words) return;
  n.style.left = drop.left + drop.width / 2 - 22 + 'px'; n.style.top = drop.bottom + 12 + 'px';
  const on = { visibility: 'visible', opacity: 1, transform: 'none' }, off = { visibility: 'visible', opacity: 0, transform: calm.matches ? 'none' : 'translateY(-5px)' };
  n.animate([off, { ...on, offset: .1 }, { ...on, offset: .85 }, { ...off, transform: 'none' }], { duration: 3000, easing: 'ease-out' });
}
// Blood and milk folded into each other. Drawn by the graphics card, small, then stretched.
let marble = null;
function swirl(w, h, t) {
  if (!marble) {
    const c = document.createElement('canvas'), g = c.getContext('webgl', { preserveDrawingBuffer: true }); marble = { c, g };
    if (g) {
      const p = g.createProgram(), add = (kind, code) => { const s = g.createShader(kind); g.shaderSource(s, code); g.compileShader(s); g.attachShader(p, s); };
      add(g.VERTEX_SHADER, 'attribute vec2 a; void main() { gl_Position = vec4(a, 0., 1.); }');
      add(g.FRAGMENT_SHADER, `precision highp float; uniform vec2 size; uniform float t;
        void main() {
          vec2 p = gl_FragCoord.xy / size.y * 4.2;
          for (int i = 1; i < 6; i++) { float k = float(i); p += vec2(.62 / k * sin(k * p.y * 1.25 + t * .55 + k * 1.7), .55 / k * cos(k * p.x * 1.15 - t * .45 + k * 2.3)); }
          float v = sin(p.x * 2.1 + p.y * 1.3) * .5 + .5, fine = sin(p.x * 6.3 - p.y * 4.1) * .5 + .5;
          float milk = smoothstep(.44, .56, v + (fine - .5) * .16);
          vec3 blood = mix(vec3(.45, .01, .11), vec3(.88, .13, .22), fine), cream = mix(vec3(1., .80, .74), vec3(1., .957, .90), smoothstep(.5, .85, v));
          vec3 c = mix(blood, cream, milk);
          c += .13 * smoothstep(.86, 1., fine) * (1. - milk);
          gl_FragColor = vec4(c, 1.);
        }`);
      g.linkProgram(p); g.useProgram(p); marble.p = p;
      g.bindBuffer(g.ARRAY_BUFFER, g.createBuffer()); g.bufferData(g.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), g.STATIC_DRAW); g.enableVertexAttribArray(0); g.bindAttribLocation(p, 0, 'a'); g.vertexAttribPointer(g.getAttribLocation(p, 'a'), 2, g.FLOAT, false, 0, 0);
    }
  }
  const { c, g, p } = marble; if (!g || g.isContextLost() || !g.getProgramParameter(p, g.LINK_STATUS)) return null;
  const k = Math.min(1, 1100 / w); if (c.width !== Math.round(w * k) || c.height !== Math.round(h * k)) { c.width = Math.round(w * k); c.height = Math.round(h * k); }
  g.viewport(0, 0, c.width, c.height); g.uniform2f(g.getUniformLocation(p, 'size'), c.width, c.height); g.uniform1f(g.getUniformLocation(p, 't'), t); g.drawArrays(g.TRIANGLES, 0, 3);
  return c;
}
function pour() {
  if (performance.now() - poured > 20000) pours = 0; // left alone, it starts small again
  poured = performance.now();
  const level = pours++ % 5; // a tiny drip first, everything by the fifth click
  moo(level === 2 ? MOO[Math.floor(Math.random() * MOO.length)] : level === 3 ? 'One more and it spills.' : '');
  if (calm.matches) return;
  document.querySelector('#brand svg').animate([0, 1, -.2, .55, 0].map(s => ({ transform: `scale(${1 + s * (.08 + level * .06)})` })), { duration: 620, easing: 'ease-in-out' });
  const now = performance.now(), brand = $('brand').getBoundingClientRect();
  const wide = [brand.width, brand.width * 1.3, innerWidth * .4, innerWidth * .75, innerWidth][level], n = level < 2 ? 2 + level * 3 : Math.max(6, Math.round(wide / 85));
  const reach = [.05, .13, .3, .55, .95][level], thick = [.4, .55, .75, .9, 1][level], left = level < 2 ? brand.left : 0;
  for (let i = 0; i < n; i++) streams.push({ at: now + Math.random() * 420, x: left + (i + .2 + Math.random() * .6) / n * wide, r: (5 + Math.random() * 11) * thick, long: (.35 + Math.random() * .65) * reach * innerHeight, life: 1500 + Math.random() * 900, milk: (i + level) % 2 === 1 });
  if (level === 4) flood = now;
  if (!pouring) { pouring = true; requestAnimationFrame(drip); }
}
function drip(now) {
  const c = $('pour'), g = c.getContext('2d'), k = devicePixelRatio, w = innerWidth, h = innerHeight, top = document.querySelector('header').offsetHeight;
  c.style.display = 'block'; if (c.width !== Math.round(w * k) || c.height !== Math.round(h * k)) { c.width = Math.round(w * k); c.height = Math.round(h * k); }
  g.setTransform(k, 0, 0, k, 0, 0); g.clearRect(0, 0, w, h);
  g.beginPath(); g.rect(0, top, w, h); g.save(); g.clip();
  streams = streams.filter(s => now < s.at + s.life);
  for (const s of streams) {
    const t = (now - s.at) / s.life; if (t < 0) continue;
    const y = top + s.long * (1 - (1 - t) ** 3), r = s.r * (1 - t * .25), neck = r * Math.max(.12, .75 - t * .7);
    const paint = g.createLinearGradient(0, top, 0, y + r); paint.addColorStop(0, s.milk ? '#fff4e6' : '#a80828'); paint.addColorStop(1, s.milk ? '#f3d9c4' : '#ff5c58');
    g.globalAlpha = Math.min(1, (1 - t) * 3); g.fillStyle = paint; g.beginPath();
    g.moveTo(s.x - r * 1.9, top); g.quadraticCurveTo(s.x - neck, top + r, s.x - neck, top + r * 2.4 * Math.min(1, t * 5)); g.lineTo(s.x - neck, y - r); g.quadraticCurveTo(s.x - r, y - r * .5, s.x - r, y);
    g.arc(s.x, y, r, Math.PI, 0, true); g.quadraticCurveTo(s.x + r, y - r * .5, s.x + neck, y - r); g.lineTo(s.x + neck, top + r * 2.4 * Math.min(1, t * 5)); g.quadraticCurveTo(s.x + neck, top + r, s.x + r * 1.9, top); g.fill();
  }
  g.globalAlpha = 1;
  const f = flood ? (now - flood - 500) / 3600 : 1; // the fifth click fills the window, then drains it
  if (flood && f > 0 && f < 1) {
    const full = Math.sin(Math.PI * f) ** .7 * (h - top + 60);
    const mixed = swirl(w, h, (now - flood) / 1000);
    for (const [paint, lift, speed, size] of [['#a80828', 34, .0021, 15], ['#fff4e6', 14, -.0027, 12], ['#c4122f', -16, .0024, 17]]) {
      g.fillStyle = paint; g.beginPath(); g.moveTo(0, h);
      for (let x = 0; x <= w + 12; x += 12) g.lineTo(x, h + 30 - full - lift + Math.sin(x * .011 + now * speed) * size + Math.sin(x * .023 - now * speed * 1.7) * size * .4);
      g.lineTo(w, h); g.fill();
      if (mixed && lift < 0) { g.save(); g.clip(); g.drawImage(mixed, 0, 0, w, h); g.restore(); }
    }
  }
  g.restore();
  if (f >= 1) flood = 0;
  if (streams.length || flood) requestAnimationFrame(drip); else { pouring = false; c.style.display = 'none'; }
}

function draw() {
  if (!full) return;
  late = !!drag; if (late) return;
  const page = $('page'), at = page.scrollTop, libraryAt = $('library') ? $('library').scrollTop : 0, id = document.activeElement && document.activeElement.id;
  serial = 0;
  page.replaceChildren(...(tab === 'Scenes' || tab === 'Overlays' ? pages[tab]() : boxes(pages[tab]())));
  if ($('tags')) refind();
  page.scrollTop = at;
  if ($('library')) $('library').scrollTop = libraryAt;
  if (id && $(id)) $(id).focus();
  if (!tabs) { tabs = TABS.flat().map(t => el('button', { type: 'button', role: 'tab', title: t, 'aria-label': t, onclick: () => { tab = t; capture = ''; draw(); } }, icon(ICONS[t]), el('span', {}, t))); TABS.forEach((g, i) => $('tabs').append(el('b', {}, GROUPS[i]), ...g.map(t => tabs[TABS.flat().indexOf(t)]))); }
  TABS.flat().forEach((t, i) => { tabs[i].setAttribute('aria-selected', t === tab); if (t === 'About') tabs[i].lastChild.textContent = ['available', 'staged'].includes(update.state) ? 'About (update)' : t; });
  moveHere();
  showAuto();
}
// ---- The window's own colours: dark, light, or made from the scheme on screen ----
const OWN = {
  dark: { bg: '#140b0e', panel: '#20131a', raise: '#2d1b24', line: '#45303a', text: '#fbeee8', soft: '#c5aeb2', red: '#e02748', hot: '#ff6b5e', on: '#ffffff', milk: '#fff4e6' },
  light: { bg: '#f1e4e1', panel: '#fffaf8', raise: '#f6e6e3', line: '#d9bebb', text: '#2a0f16', soft: '#70505a', red: '#cf1d3f', hot: '#b80f2e', on: '#ffffff', milk: '#5a3540' },
};
const parts = c => [1, 3, 5].map(i => parseInt(c.slice(i, i + 2), 16));
const mix = (a, b, t) => '#' + parts(a).map((v, i) => Math.round(v + (parts(b)[i] - v) * t).toString(16).padStart(2, '0')).join('');
const light = c => parts(c).map(v => (v /= 255) <= .04045 ? v / 12.92 : ((v + .055) / 1.055) ** 2.4).reduce((n, v, i) => n + v * [.2126, .7152, .0722][i], 0);
const contrast = (a, b) => { const x = light(a), y = light(b); return (Math.max(x, y) + .05) / (Math.min(x, y) + .05); };
const vivid = c => { const p = parts(c); return Math.max(...p) - Math.min(...p); };
function matched(colors, dark) {
  const [first, second] = [...colors].sort((a, b) => vivid(b) - vivid(a)), to = dark ? '#ffffff' : '#000000';
  const from = (base, t) => mix(base, first, t);
  const c = dark ? { bg: from('#0d0d0f', .06), panel: from('#17171a', .09), raise: from('#232327', .14), line: from('#3b3b41', .22), text: from('#fafafa', .05), soft: from('#bcbcc2', .12) }
    : { bg: from('#e9e9ed', .12), panel: from('#ffffff', .03), raise: from('#f3f3f6', .12), line: from('#c6c6cc', .22), text: from('#141416', .12), soft: from('#55555c', .12) };
  const clear = (x, least) => { for (let i = 0; i < 20 && contrast(x, c.raise) < least; i++) x = mix(x, to, .1); return x; };
  c.red = clear(first, 3); c.hot = clear(second, 3.5); c.milk = c.text;
  c.on = contrast(c.red, '#ffffff') > contrast(c.red, '#101012') ? '#ffffff' : '#101012';
  return c;
}
const system = matchMedia('(prefers-color-scheme: dark)');
let painted = '';
function paint() {
  if (!S) return;
  const dark = S.ui.mode === 'dark' || S.ui.mode === 'system' && system.matches, colors = S.ui.match_colors && live.colors && live.colors.every(c => /^#[0-9a-f]{6}$/i.test(c)) ? live.colors : null;
  document.body.classList.toggle('still', calm.matches);
  const key = dark + '|' + (colors || ''); if (key === painted) return;
  const c = colors ? matched(colors, dark) : OWN[dark ? 'dark' : 'light'], root = document.documentElement;
  if (!painted) { root.style.transition = 'none'; setTimeout(() => { root.style.transition = ''; }, 100); } // no fade when it opens
  painted = key;
  for (const [k, v] of Object.entries(c)) root.style.setProperty('--' + k, v);
  root.style.colorScheme = dark ? 'dark' : 'light';
  document.body.classList.toggle('light', !dark);
  send('frame', { index: dark ? 1 : 0, id: c.panel.slice(1) + ' ' + c.bg.slice(1) });
}
system.addEventListener('change', paint);

// ---- Play, pause, back and next. All of it stays inside the buttons, so the window's edge cuts nothing off ----
let going = null;
function showAuto() {
  if (going === S.auto) return;
  const b = $('auto'), first = going === null; going = S.auto;
  b.classList.toggle('going', going); b.querySelector('span').textContent = going ? 'Pause' : 'Play'; b.title = going ? 'Stay on this scene' : 'Change scenes by themselves';
  if (first || calm.matches) return;
  const turn = going ? 1 : -1;
  press(b);
  b.querySelector('svg').animate([{ transform: `rotate(${-180 * turn}deg) scale(.2)` }, { transform: `rotate(${14 * turn}deg) scale(1.45)`, offset: .55 }, { transform: 'none' }], { duration: 520, easing: 'ease-out' });
  b.querySelector('span:last-child').animate([{ transform: `translateY(${22 * turn}px)`, opacity: 0 }, { transform: `translateY(${-3 * turn}px)`, opacity: 1, offset: .7 }, { transform: 'none' }], { duration: 420, easing: 'ease-out' });
}
// Milk spreads through a button from its icon.
function press(b) {
  const icon = b.querySelector('svg'), ripple = el('i', { className: 'ripple' });
  ripple.style.left = icon.getBoundingClientRect().left - b.getBoundingClientRect().left + 7 + 'px';
  b.prepend(ripple);
  ripple.animate([{ transform: 'scale(0)', opacity: .55 }, { transform: 'scale(1)', opacity: .35, offset: .5 }, { transform: 'scale(1)', opacity: 0 }], { duration: 600, easing: 'ease-out' }).onfinish = () => ripple.remove();
  b.animate([{ transform: 'none' }, { transform: 'scale(.93)', offset: .25 }, { transform: 'scale(1.03)', offset: .65 }, { transform: 'none' }], { duration: 380, easing: 'ease-out' });
}
// The arrow flies out of the button and comes back in from the other side.
function fly(b, way) {
  if (calm.matches) return;
  press(b);
  b.querySelector('svg').animate([{ transform: 'none', opacity: 1 }, { transform: `translateX(${26 * way}px)`, opacity: 0, offset: .4 }, { transform: `translateX(${-26 * way}px)`, opacity: 0, offset: .41 }, { transform: `translateX(${4 * way}px)`, opacity: 1, offset: .8 }, { transform: 'none', opacity: 1 }], { duration: 480, easing: 'ease-in-out' });
}
let toastTimer;
function toast(t) { $('toast').textContent = t; $('toast').classList.add('show'); clearTimeout(toastTimer); toastTimer = setTimeout(() => $('toast').classList.remove('show'), 4500); }
const span = s => s >= 86400 ? (s < 172800 ? '1 day' : Math.floor(s / 86400) + ' days') : s >= 3600 ? Math.floor(s / 3600) + ' h ' + Math.floor(s % 3600 / 60) + ' min' : s >= 60 ? Math.floor(s / 60) + ' min' : s + ' s';

// Tells the app the page is complete. A hidden window may draw no frames, so it does not wait long for one.
function ready() {
  let told = false; const tell = () => { if (!told) send('drawn'); told = true; };
  requestAnimationFrame(() => requestAnimationFrame(tell)); setTimeout(tell, 250);
}
// The sound bars. New levels come ten times a second, so each frame moves them part of the way: up quickly, down slowly.
let gliding = 0;
function levels() {
  if (gliding) return;
  const bars = () => [...document.querySelectorAll('[data-meter], #loud')]; if (!bars().length) return;
  let was = performance.now();
  const glide = now => {
    const dt = Math.min(now - was, 100), all = bars(); was = now;
    for (const p of all) { const k = p.dataset.meter, to = k ? (k[0] === 'm' ? live.main : live.layer)[+k[1]] : live.loud; p.value += (Math.min(to, p.max) - p.value) * (1 - Math.exp(-dt / (to > p.value ? 80 : 320))); }
    gliding = all.length ? requestAnimationFrame(glide) : 0;
  };
  gliding = requestAnimationFrame(glide);
}
const typing = () => /^(text|textarea|number|search)/.test(document.activeElement.type || '');
// A picture was added, here or by dropping it on the picture window.
function arrived(had) {
  sel = { kind: 'image', i: S.images.length - 1 };
  if (jump) tab = 'Overlays';
  if (dropAt) { for (const m of S.images.slice(had)) { m.x = tidyShare(dropAt[0]); m.y = tidyShare(dropAt[1]); } changed(); }
  jump = false; dropAt = null;
}
function receive(m) {
  if (m.t === 'full') { const first = !full, had = S ? S.images.length : 0; if (drag && drag.stage) return; full = m; S = m.settings; if (!first && S.images.length > had) arrived(had); paint(); if (draft && !draft.dirty) draft = null; draw(); if (first) ready(); }
  if (m.t === 'preview') { asked = 0; if (stage) stage.children[0].src = 'data:image/jpeg;base64,' + m.jpg; setTimeout(look, 60); }
  if (m.t === 'note') toast(m.text);
  if (m.t === 'update') { update = m; draw(); }
  if (m.t === 'live' && full) {
    const moved = m.scene !== live.scene, news = x => JSON.stringify([x.texts_hidden, x.pages_hidden, (x.pictures || []).map(p => p.failed)]), other = tab === 'Overlays' && news(m) !== news(live);
    live = m; paint();
    if (tab === 'Overlays') { if (other && !typing()) draw(); else if (!drag) { learn(); layOut(); } look(); }
    const s = full.scenes.find(x => x.id === m.scene);
    $('scene').textContent = s ? s.name : '';
    $('left').textContent = m.left < 0 ? 'paused' : `next in ${Math.ceil(m.left)} s`;
    $('stats').textContent = `${Math.round(m.fps)} fps   GPU ${m.gpu_ms.toFixed(1)} ms   ${m.width} x ${m.height}` + (m.bpm ? `   ${Math.round(m.bpm)} bpm` : '') + (m.main_state === 3 ? '   Waiting for the audio device' : '');
    $('event').textContent = m.event ? `Now: ${m.event}` : m.upcoming ? `${m.upcoming} in ${span(m.upcoming_in)}` : '';
    levels(); if ($('loud')) $('loud-state').textContent = m.layer_shown > .5 ? 'Showing' : 'Hidden';
    if (moved && tab === 'Scenes' && !drag && document.activeElement.id !== 'draft-name') draw();
  }
}
for (const b of document.querySelectorAll('[data-cmd]')) b.onclick = () => { send(b.dataset.cmd); fly(b, b.dataset.cmd === 'next' ? 1 : -1); };
for (const b of document.querySelectorAll('[data-window]')) b.onclick = () => send('window', { id: b.dataset.window });
const sized = () => { /* the outer size is late here */ const k = S ? S.ui.size : 1, big = innerWidth * k >= screen.availWidth - 2 && innerHeight * k >= screen.availHeight - 3; document.body.classList.toggle('big', big); $('maximize').setAttribute('aria-label', big ? 'Restore' : 'Maximise'); if (tabs) moveHere(); };
let settle; addEventListener('resize', () => { sized(); clearTimeout(settle); settle = setTimeout(sized, 250); }); sized();
$('brand').onclick = pour;
$('auto').onclick = () => { if (!S) return; S.auto = !S.auto; showAuto(); changed(); };
if (host) { host.addEventListener('message', e => receive(e.data)); send('ready'); }
window.receive = receive; // lets tools/ui-test.html drive the page without the app
