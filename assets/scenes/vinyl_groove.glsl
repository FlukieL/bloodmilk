// name: Vinyl Groove
// author: Bloodmilk
// mood: Groovy, warm
// param: Tilt 0.4
// param: Light 0.5
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    p = rot(-0.25) * p;
    p.y *= 1.0 + param(0) * 1.3;
    float r = length(p), a = atan(p.y, p.x), spin = a + TIME * 1.1, R = 0.92 + 0.02 * BEAT, w = fwidth(r);
    vec3 c = pal(0.65) * 0.05 / (0.5 + r);
    if (r < R) {
        float x = (r - 0.33) / (R - 0.33), e = spectrum(clamp(x, 0.0, 1.0) * 0.85);
        float groove = 0.5 + 0.5 * sin(r * 420.0 + wave(fract(spin / TAU)) * 5.0);
        groove = mix(groove, 0.5, smoothstep(0.004, 0.012, w));
        float shine = pow(abs(cos(a * 1.0 - 0.7)), 18.0) + 0.6 * pow(abs(cos(a - 2.2)), 26.0);
        c = vec3(0.012) + pal(x * 0.5 + 0.1) * shine * (0.15 + 0.6 * param(1)) * (0.4 + 0.6 * groove);
        c += pal(x * 0.8 + TIME * 0.02) * e * e * (0.35 + 0.9 * groove) * (0.5 + 0.5 * sin(spin * 3.0 + x * 5.0));
        c *= 1.0 - 0.6 * smoothstep(0.012, 0.0, abs(fract(x * 5.0) - 0.5) * 0.2);
        if (r < 0.32) {
            float seg = step(0.0, sin(spin * 3.0)) * step(0.13, r) * step(r, 0.26);
            c = mix(pal(0.0), pal(0.2), seg) * (0.45 + 0.7 * BASS);
            c *= smoothstep(0.024, 0.032, r);
        }
        c *= smoothstep(R, R - 0.01, r);
    }
    c += pal(0.1 + a / TAU) * line(r - R - 0.05 - 0.22 * spectrum(abs(fract(a / TAU + 0.25) * 2.0 - 1.0) * 0.8), 0.006) * (0.6 + BEAT);
    return vec4(c, 1.0);
}
vec2 path(float t) { return rot(0.25) * (ring(t, 0.92 + 0.02 * BEAT) / vec2(1.0, 1.0 + param(0) * 1.3)); }
