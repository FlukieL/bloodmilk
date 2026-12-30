// name: Fuzzy Friends
// author: Bloodmilk
// tags: bright, playful, energetic
// kind: scene
// feedback: off
// param: Fur length 0.5
// param: Bounce 0.6
// param: Stripes 0.5
// param: Friends 3 from 1 to 7
// param: Mouths: Mixed, Singing, Smile, Buck teeth, Little fangs, Cat
// Furry singers. The big one takes the bass, the others the higher notes.
float cube(vec3 p) { float i = floor(p.z), f = fract(p.z); f = f * f * (3.0 - 2.0 * f); return mix(noise(p.xy + i * 37.3), noise(p.xy + (i + 1.0) * 37.3), f); }
// Below 0 inside the mouth. m is measured from its middle, wide is how far it opens.
float lips(vec2 m, float wide, int kind) {
    if (kind == 1) return length(m / vec2(0.20 + 0.12 * wide, 0.04 + wide * 0.95)) - 1.0;
    if (kind == 3) return length(m / vec2(0.30, 0.03 + wide)) - 1.0;
    if (kind == 5) { // two little curves under the nose, and a small mouth
        float x = min(abs(m.x), 0.27), curve = 0.07 - 0.13 * sin(x / 0.27 * PI);
        return min(length(vec2(abs(m.x) - x, m.y - curve)) / 0.042 - 1.0, length((m + vec2(0.0, 0.05 + wide * 0.45)) / vec2(0.13, 0.03 + wide * 0.55)) - 1.0);
    }
    return max(length((m - vec2(0.0, 0.10)) / vec2(0.37, 0.22 + wide * 0.75)) - 1.0, (m.y - 0.02 - 0.75 * m.x * m.x) / 0.12); // a grin
}
vec3 inside(vec2 m, float wide, int kind, vec3 dark) { // tongue and teeth
    vec3 c = dark, pink = mix(pal(0.1), vec3(1.0), 0.35) * 0.8; float low = kind == 1 || kind == 3 ? wide * 0.95 : 0.12 + wide * 0.75;
    if (kind == 5) c = mix(c, pink, smoothstep(0.1, -0.1, length((m + vec2(0.0, 0.08 + wide * 0.75)) / vec2(0.09, 0.02 + wide * 0.3)) - 1.0));
    else c = mix(c, pink, smoothstep(0.06, -0.06, length((m + vec2(0.0, low)) / vec2(0.19, 0.02 + low * 0.55)) - 1.0));
    float top = 0.02 + 0.75 * m.x * m.x;
    if (kind == 2) c = mix(c, vec3(0.95), smoothstep(0.008, -0.008, top - 0.075 - m.y));
    if (kind == 3 && abs(abs(m.x) - 0.062) < 0.058 && m.y > wide * 0.5 - 0.02) c = vec3(0.92);
    if (kind == 4) c = mix(c, vec3(0.95), smoothstep(0.008, -0.008, abs(abs(m.x) - 0.17) - 0.045 - (m.y - top) * 0.40));
    return c;
}
vec4 friend(vec3 ro, vec3 rd, vec3 at, float size, float loud, float id, int kind, vec3 sky, inout float depth) {
    float hop = param(1) * (id < 0.5 || mod(BEATS + id, 2.0) < 1.0 ? BEAT : BEAT * 0.3), sq = 1.0 + 0.16 * loud - 0.22 * hop * (1.0 - hop) * 2.0;
    at.y += size * (sq - 1.0) + 0.55 * size * sin(min(1.0, (1.0 - hop) * 1.3) * PI) * param(1) * step(0.02, hop);
    vec3 fat = size * vec3(1.0 / sqrt(sq), sq, 1.0 / sqrt(sq)), o = (ro - at) / fat, v = rd / fat; // a ball of size 1 in here
    vec2 to = normalize(mix(vec2(0.0, -1.0), normalize(ro.xz - at.xz), 0.85)); // they face the viewer
    o.xz = vec2(dot(o.xz, vec2(-to.y, to.x)), -dot(o.xz, to)); v.xz = vec2(dot(v.xz, vec2(-to.y, to.x)), -dot(v.xz, to));
    float turn = 0.28 * sin(TIME * 0.6 + id * 2.0); o.xz = rot(turn) * o.xz; v.xz = rot(turn) * v.xz;
    float lng = 0.12 + 0.42 * param(0), R = 1.0 + lng, A = dot(v, v), B = dot(o, v), H = B * B - A * (dot(o, o) - R * R);
    if (H < 0.0) return vec4(0.0);
    float t = (-B - sqrt(H)) / A; if (t < 0.0 || t > depth) return vec4(0.0);
    float inner = B * B - A * (dot(o, o) - 0.98), end = inner > 0.0 ? (-B - sqrt(inner)) / A : (-B + sqrt(H)) / A, go = (end - t) / 44.0;
    vec3 l = normalize(vec3(-0.5, 0.8, -0.6)), c = vec3(0.0); float a = 0.0;
    float awake = smoothstep(0.012, 0.035, abs(fract(TIME * 0.19 + id * 0.37) - 0.5)), open1 = 0.03 + 0.30 * loud; // face, seen from the front
    vec2 look = 0.05 * (hash2(vec2(floor(BEATS * 0.5), id)) - 0.5) * 2.0;
    for (int e = 0; e < 2; e++) { // eyes sit in the fur
        vec3 ce = vec3((float(e) - 0.5) * 0.62, 0.30, -0.93); float re = 0.25, b = dot(o - ce, v), h = b * b - A * (dot(o - ce, o - ce) - re * re);
        if (h > 0.0) {
            float s = (-b - sqrt(h)) / A; vec3 n = (o + v * s - ce) / re;
            if (s < end) {
                vec2 g = n.xy - look * 2.0 - vec2((0.5 - float(e)) * 0.10, 0.0); // big soft pupils, a little inwards
                float pu = length(g) - 0.60 - 0.05 * BEAT;
                vec3 iris = mix(pal(0.3 + id * 0.3), vec3(1.0), 0.15) * (0.35 + 0.5 * smoothstep(0.3, -0.7, g.y));
                vec3 w = mix(vec3(0.95, 0.94, 0.92), iris, smoothstep(0.03, -0.03, pu - 0.10)); w = mix(w, vec3(0.012) + iris * 0.35 * smoothstep(0.1, -0.7, g.y), smoothstep(0.05, -0.05, pu));
                w = w * (0.70 + 0.35 * max(dot(n, l), 0.0));
                w += 1.1 * smoothstep(0.03, -0.03, length(g - vec2(-0.20, 0.26)) - 0.17) + 0.6 * smoothstep(0.03, -0.03, length(g - vec2(0.20, -0.24)) - 0.08); // two sparkles
                float upper = mix(-0.35, 0.80 - 0.10 * loud, awake) - 0.25 * n.x * n.x, lower = mix(-0.40, -0.80 + 0.42 * smoothstep(0.35, 0.9, loud), awake) - 0.30 * n.x * n.x; // loud notes make them smile
                vec3 lid = mix(pal(0.05 + id * 0.27), vec3(1.0), 0.15) * (0.45 + 0.45 * max(dot(n, l), 0.0));
                w = mix(lid, w, smoothstep(-0.03, 0.03, upper - n.y) * smoothstep(-0.03, 0.03, n.y - lower));
                end = s; c = w; a = 1.0;
            }
        }
    }
    go = (end - t) / 44.0; vec3 base = c; float solid = a; c = vec3(0.0); float left = 1.0; t += go * hash(rd.xy * 917.0 + fract(TIME) * 7.0);
    for (int i = 0; i < 44 && left > 0.03; i++, t += go) {
        vec3 q = o + v * t; float r = length(q), h = (r - 1.0) / lng; if (h > 1.0) continue;
        vec3 n = q / r; h = max(h, 0.0);
        vec3 k = normalize(n + vec3(0.10 * sin(TIME * 2.0 + n.y * 4.0 + id), -0.38 * h * h, 0.0) * lng * 2.0); // hair hangs and sways
        vec2 m = vec2(k.x, k.y + 0.13); float mouth = k.z < 0.0 ? lips(m, open1, kind) : 1.0;
        vec2 near = vec2(abs(n.x) - 0.31, n.y - 0.30); float brow = n.z < 0.0 ? smoothstep(0.20, 0.33, length(near)) : 1.0; // short fur round the eyes
        float hair = cube(k * 34.0) * 0.65 + cube(k * 71.0) * 0.35, len = 0.55 + 0.45 * cube(k * 5.0 + id * 9.0) + 0.35 * loud; len *= 0.12 + 0.88 * brow;
        float muzzle = kind == 5 && n.z < 0.0 ? smoothstep(0.42, 0.34, length((n.xy + vec2(0.0, 0.16)) / vec2(1.0, 0.85))) : 0.0; len *= 1.0 - 0.85 * muzzle; // cats have a short pale one
        float d = smoothstep(0.0, 0.16, hair - 0.30 - 0.42 * h / len) * smoothstep(0.0, 0.12, mouth) * (h < len ? 1.0 : 0.0);
        if (d > 0.0) {
            float al = 1.0 - exp(-d * go * length(v * fat) / size * 34.0), st = smoothstep(0.42, 0.58, 0.5 + 0.5 * sin(k.y * 9.0 + 2.0 * cube(k * 2.5) + TIME * 0.4));
            vec3 tint = mix(pal(0.05 + id * 0.27), pal(0.35 + id * 0.27), st * param(2) * 1.4 * step(0.02, param(2)));
            tint = mix(tint, vec3(1.0), max(0.10 + 0.12 * hair, 0.6 * muzzle));
            vec3 lit = tint * (0.10 + 0.9 * max(h, 0.45 * muzzle)) * (0.40 * sky + 1.5 * max(dot(n, l) * 0.65 + 0.35, 0.0)) + tint * pow(1.0 - abs(dot(n, normalize(-v))), 3.0) * h * (0.4 + 1.2 * BEAT);
            c += left * al * lit; left *= 1.0 - al;
        }
    }
    if (inner > 0.0 && solid < 0.5) { // skin below the hair, or the mouth
        vec3 n = o + v * end; vec2 m = vec2(n.x, n.y + 0.13); float mouth = n.z < 0.0 ? lips(m, open1, kind) : 1.0;
        base = pal(0.05 + id * 0.27) * 0.10; solid = 1.0;
        if (kind == 5 && n.z < 0.0) base = mix(base, mix(pal(0.05 + id * 0.27), vec3(1.0), 0.65) * (0.45 + 0.45 * max(dot(n, l), 0.0)), smoothstep(0.42, 0.34, length((n.xy + vec2(0.0, 0.16)) / vec2(1.0, 0.85))));
        if (mouth < 0.12) base = inside(m, open1, kind, pal(0.7) * 0.05);
    }
    a = solid + (1.0 - solid) * (1.0 - left);
    if (a > 0.5) depth = min(depth, end);
    return vec4(c + base * left * solid, 1.0 - left * (1.0 - solid));
}
const int MOST = 7;
vec4 comp(vec2 uv) {
    int many = clamp(int(param(3) + 0.5), 1, MOST), row = min(many, 5), mouths = int(param(4) + 0.5);
    vec3 at[MOST]; float size[MOST] = float[MOST](many == 1 ? 1.25 : 1.0, 0.62, 0.55, 0.50, 0.46, 0.80, 0.74);
    float loud[MOST] = float[MOST](BASS, MID, TREBLE, spectrum(0.30), spectrum(0.55), spectrum(0.12), spectrum(0.42)), y = -1.15, l = 0.0, r = 0.0;
    for (int i = 0; i < row; i++) { // a row with the big one in the middle, filled to the left and right in turn
        float x = 0.0;
        if (i > 0) { int next = max(i - 2, 0); x = 1.38 * (size[i] + size[next]); if (i % 2 == 1) { l -= x; x = l; } else { r += x; x = r; } }
        at[i] = vec3(x, y + 1.15 * size[i], i == 0 ? 0.0 : -0.30 - 0.05 * float(i));
    }
    float left = l - size[row > 3 ? 3 : row > 1 ? 1 : 0] * 1.3, right = r + size[row > 4 ? 4 : row > 2 ? 2 : 0] * 1.3, mid = 0.5 * (left + right);
    for (int i = 0; i < row; i++) at[i].x -= mid;
    at[5] = vec3(-1.95 - mid, y + 1.62, 2.4); at[6] = vec3(1.90 - mid, y + 1.62, 2.4); // the last two look over their shoulders
    vec2 p = centre(uv); float zoom = clamp(5.3 * ASPECT / (right - mid + 0.45), 0.8, 2.3); // everyone fits, also in a tall window
    vec3 ro = vec3(0.35 * sin(TIME * 0.23), 0.55, -6.2), rd = normalize(vec3(p.x, p.y - 0.06 * zoom / 2.3, zoom));
    vec3 sky = mix(mix(pal(0.45), vec3(1.0), 0.45), mix(pal(0.2), vec3(1.0), 0.25), 0.5 + 0.5 * p.y) * 0.95, c = sky;
    vec2 g = rot(0.5) * p * 3.0 + vec2(TIME * 0.15, 0.0), id = floor(g); // spots that beat behind them
    c = mix(c, mix(pal(0.3 + 0.2 * hash(id)), vec3(1.0), 0.35) * 1.3, 0.8 * smoothstep(0.02, -0.02, length(fract(g) - 0.5) - 0.08 - 0.42 * spectrum(hash(id) * 0.8 + 0.02)));
    if (rd.y < 0.0) {
        float t = (y - ro.y) / rd.y; vec3 q = ro + rd * t; float s = 1.0;
        for (int i = 0; i < many; i++) { vec2 w = q.xz - at[i].xz; s *= 1.0 - 0.7 * exp(-dot(w, w) / (size[i] * size[i]) * 1.1); }
        vec3 f = mix(pal(0.12), vec3(1.0), 0.25) * 0.95 * s * (1.0 + 0.25 * BEAT * exp(-dot(q.xz, q.xz) * 0.1));
        c = mix(c, f, smoothstep(26.0, 9.0, t));
    }
    vec4 all = vec4(0.0); // from the front to the back
    for (int i = 0; i < MOST; i++) {
        int k = i < 4 ? 4 - i : i == 4 ? 0 : i; if (k >= many || all.a > 0.99) continue;
        float depth = 1e5; vec4 f = friend(ro, rd, at[k], size[k], loud[k], float(k), mouths > 0 ? mouths : int[MOST](2, 1, 5, 4, 3, 1, 2)[k], sky, depth);
        all += (1.0 - all.a) * f;
    }
    return vec4(c * (1.0 - all.a) + all.rgb, 1.0);
}
