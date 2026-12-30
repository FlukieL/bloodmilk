// name: Knot Dance
// author: Bloodmilk
// mood: Playful, flowing
// param: Twists 0.4
// param: Trail 0.6
vec3 knot(float a) {
    float q = 2.0 + floor(param(0) * 5.0), r = 0.55 + 0.20 * cos(q * a) + 0.10 * BASS;
    vec3 v = vec3(r * cos(a * 3.0 + 0.1), r * sin(a * 3.0), 0.32 * sin(q * a));
    v *= 1.0 + 0.45 * wave(fract(a / TAU)) ;
    v.xz = rot(TIME * 0.4) * v.xz; v.yz = rot(TIME * 0.27) * v.yz;
    return v;
}
vec4 warp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 old = prev(uncentre(rot(0.006 * STEP) * p * keep(0.988 - 0.01 * BASS))).rgb * keep(mix(0.80, 0.965, param(1))), c = vec3(0.0);
    vec3 a = knot(0.0);
    vec2 pa = a.xy * 1.5 / (1.6 + a.z);
    for (int i = 1; i <= 110; i++) {
        float f = float(i) / 110.0;
        vec3 b = knot(f * TAU);
        vec2 pb = b.xy * 1.5 / (1.6 + b.z), ab = pb - pa;
        float d = length(p - pa - ab * clamp(dot(p - pa, ab) / max(dot(ab, ab), 1e-5), 0.0, 1.0)), near = clamp(0.75 - b.z, 0.2, 1.4);
        c = max(c, pal(f + TIME * 0.06) * exp(-d / (0.0045 * near + 0.004 * BEAT)) * near * 0.8);
        pa = pb;
    }
    return vec4(min(old + c * STEP * 0.6, 4.0), 1.0);
}
vec4 comp(vec2 uv) { return vec4(prev(uv).rgb, 1.0); }
vec2 path(float t) { return ring(t, 0.74 + 0.08 * BASS); }
