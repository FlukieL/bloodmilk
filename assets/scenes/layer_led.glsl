// name: LED Panel
// author: Bloodmilk
// kind: layer
// frame: 2.4 1
// solid: yes
// feedback: on
// param: Dots 0.4
// param: Peaks 0.7
// A panel of small lamps showing the spectrum, with peaks that hang and fall.
vec4 warp(vec2 uv) { float now = clamp(spectrum(0.02 + 0.85 * uv.x) * 0.95, 0.0, 1.0); vec2 old = prev(uv).rg; return vec4(max(now, old.r - 0.006 * STEP), max(now, old.g - 0.035 * STEP), 0.0, 1.0); }
vec4 comp(vec2 uv) {
    vec2 p = centre(uv), size = vec2(1.2, 0.5); float px = 2.0 / u_res.y; vec2 b = abs(p) - size + 0.04; float d = length(max(b, 0.0)) + min(max(b.x, b.y), 0.0) - 0.04, body = smoothstep(px, -px, d);
    float rows = floor(10.0 + 20.0 * param(0)), cell = 0.92 / rows, cols = floor(2.32 / cell); vec2 q = vec2(p.x + cols * cell * 0.5, p.y + 0.46) / cell, i = floor(q); vec3 c = vec3(0.012);
    if (i.x >= 0.0 && i.x < cols && i.y >= 0.0 && i.y < rows) {
        vec2 v = prev(vec2((i.x + 0.5) / cols, 0.5)).rg * rows; float on = step(i.y + 0.5, max(v.g, 0.6)), peak = step(abs(i.y - floor(v.r)), 0.1) * step(1.0, v.r) * param(1), l = length(fract(q) - 0.5), dot_ = smoothstep(0.40, 0.40 - px / cell * 1.5, l); vec3 ink = pal(0.05 + 0.75 * i.y / rows);
        c += ink * (dot_ * (0.045 + 1.35 * on) + 0.25 * on * exp(-l * 3.0)) + mix(ink, vec3(1.0), 0.6) * dot_ * peak * 1.3;
    }
    return vec4(c * body, body * 0.92);
}
