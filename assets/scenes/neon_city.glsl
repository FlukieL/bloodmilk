// name: Neon City
// author: Bloodmilk
// tags: moody, retro
// param: Speed 0.4
// param: Towers 0.6
// param: Traffic 0.6
// param: Rain 0.4
// A drive over a wet avenue at night. Each square of a grid holds one building of up to two storeys of boxes.
vec3 g_n; vec2 g_id; float g_t, g_top; // what march() hit: side, square, distance and height of that box
float high(vec2 id) {
    if (abs(id.x + 0.5) < 1.0 || mod(id.y, 7.0) < 0.5) return 0.0; // the avenue and the side streets
    float h = hash(id), edge = smoothstep(9.0, 3.0, abs(id.x + 0.5));
    return 0.35 + (0.5 + 2.2 * h * h) * (0.45 + 0.55 * edge) + 1.5 * param(1) * h * spectrum(h * 0.7 + 0.03);
}
bool march(vec3 ro, vec3 rd, int steps, float far) {
    vec3 inv = 1.0 / mix(rd, vec3(1e-4), lessThan(abs(rd), vec3(1e-4)));
    vec2 id = floor(ro.xz), st = sign(inv.xz), side = (id + st * 0.5 + 0.5 - ro.xz) * inv.xz;
    for (int i = 0; i < steps; i++) {
        float h = high(id), out_ = min(side.x, side.y);
        if (h > 0.0 && ro.y + rd.y * (rd.y < 0.0 ? out_ : 0.0) < h) {
            float k = hash(id + 7.0), m = 0.05 + 0.09 * k, low = k > 0.45 ? h * (0.50 + 0.25 * k) : h; g_t = 1e5;
            for (int j = 0; j < 2; j++) {
                vec3 lo = vec3(id.x + m, -0.1, id.y + m), hi = vec3(id.x + 1.0 - m, low, id.y + 1.0 - m), a = (lo - ro) * inv, b = (hi - ro) * inv, n = min(a, b), f = max(a, b);
                float near = max(n.x, max(n.y, n.z));
                if (near > 0.0 && near < min(f.x, min(f.y, f.z)) && near < g_t) { g_t = near; g_n = step(n.yzx, n) * step(n.zxy, n); g_top = low; g_id = id; }
                if (low == h) break;
                low = h; m += 0.14;
            }
            if (g_t < far) return true;
        }
        if (out_ > far) return false;
        if (side.x < side.y) { side.x += abs(inv.x); id.x += st.x; } else { side.y += abs(inv.z); id.y += st.y; }
    }
    return false;
}
vec3 haze(vec3 rd) { // the glow of the city, low in the sky
    float y = max(rd.y, 0.0), ahead = exp(-rd.x * rd.x * 5.0);
    return pal(0.62) * 0.05 * exp(-y * 2.2) + mix(pal(0.15), pal(0.35), 0.4) * (0.09 + 0.36 * ahead * (0.5 + 1.2 * u_slow.x)) * exp(-y * 8.0);
}
vec3 sky(vec3 rd) {
    vec3 c = haze(rd); if (rd.y < 0.0) return c;
    vec2 s = rd.xy / (0.4 + rd.z) * 46.0, i = floor(s); float k = hash(i);
    c += step(0.93, k) * exp(-dot(fract(s) - 0.5, fract(s) - 0.5) * 60.0) * (0.35 + 0.3 * sin(TIME * (1.0 + 3.0 * k) + k * 90.0)) * smoothstep(0.08, 0.4, rd.y);
    vec2 m = rd.xy / rd.z - vec2(0.34, 0.43); float r = length(m); // the moon
    c += mix(pal(0.45), vec3(1.0), 0.55) * (smoothstep(0.105, 0.100, r) * (0.55 + 0.35 * noise(m * 26.0 + 4.0)) + 0.10 * exp(-r * 7.0));
    for (int j = 0; j < 3; j++) { // searchlights
        float f = float(j), a = 0.45 * sin(TIME * (0.23 + 0.07 * f) + f * 2.3), y = rd.y / rd.z; vec2 q = rot(a) * vec2(rd.x / rd.z - (f - 1.0) * 0.45, y + 0.05);
        c += pal(0.2 + 0.25 * f) * exp(-abs(q.x) / (0.006 + 0.05 * max(q.y, 0.0))) * exp(-q.y * 2.2) * step(0.0, q.y) * (0.05 + 0.16 * BASS);
    }
    return c;
}
vec3 wall(vec3 q, vec3 rd) { // what a building looks like at q
    vec3 n = g_n, id = vec3(g_id, 0.0); float k = hash(g_id + 3.0), h2 = hash(g_id + 11.0), dist = g_t;
    vec3 tint = pal(k * 0.8 + 0.1), lamp = mix(tint, pal(0.12) + 0.25, 0.45);
    if (n.y > 0.5) { // the roof, with a lit rim
        vec2 f = abs(fract(q.xz) - 0.5); return tint * (0.012 + 0.05 * smoothstep(0.30, 0.48, max(f.x, f.y)));
    }
    float along = n.x > 0.5 ? q.z : q.x, face = max(abs(dot(n, rd)), 0.05), px = 1.6 * dist / u_res.y; // the size of a pixel here
    vec2 many = k < 0.35 ? vec2(9.0, 12.0) : k < 0.7 ? vec2(14.0, 9.0) : vec2(6.0, 17.0), w = vec2(along, q.y) * many, cell = floor(w), f = abs(fract(w) - 0.5);
    vec2 soft = clamp(px * many / vec2(face, 1.0), 0.03, 1.0), size = k < 0.35 ? vec2(0.34, 0.30) : k < 0.7 ? vec2(0.47, 0.24) : vec2(0.24, 0.40);
    vec2 pane = clamp((size - f) / soft + 0.5, 0.0, 1.0);
    float flat_ = smoothstep(0.5, 1.4, max(soft.x, soft.y)), r = hash(cell + g_id * 17.0 + n.x * 5.0), on = smoothstep(0.50 - 0.10 * h2, 0.55, r) * (0.35 + 0.9 * hash(cell + 5.0 + g_id));
    on *= mix(1.0, step(0.25, hash(vec2(cell.y, floor(TIME * 0.15 + h2 * 9.0)) + g_id)), 0.6); // floors go dark and light up again
    float lit = mix(pane.x * pane.y * on, size.x * size.y * 1.1, flat_), music = 0.16 + 1.3 * spectrum(h2 * 0.8 + 0.02);
    vec3 c = tint * 0.010 + mix(lamp, tint, h2) * lit * music * 2.3;
    c += pal(0.3) * 0.05 * exp(-q.y * 5.0) * (0.6 + BASS); // light from the street
    float rim = (g_top - q.y) / max(px, 0.006); c += tint * exp(-rim * rim * 0.5) * (1.1 + 2.6 * BEAT) * step(0.35, h2);
    // Signs on the side of the avenue.
    if (n.x > 0.5 && abs(g_id.x + 0.5) < 2.0 && h2 > 0.42) {
        float wide = 0.075, tall = min(0.62, g_top * 0.6), mid = g_id.y + 0.30 + 0.4 * k, base = max(g_top * 0.55, 0.42); vec2 s = vec2((along - mid) / wide, (q.y - base) / tall * 2.0);
        if (abs(s.x) < 1.25 && abs(s.y) < 1.12) {
            vec3 ink = pal(h2 * 1.7); float edge = max(abs(s.x) - 1.0, (abs(s.y) - 1.0) * tall / wide * 0.5), e = max(px / wide / face, 0.09);
            vec2 g = vec2(s.x * 2.5 + 2.5, (s.y * 0.5 + 0.5) * floor(tall / wide * 2.3)), gi = floor(g); gi.x = gi.x > 2.0 ? 4.0 - gi.x : gi.x;
            float mark = step(0.42, hash(gi + g_id * 3.0)) * step(0.5, mod(floor(g.y), 6.0)) * step(abs(s.x), 0.95) * step(abs(s.y), 0.93), flick = step(0.06, hash(vec2(floor(TIME * 9.0), h2)));
            c = mix(c, ink * 0.05, step(edge, 0.0)) + ink * (exp(-edge * edge / (e * e)) * 1.3 + mark * 0.9 * (1.0 - 0.6 * flat_)) * flick * (0.9 + 2.2 * spectrum(k * 0.6 + 0.05) + 0.7 * BEAT);
        }
    }
    return c;
}
vec3 view(vec3 ro, vec3 rd, int steps, float far) {
    if (!march(ro, rd, steps, far)) return vec3(-1.0);
    return mix(haze(rd), wall(ro + rd * g_t, rd), exp(-0.0055 * g_t * g_t - 0.02 * g_t));
}
vec3 street(vec3 q, vec3 rd, float t) {
    float x = q.x, ax = abs(x), px = 2.0 * t / u_res.y, side = smoothstep(0.86 - px, 0.86 + px, ax), cross_ = step(mod(floor(q.z), 7.0), 0.5);
    vec3 c = pal(0.62) * 0.008 * (0.6 + noise(q.xz * 40.0)) + vec3(0.012) * side;
    c += pal(0.3) * 0.30 * exp(-pow((ax - 0.86) / max(px, 0.008), 2.0)) * (1.0 - cross_); // kerb
    c += (pal(0.15) + 0.2) * 0.20 * exp(-pow(x / max(px, 0.009), 2.0)) * smoothstep(0.35, 0.45, abs(fract(q.z * 1.2) - 0.5) + 0.12) * (1.0 - cross_);
    c += 0.10 * cross_ * step(0.5, fract(x * 7.0)) * step(abs(abs(fract(q.z) - 0.5) - 0.40), 0.07) * step(ax, 0.86); // crossing
    for (int j = 0; j < 4; j++) { // cars: two lanes each way, each a pair of lamps with their light on the wet road
        float f = float(j), way = j < 2 ? -1.0 : 1.0, lane = way * (0.22 + 0.36 * mod(f, 2.0)), z = (q.z - way * TIME * (1.6 + 0.5 * mod(f, 2.0)) * (way > 0.0 ? 2.2 : 1.0)) / 3.1 + f * 0.37, id = floor(z);
        if (hash(vec2(id, f)) > param(2) * 1.1) continue;
        float u = (fract(z) - 0.5) * 3.1 * way, lx = (abs(x - lane) - 0.055) / 0.022, core = exp(-lx * lx - u * u * 900.0), trail = exp(-lx * lx * 0.35) * exp(-abs(u) * (u > 0.0 == way < 0.0 ? 3.0 : 9.0));
        vec3 ink = way < 0.0 ? mix(pal(0.45), vec3(1.0), 0.6) : mix(pal(0.0), vec3(1.0, 0.05, 0.03), 0.35);
        c += ink * (core * 5.0 + trail * 0.45);
    }
    return c;
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 ro = vec3(0.30 * sin(TIME * 0.13), 0.82 + 0.20 * sin(TIME * 0.19), TIME * (0.35 + 1.9 * param(0)) + floor(SEED * 90.0)), rd = normalize(vec3(p.x + 0.12 * sin(TIME * 0.11), p.y + 0.02, 1.35));
    rd.xy = rot(0.05 * sin(TIME * 0.17)) * rd.xy;
    float tg = rd.y < 0.0 ? -ro.y / rd.y : 1e5; vec3 c = view(ro, rd, 40, min(tg, 26.0));
    if (c.x < 0.0) {
        if (tg < 26.0) {
            vec3 q = ro + rd * tg; float wet = 0.35 + 0.65 * smoothstep(0.35, 0.65, noise(q.xz * vec2(3.0, 1.3)));
            c = street(q, rd, tg);
            vec2 w = (vec2(noise(q.xz * 30.0 + TIME * 3.0), noise(q.xz * 30.0 + 50.0 - TIME * 3.0)) - 0.5) * (0.03 + 0.05 * param(3)); // small waves stretch the lights
            vec3 rr = normalize(vec3(rd.x + w.x, -rd.y + abs(w.y), rd.z)), m = view(q + vec3(0.0, 0.002, 0.0), rr, 12, 14.0);
            c += (m.x < 0.0 ? sky(rr) : m) * wet * (0.45 + 0.75 * pow(1.0 + rd.y, 3.0));
            c = mix(haze(rd), c, exp(-0.0055 * tg * tg - 0.02 * tg));
        } else c = rd.y < 0.0 ? haze(rd) : sky(rd);
    }
    for (int j = 0; j < 2 && param(3) > 0.01; j++) { // rain, near and far
        float f = float(j), m = 26.0 + 22.0 * f; vec2 r = vec2((p.x + p.y * 0.06) * m, p.y * (1.6 + f) + TIME * (5.5 + 2.0 * f)); r.y += hash(floor(r.x)) * 17.0;
        c += (pal(0.55) + 0.4) * 0.05 * step(1.0 - 0.45 * param(3), hash(floor(r))) * exp(-pow((fract(r.x) - 0.5) * 9.0, 2.0)) * smoothstep(0.0, 0.5, fract(r.y)) * smoothstep(1.0, 0.9, fract(r.y));
    }
    return vec4(c * (1.0 - 0.18 * dot(uv - 0.5, uv - 0.5)), 1.0);
}
