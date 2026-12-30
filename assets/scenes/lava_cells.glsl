// name: Lava Cells
// author: Bloodmilk
// mood: Mellow, retro
// kind: scene
// feedback: off
// param: Blobs 0.6
// param: Heat 0.5
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    float f = 0.0, w = 0.0;
    int n = 5 + int(param(0) * 9.0);
    for (int i = 0; i < n; i++) {
        float k = float(i), sp = 0.12 + 0.2 * hash(k + 3.0);
        vec2 o = vec2(sin(TIME * sp + k * 2.4) * ASPECT * 0.85, sin(TIME * sp * 0.77 + k * 1.3 + SEED * 9.0) * 1.05);
        float r = 0.10 + 0.10 * hash(k) + 0.24 * spectrum(k / float(n) * 0.7), v = r * r / (dot(p - o, p - o) + 0.004);
        f += v; w += v * k;
    }
    w /= max(f * float(n), 1e-3);
    float inside = smoothstep(0.95, 1.05, f);
    vec3 c = pal(0.65 + p.y * 0.1) * (0.05 + 0.10 * f);
    c = mix(c, pal(w * 0.7 + TIME * 0.02) * (0.35 + 0.22 * min(f, 4.0) * (0.5 + param(1))), inside);
    c += pal(w + 0.2) * line(f - 1.0, 0.09) * (0.6 + 1.2 * BEAT);
    return vec4(c, 1.0);
}
