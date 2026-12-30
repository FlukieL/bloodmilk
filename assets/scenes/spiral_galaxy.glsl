// name: Spiral Galaxy
// author: Bloodmilk
// tags: calm, dreamy, spacey
// param: Arms 0.4
// param: Tilt 0.5
vec4 comp(vec2 uv) {
    vec2 p = rot(0.35) * centre(uv);
    vec3 c = vec3(0.0);
    for (int l = 0; l < 2; l++) {
        vec2 g = floor(p * (22.0 + 17.0 * float(l))), s = fract(p * (22.0 + 17.0 * float(l))) - 0.5 - (hash2(g) - 0.5) * 0.6;
        c += step(0.94, hash(g + 4.0)) * exp(-dot(s, s) * 220.0) * (0.3 + 0.5 * hash(g));
    }
    p.y *= 1.0 + 2.2 * param(1);
    float r = length(p), a = atan(p.y, p.x), n = 2.0 + floor(param(0) * 4.0);
    float th = a * n - log(r + 0.05) * 5.5 + TIME * 0.35 * n;
    float arm = pow(0.5 + 0.5 * cos(th), 2.2), e = spectrum(clamp(r * 0.65, 0.0, 1.0) * 0.85);
    vec2 q = rot(-TIME * 0.35 + log(r + 0.05) * 1.6) * p;
    float dust = fbm(q * 5.0 + 3.0), fine = fbm(q * 15.0);
    float disc = exp(-r * 2.1) * smoothstep(1.7, 0.7, r);
    c += pal(0.05 + r * 0.45) * disc * (0.12 + 1.6 * arm * dust) * (0.35 + 1.6 * e) * (0.5 + fine);
    vec2 g = floor(q * 26.0), s = fract(q * 26.0) - 0.5 - (hash2(g) - 0.5) * 0.5;
    c += pal(hash(g) * 0.4 + 0.2) * step(0.6, hash(g + 2.0)) * exp(-dot(s, s) * 70.0) * disc * arm * (0.8 + 7.0 * spectrum(hash(g + 9.0) * 0.8));
    c *= 1.0 - 0.55 * smoothstep(0.5, 0.75, fbm(q * 7.0 + 20.0)) * smoothstep(0.1, 0.3, r);
    c += (pal(0.4) + 0.3) * exp(-r * 9.0) * (0.7 + 1.4 * BASS) + pal(0.2) * exp(-r * 3.0) * 0.22 * (0.4 + BEAT);
    return vec4(c, 1.0);
}
vec2 path(float t) { return rot(-0.35) * (ring(t, 0.95 + 0.05 * BASS) / vec2(1.0, 1.0 + 2.2 * param(1))); }
