// Runs the app's own scene files in the page with WebGL 2, moving to made-up music.
// site/build.mjs puts ENGINE above this: the app's shaders, changed for the browser.
// The passes are the ones in src/gfx.blood, and the numbers below are its uniform block.
const RES = 0, TIME = 4, AUDIO = 8, SLOW = 12, BEAT = 16, PAL = 20, PARAM = 40, SEED = 48, EXTRA = 52, FLOATS = 84;

// What the app would hear from a relaxed band at 92 beats a minute: the same values as src/analysis.blood, without any sound.
// Levels swell instead of jumping, and only every second beat counts as one, so no scene gets restless.
function band() {
  const at = hz => Math.log(hz / 35) / Math.log(16000 / 35), bump = (x, c, w) => Math.exp(-(((x - c) / w) ** 2)), ease = (a, b, rate, dt) => a + (b - a) * (1 - Math.exp(-rate * dt));
  const CHORDS = [[55, 220, 262, 330], [44, 175, 220, 262], [65, 196, 262, 330], [49, 196, 247, 294]], TUNE = [1, 2, 3, 2, 1, 3, 2, 3];
  const s = { spectrum: new Float32Array(512), wave: new Float32Array(512), fast: [.4, .4, .4, .4], slow: [.4, .4, .4, .4], beat: 0, beats: 0 };
  let pos = 0, last = -1, time = 0, tone = 220, low = 110;
  s.update = dt => {
    time += dt; pos += dt * 92 / 60;
    const n = Math.floor(pos), b = pos - n, main = n % 2 === 0, full = .8 + .2 * Math.sin(pos * Math.PI / 32); // louder and quieter over 64 beats
    const chord = CHORDS[Math.floor(n / 8) % 4], note = chord[TUNE[n % 8]] * (n % 32 >= 16 ? 2 : 1);
    const kick = Math.exp(-b * 3) * full * (main ? 1 : .35), snare = main ? 0 : Math.exp(-b * 4) * full, hat = Math.exp(-(pos * 2 % 1) * 2.5) * full, bass = Math.exp(-(pos % 2) * .7) * full, lead = Math.exp(-b * 1.2) * (.6 + .4 * Math.sin(pos * .2) ** 2);
    tone = ease(tone, note, 2.5, dt); low = ease(low, chord[0] * 2, 4, dt); const [f0, f1] = s.fast;
    for (let i = 0; i < 512; i++) {
      const x = (i + .5) / 512, grain = .72 + .28 * Math.sin(i * .37 + time * 1.3) * Math.sin(i * .113 - time * .9);
      let v = .9 * kick * bump(x, .08, .07) + .7 * bass * (bump(x, at(chord[0] * 2), .03) + .5 * bump(x, at(chord[0] * 4), .025)) + grain * (.4 * snare * bump(x, .62, .22) + .35 * hat * bump(x, .88, .1) + .12);
      for (let h = 1; h < 5; h++) v += lead * .65 / h * bump(x, at(note * h), .016);
      for (let c = 1; c < 4; c++) v += .34 * bump(x, at(chord[c]), .016) + .18 * bump(x, at(chord[c] * 2), .014);
      v = Math.min(v, 1) ** .8; s.spectrum[i] = ease(s.spectrum[i], v, v > s.spectrum[i] ? 14 : 4, dt);
      const t = i / 24000, w = f => Math.sin(6.28318 * f * t);
      s.wave[i] = Math.max(-1, Math.min(1, .55 * f0 * w(52) + .3 * w(low) + .4 * f1 * (w(tone) + .4 * w(tone * 2))));
    }
    [.22 + .95 * kick + .25 * bass, .28 + .4 * lead + .25 * snare, .22 + .4 * hat + .3 * snare, .28 + .45 * kick + .15 * snare + .15 * lead].forEach((v, i) => { s.fast[i] = ease(s.fast[i], v, v > s.fast[i] ? 18 : 5, dt); s.slow[i] = ease(s.slow[i], v, 1.2, dt); });
    s.beat *= Math.exp(-4.5 * dt); if (n !== last) { last = n; if (main) { s.beat = .8; s.beats++; } }
  };
  for (let i = 0; i < 90; i++) s.update(1 / 60);
  return s;
}

// Starting values of a scene's sliders. src/scenes.blood reads the same lines.
const sliders = text => [...text.matchAll(/^\/\/ param: (.*)$/gm)].map(([, v]) => v.includes(':') ? 0 : +(v.match(/ (\d+) from \d+ to \d+\s*$/) || v.match(/ ([\d.]+)\s*$/) || [0, .5])[1]);

