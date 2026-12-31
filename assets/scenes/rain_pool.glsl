// name: Rain Pool
// author: Bloodmilk
// tags: calm, moody
// param: Drops 0.5
// param: Ripple 0.5
// param: Pool: Changing, Pebbles, Lilies, Night lights
// Rain on a pond, from above. Every drop keeps the strength the music had when it fell, so its rings
// only ever spread and fade. warp() remembers the drops: one column each, with age (a coarse and a fine part), strength and number.
const int RAIN = 13, MANY = 21; // the last eight fall on beats
vec4 warp(vec2 uv) {
    int i = int(uv.x * float(MANY)); float f = float(i), life = 4.0 + 2.4 * hash(f + 3.0);
    vec4 d = prev(vec2((f + 0.5) / float(MANY), 0.5));
    if (d.w < 0.5) return i < RAIN ? vec4(floor(hash(f + 5.0) * life * 64.0) / 64.0, 0.0, 0.45, 1.0 + floor(hash(f) * 400.0)) : vec4(9.0, 0.0, 0.0, 1.0);
    float age = d.x + d.y / 64.0 + DT;
    if (i < RAIN) { if (age > life) return vec4(0.0, 0.0, 0.35 + 0.6 * spectrum(0.05 + 0.75 * hash(f + 2.0)), mod(d.w, 1000.0) + 1.0); }
    else if (int(mod(BEATS, float(MANY - RAIN))) == i - RAIN && d.w != mod(BEATS, 1000.0) + 2.0) return vec4(0.0, 0.0, 0.45 + 0.5 * min(BASS, 1.0), mod(BEATS, 1000.0) + 2.0);
    age = min(age, 9.0);
    return vec4(floor(age * 64.0) / 64.0, fract(age * 64.0), d.zw);
}
float glint = 0.0; // the splash where a drop has just landed
// Slope of the water in xy, height in z.
vec3 water(vec2 p) {
    vec2 q = p * 1.7 + vec2(0.11, 0.07) * TIME, e = vec2(0.02, 0.0); float a = noise(q) + 0.5 * noise(q * 2.3 - 0.2 * TIME);
    vec2 g = 0.035 * (vec2(noise(q + e.xy) + 0.5 * noise((q + e.xy) * 2.3 - 0.2 * TIME), noise(q + e.yx) + 0.5 * noise((q + e.yx) * 2.3 - 0.2 * TIME)) - a) / e.x * 1.7; // a slow breeze
    float h = 0.0, rain = 2.5 + 10.5 * param(0), big = 0.35 + 1.3 * param(1);
    for (int i = 0; i < MANY; i++) {
        float f = float(i), life = i < RAIN ? 4.0 + 2.4 * hash(f + 3.0) : 5.2, on = i < RAIN ? clamp(rain - f, 0.0, 1.0) : 1.0;
        vec4 d = prev(vec2((f + 0.5) / float(MANY), 0.5)); float t = d.x + d.y / 64.0;
        if (on <= 0.0 || t >= life) continue;
        vec2 o = p - (hash2(vec2(d.w, f * 7.0 + 1.0)) - 0.5) * vec2(2.0 * ASPECT, 2.0);
        float r = length(o), x = r - 0.27 * t - 0.10 * (1.0 - exp(-2.5 * t)), w = 0.055 + 0.06 * t; // slow and wide: thin, quick crests flicker
        float s = d.z * on * big * smoothstep(0.0, 0.14, t) * exp(-0.42 * t) * smoothstep(life, life * 0.55, t);
        glint += on * d.z * (exp(-r * r * 2600.0) * smoothstep(0.22, 0.0, t) + 0.45 * exp(-pow((r - 0.03 - 0.26 * t - 0.012 * sin(atan(o.y, o.x) * 5.0 + d.w)) * 110.0, 2.0)) * smoothstep(0.30, 0.03, t) * smoothstep(0.5, 1.0, sin(atan(o.y, o.x) * 11.0 + 1.6 * sin(atan(o.y, o.x) * 3.0 + d.w))));
        if (abs(x) > 3.0 * w) continue;
        float k = 40.0 / (1.0 + 0.22 * t), env = exp(-x * x / (w * w)) * s, c = cos(k * x), n = sin(k * x);
        h += c * env; g += o / max(r, 1e-3) * smoothstep(0.0, 0.05, r) * env * (-n - 2.0 * x / (w * w * k) * c); // the slope, as steep for long waves as for short ones
    }
    // Drizzle: many small rings, each inside its own square of a grid.
    for (int j = 0; j < 2; j++) {
        float m = 3.1 + 1.7 * float(j); vec2 c = p * m + 5.7 * float(j), id = floor(c); float k = hash(id + 20.0 * float(j)), t = TIME * (0.26 + 0.12 * k) + k * 9.0, n = floor(t); t = fract(t);
        if (hash(id + n * 1.7) > 0.25 + 0.6 * param(0)) continue;
        vec2 o = c - id - 0.5 - 0.3 * (hash2(id + n * 3.1) - 0.5); float r = length(o), x = r - 0.33 * t; // never reaches the next square
        g += o / max(r, 1e-3) * smoothstep(0.0, 0.05, r) * sin(x * 48.0) * exp(-x * x * 420.0) * 0.20 * big * smoothstep(0.0, 0.08, t) * (1.0 - t) * (1.0 - t);
        glint += 0.35 * exp(-r * r * 1800.0) * smoothstep(0.10, 0.0, t);
    }
    return vec3(g, h);
}
// Stones on the ground: colour and how high.
vec4 stones(vec2 p) {
    vec2 id = floor(p), f = p - id, near = vec2(0.0), at = vec2(0.0); float a = 9.0, b = 9.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        vec2 c = vec2(x, y), r = c + 0.15 + 0.7 * hash2(id + c) - f; float d = dot(r, r) * (0.8 + 0.5 * hash(id + c + 9.0));
        if (d < a) { b = a; a = d; near = r; at = id + c; } else b = min(b, d);
    }
    float k = hash(at + 31.0), edge = min((sqrt(b) - sqrt(a)) * 0.75 - 0.03, 0.40 + 0.16 * k - sqrt(a)), up = smoothstep(0.0, 0.05, edge), dome = sqrt(clamp(edge * 3.6, 0.0, 1.0)); // round, but flat where two touch
    vec3 tint = pal(0.55 + 0.5 * k), col = mix(tint, vec3(luma(tint)), 0.3) * (0.30 + 0.75 * k * k) * (0.72 + 0.35 * noise(p * 7.0 + k * 40.0) + 0.22 * noise(p * 23.0));
    float turn = k * TAU, band = smoothstep(0.80, 1.0, sin(dot(near, vec2(cos(turn), sin(turn))) * 17.0 + 3.0 * noise(p * 2.0 + k * 9.0))) * step(0.6, hash(at + 2.0)); // some have pale veins
    col = (col + 0.16 * band) * (0.16 + 0.92 * dome) * (1.0 + 1.25 * dot(near, vec2(0.55, -0.75))) + 0.10 * pow(max(1.0 - length(near + vec2(0.16, -0.20)) * 2.6, 0.0), 2.0);
    return vec4(max(col, 0.0), up);
}
// Lamps above, seen in the water.
vec3 lamps(vec2 s) {
    vec3 c = vec3(0.0);
    for (int j = 0; j < 2; j++) {
        vec2 q = s * (1.5 + 1.1 * float(j)) + vec2(0.03 * TIME, 7.3 * float(j)), id = floor(q), o = q - id - 0.5 - 0.22 * (hash2(id + 5.0) - 0.5); float k = hash(id + 13.0 * float(j)), r = 0.16 + 0.16 * hash(id + 3.0), d = length(o);
        c += pal(k * 1.3 + 0.1) * step(0.35, k) * (smoothstep(r + 0.04, r - 0.09, d) * (0.45 + 0.5 * smoothstep(r - 0.12, r, d)) + 0.25 * exp(-d * 6.0) * smoothstep(0.39, 0.2, d)) * (0.5 + 1.1 * u_slow[int(k * 3.99)]);
    }
    return c;
}
// Lily pads and flowers. Alpha covers the water; low is the shadow on the ground.
vec4 lilies(vec2 p, vec2 sl, out float low) {
    vec4 c = vec4(0.0); low = 0.0;
    for (int i = 0; i < 9; i++) {
        float f = float(i), k = hash(f + 50.0), R = 0.17 + 0.17 * k, turn = f * 2.4 + 0.12 * sin(TIME * 0.17 + f);
        vec2 at = vec2((fract(hash(f + 60.0) + f * 0.618 + TIME * 0.0035 * (0.5 + k)) - 0.5) * (2.0 * ASPECT + 0.9), (hash(f + 70.0) - 0.5) * 1.9 + 0.03 * sin(TIME * 0.3 + f * 2.0));
        low = max(low, smoothstep(R + 0.05, R - 0.06, length(p - at - vec2(0.05, -0.07))));
        vec2 o = rot(turn) * (p + sl * 0.012 - at); float r = length(o), a = atan(o.y, o.x), px = 2.5 / u_res.y;
        float edge = R * (1.0 + 0.025 * sin(a * 5.0 + f) + 0.012 * sin(a * 13.0)), notch = smoothstep(0.0, px / max(r, 0.02) + 0.02, abs(a) - 0.20 * smoothstep(0.02, R, r)), pad = smoothstep(edge + px, edge - px, r) * notch;
        if (pad > 0.0) {
            float vein = smoothstep(0.10, 0.0, abs(fract(a * 14.0 / TAU + 0.5) - 0.5) * r / R * 2.0) * smoothstep(0.02, 0.10, r), curl = smoothstep(edge - 0.03, edge, r);
            vec3 leaf = mix(pal(0.58 + 0.10 * k), pal(0.42), 0.25 + 0.35 * curl) * (0.24 + 0.20 * noise(o * 26.0) + 0.16 * vein + 0.30 * curl) * (0.85 + 0.5 * dot(o / R, vec2(-0.4, 0.5))) + 0.05 * max(dot(sl, vec2(0.6, 0.8)), 0.0);
            c = mix(c, vec4(leaf, 1.0), pad);
        }
        if (k > 0.45) {
            vec2 b = p + sl * 0.012 - at - 0.35 * R * vec2(cos(f), sin(f)); float br = length(b), ba = atan(b.y, b.x) + f, open = 0.80 + 0.25 * u_slow.y;
            for (int j = 0; j < 3; j++) {
                float n = float(j), size = R * (0.42 + 0.34 * hash(f + 80.0)) * (1.0 - 0.25 * n) * open, m = abs(fract(ba * 8.0 / TAU + 0.5 * n) - 0.5) * 2.0, tip = size * (1.0 - 0.55 * pow(m, 1.6)), petal = smoothstep(tip + px, tip - px, br); // eight petals in each of three rounds
                vec3 col = mix(pal(0.12), vec3(1.0), 0.35 + 0.18 * n) * (0.34 + 0.62 * br / size) * (1.0 - 0.45 * pow(m, 3.0));
                c = mix(c, vec4(col, 1.0), petal);
            }
            c.rgb += pal(0.3) * 0.9 * smoothstep(R * 0.13, R * 0.05, br);
        }
    }
    return c;
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); vec3 w = water(p); vec2 sl = w.xy;
    float pick = param(2), turn = TIME / 24.0 + SEED * 3.0, was = mod(floor(turn), 3.0), k = smoothstep(0.82, 1.0, fract(turn)); // the pool changes about every 24 seconds
    vec3 mood = pick < 0.5 ? mix(vec3(equal(ivec3(was), ivec3(0, 1, 2))), vec3(equal(ivec3(mod(was + 1.0, 3.0)), ivec3(0, 1, 2))), k) : vec3(equal(ivec3(pick - 0.5), ivec3(0, 1, 2)));
    vec2 q = p + sl * 0.055; float low = 0.0; vec4 pads = vec4(0.0);
    if (mood.y > 0.0) { pads = lilies(p, sl, low); pads.a *= smoothstep(0.0, 1.0, mood.y); low *= mood.y; }
    // Light through the water gathers under the crests, on top of a slow net of its own.
    float net = 1.0 - abs(noise(q * 3.1 + 0.25 * TIME) + noise(q * 3.4 - vec2(0.2, 0.27) * TIME + 9.0) - 1.0), light = 0.55 + 0.75 * pow(max(net, 0.0), 7.0) + 1.1 * w.z;
    float deep = 0.75 * mood.y + 0.93 * mood.z, day = 0.45 + 0.75 * u_slow.w;
    vec3 c = mix(pal(0.62), pal(0.05), clamp(fbm(q * 1.3 + 0.03 * TIME) * 1.5 - 0.2, 0.0, 1.0)) * 0.10;
    if (deep < 0.9) {
        vec2 at = q + 0.02 * vec2(noise(q * 5.0), noise(q * 5.0 + 40.0)); vec4 big = stones(at * 3.9 + 20.0), low = stones(at * 11.0 + 3.0);
        vec3 bed = mix(pal(0.62) * (0.03 + 0.05 * noise(q * 90.0)), low.rgb * 0.75, low.a) * (0.35 + 0.65 * smoothstep(0.0, 0.5, big.a)); // gravel between the stones
        c = mix(mix(bed, big.rgb, big.a) * 1.6 + c * 0.25, c, deep);
    }
    c *= max(light, 0.08) * day * (1.0 - 0.6 * low);
    vec3 n = normalize(vec3(-sl * 0.62, 1.0)), l = normalize(vec3(-0.45, 0.62, 0.72));
    c += lamps(p * 0.8 + n.xy * 0.62) * (0.16 + 0.10 * mood.y + 1.05 * mood.z);                                             // reflections, bent by the rings
    c += mix(pal(0.25 + 0.12 * q.x), vec3(1.0), 0.3) * (0.42 * pow(max(dot(n, normalize(l + vec3(0, 0, 1))), 0.0), 26.0) * smoothstep(0.05, 0.6, length(sl)) + 0.9 * pow(max(dot(reflect(vec3(0, 0, -1), n), l), 0.0), 22.0)); // crests facing the light
    c += pal(0.5 + 0.2 * q.y) * 0.22 * pow(max(dot(n.xy, normalize(vec2(0.8, -0.3))), 0.0), 1.5);                              // and a softer light behind them
    c = mix(c, pads.rgb * (0.7 + 0.5 * day), pads.a);
    return vec4(max(c, 0.0) + mix(pal(0.3), vec3(1.0), 0.6) * glint * (1.0 - 0.5 * pads.a) * 0.9, 1.0);
}
vec2 path(float t) { return ring(t, 0.50 + 0.05 * u_slow.x + 0.02 * sin(TIME * 0.8)); }
