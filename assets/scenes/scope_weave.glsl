// name: Scope Weave
// author: Bloodmilk
// tags: energetic, hypnotic
// kind: scene
// param: Lines 0.5
// param: Drift 0.5
vec4 warp(vec2 uv) {
    vec2 p = centre(uv);
    vec2 q = p * keep(0.985 - 0.015 * BASS) + 0.006 * STEP * (param(1) + 0.2) * vec2(sin(p.y * 4.0 + TIME), cos(p.x * 4.0 - TIME * 0.8));
    vec3 old = prev(uncentre(rot(0.004 * STEP * sin(TIME * 0.21)) * q)).rgb * keep(0.965), c = vec3(0.0);
    old = mix(old, old.gbr, min(0.012 * STEP, 1.0));
    int n = 2 + int(param(0) * 5.0);
    for (int i = 0; i < n; i++) {
        float f = float(i) / float(n);
        vec2 s = rot(f * PI + TIME * 0.11) * p;
        float x = s.x / (ASPECT * 1.2) * 0.5 + 0.5;
        float y = wave(fract(x * 0.7 + f * 0.3)) * 0.55 * smoothstep(0.0, 0.25, x) * smoothstep(1.0, 0.75, x);
        c += pal(f + x * 0.3 + TIME * 0.03) * line(s.y - y, 0.0035 + 0.004 * TREBLE) * 0.34;
    }
    return vec4(min(old + c * STEP, 4.0), 1.0);
}
vec4 comp(vec2 uv) { return vec4(prev(uv).rgb * (0.95 + 0.4 * BEAT), 1.0); }
vec2 path(float t) { float x = (t * 2.0 - 1.0) * ASPECT * 1.08; return vec2(x, (0.10 + 0.25 * u_slow.w) * sin(x * 1.6 + TIME * 0.8)); }