// Gives nothing back when this browser cannot run the scenes. `lost` is called when it stops being able to.
function makeLive(canvas, lost) {
  const gl = canvas.getContext('webgl2', { alpha: false, antialias: false, depth: false, powerPreference: 'high-performance', failIfMajorPerformanceCaveat: true });
  if (!gl || !gl.getExtension('EXT_color_buffer_float') && !gl.getExtension('EXT_color_buffer_half_float')) return null;
  const slowly = gl.getExtension('KHR_parallel_shader_compile'), u = new Float32Array(FLOATS), sound = band(), scenes = new Map(), slow = new Set();
  const block = gl.createBuffer(); gl.bindBufferBase(gl.UNIFORM_BUFFER, 0, block); gl.bufferData(gl.UNIFORM_BUFFER, u.byteLength, gl.DYNAMIC_DRAW); gl.bindVertexArray(gl.createVertexArray());
  const set = (at, ...v) => u.set(v, at);

  // ---- Programs ----
  const shader = (kind, text) => { const s = gl.createShader(kind); gl.shaderSource(s, text); gl.compileShader(s); return s; };
  const vertex = shader(gl.VERTEX_SHADER, `#version 300 es
    uniform float flip; out vec2 v_uv;
    void main() { v_uv = vec2((gl_VertexID << 1) & 2, gl_VertexID & 2); gl_Position = vec4((v_uv * 2.0 - 1.0) * vec2(1.0, flip), 0.0, 1.0); }`);
  async function program(text) {
    const p = gl.createProgram(), f = shader(gl.FRAGMENT_SHADER, ENGINE.common + '\n' + text); gl.attachShader(p, vertex); gl.attachShader(p, f); gl.linkProgram(p);
    while (slowly && !gl.isContextLost() && !gl.getProgramParameter(p, slowly.COMPLETION_STATUS_KHR)) await new Promise(r => setTimeout(r, 30)); // the page stays quick meanwhile
    if (!gl.getProgramParameter(p, gl.LINK_STATUS)) throw new Error(gl.getShaderInfoLog(f) || gl.getProgramInfoLog(p) || 'lost');
    gl.useProgram(p); gl.uniformBlockBinding(p, gl.getUniformBlockIndex(p, 'Block'), 0); gl.uniform1iv(gl.getUniformLocation(p, 'u_tex'), [0, 1, 2]);
    gl.deleteShader(f); return { p, flip: gl.getUniformLocation(p, 'flip') };
  }
  const entry = (text, name) => program(`${text}\nvoid main() { o_color = ${name}(v_uv); }`);
  function load(id) {
    if (!scenes.has(id)) scenes.set(id, (async () => {
      const r = await fetch(`scenes/${id}.glsl`); if (!r.ok) throw new Error(`${id}: ${r.status}`);
      const text = await r.text(), [comp, warp] = await Promise.all([entry(text, 'comp'), text.includes('vec4 warp(') && entry(text, 'warp')]);
      return { id, comp, warp, params: sliders(text) };
    })());
    return scenes.get(id).catch(e => { scenes.delete(id); throw e; }); // a lost connection may be back next time
  }
  const passes = Promise.all([program(ENGINE.blur), program(ENGINE.grade), program(ENGINE.blit)]);
  const changes = []; // transitions, as they get ready
  const more = async () => { for (const text of ENGINE.transitions) try { await new Promise(r => setTimeout(r, 400)); changes.push({ params: sliders(text), pipe: await program(`vec3 from(vec2 uv) { return texture(u_tex[0], uv).rgb; }\nvec3 to(vec2 uv) { return texture(u_tex[2], uv).rgb; }\n${text}\nvoid main() { o_color = vec4(max(transition(v_uv, PROGRESS), 0.0), 1.0); }`) }); } catch (e) { console.warn(e); } };

  // ---- Pictures ----
  function texture(w, h, inside, kind, data) {
    const t = gl.createTexture(); gl.activeTexture(gl.TEXTURE0); gl.bindTexture(gl.TEXTURE_2D, t); gl.texImage2D(gl.TEXTURE_2D, 0, inside, w, h, 0, inside === gl.R16F ? gl.RED : gl.RGBA, kind, data);
    for (const [k, v] of [[gl.TEXTURE_MIN_FILTER, gl.LINEAR], [gl.TEXTURE_MAG_FILTER, gl.LINEAR], [gl.TEXTURE_WRAP_S, gl.CLAMP_TO_EDGE], [gl.TEXTURE_WRAP_T, gl.CLAMP_TO_EDGE]]) gl.texParameteri(gl.TEXTURE_2D, k, v);
    return t;
  }
  function target(w, h) {
    const t = { w, h, tex: texture(w, h, gl.RGBA16F, gl.HALF_FLOAT, null), fb: gl.createFramebuffer() };
    gl.bindFramebuffer(gl.FRAMEBUFFER, t.fb); gl.framebufferTexture2D(gl.FRAMEBUFFER, gl.COLOR_ATTACHMENT0, gl.TEXTURE_2D, t.tex, 0); gl.clearColor(0, 0, 0, 0); gl.clear(gl.COLOR_BUFFER_BIT); return t;
  }
  const free = t => { if (t) { gl.deleteFramebuffer(t.fb); gl.deleteTexture(t.tex); } };
  const none = texture(1, 1, gl.RGBA8, gl.UNSIGNED_BYTE, new Uint8Array(4)), heard = texture(512, 4, gl.R16F, gl.FLOAT, new Float32Array(2048));
  function pass(to, pipe, tex, w, h) {
    gl.bufferSubData(gl.UNIFORM_BUFFER, 0, u); gl.bindFramebuffer(gl.FRAMEBUFFER, to ? to.fb : null); gl.viewport(0, 0, w, h); gl.useProgram(pipe.p); gl.uniform1f(pipe.flip, to ? 1 : -1);
    for (let i = 0; i < 3; i++) { gl.activeTexture(gl.TEXTURE0 + i); gl.bindTexture(gl.TEXTURE_2D, i === 1 && tex[1] === undefined ? heard : tex[i] || none); }
    gl.drawArrays(gl.TRIANGLES, 0, 3);
  }

  // ---- A frame ----
  let cast = [], w = 0, h = 0, main = null, bloom = [], engine = null, change = null, moved = 0, time = 20 + Math.random() * 200, frame = 0;
  const size = (w, h) => set(RES, w, h, w / h, frame % 1e6);
  const actor = s => ({ s, age: 0, seed: [0, 0, 0, 0].map(Math.random), feed: [], flip: 0, out: null });
  const leave = a => [...a.feed, a.out].forEach(free);
  const settle = () => { if (cast.length > 1) leave(cast.shift()); change = null; };
  // Sharpness steps down on slow machines: a share of the full size.
  const STEPS = [1, .8, .62, .48, .36]; let level = 0, times = [], poor = 0;
  function resize() {
    const box = canvas.getBoundingClientRect(), ratio = Math.min(devicePixelRatio || 1, 2), full = Math.min(1, Math.sqrt(1920 * 1080 / Math.max(box.width * box.height * ratio * ratio, 1))), k = ratio * full;
    const cw = Math.max(16, Math.round(box.width * k)), ch = Math.max(16, Math.round(box.height * k)); if (canvas.width !== cw || canvas.height !== ch) { canvas.width = cw; canvas.height = ch; }
    const nw = Math.max(8, Math.round(cw * STEPS[level])), nh = Math.max(8, Math.round(ch * STEPS[level])); if (nw === w && nh === h) return;
    w = nw; h = nh; free(main); bloom.forEach(free); main = target(w, h); bloom = [0, 1].map(() => target(Math.max(8, w >> 2), Math.max(8, h >> 2)));
  }
  function play(a, dt) {
    a.age += dt;
    if (!a.out || a.out.w !== w || a.out.h !== h) {
      free(a.out); a.out = target(w, h);
      if (a.s.warp) { const old = a.feed; a.feed = [target(w, h), target(w, h)]; set(EXTRA, 1, 0, 0, 0); if (old.length) pass(a.feed[a.flip], engine[2], [old[a.flip].tex], w, h); old.forEach(free); } // trails stay when the size changes
    }
    for (let i = 0; i < 8; i++) u[PARAM + i] = a.s.params[i] || 0;
    set(SEED, ...a.seed); u[TIME + 2] = a.age; u[TIME + 3] = 0; size(w, h); let feed = null;
    if (a.s.warp) { const to = 1 - a.flip; pass(a.feed[to], a.s.warp, [a.feed[a.flip].tex], w, h); a.flip = to; feed = a.feed[to].tex; }
    pass(a.out, a.s.comp, [feed], w, h);
  }
  function draw(dt) {
    resize(); time = (time + dt) % 1000; frame++; sound.update(dt);
    const data = new Float32Array(2048); data.set(sound.spectrum); data.set(sound.wave, 512); gl.activeTexture(gl.TEXTURE1); gl.bindTexture(gl.TEXTURE_2D, heard); gl.texSubImage2D(gl.TEXTURE_2D, 0, 0, 0, 512, 4, gl.RED, gl.FLOAT, data);
    set(TIME, time, dt); set(AUDIO, ...sound.fast); set(SLOW, ...sound.slow); set(BEAT, sound.beat, sound.beats % 4096, 0, 1);
    for (const a of cast) play(a, dt);
    let shown = cast[0].out;
    if (cast.length > 1) {
      moved += dt / 1.5;
      if (moved >= 1 || !change) { settle(); shown = cast[0].out; }
      else { for (let i = 0; i < 8; i++) u[PARAM + i] = change.params[i] || 0; u[TIME + 3] = moved; pass(main, change.pipe, [cast[0].out.tex, undefined, cast[1].out.tex], w, h); shown = main; }
    }
    const [blur, grade] = engine, [b0, b1] = bloom;
    for (const [to, from, ...way] of [[b0, shown, 1, 0, .55], [b1, b0, 0, 1, -1], [b0, b1, 2.5, 0, -1], [b1, b0, 0, 2.5, -1]]) { set(EXTRA, ...way, 0); pass(to, blur, [from.tex], b0.w, b0.h); }
    size(canvas.width, canvas.height); set(EXTRA, .5, 0, 1, 1, 1, 0, .25, 0, .3, 0, .1, 1); // the app's own starting look
    pass(null, grade, [shown.tex, b1.tex], canvas.width, canvas.height);
  }
  // Watches the frame rate. Below 40 it draws smaller, and a scene that still crawls gets its picture back.
  function pace(gap) {
    if (cast.length > 1 || cast[0].age < .7 || gap > 1) { times = []; return; }
    times.push(gap); if (times.length < 30) return;
    const mean = times.reduce((a, b) => a + b) / times.length; times = [];
    if (mean > 1 / 40 && level < STEPS.length - 1) level++;
    else if (mean > 1 / 18) { if (++poor > 1) { poor = 0; slow.add(cast[0].s.id); on = false; lost(slow.size > 2); } } else poor = 0;
  }

  // ---- What the page uses ----
  let on = false, asked = 0, last = 0, turn = 0;
  function tick(now) {
    asked = 0; if (!on || !engine || !cast.length || document.hidden || !canvas.offsetParent || !seen) return;
    asked = requestAnimationFrame(tick);
    const gap = (now - last) / 1000; if (gap < .0095) return; // fast displays do not need more: 60 to 100 a second, always a whole number of theirs
    last = now; draw(Math.min(gap, .05)); pace(gap);
  }
  const wake = () => { if (!asked) { last = performance.now(); times = []; asked = requestAnimationFrame(tick); } };
  let seen = true; new IntersectionObserver(e => { seen = e.at(-1).isIntersecting; if (seen) wake(); }).observe(canvas);
  document.addEventListener('visibilitychange', wake);
  canvas.addEventListener('webglcontextlost', () => { on = false; lost(true); });
  return {
    wake,
    colours(list) { for (let i = 0; i < 5; i++) { const c = list[i % list.length]; set(PAL + i * 4, ...[1, 3, 5].map(k => parseInt(c.slice(k, k + 2), 16) / 255), 1); } },
    ready: id => { if (!slow.has(id)) load(id).catch(() => {}); },
    stop() { on = false; turn++; },
    // True once the scene is on screen, false when it has to be a picture.
    async show(id, instant) {
      const mine = ++turn; if (slow.has(id)) return false;
      try {
        const s = await load(id), first = !engine; engine = await passes; if (mine !== turn) return false;
        if (first) setTimeout(more, 1500);
        settle(); if (instant() && cast.length) leave(cast.pop());
        cast.push(actor(s)); if (cast.length > 1) { moved = 0; change = changes[Math.floor(Math.random() * changes.length)] || null; }
        level = Math.max(0, level - 1); poor = 0; on = true; wake(); return true;
      } catch (e) { if (!gl.isContextLost()) console.warn(id, e); return false; }
    },
  };
}
