// name: Lava Cells
// author: Bloodmilk
// tags: calm, retro
// kind: scene
// param: Blobs 0.6
// param: Heat 0.5
// param: Look: Changing, Lamp, Cells, Contours
// Soft blobs that meet and part. warp() remembers how loud each one's notes are, one column each, so they swell instead of jumping.
const int MOST = 12;
vec4 kept(int i) { return prev(vec2((float(i) + 0.5) / float(MOST), 0.02)); }
vec4 warp(vec2 uv) {
    if (uv.y > 0.1) return vec4(0.0);
    int i = int(uv.x * float(MOST)); vec4 d = kept(i); float x = 0.04 + 0.6 * float(i) / float(MOST);
    float e = 0.25 * (spectrum(x - 0.03) + spectrum(x) + spectrum(x + 0.03) + spectrum(x + 0.06));
    return vec4(mix(e, d.x, keep(0.955)), mix(BEAT, d.y, keep(0.90)), 0.0, 1.0);
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv), g = vec2(0.0), q = p + 0.025 * vec2(sin(p.y * 3.1 + TIME * 0.35), sin(p.x * 2.7 - TIME * 0.29)); // never quite round
    float f = 0.0, seed = 0.0, seedrim = 0.0, px = 2.0 / u_res.y, beat = kept(0).y; vec3 tint = vec3(0.0);
    int n = 4 + int(param(0) * 8.0);
    for (int i = 0; i < n; i++) {
        float k = float(i), h = hash(k + 3.0), loud = kept(i).x, r = 0.20 + 0.15 * hash(k) + 0.15 * loud, R = r * 1.9;
        vec2 o = vec2((fract(k * 0.618034 + 0.3) * 2.0 - 1.0) * ASPECT * 0.88 + 0.22 * sin(TIME * (0.11 + 0.08 * h) + k * 1.9), 1.12 * sin(TIME * (0.10 + 0.13 * h) + k * 2.4 + SEED * 9.0)), d = q - o;
        float x = dot(d, d) / (R * R); if (x >= 1.0) continue; // a blob ends, so the others do not shake with it
        float v = (1.0 - x) * (1.0 - x); f += v; g -= 4.0 * (1.0 - x) * d / (R * R); tint += pal(k * 0.17 + 0.012 * TIME) * v;
        float s = length(d - 0.22 * r * vec2(sin(TIME * 0.4 + k), cos(TIME * 0.33 + k * 2.0))) - r * (0.27 + 0.12 * loud); // the middle of a cell
        seed = max(seed, smoothstep(0.012, -0.012, s)); seedrim = max(seedrim, line(s, 0.012));
    }
    tint /= max(f, 1e-3); float slope = length(g), deep = (f - 0.5) / max(slope, 0.9), in1 = smoothstep(-px, px, deep), heat = 0.5 + param(1), low = 0.5 - 0.5 * p.y; // deep = distance inside the edge
    vec3 back = mix(pal(0.72) * 0.03, pal(0.62) * 0.10, low * low) + tint * smoothstep(0.0, 0.5, f) * 0.10 * heat;

    float pick = param(2), turn = TIME / 26.0 + SEED * 3.0, was = mod(floor(turn), 3.0), k = smoothstep(0.80, 1.0, fract(turn));
    vec3 mood = pick < 0.5 ? mix(vec3(equal(ivec3(was), ivec3(0, 1, 2))), vec3(equal(ivec3(mod(was + 1.0, 3.0)), ivec3(0, 1, 2))), k) : vec3(equal(ivec3(pick - 0.5), ivec3(0, 1, 2)));
    vec3 c = vec3(0.0);
    if (mood.x > 0.0) { // warm wax, lit by the lamp below
        float full = smoothstep(0.45, 1.5, f); vec3 u = normalize(vec3(-g * 0.30 * (1.0 - 0.6 * full), 1.0));
        vec3 wax = tint * (0.30 + 0.50 * low + 0.35 * max(dot(u, normalize(vec3(0.1, -0.8, 0.5))), 0.0)) * (0.55 + 0.75 * heat) + mix(tint, vec3(1.0), 0.4) * 0.30 * full * heat * low;
        wax += mix(tint, vec3(1.0), 0.6) * (0.50 * pow(max(dot(u, normalize(vec3(-0.45, 0.55, 0.75))), 0.0), 26.0) + 0.14 * exp(-max(deep, 0.0) * 26.0) * (1.0 + 1.5 * beat));
        c += mood.x * mix(back * 1.5, wax, in1);
    }
    if (mood.y > 0.0) { // clear cells with a skin and a middle
        vec3 a = back + in1 * tint * (0.10 + 0.05 * noise(q * 22.0) + 0.22 * exp(-max(deep, 0.0) * 9.0)) * heat;
        a += tint * line(deep, 0.006 + px) * (0.75 + 0.6 * beat) + tint * line(deep - 0.035, 0.007 + px) * 0.28 * in1;
        vec3 core = mix(tint.gbr, pal(0.35), 0.75); a = mix(a, core * 0.55 * heat, seed * 0.8 * in1) + core * seedrim * 0.45 * in1;
        c += mood.y * a;
    }
    if (mood.z > 0.0) { // a map of the same hills
        float band = f * 5.0 + 0.5, step1 = floor(band), w = max(slope * 5.0 * px, 0.02), t = fract(band), lines = smoothstep(1.6 * w, 0.6 * w, min(t, 1.0 - t));
        vec3 hill = pal(0.62 + 0.09 * step1 + 0.01 * TIME) * (0.035 + 0.075 * step1) * heat;
        c += mood.z * (mix(hill, mix(tint, vec3(1.0), 0.2) * (0.45 + 0.35 * beat), lines * smoothstep(0.02, 0.12, f)) + pal(0.72) * 0.015);
    }
    return vec4(c, 1.0);
}
