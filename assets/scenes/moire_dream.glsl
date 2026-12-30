// name: Moire Dream
// author: Bloodmilk
// tags: hypnotic, trippy
// param: Rings 0.5
// param: Drift 0.5
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    float n = 14.0 + param(0) * 34.0, m = 0.3 + 0.7 * param(1), v = 0.0;
    vec3 c = vec3(0.0);
    for (int i = 0; i < 3; i++) {
        float f = float(i), t = TIME * (0.17 + f * 0.05) + f * 2.1;
        vec2 o = m * vec2(sin(t) * 0.9, cos(t * 1.27) * 0.6);
        float r = length(p - o), w = fwidth(r) * n;
        float g = sin(r * n * TAU * 0.5 - TIME * 1.5 - 5.0 * BASS * exp(-r) + wave(clamp(r * 0.5, 0.0, 1.0)) * 2.0);
        float s = smoothstep(-0.15 - w, 0.15 + w, g);
        v = abs(v - s);
        c += pal(f * 0.27 + r * 0.25 - TIME * 0.03) * s * (0.12 + 0.9 * spectrum(clamp(r * 0.5, 0.0, 1.0)));
    }
    return vec4(c * (0.12 + 0.88 * v) * (1.0 + 0.6 * BEAT), 1.0);
}
vec2 path(float t) { return (0.3 + 0.7 * param(1)) * vec2(sin(TIME * 0.17) * 0.9, cos(TIME * 0.17 * 1.27) * 0.6) * 0.6 + ring(t, 0.45 + 0.05 * BASS); }
