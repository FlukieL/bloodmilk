// name: Jelly Drift
// author: Bloodmilk
// tags: calm, dreamy, playful
// param: Number 0.5
// param: Glow 0.5
// param: Kind: Mixed, Moon, Compass, Lantern
// A few jellyfish in deep water. warp() remembers how loud each one's notes are, one column each, so they swell and dim softly.
const int MOST = 10;
vec4 kept(int i) { return prev(vec2((float(i) + 0.5) / float(MOST), 0.02)); }
vec4 warp(vec2 uv) {
    if (uv.y > 0.1) return vec4(0.0);
    int i = int(uv.x * float(MOST)); vec4 d = kept(i); float x = 0.05 + 0.5 * hash(float(i) + 3.0);
    float e = 0.25 * (spectrum(x - 0.03) + spectrum(x) + spectrum(x + 0.03) + spectrum(x + 0.06));
    return vec4(mix(e, d.x, keep(0.95)), mix(BEAT, d.y, keep(0.88)), 0.0, 1.0);
}
// Adds one jellyfish to c. q is measured in bells, soft is how blurred its edges are.
vec3 jelly(vec3 c, vec2 q, float f, int kind, float loud, float beat, float soft, float dim) {
    if (abs(q.x) > 2.4 || q.y > 2.2 || q.y < -4.6) return c;
    float k = hash(f + 3.0), swim = TIME * (1.3 + 0.5 * k) + f * 2.0, push = 0.5 + 0.5 * sin(swim); push *= push; // slow to open, quick to close
    vec3 tint = pal(k + 0.02 * TIME), pale = mix(tint, vec3(1.0), 0.45), low = pal(k + 0.22 + 0.02 * TIME);
    float wide = (kind == 3 ? 0.74 : 1.04) - 0.15 * push + 0.10 * loud, tall = (kind == 1 ? 0.66 : kind == 2 ? 0.80 : 1.08) + 0.13 * push;
    vec2 b = q / vec2(wide, tall); float r = length(b), light = (0.45 + 1.1 * loud + 0.25 * beat) * dim;
    c += tint * exp(-max(r - 0.85, 0.0) * 3.2) * smoothstep(2.2, 1.2, r) * 0.20 * param(1) * (0.4 + 2.0 * loud) * dim;
    float d = -q.y - 0.05; // how far below the bell
    if (d > 0.0) {
        float far = kind == 1 ? 1.3 : kind == 2 ? 3.6 : 2.4;
        for (int t = 0; t < 8; t++) { // fine threads: each wave of the bell runs down them
            float g = (float(t) - 3.5) / 3.5, reach = far * (0.65 + 0.35 * hash(f * 3.0 + float(t)));
            float x = g * wide * 0.88 * (1.0 - 0.10 * d) + (0.05 + 0.055 * d) * sin(d * 2.1 - swim + g * 1.4) * smoothstep(0.0, 0.7, d);
            c += low * line(q.x - x, 0.014 + soft * 0.6) * smoothstep(reach, reach * 0.2, d) * smoothstep(0.0, 0.12, d) * 0.55 * light;
        }
        int arms = kind == 2 ? 4 : 3; float end = kind == 1 ? 1.1 : kind == 2 ? 2.7 : 1.5;
        for (int t = 0; t < arms; t++) { // frilly arms from the middle
            float g = float(t) - 0.5 * float(arms - 1), x = g * 0.17 * (1.0 + 0.25 * d) + 0.10 * d * sin(d * 1.7 - swim + 0.8 * g + 0.6);
            float w = (0.075 + 0.028 * sin(d * 13.0 - swim * 1.5 + g * 2.0)) * smoothstep(end, 0.1, d) + 0.002, e = abs(q.x - x);
            c = mix(c, pale * (0.30 + 0.35 * e / w) * light, 0.55 * smoothstep(w + 0.012 + soft, w - 0.012 - soft, e) * smoothstep(end, end * 0.6, d));
        }
    }
    float lip = -0.20 + 0.16 * b.x * b.x + 0.022 * cos(b.x * 24.0), bell = smoothstep(1.0 + soft, 0.985 - soft, r) * smoothstep(lip - 0.02 - soft, lip + 0.02 + soft, b.y);
    if (bell > 0.0) {
        float turn = asin(clamp(b.x / sqrt(max(1.0 - b.y * b.y, 0.04)), -1.0, 1.0)), rim = pow(min(r, 1.0), 7.0); // turn = how far round the bell
        float edge = exp(-max(b.y - lip, 0.0) * 9.0), top = smoothstep(-0.3, 1.0, b.y);
        vec3 body = tint * (0.16 + 0.22 * top + 0.75 * rim + 0.40 * edge);
        if (kind == 1) { // four rings, seen from a little above
            vec2 o = abs(vec2(b.x, (b.y - 0.38) * 1.7)) - vec2(0.27, 0.25); body += pale * line(length(o) - 0.16, 0.028 + soft) * 0.75;
        } else if (kind == 2) body = mix(body, low * 0.75, smoothstep(0.25, 0.75, cos(turn * 11.0)) * smoothstep(0.98, 0.45, b.y) * 0.65); // stripes
        else { // little lights that climb its ribs
            float rib = pow(0.5 + 0.5 * cos(turn * 10.0), 14.0), dot1 = smoothstep(0.55, 1.0, cos((b.y - TIME * 0.10) * 34.0));
            body += pale * rib * (0.10 + 1.3 * dot1 * (0.35 + loud)) + low * exp(-dot(b - vec2(0.0, 0.15), b - vec2(0.0, 0.15)) * 9.0) * (0.6 + 1.2 * loud);
        }
        body += pale * 0.5 * exp(-dot((b - vec2(-0.38, 0.62)) * vec2(2.2, 5.0), (b - vec2(-0.38, 0.62)) * vec2(2.2, 5.0))); // a shine
        c = mix(c, c * 0.35 + body * light * 1.5, bell * 0.92);
    }
    return c;
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); float up = 0.5 + 0.5 * p.y, px = 2.0 / u_res.y; vec3 c = mix(pal(0.75) * 0.025, pal(0.6) * 0.16, up * up);
    float ray = p.x * 1.5 + p.y * 0.55; c += pal(0.4) * smoothstep(0.35, 0.95, noise(vec2(ray * 1.5 + TIME * 0.05, TIME * 0.04)) * 0.7 + noise(vec2(ray * 4.0 - TIME * 0.06, 9.0)) * 0.3) * up * up * (0.10 + 0.08 * u_slow.x);
    for (int l = 0; l < 2; l++) { // specks sink slowly
        float m = 2.6 + 2.0 * float(l); vec2 g = p * m + vec2(0.4 * sin(TIME * 0.2 + float(l)), TIME * (0.16 + 0.10 * float(l))), id = floor(g); vec2 o = fract(g) - 0.5 - 0.6 * (hash2(id + 7.0 * float(l)) - 0.5);
        c += pal(0.3) * exp(-dot(o, o) * (5200.0 / (m * m))) * step(0.62, hash(id + 3.0)) * (0.07 + 0.10 * hash(id));
    }
    int n = 3 + int(param(0) * 7.0), pick = int(param(2) + 0.5);
    for (int i = 0; i < n; i++) { // the far ones first, small and dim
        float f = float(i), near = (f + 0.5) / float(n), size = mix(0.14, 0.42, near * near) * (0.85 + 0.3 * hash(f + 8.0)), k = hash(f + 5.0); vec4 heard = kept(i);
        float swim = TIME * (1.3 + 0.5 * hash(f + 3.0)) + f * 2.0, climb = fract(TIME * mix(0.012, 0.024, near) * (0.8 + 0.4 * k) + f * 0.5698403 + 0.35);
        vec2 at = vec2((fract(f * 0.7548777 + 0.45) - 0.5) * 1.8 * ASPECT + 0.10 * sin(TIME * 0.23 + f), mix(-1.0 - 1.5 * size, 1.0 + 4.6 * size, climb) - 0.10 * size * cos(swim - 0.5)); // each push lifts it
        vec2 q = rot(0.22 * sin(TIME * 0.31 + f * 1.7)) * (p - at) / size;
        c = jelly(c, q, f, pick > 0 ? pick : 1 + i % 3, heard.x, heard.y, px / size + 0.05 * (1.0 - near) * (1.0 - near), mix(0.45, 1.0, near));
    }
    return vec4(c, 1.0);
}
