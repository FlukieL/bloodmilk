// name: Julia Bloom
// author: Bloodmilk
// tags: hypnotic, trippy
// kind: scene
// feedback: off
// param: Zoom 0.4
// param: Morph 0.5
vec4 comp(vec2 uv) {
    vec2 z = rot(TIME * 0.05) * centre(uv) * (1.7 - param(0) * 1.1 - 0.08 * BASS);
    float a = TIME * (0.03 + 0.12 * param(1)) + SEED * TAU;
    vec2 k = 0.7885 * vec2(cos(a), sin(a)) * (0.97 + 0.04 * u_slow.x);
    float n = 0.0, trap = 1e3;
    for (int i = 0; i < 90; i++) {
        z = vec2(z.x * z.x - z.y * z.y, 2.0 * z.x * z.y) + k;
        float m = dot(z, z);
        trap = min(trap, abs(z.x * z.y));
        if (m > 64.0) { n += 1.0 - log2(log2(m) * 0.5); break; }
        n += 1.0;
    }
    float s = n / 90.0;
    vec3 c = pal(sqrt(s) * 1.6 + TIME * 0.03) * smoothstep(0.0, 0.5, s) * 1.3;
    c += pal(0.5 + trap) * exp(-trap * 24.0) * (0.25 + 1.6 * spectrum(clamp(s, 0.0, 0.8)) + 0.5 * BEAT);
    return vec4(c, 1.0);
}
