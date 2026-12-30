// name: Star Drive
// author: Bloodmilk
// tags: energetic, spacey
// kind: scene
// param: Speed 0.5
// param: Streaks 0.6
vec4 warp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 old = prev(uncentre(p * keep(1.0 - 0.02 * param(1) - 0.02 * BASS))).rgb * keep(mix(0.7, 0.95, param(1))), c = vec3(0.0);
    float t = TIME * (0.08 + 0.35 * param(0));
    for (int i = 0; i < 7; i++) {
        float f = fract(float(i) / 7.0 + t), s = mix(9.0, 0.4, f);
        vec2 q = rot(float(i) * 1.7 + TIME * 0.03) * p * s + float(i) * 17.3, id = floor(q);
        vec2 o = hash2(id) - 0.5;
        float d = length(fract(q) - 0.5 - o * 0.7), k = hash(id + 7.0);
        c += pal(k + TIME * 0.02) * smoothstep(0.09, 0.0, d) * f * (1.0 - f) * step(0.55, k) * (0.6 + 4.0 * spectrum(k * 0.7));
    }
    return vec4(min(old + c * STEP, 5.0), 1.0);
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 neb = pal(fbm(p + TIME * 0.03) + 0.2) * pow(fbm(p * 1.5 - TIME * 0.02), 3.0) * (0.4 + u_slow.x);
    return vec4(prev(uv).rgb + neb, 1.0);
}
vec2 path(float t) { return ring(t, 0.45 + 0.15 * BASS); }
