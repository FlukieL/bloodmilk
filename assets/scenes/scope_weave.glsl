// name: Scope Weave
// author: Bloodmilk
// kind: scene
// param: Lines 0.5
// param: Drift 0.5
vec4 warp(vec2 uv) {
    vec2 p = centre(uv);
    vec2 q = p * (0.985 - 0.015 * BASS) + 0.006 * (param(1) + 0.2) * vec2(sin(p.y * 4.0 + TIME), cos(p.x * 4.0 - TIME * 0.8));
    vec3 c = prev(uncentre(rot(0.004 * sin(TIME * 0.21)) * q)).rgb * 0.965;
    c = mix(c, c.gbr, 0.012);
    int n = 2 + int(param(0) * 5.0);
    for (int i = 0; i < n; i++) {
        float f = float(i) / float(n);
        vec2 s = rot(f * PI + TIME * 0.11) * p;
        float x = s.x / (ASPECT * 1.2) * 0.5 + 0.5;
        float y = wave(fract(x * 0.7 + f * 0.3)) * 0.55 * smoothstep(0.0, 0.25, x) * smoothstep(1.0, 0.75, x);
        c += pal(f + x * 0.3 + TIME * 0.03) * line(s.y - y, 0.0035 + 0.004 * TREBLE) * 0.34;
    }
    return vec4(min(c, 4.0), 1.0);
}
vec4 comp(vec2 uv) { return vec4(prev(uv).rgb * (0.95 + 0.4 * BEAT), 1.0); }
