// name: Blood Tunnel
// author: Bloodmilk
// tags: dark, energetic, hypnotic
// kind: scene
// param: Speed 0.5
// param: Twist 0.5
// param: Trail 0.75
vec4 warp(vec2 uv) {
    vec2 p = centre(uv);
    float r = length(p);
    vec2 q = rot(0.012 * (param(1) * 2.0 - 0.4) * (1.0 + u_slow.y) * sin(TIME * 0.13 + r) * STEP) * p;
    q *= keep(1.0 - (0.008 + 0.03 * param(0) * (0.4 + BASS)) * (0.6 + 0.4 * r));
    q += 0.004 * STEP * vec2(sin(TIME * 0.4 + p.y * 3.0), cos(TIME * 0.37 + p.x * 3.0));
    vec3 old = max(prev(uncentre(q)).rgb * keep(mix(0.90, 0.985, param(2))) - 0.002 * STEP, 0.0), c = vec3(0.0);
    float a = atan(p.y, p.x) / TAU + 0.5;
    float w = wave(abs(a * 2.0 - 1.0));
    float ring = 0.32 + 0.12 * BASS + 0.22 * w;
    c += pal(a + TIME * 0.05) * line(r - ring, 0.006 + 0.012 * BEAT) * (0.35 + VOLUME);
    c += pal(0.5 + BEATS * 0.21) * BEAT * line(r - 0.08, 0.03) * 0.6;
    return vec4(old + c * STEP, 1.0);
}
vec4 comp(vec2 uv) {
    vec3 c = prev(uv).rgb;
    c += 0.35 * prev(1.0 - uv).rgb * vec3(0.7, 0.5, 0.9);
    return vec4(c * (1.0 + 0.4 * BEAT), 1.0);
}
vec2 path(float t) { return ring(t, 0.38 + 0.12 * BASS); }
