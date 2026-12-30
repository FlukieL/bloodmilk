// name: Glass Orbs
// author: Bloodmilk
// tags: bright, elegant, dreamy
// kind: scene
// feedback: off
// param: Size 0.5
// param: Rainbow edge 0.5
// param: Stripes 0.5
// Solid glass that bends the wall behind it. Every orb swells with its own pitch.
const int ORBS = 7;
vec4 orbs[ORBS];
vec3 wall(vec3 rd) { // what is seen in every direction: a striped wall and soft lamps
    vec2 q = rd.xy / (abs(rd.z) + 0.35);
    float w = wave(clamp(0.5 + q.x * 0.16, 0.0, 1.0)), n = 3.0 + 14.0 * param(2), y = q.y * n + 1.6 * sin(q.x * 1.6 + TIME * 0.25) + w * 1.6 + TIME * 0.12, i = floor(y), f = fract(y);
    float soft = fwidth(q.y) * n + 0.012;
    soft = clamp(soft, 0.012, 0.25);
    vec3 a = mix(pal(i * 0.13), vec3(1.0), 0.18), b = mix(pal((i + 1.0) * 0.13), vec3(1.0), 0.18), c = mix(a, b, smoothstep(1.0 - soft, 1.0, f));
    c *= 0.40 + 0.45 * f + 1.3 * spectrum(fract(i * 0.137) * 0.8 + 0.02);
    if (rd.z < 0.0) c = mix(c, vec3(0.03), 0.65);
    c += vec3(1.0, 0.97, 0.92) * (2.4 * smoothstep(0.80, 0.86, dot(rd, normalize(vec3(-0.5, 0.8, -0.35)))) + 1.0 * smoothstep(0.93, 0.95, dot(rd, normalize(vec3(0.9, 0.2, -0.4)))));
    return c;
}
int nearest(vec3 ro, vec3 rd, int skip, out float t) {
    int k = -1; t = 1e5;
    for (int i = 0; i < ORBS; i++) {
        if (i == skip) continue;
        vec3 q = ro - orbs[i].xyz; float b = dot(q, rd), h = b * b - dot(q, q) + orbs[i].w * orbs[i].w;
        if (h > 0.0) { float s = -b - sqrt(h); if (s > 0.001 && s < t) { t = s; k = i; } }
    }
    return k;
}
vec3 trace(vec3 ro, vec3 rd, float ior) {
    vec3 c = vec3(0.0), left = vec3(1.0); int last = -1;
    for (int b = 0; b < 4; b++) {
        float t; int k = nearest(ro, rd, last, t);
        if (k < 0) break;
        vec3 q = ro + rd * t, n = (q - orbs[k].xyz) / orbs[k].w;
        float fr = 0.04 + 0.96 * pow(1.0 - max(dot(n, -rd), 0.0), 5.0);
        c += left * fr * wall(reflect(rd, n)); left *= 1.0 - fr;
        vec3 in1 = refract(rd, n, 1.0 / ior); float go = -2.0 * dot(in1, n) * orbs[k].w;
        ro = q + in1 * go; vec3 m = (ro - orbs[k].xyz) / orbs[k].w;
        left *= exp(-go * 0.55 * (1.0 - mix(pal(float(k) * 0.17 + 0.1), vec3(1.0), 0.35)));
        c += left * pal(float(k) * 0.17 + 0.1) * BEAT * 0.25 * exp(-3.0 * dot(q - orbs[k].xyz + in1 * go * 0.5, q - orbs[k].xyz + in1 * go * 0.5) / (orbs[k].w * orbs[k].w));
        vec3 o = refract(in1, -m, ior); rd = dot(o, o) > 0.0 ? o : reflect(in1, -m); last = k;
    }
    return c + left * wall(rd);
}
vec4 comp(vec2 uv) {
    for (int i = 0; i < ORBS; i++) {
        float f = float(i), a = f * 2.4 + TIME * (0.16 + 0.02 * f) + SEED * TAU, r = i == 0 ? 0.25 : 0.85 + 0.42 * float(i % 3), kick = BEAT * (mod(BEATS + f, 2.0) < 1.0 ? 0.16 : 0.03);
        vec3 at = vec3(cos(a) * r * 1.25, sin(a * 1.13 + f) * r * 0.62 + kick, sin(a) * 0.9 - 0.1 * f);
        orbs[i] = vec4(at, (i == 0 ? 0.58 : 0.24 + 0.09 * float(i % 4)) * (0.55 + 0.6 * param(0)) * (0.85 + 0.55 * spectrum(0.03 + f * 0.11)));
    }
    vec2 p = centre(uv);
    vec3 ro = vec3(0.25 * sin(TIME * 0.2), 0.15 * cos(TIME * 0.17), -4.2), rd = normalize(vec3(p, 2.6));
    float s = 0.09 * param(1), t;
    vec3 c;
    if (nearest(ro, rd, -1, t) < 0) c = wall(rd); // the three colours only part inside glass
    else c = vec3(trace(ro, rd, 1.45 - s).r, trace(ro, rd, 1.45).g, trace(ro, rd, 1.45 + s).b);
    return vec4(c * (1.0 - 0.12 * dot(p, p) / (ASPECT * ASPECT)), 1.0);
}
