// name: Liquid Ink
// author: Bloodmilk
// mood: Smooth, moody
// kind: scene
// param: Flow 0.5
// param: Ink 0.5
float field(vec2 p) { return fbm(p * 1.6 + vec2(0.0, TIME * 0.12)); }
vec4 warp(vec2 uv) {
    vec2 p = centre(uv);
    const vec2 e = vec2(0.02, 0.0);
    vec2 curl = vec2(field(p + e.yx) - field(p - e.yx), field(p - e.xy) - field(p + e.xy)) / 0.04;
    vec3 old = prev(uncentre(p - curl * 0.012 * STEP * (0.4 + param(0) * 2.0) * (0.5 + VOLUME))).rgb * keep(0.988), c = vec3(0.0);
    for (int i = 0; i < 5; i++) {
        float f = float(i);
        vec2 o = vec2(sin(TIME * (0.31 + f * 0.06) + f * 1.9) * ASPECT * 0.7, cos(TIME * (0.27 + f * 0.05) + f * 2.7) * 0.7);
        float s = spectrum(0.03 + f * 0.13);
        c += pal(f * 0.2 + TIME * 0.02) * exp(-dot(p - o, p - o) * 90.0 / (0.3 + s * 2.0)) * (0.02 + s) * (0.12 + 0.45 * param(1));
    }
    return vec4(min(old + c * STEP, 3.0), 1.0);
}
vec4 comp(vec2 uv) {
    vec2 d = 2.0 / u_res.xy;
    vec3 c = prev(uv).rgb;
    float h = luma(c), hx = luma(prev(uv + vec2(d.x, 0)).rgb) - h, hy = luma(prev(uv + vec2(0, d.y)).rgb) - h;
    vec3 n = normalize(vec3(-hx * 6.0, -hy * 6.0, 1.0));
    float s = pow(max(dot(n, normalize(vec3(-0.4, -0.6, 0.8))), 0.0), 40.0);
    return vec4(c * (0.9 + 0.3 * BEAT) + s * h * 0.6, 1.0);
}
