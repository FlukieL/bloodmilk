// name: Confetti and Balloons
// author: Bloodmilk
// kind: event
// feedback: off
// param: Confetti 0.6
// param: Balloons 0.5
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    vec4 o = vec4(0.0);
    int n = int(param(1) * 16.0);
    for (int i = 0; i < n; i++) {
        float f = float(i), sp = 0.16 + 0.12 * hash(f + 4.0), t = AGE * sp + hash(f) * 1.0 - 0.6;
        if (t < 0.0) continue;
        float id = f + floor(t) * 40.0;
        vec2 c = vec2((hash(id + 8.0) - 0.5) * 2.0 * ASPECT + 0.06 * sin(TIME + f), mix(-1.4, 1.6, fract(t)));
        float r = 0.10 + 0.07 * hash(id + 2.0) + 0.02 * BEAT;
        vec2 q = (p - c) / r;
        q.x *= 1.0 + 0.12 * q.y * -1.0;
        float d = length(q * vec2(1.12, 0.94)) - 1.0, w = fwidth(d);
        vec3 col = pal(hash(id + 6.0));
        float str = line(q.x - 0.12 * sin(q.y * 3.0 + TIME * 2.0), 0.02) * step(q.y, -1.05) * step(-3.2, q.y) * 0.5;
        float k = smoothstep(w, -w, d) * 0.93;
        vec3 sh = col * (0.65 + 0.35 * dot(normalize(vec3(q, 1.0)), normalize(vec3(-0.5, 0.6, 0.8)))) + 0.7 * exp(-dot(q - vec2(-0.35, 0.4), q - vec2(-0.35, 0.4)) * 18.0);
        o = vec4(sh, 1.0) * k + o * (1.0 - k);
        o += vec4(vec3(0.7), 1.0) * str * (1.0 - o.a);
    }
    int layers = int(param(0) * 6.0) + 1;
    for (int l = 0; l < layers; l++) {
        float f = float(l), s = 9.0 + f * 3.0;
        vec2 q = p * s * 0.5 + vec2(sin(TIME * 0.7 + f) * 0.5, TIME * (1.6 + f * 0.35)) + f * 13.1, id = floor(q), g = fract(q) - 0.5;
        float h = hash(id + f * 31.0);
        if (h < 0.55) continue;
        g = rot(TIME * (h * 5.0 - 3.5) + h * 9.0) * (g - (hash2(id) - 0.5) * 0.4);
        g.y /= 0.25 + 0.75 * abs(cos(TIME * (2.0 + h * 4.0) + h * 40.0));
        float k = smoothstep(0.02, -0.02, max(abs(g.x) - 0.10, abs(g.y) - 0.17));
        o = vec4(pal(h * 7.0) * (0.75 + 0.5 * abs(cos(TIME * (2.0 + h * 4.0)))), 1.0) * k + o * (1.0 - k);
    }
    return o * smoothstep(0.0, 0.05, PROGRESS) * smoothstep(1.0, 0.92, PROGRESS);
}
