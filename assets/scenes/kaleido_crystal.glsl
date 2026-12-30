// name: Kaleido Crystal
// author: Bloodmilk
// mood: Bright, trippy
// kind: scene
// param: Segments 0.4
// param: Spin 0.4
vec4 warp(vec2 uv) {
    vec2 p = centre(uv);
    float n = floor(3.0 + param(0) * 7.0), a = atan(p.y, p.x) + TIME * 0.2 * (param(1) - 0.2), r = length(p);
    a = abs(mod(a, TAU / n) - PI / n);
    vec2 k = r * vec2(cos(a), sin(a));
    vec3 old = prev(uncentre(k * keep(0.97 - 0.02 * BASS) + 0.01 * STEP * sin(TIME * vec2(0.3, 0.41)))).rgb * keep(0.93), c = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        float f = float(i);
        // Inside the mirrored wedge, or nothing would show.
        vec2 o = vec2(0.45 + 0.4 * sin(TIME * (0.21 + f * 0.07) + f * 2.0), 0.12 + 0.14 * cos(TIME * (0.17 + f * 0.05) + f));
        vec2 d = rot(TIME * 0.3 + f) * (k - o);
        float box = max(abs(d.x), abs(d.y)) - 0.06 - 0.16 * spectrum(0.05 + f * 0.17);
        c += pal(f * 0.21 + r * 0.3 + TIME * 0.04) * line(box, 0.006) * 0.4;
    }
    return vec4(min(old + c * STEP, 4.0), 1.0);
}
vec4 comp(vec2 uv) {
    vec2 d = 1.5 / u_res.xy;
    vec3 c = prev(uv).rgb, e = abs(c - prev(uv + d).rgb) + abs(c - prev(uv - d).rgb);
    return vec4(c * 0.85 + e * 1.6 * (0.5 + TREBLE), 1.0);
}
vec2 path(float t) { return ring(t, 0.60 + 0.06 * BASS); }
