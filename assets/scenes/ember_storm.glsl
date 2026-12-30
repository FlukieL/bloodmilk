// name: Ember Storm
// author: Bloodmilk
// tags: dark, energetic
// param: Embers 0.5
// param: Wind 0.5
vec4 warp(vec2 uv) {
    vec2 p = centre(uv);
    vec2 wind = vec2(fbm(p * 1.4 + vec2(TIME * 0.25, 3.0)) - 0.5, fbm(p * 1.4 + vec2(9.0, TIME * 0.2)) - 0.35) * (0.012 + 0.05 * param(1)) * (0.6 + BASS);
    vec3 old = prev(uncentre(p - wind * STEP)).rgb * keep(0.955), c = vec3(0.0);
    for (int l = 0; l < 4; l++) {
        float L = float(l), s = 3.0 + L * 2.2;
        vec2 q = p * s + vec2(sin(TIME * 0.3 + L * 2.0) * 0.8 - TIME * param(1) * 0.8, -TIME * (0.8 + 0.4 * L)), id = floor(q);
        vec2 o = (hash2(id + L * 13.0) - 0.5) * 0.7 + 0.12 * sin(TIME * 3.0 + hash(id) * TAU);
        float k = hash(id + 7.0 + L), d = length(fract(q) - 0.5 - o);
        c += mix(pal(0.05), pal(0.4), k) * exp(-d * d * 900.0) * step(1.0 - 0.75 * param(0) - 0.1, k) * (0.25 + 2.2 * spectrum(k * 0.8));
    }
    float bed = fbm(vec2(p.x * 3.0, p.y * 2.0 - TIME * 1.4)) * exp(-(p.y + 1.0) * 3.2);
    c += pal(0.12) * bed * bed * (0.03 + 0.16 * BASS + 0.08 * BEAT);
    return vec4(min(old + c * STEP, 5.0), 1.0);
}
vec4 comp(vec2 uv) { return vec4(prev(uv).rgb, 1.0); }
