// name: Fuzzy Friends
// author: Bloodmilk
// tags: bright, playful, energetic
// kind: scene
// feedback: off
// param: Fur length 0.5
// param: Bounce 0.6
// param: Stripes 0.5
// Three furry singers. The big one takes the bass, the small ones the middle and the high notes.
float cube(vec3 p) { float i = floor(p.z), f = fract(p.z); f = f * f * (3.0 - 2.0 * f); return mix(noise(p.xy + i * 37.3), noise(p.xy + (i + 1.0) * 37.3), f); }
vec4 friend(vec3 ro, vec3 rd, vec3 at, float size, float loud, float id, vec3 sky, inout float depth) {
    float hop = param(1) * (id < 0.5 || mod(BEATS + id, 2.0) < 1.0 ? BEAT : BEAT * 0.3), sq = 1.0 + 0.16 * loud - 0.22 * hop * (1.0 - hop) * 2.0;
    at.y += size * (sq - 1.0) + 0.55 * size * sin(min(1.0, (1.0 - hop) * 1.3) * PI) * param(1) * step(0.02, hop);
    vec3 fat = size * vec3(1.0 / sqrt(sq), sq, 1.0 / sqrt(sq)), o = (ro - at) / fat, v = rd / fat; // a ball of size 1 in here
    float turn = 0.35 * sin(TIME * 0.6 + id * 2.0); o.xz = rot(turn) * o.xz; v.xz = rot(turn) * v.xz;
    float lng = 0.12 + 0.42 * param(0), R = 1.0 + lng, A = dot(v, v), B = dot(o, v), H = B * B - A * (dot(o, o) - R * R);
    if (H < 0.0) return vec4(0.0);
    float t = (-B - sqrt(H)) / A; if (t < 0.0 || t > depth) return vec4(0.0);
    float inner = B * B - A * (dot(o, o) - 0.98), end = inner > 0.0 ? (-B - sqrt(inner)) / A : (-B + sqrt(H)) / A, go = (end - t) / 44.0;
    vec3 l = normalize(vec3(-0.5, 0.8, -0.6)), c = vec3(0.0); float a = 0.0;
    float blink = smoothstep(0.02, 0.05, abs(fract(TIME * 0.23 + id * 0.37) - 0.5)), open1 = 0.05 + 0.34 * loud; // face, seen from the front
    vec2 look = 0.10 * (hash2(vec2(floor(BEATS * 0.5), id)) - 0.5) * 2.0;
    for (int e = 0; e < 2; e++) { // eyes sit in the fur
        vec3 ce = vec3((float(e) - 0.5) * 0.66, 0.36, -0.98); float re = 0.27, b = dot(o - ce, v), h = b * b - A * (dot(o - ce, o - ce) - re * re);
        if (h > 0.0) {
            float s = (-b - sqrt(h)) / A; vec3 n = (o + v * s - ce) / re;
            if (s < end) {
                float pu = length(n.xy - look * 2.4) - 0.40 - 0.16 * BEAT;
                vec3 w = mix(vec3(0.95), mix(pal(0.1 + id * 0.3), vec3(0.0), 0.35), smoothstep(0.03, -0.03, pu - 0.14)); w = mix(w, vec3(0.01), smoothstep(0.03, -0.03, pu));
                w = mix(mix(pal(0.05 + id * 0.27), vec3(1.0), 0.1) * 0.6, w, step(abs(n.y), blink * 1.1 - 0.05));
                w = w * (0.45 + 0.6 * max(dot(n, l), 0.0)) + 0.9 * smoothstep(0.965, 0.98, dot(n, normalize(vec3(-0.35, 0.5, -0.8))));
                end = s; c = w; a = 1.0;
            }
        }
    }
    go = (end - t) / 44.0; vec3 base = c; float solid = a; c = vec3(0.0); float left = 1.0; t += go * hash(rd.xy * 917.0 + fract(TIME) * 7.0);
    for (int i = 0; i < 44 && left > 0.03; i++, t += go) {
        vec3 q = o + v * t; float r = length(q), h = (r - 1.0) / lng; if (h > 1.0) continue;
        vec3 n = q / r; h = max(h, 0.0);
        vec3 k = normalize(n + vec3(0.10 * sin(TIME * 2.0 + n.y * 4.0 + id), -0.38 * h * h, 0.0) * lng * 2.0); // hair hangs and sways
        vec2 m = vec2(k.x, k.y + 0.13); float mouth = length(m / vec2(0.30, open1)) - 1.0; mouth = k.z < 0.0 ? mouth : 1.0;
        float hair = cube(k * 34.0) * 0.65 + cube(k * 71.0) * 0.35, len = 0.55 + 0.45 * cube(k * 5.0 + id * 9.0) + 0.35 * loud;
        float d = smoothstep(0.0, 0.16, hair - 0.30 - 0.42 * h / len) * smoothstep(0.0, 0.12, mouth) * (h < len ? 1.0 : 0.0);
        if (d > 0.0) {
            float al = 1.0 - exp(-d * go * length(v * fat) / size * 34.0), st = smoothstep(0.42, 0.58, 0.5 + 0.5 * sin(k.y * 9.0 + 2.0 * cube(k * 2.5) + TIME * 0.4));
            vec3 tint = mix(pal(0.05 + id * 0.27), pal(0.35 + id * 0.27), st * param(2) * 1.4 * step(0.02, param(2)));
            tint = mix(tint, vec3(1.0), 0.10 + 0.12 * hair);
            vec3 lit = tint * (0.10 + 0.9 * h) * (0.40 * sky + 1.5 * max(dot(n, l) * 0.65 + 0.35, 0.0)) + tint * pow(1.0 - abs(dot(n, normalize(-v))), 3.0) * h * (0.4 + 1.2 * BEAT);
            c += left * al * lit; left *= 1.0 - al;
        }
    }
    if (inner > 0.0 && solid < 0.5) { // skin below the hair, or the mouth
        vec3 n = o + v * end; vec2 m = vec2(n.x, n.y + 0.13); float mouth = n.z < 0.0 ? length(m / vec2(0.30, open1)) - 1.0 : 1.0;
        base = pal(0.05 + id * 0.27) * 0.10; solid = 1.0;
        if (mouth < 0.12) { base = pal(0.7) * 0.05; base = mix(base, mix(pal(0.1), vec3(1.0), 0.25) * 0.7, smoothstep(0.05, -0.05, length((m + vec2(0.0, open1 * 0.75)) / vec2(0.20, open1 * 0.6 + 0.02)) - 1.0));
            if (abs(abs(m.x) - 0.075) < 0.062 && m.y > open1 * 0.45) base = vec3(0.9); }
    }
    a = solid + (1.0 - solid) * (1.0 - left);
    if (a > 0.5) depth = min(depth, end);
    return vec4(c + base * left * solid, 1.0 - left * (1.0 - solid));
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 ro = vec3(0.35 * sin(TIME * 0.23), 0.55, -6.2), rd = normalize(vec3(p.x, p.y - 0.06, 2.3));
    vec3 sky = mix(mix(pal(0.45), vec3(1.0), 0.45), mix(pal(0.2), vec3(1.0), 0.25), 0.5 + 0.5 * p.y) * 0.95, c = sky;
    vec2 g = rot(0.5) * p * 3.0 + vec2(TIME * 0.15, 0.0), id = floor(g); // spots that beat behind them
    c = mix(c, mix(pal(0.3 + 0.2 * hash(id)), vec3(1.0), 0.35) * 1.3, 0.8 * smoothstep(0.02, -0.02, length(fract(g) - 0.5) - 0.08 - 0.42 * spectrum(hash(id) * 0.8 + 0.02)));
    float y = -1.15; vec3 at[3] = vec3[3](vec3(0.0, 0.0, 0.0), vec3(-2.25, -0.42, -0.35), vec3(2.25, -0.50, -0.45)); float size[3] = float[3](1.0, 0.62, 0.55), loud[3] = float[3](BASS, MID, TREBLE);
    if (rd.y < 0.0) {
        float t = (y - ro.y) / rd.y; vec3 q = ro + rd * t; float s = 1.0;
        for (int i = 0; i < 3; i++) s *= 1.0 - 0.7 * exp(-dot(q.xz - at[i].xz, q.xz - at[i].xz) / (size[i] * size[i]) * 1.1);
        vec3 f = mix(pal(0.12), vec3(1.0), 0.25) * 0.95 * s * (1.0 + 0.25 * BEAT * exp(-dot(q.xz, q.xz) * 0.1));
        c = mix(c, f, smoothstep(26.0, 9.0, t));
    }
    float depth = 1e5; vec4 f[3];
    for (int i = 1; i < 3; i++) { f[i] = friend(ro, rd, at[i], size[i], loud[i], float(i), sky, depth); }
    f[0] = friend(ro, rd, at[0], size[0], loud[0], 0.0, sky, depth);
    c = c * (1.0 - f[0].a) + f[0].rgb; for (int i = 1; i < 3; i++) c = c * (1.0 - f[i].a) + f[i].rgb; // the small ones stand in front
    return vec4(c, 1.0);
}
