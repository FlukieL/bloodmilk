// name: Ridge Lines
// author: Bloodmilk
// tags: elegant, moody
// param: Height 0.5
// param: Lines 0.5
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 c = vec3(0.0);
    float n = floor(18.0 + param(1) * 34.0);
    for (float i = 0.0; i < n; i++) { // back to front, each hides what is behind
        float f = i / n, base = mix(0.62, -0.88, f), x = p.x / (0.75 + 0.35 * f);
        float env = exp(-x * x * 5.0), h = 0.0;
        h += spectrum(clamp(0.03 + abs(x + 0.25 * sin(f * 9.0)) * 0.7, 0.0, 1.0)) * (0.5 + 0.8 * noise(vec2(x * 9.0 + f * 40.0, TIME * 0.6 + f * 7.0)));
        h += 0.16 * noise(vec2(x * 14.0 + i * 3.7, TIME * 0.9 - f * 6.0));
        float y = base + env * h * (0.15 + 0.75 * param(0)), w = fwidth(p.y) * 1.3;
        if (abs(x) < 1.25) {
            if (p.y < y) c *= 0.0;
            c += pal(0.05 + f * 0.7 + TIME * 0.02) * smoothstep(w * 1.6, 0.0, abs(p.y - y)) * (0.5 + env * (0.8 + 1.2 * BEAT)) * smoothstep(1.25, 0.8, abs(x));
        }
    }
    return vec4(c, 1.0);
}
vec2 path(float t) { float x = (t * 2.0 - 1.0) * 0.95; return vec2(x, 0.56 + exp(-x * x * 5.0) * (0.04 + 0.16 * u_slow.x) * (0.3 + param(0))); }
