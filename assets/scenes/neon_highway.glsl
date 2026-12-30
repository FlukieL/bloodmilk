// name: Neon Highway
// author: Bloodmilk
// mood: Night drive, retro
// kind: scene
// feedback: off
// param: Speed 0.5
// param: Hills 0.6
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    float hz = 0.05, t = TIME * (0.6 + 2.5 * param(0));
    vec3 c;
    vec2 sp = p - vec2(0.0, 0.42);
    float sun = length(sp) - 0.34 - 0.04 * BASS;
    float cut = smoothstep(0.0, 0.03, abs(fract((sp.y - TIME * 0.05) * 9.0) - 0.5) - max(0.0, -sp.y * 0.9));
    c = mix(pal(0.0), pal(0.2), p.y) * 0.10 * smoothstep(1.4, 0.0, p.y);
    vec2 g = floor(p * 28.0), s = fract(p * 28.0) - 0.5 - (hash2(g) - 0.5) * 0.6;
    c += step(0.93, hash(g + 9.0)) * step(hz, p.y) * exp(-dot(s, s) * 170.0) * (0.35 + 0.3 * sin(TIME * 2.0 + hash(g) * 40.0) + TREBLE * 2.0 * hash(g + 3.0));
    float disc = smoothstep(0.01, -0.01, sun) * cut;
    c = mix(c, mix(pal(0.45), pal(0.2), clamp(sp.y * 1.6 + 0.5, 0.0, 1.0)) * 1.3, disc);
    c += pal(0.3) * exp(-max(sun, 0.0) * 5.0) * (0.18 + 0.4 * BEAT);
    for (int i = 5; i >= 0; i--) { // skyline driven by the spectrum
        float f = float(i), x = p.x * (1.0 + f * 0.35) + f * 3.1;
        float b = abs(p.x) / ASPECT, h = hz + (0.04 + 0.5 * spectrum(b * 0.8 + f * 0.02) * param(1)) * (0.5 + 0.5 * hash(floor(x * 9.0) + f)) * (0.4 + b) * (1.0 - f * 0.1);
        if (p.y < h) c = mix(pal(0.6 + f * 0.05) * 0.06, pal(0.1 + f * 0.1) * 0.9, line(p.y - h, 0.006));
    }
    if (p.y < hz) {
        float z = 0.35 / (hz - p.y + 0.02);
        vec2 q = vec2(p.x * z * 1.6, z + t);
        vec2 w = fwidth(q) * 1.2, l = abs(fract(q) - 0.5);
        float k = max(smoothstep(0.5 - w.x - 0.02, 0.5, l.x), smoothstep(0.5 - w.y - 0.02, 0.5, l.y));
        c = pal(0.65) * 0.05 + pal(0.1 + 0.02 * z) * k * (0.5 + 1.2 * u_slow.x + BEAT) * exp(-z * 0.12);
        c += pal(0.4) * exp(-(hz - p.y) * 18.0) * 0.35;
    }
    return vec4(c, 1.0);
}
vec2 path(float t) { return vec2(0.0, 0.42) + ring(t, 0.27 + 0.04 * BASS); }
