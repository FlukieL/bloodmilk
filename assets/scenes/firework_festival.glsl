// name: Firework Festival
// author: Bloodmilk
// tags: bright, energetic, elegant
// param: Amount 0.6
// param: Size 0.5
// param: Trails 0.5
// Shells over a town and a lake. A shell can have hundreds of sparks, because every pixel works out which
// one spark of each ring points its way and draws only that. The bottom of warp's picture is never seen, so
// it remembers the shells there: one column each, with age (a coarse and a fine part), strength and number.
const int MANY = 10, CALM = 4; // the first four go up by themselves, the rest burst on beats
const float SHORE = -0.52, LIFE = 3.6;
vec4 shell(int i) { return prev(vec2((float(i) + 0.5) / float(MANY), 0.95)); }
float rise(int i) { return i < CALM ? 1.1 : 0.0; }
vec2 place(int i, vec4 s) { vec2 h = hash2(vec2(s.w * 1.37 + 3.0, float(i) * 5.1)); float n = i < CALM ? (float(i) + h.x) / float(CALM) : h.x; return vec2((n * 2.0 - 1.0) * 0.86 * ASPECT, 0.02 + 0.66 * h.y); }
float seed(int i, vec4 s) { return hash(s.w * 3.71 + float(i) * 17.3); }
vec4 recall(int i) {
    vec4 s = shell(i); float f = float(i);
    if (s.w < 0.5) return i < CALM ? vec4(floor(hash(f + 2.0) * 3.0 * 64.0) / 64.0, 0.0, 0.7, 1.0 + floor(hash(f + SEED) * 300.0)) : vec4(9.0, 0.0, 0.0, 1.0);
    float age = s.x + s.y / 64.0 + DT;
    if (i < CALM) { if (age > rise(i) + LIFE + 2.5 * (1.0 - param(0)) * hash(s.w + f)) return vec4(0.0, 0.0, 0.55 + 0.45 * min(u_slow.w * 1.5, 1.0), mod(s.w, 900.0) + 1.0); }
    else if (int(mod(BEATS, float(MANY - CALM))) == i - CALM && s.w != mod(BEATS, 900.0) + 2.0) return vec4(0.0, 0.0, hash(BEATS + 0.3) < 0.25 + param(0) ? 0.6 + 0.6 * min(BASS, 1.0) : 0.0, mod(BEATS, 900.0) + 2.0);
    age = min(age, 9.0); return vec4(floor(age * 64.0) / 64.0, fract(age * 64.0), s.zw);
}
vec4 warp(vec2 uv) {
    if (uv.y > 0.90) return recall(int(uv.x * float(MANY)));
    vec2 p = centre(uv); if (p.y < SHORE - 0.05) return vec4(0.0);
    vec4 was = prev(uv + vec2(0.00012, -0.0002) * STEP); float stay = was.a; // alpha: how long the sparks here glow
    vec3 old = max(was.rgb * keep(mix(0.86, 0.975, stay)) - 0.0012 * STEP, 0.0), c = vec3(0.0); float glow = 0.0;
    for (int i = 0; i < MANY; i++) {
        vec4 s = shell(i); float t = s.x + s.y / 64.0 - rise(i); if (s.w < 0.5 || s.z < 0.01 || t > LIFE) continue;
        vec2 o = place(i, s); float k = seed(i, s), k2 = fract(k * 37.7), size = (0.30 + 0.62 * param(1)) * (0.65 + 0.6 * k2) * (0.75 + 0.35 * s.z); vec3 ink = pal(k * 3.0), ink2 = pal(k * 3.0 + 0.2 + 0.4 * k2);
        if (t < 0.0) { // on its way up, with a wobbling tail
            float g = -t / rise(i); vec2 q = vec2(o.x + (k - 0.5) * 0.35 * g * g + 0.006 * sin(t * 34.0), mix(o.y, SHORE, g * g)), d = p - q; d.y -= clamp(d.y, -0.035 * g, 0.0);
            c = max(c, (ink * 0.4 + vec3(1.0, 0.75, 0.45)) * exp(-dot(d, d) * 60000.0) * 1.1); glow = max(glow, 0.35 * step(0.02, exp(-dot(d, d) * 60000.0))); continue;
        }
        if (length(p - o) > size * 1.15 + 0.32) continue;
        int kind = int(k * 5.99); // 0 and 1 peony, 2 willow, 3 ring in a ball, 4 palm, 5 crackle
        float drag = kind == 2 ? 2.0 : 3.0, life = kind == 2 ? LIFE : kind == 4 ? 2.6 : 2.3 + 0.5 * k2, b = max(t - DT, 0.0), fall = kind == 2 ? 0.105 : kind == 4 ? 0.10 : 0.055, dim = max(1.0 - t / life, 0.0);
        vec2 q = p - o + vec2(0.0, fall * t * t); float r = length(q), turn = atan(q.y, q.x) / TAU + 0.5, far = 1.0 - exp(-drag * t), near = 1.0 - exp(-drag * b);
        c = max(c, (ink * 0.5 + 0.8) * exp(-t * 16.0) * exp(-r * r * 90.0) * 2.2 * s.z);
        if (dim <= 0.0 || r > size * far * 1.12 + 0.015) continue; // outside the ball, which is most of the sky
        int rings = kind == 4 ? 2 : 7; float each_ = kind == 4 ? 11.0 : 30.0 + floor(10.0 * k2);
        for (int j = 0; j < rings; j++) {
            float f = float(j), a = turn * each_ + f * 0.37 + k * 7.0, id = mod(floor(a), each_); vec2 h = hash2(vec2(id + f * 41.0, s.w + float(i) * 13.0));
            float z = (f + h.x) / float(rings), v = kind == 3 ? (j < 3 ? 1.0 : 0.62 * sqrt(1.0 - z * z)) : kind == 4 ? 0.8 + 0.3 * h.x : sqrt(1.0 - z * z * 0.97) * (0.94 + 0.10 * h.y); // a ball seen from the side
            float w = (floor(a) + 0.5 + 0.55 * (h.y - 0.5) - f * 0.37 - k * 7.0) / each_ * TAU - PI; vec2 dir = vec2(cos(w), sin(w)); float along = dot(q, dir), hi = v * size * far, lo = v * size * near;
            float d = length(vec2(dir.x * q.y - dir.y * q.x, along - clamp(along, lo, hi))), wide = kind == 4 ? 0.0060 : 0.0036, spark = exp(-d * d / (wide * wide)); if (spark < 0.01) continue;
            vec3 tint = kind == 2 ? mix(vec3(1.0, 0.62, 0.25), ink, 0.35) : kind == 3 && j > 2 ? ink2 : kind == 1 ? mix(ink, ink2, smoothstep(0.25, 0.9, t)) : kind == 5 ? mix(ink, vec3(1.0, 0.9, 0.7), smoothstep(0.4, 1.0, t)) : ink;
            float tw = kind == 5 && t > 0.7 ? 2.2 * step(0.72, hash(id + f * 31.0 + floor(TIME * 24.0) * 1.7)) : 1.0 + 0.5 * step(0.8, hash(id + f * 7.0 + floor(TIME * 18.0))) * step(0.9, t);
            c = max(c, (tint + 0.25 + 0.8 * exp(-t * 5.0)) * spark * pow(dim, 0.8) * tw * 1.35 * s.z); if (spark > 0.15) glow = max(glow, kind == 2 ? 0.95 : kind == 4 ? 0.85 : kind == 5 ? 0.15 : 0.55);
        }
    }
    bool fresh = luma(c) > luma(old); return vec4(min(max(old, c), 5.0), fresh ? clamp(glow * (0.55 + 0.9 * param(2)), 0.0, 1.0) : stay);
}
vec3 light(vec2 p, float smoke) { // the shells light their own smoke
    vec3 c = vec3(0.0);
    for (int i = 0; i < MANY; i++) { vec4 s = shell(i); float t = s.x + s.y / 64.0 - rise(i); if (t < 0.0 || t > 2.6 || s.w < 0.5) continue; vec2 d = p - place(i, s) - vec2(0.03 * t, 0.0); c += (pal(seed(i, s) * 3.0) + 0.08) * s.z * exp(-t * 1.6) * (exp(-dot(d, d) * (9.0 / (1.0 + t))) * smoke * 0.55 + 0.045 * exp(-dot(d, d) * 0.9)); }
    return c;
}
vec3 scene(vec2 p, vec3 lit, float px) {
    vec3 c = pal(0.62) * mix(0.050, 0.008, smoothstep(SHORE, 0.7, p.y)) + lit; vec2 s = p * 42.0, i = floor(s); float k = hash(i);
    c += step(0.955, k) * exp(-dot(fract(s) - 0.5, fract(s) - 0.5) * 70.0) * 0.25 * smoothstep(-0.2, 0.4, p.y);
    c += prev(uncentre(p)).rgb;
    // The far shore: roofs with a few windows, and a bridge with lamps.
    float x = p.x * 15.0, id = floor(x), h = 0.03 + 0.13 * hash(id) * hash(id + 9.0) + 0.05 * smoothstep(0.3, 1.2, abs(p.x) / ASPECT * 1.6), y = p.y - SHORE;
    float roof = smoothstep(px, -px, y - h - (hash(id + 4.0) > 0.7 ? 0.03 * (1.0 - abs(fract(x) * 2.0 - 1.0)) : 0.0)); c = mix(c, pal(0.62) * 0.006 + lit * 0.10, roof);
    vec2 w = vec2(fract(x) * 5.0, y * 62.0), wi = floor(w), wf = abs(fract(w) - 0.5); c += mix(pal(0.2), vec3(1.0, 0.7, 0.4), 0.5) * roof * step(y, h - 0.012) * step(0.012, y) * step(0.62, hash(wi + id * 7.0)) * smoothstep(0.38, 0.22, max(wf.x, wf.y)) * (0.22 + 0.7 * spectrum(hash(id + 2.0) * 0.7 + 0.03));
    float lamp = abs(fract(p.x * 5.0) - 0.5) / 5.0; c += mix(pal(0.25), vec3(1.0, 0.8, 0.5), 0.5) * exp(-(lamp * lamp + (y - 0.012) * (y - 0.012)) * 26000.0) * (0.7 + 0.8 * BEAT);
    return c;
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); float px = 1.5 / u_res.y;
    if (p.y > SHORE) return vec4(scene(p, light(p, 0.25 + 1.1 * noise(p * 3.2 + vec2(TIME * 0.05, 0.0)) * noise(p * 7.0 - 3.0)), px), 1.0);
    float down = SHORE - p.y, wave_ = (noise(vec2(p.x * 9.0 / (0.25 + down * 2.0), down * 70.0 / (0.3 + down * 1.6) - TIME * 1.4)) - 0.5) + 0.6 * (noise(vec2(p.x * 26.0, down * 95.0 + TIME * 2.2)) - 0.5);
    vec2 m = vec2(p.x + wave_ * (0.012 + 0.10 * down), SHORE + down * 1.9 + abs(wave_) * 0.10 * (0.2 + down)); vec3 c = scene(m, light(m, 0.5), px * 3.0) * (0.72 - 0.55 * down);
    c += light(vec2(p.x, 0.1), 0.0) * smoothstep(0.32, 0.5, wave_) * 1.6; // glints
    return vec4(c, 1.0);
}
vec2 path(float t) { float x = mix(-0.78, 0.78, t) * ASPECT; return vec2(x, -0.18 + 0.10 * cos(x * 0.9)); }
