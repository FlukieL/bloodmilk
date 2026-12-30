// name: Spectrum Rose
// author: Bloodmilk
// tags: bright, elegant
// kind: scene
// param: Petals 0.4
// param: Trail 0.6
vec4 warp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 old = prev(uncentre(rot(0.01 * STEP) * p * keep(0.975 - 0.02 * BEAT))).rgb * keep(mix(0.86, 0.97, param(1))), c = vec3(0.0);
    float n = floor(3.0 + param(0) * 9.0);
    float a = atan(p.y, p.x) + TIME * 0.12, r = length(p);
    float k = abs(fract(a / TAU * n) * 2.0 - 1.0);
    float s = spectrum(k * 0.85);
    float edge = 0.22 + 0.62 * s + 0.05 * BASS;
    c += pal(k * 0.6 + r * 0.4 + TIME * 0.04) * line(r - edge, 0.010) * (0.35 + s);
    c += pal(k + 0.3) * smoothstep(edge, edge - 0.35, r) * s * 0.07;
    return vec4(old + c * STEP, 1.0);
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    return vec4(prev(uv).rgb + pal(TIME * 0.05) * exp(-length(p) * 7.0) * (0.15 + BASS), 1.0);
}
vec2 path(float t) { return ring(t, 0.55 + 0.10 * BASS); }
