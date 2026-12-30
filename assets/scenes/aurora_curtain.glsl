// name: Aurora Curtain
// author: Bloodmilk
// tags: calm, dreamy, spacey
// param: Folds 0.5
// param: Reach 0.6
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 c = mix(pal(0.6), pal(0.8), uv.y) * 0.025;
    vec2 g = floor(p * 34.0), s = fract(p * 34.0) - 0.5 - (hash2(g) - 0.5) * 0.6;
    c += step(0.93, hash(g + 4.0)) * exp(-dot(s, s) * 190.0) * (0.25 + 0.6 * TREBLE);
    for (int i = 0; i < 5; i++) {
        float f = float(i), x = p.x * (0.8 + f * 0.13) + f * 5.0;
        float bend = fbm(vec2(x * (0.7 + 1.6 * param(0)) + TIME * 0.05, TIME * 0.07 + f)) * 1.5 - 0.75;
        float y = p.y - bend * 0.75 + 0.42 - f * 0.12;
        float ray = 0.35 + 0.65 * noise(vec2((x + bend * 1.5) * 26.0, TIME * 0.7 + f * 9.0));
        float e = spectrum(fract(x * 0.13 + f * 0.17) * 0.8), up = exp(-max(y, 0.0) * mix(6.0, 1.6, param(1)) / (0.6 + e));
        c += pal(0.1 + f * 0.13 + y * 0.35) * ray * up * smoothstep(-0.04, 0.03, y) * (0.22 + 1.1 * e + 0.2 * BEAT);
    }
    float hill = -0.72 + 0.16 * fbm(vec2(p.x * 1.7, 3.0));
    c = mix(c, pal(0.7) * 0.012, smoothstep(hill + 0.004, hill - 0.004, p.y));
    return vec4(c, 1.0);
}
vec2 path(float t) { // over the hills
    float x = (t * 2.0 - 1.0) * ASPECT * 1.08, y = 0.0;
    for (int i = -3; i <= 3; i++) y += fbm(vec2((x + float(i) * 0.05) * 1.7, 3.0)) / 7.0;
    return vec2(x, -0.70 + 0.16 * y);
}
