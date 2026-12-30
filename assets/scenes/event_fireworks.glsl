// name: Fireworks
// author: Bloodmilk
// kind: event
// feedback: on
// param: Amount 0.6
// param: Size 0.6
// param: Darken 0.6
vec4 warp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 old = max(prev(uv + vec2(0.0, -0.0006 * STEP)).rgb * keep(0.90) - 0.003 * STEP, 0.0), c = vec3(0.0);
    int n = 3 + int(param(0) * 6.0);
    for (int i = 0; i < n; i++) {
        float f = float(i), len = 2.2 + hash(f + 1.0) * 1.2, t = AGE / len + hash(f + 5.0), id = floor(t) * 31.7 + f * 7.3 + SEED * 50.0;
        t = fract(t) * len;
        vec2 o = vec2((hash(id) - 0.5) * 1.7 * ASPECT, 0.15 + 0.65 * hash(id + 2.0));
        float rise = 0.75;
        vec3 col = pal(hash(id + 3.0));
        if (t < rise) {
            float k = t / rise;
            vec2 q = vec2(o.x + 0.02 * sin(k * 20.0), mix(-1.1, o.y, 1.0 - (1.0 - k) * (1.0 - k)));
            c += (col * 0.5 + 0.5) * exp(-dot(p - q, p - q) * 9000.0) * 1.5;
            continue;
        }
        float b = t - rise, life = len - rise;
        c += (col + 0.6) * exp(-b * 14.0) * exp(-dot(p - o, p - o) * 70.0) * (0.3 + 0.3 * BASS);
        float reach = (0.35 + 0.65 * param(1)) * (0.7 + 0.5 * hash(id + 9.0));
        if (length(p - o) > reach + 0.5) continue;
        int style = int(hash(id + 11.0) * 3.0);
        for (int s = 0; s < 46; s++) {
            float g = float(s), a = g * 2.399963 + id, v = style == 1 ? 1.0 : sqrt((g + 0.5) / 46.0);
            float out_ = reach * v * (1.0 - exp(-b * 3.2));
            vec2 q = o + out_ * vec2(cos(a), sin(a)) - vec2(0.0, 0.16 * b * b);
            float tw = style == 2 ? step(0.35, hash(g + floor(TIME * 22.0))) : 1.0;
            vec2 d = p - q;
            c += mix(col, pal(hash(id + 3.0) + 0.25), step(23.0, g)) * tw * exp(-dot(d, d) * 14000.0) * pow(max(1.0 - b / life, 0.0), 1.4) * 1.6;
        }
    }
    return vec4(min(old + c * STEP, 4.0), 1.0);
}
vec4 comp(vec2 uv) {
    float fade = smoothstep(0.0, 0.04, PROGRESS) * smoothstep(1.0, 0.92, PROGRESS);
    vec3 c = prev(uv).rgb * 1.5 * fade;
    return vec4(c, clamp(max(max(c.r, max(c.g, c.b)) * 0.8, param(2) * fade), 0.0, 1.0));
}
