// Makes the website in build/site. Run: node site/build.mjs
// The words come from README.md, the scenes from assets/scenes, and the look, the
// colour schemes and the logo animation from the app itself, so nothing is written twice.
import { readFileSync, writeFileSync, mkdirSync, rmSync, cpSync, readdirSync, existsSync } from 'node:fs';
import { join, resolve } from 'node:path';

const root = resolve(import.meta.dirname, '..'), out = join(root, 'build/site'), read = f => readFileSync(join(root, f), 'utf8').replaceAll('\r\n', '\n');
const REPO = 'https://github.com/FlukieL/bloodmilk', HOME = 'https://bloodmilk.lukeharper.co.uk/', GET = REPO + '/releases';
const stop = why => { throw new Error(why); };
// The part of a file from one mark up to the next. Stops the build when the app's code has moved.
const part = (text, from, to) => { const a = text.indexOf(from), b = to ? text.indexOf(to, a) : text.length; return a < 0 || b < 0 ? stop(`"${a < 0 ? from : to}" is not in the app's code any more; change site/build.mjs`) : text.slice(a, b); };

// ---- Markdown, as much of it as the README uses ----
const esc = s => s.replaceAll('&', '&amp;').replaceAll('<', '&lt;').replaceAll('>', '&gt;').replaceAll('"', '&quot;');
const link = u => /^https?:/.test(u) ? u : u.startsWith('#') ? u : `${REPO}/blob/main/${u}`;
const inline = s => s.split(/(`[^`]+`)/).map(p => p.startsWith('`') ? `<code>${esc(p.slice(1, -1))}</code>` : esc(p).replace(/\[([^\]]+)\]\(([^)]+)\)/g, (_, t, u) => `<a href="${link(u)}">${t}</a>`).replace(/\*\*([^*]+)\*\*/g, '<strong>$1</strong>')).join('');
function html(md) {
  return md.trim().split(/\n{2,}(?![^`]*\n```(?:\n|$))/).map(b => {
    if (b.startsWith('```')) return `<pre><code>${esc(b.replace(/^```\w*\n|\n```$/g, ''))}</code></pre>`;
    if (b.startsWith('![')) return ''; // the site shows its own pictures
    if (b.startsWith('- ')) return `<ul>${b.split('\n').map(l => `<li>${inline(l.slice(2))}</li>`).join('')}</ul>`;
    if (b.startsWith('|')) return `<table>${b.split('\n').slice(2).map(r => `<tr>${r.slice(1, -1).split('|').map((c, i) => i ? `<td>${inline(c.trim())}</td>` : `<th scope="row">${inline(c.trim())}</th>`).join('')}</tr>`).join('')}</table>`;
    return `<p>${inline(b.replaceAll('\n', ' '))}</p>`;
  }).join('\n');
}
const box = (title, body) => `<section class="box"><h2>${esc(title)}</h2>${body}</section>`;
const readme = read('README.md'), sections = {};
for (const s of readme.split(/^## /m).slice(1)) { const at = s.indexOf('\n'); sections[s.slice(0, at)] = s.slice(at + 1); }
const about = readme.split(/^## /m)[0].split('\n\n').slice(1).find(p => !/^[*!]/.test(p)) || stop('README.md has no introduction');
const take = name => { const s = sections[name] ?? stop(`README.md has no "${name}" section any more; change site/build.mjs`); delete sections[name]; return s; };
// A section as boxes: what comes before the first ### goes under the section's own name.
const boxes = name => { const [first, ...rest] = take(name).split(/^### /m); return (first.trim() ? box(name, html(first)) : '') + rest.map(r => box(r.slice(0, r.indexOf('\n')), html(r.slice(r.indexOf('\n'))))).join(''); };

// ---- What the app is made of ----
const panel = read('assets/ui/panel.js'), page = read('assets/ui/index.html'), theme = read('src/theme.blood');
const icons = new Function(part(panel, 'const ICONS', 'function icon(') + 'return ICONS;')();
Object.assign(icons, { Home: 'M3 9.5 10 3.5 17 9.5M5 8V16.5H15V8M8.5 16.5V12H11.5V16.5', Download: 'M10 3V12.5M6 8.8 10 12.8 14 8.8M3.5 16.5H16.5', Use: 'M10 5.5C8 4 5.5 3.7 3 4V15.5C5.5 15.2 8 15.5 10 17 12 15.5 14.5 15.2 17 15.5V4C14.5 3.7 12 4 10 5.5ZM10 5.5V17', Build: 'M7 5.5 2.5 10 7 14.5M13 5.5 17.5 10 13 14.5M11.3 4 8.7 16' });
const schemes = [...part(theme, 'pub fn builtin()', '\n}').matchAll(/make\("([^"]+)", ([^)]+)\)/g)].map(m => ({ name: m[1], colors: m[2].match(/#[0-9a-f]{6}/g) }));
const scenes = readdirSync(join(root, 'assets/scenes')).filter(f => f.endsWith('.glsl')).map(f => {
  const t = read('assets/scenes/' + f), say = k => (t.match(new RegExp(`^// ${k}: (.*)$`, 'm')) || [])[1] || '';
  return { id: f.slice(0, -5), name: say('name'), kind: say('kind') || 'scene', tags: say('tags').split(',').map(s => s.trim()).filter(Boolean) };
}).filter(s => s.kind === 'scene').sort((a, b) => a.name.localeCompare(b.name));
const cap = s => s[0].toUpperCase() + s.slice(1), slug = s => s.toLowerCase().replaceAll(' ', '-');
for (const s of scenes) for (const f of [`site/pictures/${s.id}.jpg`, `assets/ui/thumbs/${s.id}.jpg`]) if (!existsSync(join(root, f))) stop('missing ' + f);

// ---- The pages ----
const svg = d => `<svg viewBox="0 0 20 20" aria-hidden="true"><path d="${d}"/></svg>`;
const START = scenes.find(s => s.id === 'neon_highway') || scenes[0];
const stage = `<div class="stage"><img src="pictures/${START.id}.jpg" width="1280" height="720" alt="The ${START.name} scene"></div>`;
const tags = [...new Set(scenes.flatMap(s => s.tags))].sort();
// site.js changes the words marked data-for on a phone or a Mac.
const get = `<a class="button main big" href="${GET}">${svg(icons.Download)}<span data-for="get">Download for Windows</span></a>`;
const others = `<a class="button" href="#download">Other versions</a>`;
const PAGES = {
  Home: () => `<section class="box wide hero"><div class="lead"><h1>A music visualiser for <span data-for="name">Windows</span></h1>${html(about.replace(/^A music visualiser for Windows in the spirit of Milkdrop\. /, 'In the spirit of Milkdrop. '))}<div class="row">${get}${others}<a class="button" href="#scenes">See the scenes</a></div><p class="fine">Free and open source. <span data-for="needs">Windows 10 or later, with a Vulkan 1.3 graphics card.</span></p></div>${stage}</section>` + box('What it does', html(take('What it does'))) + `<section class="box"><h2>The settings window</h2><img class="shot" src="settings.jpg" width="1400" height="860" loading="lazy" alt="Bloodmilk's settings window, with the list of scenes, sliders and a playlist"><p>This site is dressed as it. The buttons at the top change the picture, and the logo likes to be clicked.</p></section>`,
  Scenes: () => `<div class="split"><section class="box library"><h2>Scenes (${scenes.length})</h2><input type="text" id="find" placeholder="Find a scene" aria-label="Find a scene" autocomplete="off"><div class="tags" id="tags">${tags.map(t => `<button type="button" data-tag="${t}" aria-pressed="false">${cap(t)} <small>${scenes.filter(s => s.tags.includes(t)).length}</small></button>`).join('')}</div><div class="list" id="library">${scenes.map(s => `<div class="item"><button type="button" class="play" data-scene="${s.id}" data-name="${esc(s.name)}" data-tags="${s.tags.join(' ')}"><span class="thumb"><img src="thumbs/${s.id}.jpg" width="72" height="40" loading="lazy" alt=""></span><span>${esc(s.name)}<span class="has">${s.tags.map(t => `<i>${cap(t)}</i>`).join('')}</span></span></button></div>`).join('')}</div><p id="none" hidden>No scene matches that.</p></section><div class="side"><section class="box"><h2 class="on-screen">${esc(START.name)}</h2>${stage}<p id="how">In Bloodmilk it moves with your music.</p></section>${box('Make your own', html('Each scene is one text file. Save it and the picture changes at once. [How to write a scene](docs/SCENES.md) explains everything, and a scene can be shared by sending its file.'))}</div></div>`,
  Colours: () => box('Colours of this site', `<div class="field"><label for="mode">Mode</label><select id="mode"><option value="system">Follow my system</option><option value="dark">Dark</option><option value="light">Light</option></select></div><p>In Bloodmilk the settings window can do this too, and it can take its colours from the visuals.</p>`) + `<section class="box wide"><h2>Colour schemes</h2><p>Every scene can use any of these, and you can make your own. Pick one to dress this site in it.</p><div class="themes">${schemes.map((s, i) => `<button type="button" data-scheme="${i}" aria-pressed="${!i}"><img src="pictures/scheme-${slug(s.name)}.jpg" width="480" height="270" loading="lazy" alt="Knot Dance in the ${s.name} colours"><span class="swatch"></span>${s.name}</button>`).join('')}</div></section>`,
  Download: () => boxes('Download').replace('</table>', `</table><div class="row">${get}<a class="button" href="${GET}">Other versions</a></div>`),
  Use: () => boxes('Use'),
  Build: () => boxes('Build'),
  About: () => boxes('Privacy') + boxes('Licence') + box('GitHub', `<p>Source code, new versions, and the place to report a problem or share a scene.</p><a class="button" href="${REPO}">${REPO.replace('https://', '')}</a>`) + box('This site', '<p>It keeps no cookies and counts no visits. Your choice of colours stays in your browser. GitHub hosts the site and sees your address when you open it.</p>'),
};
const GROUPS = { Visuals: ['Home', 'Scenes', 'Colours'], 'Get started': ['Download', 'Use'], More: ['Build', 'About'] };
const nav = Object.entries(GROUPS).map(([g, all]) => `<b>${g}</b>` + all.map(t => `<a href="#${slug(t)}" title="${t}">${svg(icons[t])}<span>${t}</span></a>`).join('')).join('');
const body = Object.entries(PAGES).map(([t, make]) => `<div class="page" id="${slug(t)}" data-page="${t}">${make()}</div>`).join('\n');
if (Object.keys(sections).length) stop(`README.md has sections the site does not show: ${Object.keys(sections).join(', ')}. Give them a page in site/build.mjs`);

const brand = part(page, '<button id="brand"', '<div class="now">'), prev = part(page, '<button data-cmd="prev"', '<button id="auto"').trim(), auto = part(page, '<button id="auto"', '<button data-cmd="next"').trim().replace(' class="main"', ''), next = part(page, '<button data-cmd="next"', '</div>').trim();
const about1 = `A free music visualiser for Windows in the spirit of Milkdrop, with ${scenes.length} scenes, playlists, colour schemes, text, overlays and events. Early test versions for Android, Mac and Linux.`;
const head = (title, extra = '') => `<!doctype html>
<html lang="en-GB">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'; style-src 'self'; img-src 'self'; connect-src 'self'; base-uri 'none'; form-action 'none'">
<title>${title}</title>
<link rel="icon" href="/icon.svg" type="image/svg+xml">
<link rel="stylesheet" href="/style.css">
${extra}</head>`;
const site = head('Bloodmilk, a music visualiser for Windows', `<meta name="description" content="${about1}">
<link rel="canonical" href="${HOME}">
<meta property="og:type" content="website"><meta property="og:title" content="Bloodmilk"><meta property="og:description" content="${about1}"><meta property="og:url" content="${HOME}"><meta property="og:image" content="${HOME}pictures/${START.id}.jpg"><meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#20131a">
<script src="/live.js" defer></script>
<script src="/site.js" defer></script>
`) + `
<body>
<header>
  ${brand.trim()}
  <div class="now"><b id="scene">${esc(START.name)}</b><span id="left"></span></div>
  <div class="transport">${prev}${auto}${next}</div>
  <a class="button main get" href="${GET}">Download</a>
</header>
<nav id="tabs" aria-label="Pages"><span id="here"></span>${nav}</nav>
<main id="page">
${body}
</main>
<footer><span id="stats">${scenes.length} scenes, ${schemes.length} colour schemes</span><span><button type="button" id="motion" class="quiet" hidden>Stop the motion</button> <a href="${REPO}">GitHub</a>   Made by <a href="https://links.lukeharper.co.uk" target="_blank" rel="noopener">FlukieL</a></span></footer>
<canvas id="pour" aria-hidden="true"></canvas>
<div id="moo" role="status"></div>
</body>
</html>
`;

// ---- Write it all ----
mkdirSync(out, { recursive: true }); for (const f of readdirSync(out)) rmSync(join(out, f), { recursive: true, force: true });
cpSync(join(root, 'site/pictures'), join(out, 'pictures'), { recursive: true }); cpSync(join(root, 'assets/ui/thumbs'), join(out, 'thumbs'), { recursive: true }); cpSync(join(root, 'docs/settings.jpg'), join(out, 'settings.jpg'));
writeFileSync(join(out, 'index.html'), site);
writeFileSync(join(out, '404.html'), head('Not found, Bloodmilk') + `\n<body class="lost"><main><section class="box"><h2>There is nothing here</h2><p>The page may have moved.</p><a class="button main" href="/">Go to Bloodmilk</a></section></main></body>\n</html>\n`);
// The app's bar is made of buttons; here they are links, so they work in a new tab and without scripts.
writeFileSync(join(out, 'style.css'), read('assets/ui/style.css').replaceAll('nav button', 'nav a').replaceAll('[aria-selected=true]', '[aria-current=page]') + read('site/site.css'));
writeFileSync(join(out, 'site.js'), [`const SCHEMES = ${JSON.stringify(schemes)};`, part(panel, 'function el(', '\n}\n') + '\n}', read('site/site.js'), part(panel, '// ---- Click the logo ----', 'function draw()'), part(panel, 'const OWN = {', 'const system ='), part(panel, 'let going = null;', 'let toastTimer;'), 'begin();'].join('\n'));
// The scenes run in the page too. A browser's GLSL is close to the app's: only the top of common.glsl differs.
const swap = (text, pairs) => pairs.reduce((t, [a, b]) => t.includes(a) ? t.replace(a, b) : stop(`"${a}" is not in common.glsl any more; change site/build.mjs`), text);
const engine = {
  common: swap(read('assets/shaders/common.glsl'), [['#version 460', '#version 300 es\nprecision highp float; precision highp int; precision highp sampler2D;'], ['layout(set = 0, binding = 0, std140)', 'layout(std140)'], ['layout(set = 0, binding = 1) uniform sampler2D u_tex[8]', 'uniform sampler2D u_tex[3]'], ['layout(location = 0) in', 'in']]),
  ...Object.fromEntries(['blur', 'grade', 'blit'].map(f => [f, read(`assets/shaders/${f}.frag`)])),
  transitions: readdirSync(join(root, 'assets/transitions')).filter(f => f.endsWith('.glsl')).map(f => read('assets/transitions/' + f)),
};
mkdirSync(join(out, 'scenes')); for (const s of scenes) writeFileSync(join(out, `scenes/${s.id}.glsl`), read(`assets/scenes/${s.id}.glsl`));
writeFileSync(join(out, 'live.js'), `const ENGINE = ${JSON.stringify(engine)};\n` + read('site/live.js'));
const g = part(page, '<defs>', '</svg>'), drop = `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 256 256">${g.trim()}</svg>`;
writeFileSync(join(out, 'icon.svg'), drop);
console.log(`built ${out}: ${scenes.length} scenes, ${Object.keys(PAGES).length} pages`);
