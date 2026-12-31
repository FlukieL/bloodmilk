// name: Spark Fountains
// author: Bloodmilk
// tags: bright, energetic, playful
// param: Height 0.6
// param: Wheels 0.7
// param: Glow time 0.5
// A stage of golden fountains, each as high as its part of the music, with spinning wheels above and a fan
// of comets on every beat. The bottom strip of warp's picture is hidden: it keeps how hard each spark was thrown.
const int JETS = 9, SPARKS = 26, FANS = 3; const float FLOOR_ = -0.62, PULL = 1.7; const int SLOTS = 237; // 9 times 26, and three fans
float jet(int i) { return (float(i) - 4.0) * 0.215 * ASPECT; }
vec4 slot(int i) { return prev(vec2((float(i) + 0.5) / float(SLOTS), 0.965)); }
float count_(int i) { float f = float(i); return TIME / (1.15 + 0.75 * hash(f + 1.0)) + hash(f + 5.0) * 9.0; } // which throw a spark is on, and how far through
float near(vec2 p, vec2 a, vec2 b) { vec2 d = b - a; return length(p - a - d * clamp(dot(p - a, d) / max(dot(d, d), 1e-8), 0.0, 1.0)); }
vec4 recall(int i) {
    vec4 s = slot(i);
    if (i >= JETS * SPARKS) { // the fans: age in two parts, then the beat they belong to
        float n = mod(BEATS, 900.0) + 2.0; if (int(mod(BEATS, float(FANS))) == i - JETS * SPARKS && s.w != n) return vec4(0.0, 0.0, 0.5 + 0.5 * min(BASS, 1.0), n);
        float age = s.w < 0.5 ? 9.0 : min(s.x + s.y / 64.0 + DT, 9.0); return vec4(floor(age * 64.0) / 64.0, fract(age * 64.0), s.z, max(s.w, 1.0));
    }
    float n = mod(floor(count_(i)), 900.0) + 1.0; if (s.w == n) return s;
    float x = abs(float(i / SPARKS) - 4.0) / 4.0; return vec4(0.42 + 0.85 * min(sqrt(spectrum(0.04 + 0.62 * x)) * 0.9, 1.0), 0.0, 0.0, n);
}
vec4 warp(vec2 uv) {
    if (uv.y > 0.93) return recall(int(uv.x * float(SLOTS)));
    vec2 p = centre(uv); if (p.y < FLOOR_ - 0.04) return vec4(0.0);
    vec3 old = max(prev(uv + vec2(0.0, 0.0003) * STEP).rgb * keep(0.88 + 0.095 * param(2)) - 0.0015 * STEP, 0.0), c = vec3(0.0), gold = vec3(1.0, 0.66, 0.30);
    for (int j = 0; j < JETS; j++) {
        float dx = p.x - jet(j); if (abs(dx) > 0.42) continue; vec3 ink = pal(0.06 + 0.11 * abs(float(j) - 4.0));
        for (int i = 0; i < SPARKS; i++) {
            int k = j * SPARKS + i; float m = count_(k), n = floor(m), life = 1.15 + 0.75 * hash(float(k) + 1.0), t = (m - n) * life, was = max(t - DT, 0.0); vec2 h = hash2(vec2(n * 1.7, float(k) * 3.1));
            float vx = (h.x - 0.5) * (0.16 + 0.26 * h.y); if (abs(dx - vx * t) > 0.012 + abs(vx) * DT) continue; // most sparks are nowhere near
            vec4 s = slot(k); if (s.w < 0.5) continue; float up = sqrt(2.0 * PULL * (0.25 + 1.15 * param(0)) * s.x) * (0.70 + 0.36 * h.y); vec2 a = vec2(vx * was, up * was - 0.5 * PULL * was * was), b = vec2(vx * t, up * t - 0.5 * PULL * t * t);
            a.y = a.y < 0.0 ? -a.y * 0.3 : a.y; b.y = b.y < 0.0 ? -b.y * 0.3 : b.y; float d = near(vec2(dx, p.y - FLOOR_), a, b), spark = exp(-d * d * 62000.0); if (spark < 0.01) continue; // sparks bounce once
            float hot = 1.0 - t / life; c = max(c, (mix(ink, gold, 0.55 * hot + 0.15) + 0.9 * hot * hot) * spark * (0.35 + 1.3 * hot));
        }
        c = max(c, (gold + 0.4) * exp(-dot(vec2(dx, (p.y - FLOOR_ - 0.02) * 0.6), vec2(dx, (p.y - FLOOR_ - 0.02) * 0.6)) * 2600.0) * (0.7 + 1.2 * spectrum(0.04 + 0.62 * abs(float(j) - 4.0) / 4.0)));
    }
    for (int j = 0; j < 2 && param(1) > 0.02; j++) { // wheels: sparks leave the rim along it, and fall
        float way = float(j) * 2.0 - 1.0; vec2 o = p - vec2(way * 0.60 * ASPECT, 0.42); if (length(o) > 0.66) continue; float R = 0.10 + 0.05 * param(1), spin = way * 7.0; vec3 ink = pal(0.30 + 0.35 * float(j));
        for (int i = 0; i < 26; i++) {
            float f = float(i), m = TIME / 0.75 + f / 26.0, n = floor(m), t = (m - n) * 0.75, was = max(t - DT, 0.0), arm = floor(hash(n + f * 3.3) * 4.0) * TAU * 0.25, a = spin * (n - f / 26.0) * 0.75 + arm, v = (0.55 + 0.5 * hash(n * 1.3 + f)) * (0.35 + 0.75 * param(1));
            vec2 dir = vec2(cos(a), sin(a)), go = vec2(-dir.y, dir.x) * way * v + dir * 0.18; float d = near(o, dir * R + go * was - vec2(0.0, 0.5 * was * was), dir * R + go * t - vec2(0.0, 0.5 * t * t)), spark = exp(-d * d * 70000.0), hot = 1.0 - t / 0.75;
            c = max(c, (mix(ink, gold, 0.4 * hot) + 0.7 * hot) * spark * (0.3 + 1.2 * hot) * (0.5 + 0.9 * MID));
        }
        float arms = atan(o.y, o.x) - spin * TIME; c = max(c, (ink + 0.5) * pow(0.5 + 0.5 * cos(arms * 4.0), 40.0) * (exp(-pow((length(o) - R) * 160.0, 2.0)) * 1.6 + 0.35 * step(length(o), R)));
    }
    for (int j = 0; j < FANS; j++) { // comets thrown up on a beat, in a fan
        vec4 s = slot(JETS * SPARKS + j); float t = s.x + s.y / 64.0, life = 1.7, was = max(t - DT, 0.0); if (s.w < 1.5 || t > life) continue; float pick = floor(hash(s.w) * 3.0); vec3 ink = pal(hash(s.w + 4.0) * 3.0);
        vec2 from_ = vec2((pick - 1.0) * -0.43 * ASPECT, FLOOR_); float v = (1.35 + 0.5 * param(0)) * (0.75 + 0.4 * s.z); if (abs(length(p - from_ + vec2(0.0, 0.5 * PULL * t * t)) - v * t) > 0.03 + 3.0 * DT) continue; // the comets are always on one circle
        for (int i = 0; i < 9; i++) {
            float a = (float(i) - 4.0) * 0.17 + (pick - 1.0) * 0.25; vec2 go = vec2(sin(a), cos(a)) * v;
            float d = near(p - from_, go * was - vec2(0.0, 0.5 * PULL * was * was), go * t - vec2(0.0, 0.5 * PULL * t * t)); c = max(c, (ink + 0.35 + 0.6 * exp(-t * 4.0)) * exp(-d * d * 22000.0) * pow(1.0 - t / life, 0.6) * 1.8 * s.z);
        }
    }
    return vec4(min(max(old, c), 5.0), 1.0);
}
vec3 air(vec2 p) { // smoke, lit from below by the fountains
    float s = noise(p * 2.6 + vec2(TIME * 0.06, -TIME * 0.12)) * 0.6 + 0.4 * noise(p * 6.0 - vec2(0.0, TIME * 0.2)); vec3 c = pal(0.62) * 0.012;
    for (int j = 0; j < JETS; j++) { float f = abs(float(j) - 4.0), d = p.x - jet(j); c += mix(pal(0.06 + 0.11 * f), vec3(1.0, 0.6, 0.3), 0.3) * exp(-d * d * 14.0) * exp(-(p.y - FLOOR_) * 1.7) * (0.02 + 0.20 * spectrum(0.04 + 0.155 * f)) * s; }
    return c + pal(0.62) * 0.05 * s * BEAT * exp(-(p.y - FLOOR_) * 1.5);
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); if (p.y > FLOOR_) return vec4(air(p) + prev(uv).rgb, 1.0);
    float down = FLOOR_ - p.y; vec2 m = vec2(p.x + (noise(vec2(p.x * 30.0, down * 60.0)) - 0.5) * 0.03, FLOOR_ + down * 1.6), e = vec2(0.0, 0.012 + 0.05 * down); vec3 c = vec3(0.0); // a polished floor blurs what it mirrors
    for (int i = -2; i <= 2; i++) { vec2 q = m + e * float(i) + e.yx * 0.25 * float(i % 2); c += prev(uncentre(vec2(q.x, max(q.y, FLOOR_ + 0.004)))).rgb * 0.2; }
    float seam = abs(fract(p.x / (0.5 + down * 1.6) * 2.5) - 0.5); c = (c + air(m)) * (0.60 - 0.8 * down) * (0.75 + 0.25 * smoothstep(0.0, 0.02, seam));
    return vec4(c + pal(0.1) * 0.10 * exp(-down * 160.0) * (0.5 + BASS), 1.0);
}
vec2 path(float t) { float x = mix(-0.7, 0.7, t) * ASPECT; return vec2(x, 0.55 - 0.18 * x * x / (ASPECT * ASPECT)); }
