// name: Plasma Veins
// author: Bloodmilk
// tags: dreamy, trippy
// kind: scene
// feedback: off
// param: Scale 0.4
// param: Flow 0.5
// param: Veins 0.6
vec4 comp(vec2 uv) {
    vec2 p = centre(uv) * (0.8 + param(0) * 2.5) + SEED * 20.0;
    float t = TIME * (0.05 + 0.25 * param(1));
    vec2 q = vec2(fbm(p + t), fbm(p + vec2(5.2, 1.3) - t));
    vec2 r = vec2(fbm(p + 3.5 * q + vec2(1.7, 9.2) + 0.6 * u_slow.x), fbm(p + 3.5 * q + vec2(8.3, 2.8) - t));
    float f = fbm(p + 3.0 * r);
    float v = pow(1.0 - abs(2.0 * fract(f * 3.0 + 0.15 * BASS) - 1.0), mix(3.0, 14.0, param(2)));
    vec3 c = pal(f * 0.9 + r.x * 0.4 + TIME * 0.01) * (0.08 + 0.75 * f * f);
    c += pal(q.x + 0.25) * v * (0.25 + 1.4 * u_slow.w + 1.1 * BEAT);
    c += vec3(1.0) * pow(v, 6.0) * spectrum(fract(f * 2.0)) * 0.7;
    return vec4(c, 1.0);
}
