// name: Floating Hearts
// author: Bloodmilk
// kind: event
// feedback: off
// param: Amount 0.5
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    vec4 o = vec4(0.0);
    int n = 8 + int(param(0) * 24.0);
    for (int i = 0; i < n; i++) {
        float f = float(i), t = AGE * (0.10 + 0.12 * hash(f)) + hash(f + 1.0) - 0.7;
        if (t < 0.0) continue;
        float id = f + floor(t) * 53.0, y = fract(t);
        vec2 c = vec2((hash(id + 2.0) - 0.5) * 2.1 * ASPECT + 0.08 * sin(TIME * 1.3 + f), mix(-1.25, 1.3, y));
        vec2 q = rot(0.25 * sin(TIME + f)) * (p - c) / (0.05 + 0.10 * hash(id + 3.0) * (1.0 + 0.4 * BEAT));
        q.y -= 0.35 * sqrt(abs(q.x) + 0.0001);
        float d = length(q * vec2(0.95, 1.0)) - 0.8, k = smoothstep(fwidth(d) + 0.02, -0.02, d) * smoothstep(1.0, 0.8, y);
        o = vec4(pal(hash(id + 4.0) * 0.5) * (1.1 - 0.5 * length(q)) + 0.1, 1.0) * k + o * (1.0 - k);
    }
    return o * smoothstep(0.0, 0.05, PROGRESS) * smoothstep(1.0, 0.92, PROGRESS);
}
