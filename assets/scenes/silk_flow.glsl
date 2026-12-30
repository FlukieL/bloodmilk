// name: Silk Flow
// author: Bloodmilk
// mood: Smooth, elegant
// param: Waves 0.5
// param: Threads 0.5
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 c = pal(0.7) * 0.02;
    float n = 24.0 + floor(param(1) * 40.0);
    for (float i = 0.0; i < n; i++) {
        float f = i / n, x = p.x;
        float y = 0.32 * sin(x * (1.0 + 1.5 * param(0)) + TIME * 0.5 + f * 2.4) + 0.2 * sin(x * 2.3 - TIME * 0.37 + f * 4.5) * (0.6 + BASS);
        y += (f - 0.5) * (0.25 + 0.9 * sin(x * 0.8 + TIME * 0.23) * sin(x * 0.8 + TIME * 0.23));
        y += wave(clamp(x / ASPECT * 0.5 + 0.5, 0.0, 1.0)) * 0.10 * sin(f * PI);
        float d = abs(p.y - y), w = 0.0022 + 0.002 * BEAT;
        c += pal(f * 0.6 + x * 0.12 + TIME * 0.03) * (exp(-d / w) * 0.55 + exp(-d * 28.0) * 0.022) * (0.4 + 1.3 * spectrum(f * 0.7));
    }
    return vec4(c, 1.0);
}
vec2 path(float t) { // the middle thread
    float x = (t * 2.0 - 1.0) * ASPECT * 1.08;
    return vec2(x, 0.32 * sin(x * (1.0 + 1.5 * param(0)) + TIME * 0.5 + 1.2) + 0.2 * sin(x * 2.3 - TIME * 0.37 + 2.25) * (0.6 + BASS));
}
