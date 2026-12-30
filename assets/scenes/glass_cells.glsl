// name: Glass Cells
// author: Bloodmilk
// mood: Bright, playful
// param: Size 0.4
// param: Lead 0.4
vec4 comp(vec2 uv) {
    vec2 p = rot(TIME * 0.02) * centre(uv) * mix(6.0, 2.2, param(0)), ip = floor(p), fp = fract(p), best = vec2(0.0), at = vec2(0.0);
    float d1 = 9.0, edge = 9.0;
    for (int y = -1; y <= 1; y++) for (int x = -1; x <= 1; x++) {
        vec2 g = vec2(x, y), r = g + 0.5 + 0.4 * sin(TIME * 0.45 + TAU * hash2(ip + g)) - fp;
        float d = dot(r, r);
        if (d < d1) { d1 = d; best = r; at = ip + g; }
    }
    for (int y = -2; y <= 2; y++) for (int x = -2; x <= 2; x++) {
        vec2 g = vec2(x, y), r = g + 0.5 + 0.4 * sin(TIME * 0.45 + TAU * hash2(ip + g)) - fp;
        if (dot(r - best, r - best) > 1e-4) edge = min(edge, dot(0.5 * (r + best), normalize(r - best)));
    }
    float k = hash(at + 11.0), e = spectrum(k * 0.85), lead = 0.015 + 0.09 * param(1);
    vec3 c = pal(k + TIME * 0.015) * (0.07 + 1.5 * e * e + 0.4 * BEAT * step(0.75, hash(at + BEATS)));
    c *= 0.55 + 0.45 * noise(p * 9.0 + k * 30.0) + 0.5 * exp(-d1 * 5.0);
    c *= smoothstep(lead, lead + 0.03, edge);
    c += pal(k + 0.2) * exp(-abs(edge - lead - 0.04) * 45.0) * (0.12 + 0.7 * e);
    return vec4(c, 1.0);
}
