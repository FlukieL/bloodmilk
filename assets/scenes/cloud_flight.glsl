// name: Cloud Flight
// author: Bloodmilk
// tags: calm, dreamy, spacey
// kind: scene
// param: Speed 0.4
// param: Cover 0.5
// param: Lightning 0.6
// Clouds with real depth. They are heavy to draw, so warp makes them at half size
// in one quarter of its picture, and comp puts them over a sharp sky.
float cube(vec3 p) { float i = floor(p.z), f = fract(p.z); f = f * f * (3.0 - 2.0 * f); return mix(noise(p.xy + i * 37.3), noise(p.xy + (i + 1.0) * 37.3), f); }
vec3 sunward() { return normalize(vec3(0.38, 0.24, 1.0)); }
vec3 look(vec2 p) { vec3 rd = normalize(vec3(p.x, p.y - 0.16, 1.5)); rd.xy = rot(0.12 * sin(TIME * 0.11)) * rd.xy; return rd; }
// Heaped clouds: round heads with creases between them, from noise folded in half. Above 0 is inside.
float thick(vec3 p, int octaves) {
    float hill = cube(vec3(p.xz * 0.36, 3.0)), up = 0.45 * u_slow.x + 0.30 * BASS, top = -0.95 + (1.9 + 0.8 * up) * hill * hill + 0.9 * param(1);
    float s = 0.0, a = 0.62; vec3 q = p * 1.15 + vec3(0.0, -TIME * 0.03, 0.0);
    for (int i = 0; i < octaves; i++) { s += a * (abs(2.0 * cube(q) - 1.0) - 0.36); q = q.yzx * 2.17 + vec3(5.2, 1.3, 2.8); a *= 0.46; }
    return (min(top - p.y, 0.7) + s) * 2.6;
}
vec3 heaven(vec3 rd) {
    float s = max(dot(rd, sunward()), 0.0);
    return mix(mix(pal(0.05), vec3(1.0), 0.10) * 0.8, pal(0.62) * 0.16, smoothstep(-0.05, 0.55, rd.y)) + mix(pal(0.25), vec3(1.0), 0.35) * (0.30 * pow(s, 7.0) + (0.5 + 0.7 * BASS) * pow(s, 70.0));
}
vec4 warp(vec2 uv) {
    if (uv.x > 0.5 || uv.y > 0.5) return vec4(0.0);
    vec3 rd = look(centre(uv * 2.0)), ro = vec3(1.2 * sin(TIME * 0.05), 0.95 + 0.15 * sin(TIME * 0.21), TIME * (0.25 + 1.6 * param(0)) + SEED * 90.0), l = sunward();
    vec3 warm = mix(pal(0.25), vec3(1.0), 0.45), cool = pal(0.62), far = heaven(normalize(vec3(rd.x, 0.02, rd.z)));
    float s = max(dot(rd, l), 0.0), bolt = param(2) * BEAT * BEAT;
    vec3 hit = vec3((hash(BEATS) - 0.5) * 6.0, -0.5, ro.z + 3.0 + 4.0 * hash(BEATS + 9.0)), c = vec3(0.0);
    float left = 1.0, t = 0.3 + 0.1 * hash(uv * u_res.xy + fract(TIME) * 61.0);
    if (rd.y < 0.0) t += max(0.0, (ro.y - 2.4) / -rd.y);
    for (int i = 0; i < 44 && left > 0.03 && t < 18.0; i++) {
        vec3 q = ro + rd * t; if (rd.y > 0.0 && q.y > 2.4) break;
        float d = thick(q, t < 5.0 ? 4 : 3) - 1.6 * smoothstep(1.5, 0.3, t), go = 0.05 + 0.030 * t;
        if (d > 0.0) {
            d = min(d, 1.0);
            float near = max(thick(q + l * 0.22, 3), 0.0), wide = max(thick(q + l * 0.75, 1), 0.0), shade = exp(-1.5 * near) * (0.25 + 0.75 * exp(-0.55 * wide)), a = 1.0 - exp(-d * go * 34.0);
            float high = smoothstep(-0.9, 0.9, q.y); vec3 w = q - hit;
            vec3 lit = mix(cool * 0.10, far * 0.34, high) + warm * shade * (0.80 + 1.1 * pow(s, 10.0));
            lit += mix(pal(0.45), vec3(1.0), 0.4) * bolt * 9.0 * exp(-dot(w, w) * 0.55) + pal(0.3 + q.x * 0.08) * 0.5 * TREBLE * smoothstep(0.35, 0.0, d) * high;
            c += left * a * mix(lit, far, smoothstep(6.0, 17.0, t)); left *= 1.0 - a;
        } else go = max(go, min(-d * 0.24, 0.8));
        t += go;
    }
    return AGE < 0.05 ? vec4(c, left) : mix(vec4(c, left), prev(uv), 0.72 * keep(0.9)); // a little of the last frame hides the grain
}
vec4 comp(vec2 uv) {
    vec3 rd = look(centre(uv)); vec2 e = 1.0 / u_res.xy; vec4 k = vec4(0.0);
    for (int i = 0; i < 4; i++) k += 0.25 * prev(clamp(uv * 0.5 + (vec2(i % 2, i / 2) - 0.5) * e, e, 0.5 - 1.5 * e));
    float disc = smoothstep(0.9983, 0.9988, dot(rd, sunward()));
    return vec4(k.rgb + k.a * (heaven(rd) + mix(pal(0.25), vec3(1.0), 0.6) * 2.5 * disc), 1.0);
}
vec2 path(float t) { float x = mix(-0.8, 0.8, t) * ASPECT; return vec2(x, 0.38 + 0.08 * sin(x * 1.3 + TIME * 0.4)); }
