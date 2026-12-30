// name: Jelly Drift
// author: Bloodmilk
// tags: calm, dreamy, playful
// param: Number 0.5
// param: Glow 0.5
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 c = mix(pal(0.6) * 0.05, pal(0.75) * 0.012, uv.y);
    c += pal(0.4) * pow(fbm(p * vec2(1.6, 0.5) + vec2(TIME * 0.05, 0.0)), 4.0) * smoothstep(-0.8, 1.2, p.y) * 0.5;
    int n = 5 + int(param(0) * 8.0);
    for (int i = 0; i < n; i++) {
        float f = float(i), k = hash(f + 3.0), s = 0.16 + 0.20 * hash(f + 8.0), e = spectrum(0.02 + k * 0.5);
        float beat = 0.5 + 0.5 * sin(TIME * (1.6 + k) + f * 2.0), up = fract(TIME * (0.025 + 0.02 * k) + f * 0.5698403 + 0.35);
        vec2 q = p - vec2((fract(f * 0.7548777 + 0.45) - 0.5) * 2.0 * ASPECT + 0.12 * sin(TIME * 0.3 + f), mix(-1.3, 1.6, up));
        q = rot(0.25 * sin(TIME * 0.4 + f)) * q / s;
        vec3 tint = pal(k + 0.05 * TIME);
        float wide = 1.0 + 0.18 * beat + 0.25 * e, r = length(q * vec2(1.0 / wide, 1.15));
        float rim = -0.12 + 0.07 * cos(q.x * 11.0);
        float bell = smoothstep(1.0, 0.94, r) * smoothstep(rim - 0.05, rim + 0.05, q.y);
        c += tint * bell * (0.10 + 0.9 * pow(clamp(r, 0.0, 1.0), 5.0) + 0.25 * pow(abs(cos(atan(q.x, q.y + 0.25) * 5.0)), 10.0)) * (0.35 + 1.4 * e + 0.4 * BEAT);
        c += tint * exp(-max(r - 0.9, 0.0) * 4.0) * 0.06 * param(1) * (1.0 + 4.0 * e);
        if (q.y < 0.1 && q.y > -3.2) for (int t = 0; t < 7; t++) {
            float g = (float(t) - 3.0) / 3.5, x = g * wide * 0.85 * (1.0 + 0.12 * q.y) + 0.13 * sin(q.y * 3.2 + TIME * 2.2 + g * 3.0 + f) * min(-q.y + 0.1, 1.6);
            c += pal(k + 0.2) * line(q.x - x, 0.018) * smoothstep(-2.0 - 1.1 * hash(f + g), -0.2, q.y) * smoothstep(0.1, -0.05, q.y) * (0.16 + 0.8 * e);
        }
    }
    return vec4(c, 1.0);
}
