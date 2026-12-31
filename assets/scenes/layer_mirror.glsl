// name: Mirror Bars
// author: Bloodmilk
// kind: layer
// frame: 2.4 1
// param: Bars 0.5
// param: Height 0.6
// param: Round 0.7
// The spectrum as rounded bars that grow up and down from a middle line, low sounds in the centre.
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); float n = floor(10.0 + 26.0 * param(0)), w = 1.18 / n, i = floor(abs(p.x) / w), px = 2.0 / u_res.y; if (i >= n) return vec4(0.0);
    float h = w * 0.36 + spectrum(0.02 + 0.8 * i / n) * 0.75 * param(1) * (1.0 - 0.35 * i / n), r = w * 0.36 * param(2);
    vec2 q = abs(vec2(abs(p.x) - (i + 0.5) * w, p.y)) - vec2(w * 0.36, min(h, 0.48)) + r; float d = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - r;
    float k = smoothstep(px, -px, d), glow = exp(-max(d, 0.0) * 40.0) * 0.18;
    return vec4(pal(i / n * 0.6 + abs(p.y) * 0.5 + TIME * 0.03) * (k * (0.75 + abs(p.y) * 1.2) + glow), clamp(k + glow, 0.0, 1.0));
}
