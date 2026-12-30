// name: Smoke Rings
// author: Bloodmilk
// mood: Mellow, smoky
// param: Size 0.5
// param: Swirl 0.5
vec4 warp(vec2 uv) {
    vec2 p = centre(uv);
    float r = length(p);
    vec2 q = p * keep(0.990 - 0.012 * BASS);
    vec2 turn = vec2(noise(p * 3.5 + TIME * 0.3) - 0.5, noise(p * 3.5 + 40.0 - TIME * 0.27) - 0.5);
    q += turn * (0.004 + 0.018 * param(1)) * STEP;
    vec3 old = prev(uncentre(rot(0.004 * STEP * (param(1) - 0.3)) * q)).rgb * keep(0.982), c = vec3(0.0);
    float a = atan(p.y, p.x) / TAU, R = 0.14 + 0.24 * param(0) + 0.03 * noise(vec2(cos(a * TAU), sin(a * TAU)) * 2.0 + TIME);
    c += pal(BEATS * 0.17 + abs(a) * 0.3) * exp(-abs(r - R) * 38.0) * BEAT * BEAT * 0.42;
    c += pal(0.5 + abs(a) + TIME * 0.05) * exp(-abs(r - R * 0.55) * 60.0) * spectrum(abs(a) * 1.6) * 0.07;
    return vec4(min(old + c * STEP, 4.0), 1.0);
}
vec4 comp(vec2 uv) {
    vec3 c = prev(uv).rgb;
    return vec4(c * (0.75 + 0.5 * fbm(centre(uv) * 4.0 + TIME * 0.1)), 1.0);
}
vec2 path(float t) { return ring(t, 0.20 + 0.24 * param(0) + 0.04 * BASS); }
