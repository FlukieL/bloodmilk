// name: Voice Ribbon
// author: Bloodmilk
// kind: layer
// feedback: off
// param: Height 0.2
// param: Amount 0.6
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    float y = p.y + 0.95 - param(0) * 1.9, env = smoothstep(0.0, 0.2, uv.x) * smoothstep(1.0, 0.8, uv.x);
    vec3 c = vec3(0.0);
    for (int i = 0; i < 4; i++) {
        float f = float(i), w = wave(uv.x * (0.6 + f * 0.08) + 0.02 + f * 0.03) * (0.7 - f * 0.12) * param(1) * env;
        c += pal(uv.x * 0.4 + f * 0.15 + TIME * 0.05) * line(y - w, 0.004 + 0.003 * f) * (1.0 - f * 0.2) * env;
    }
    return vec4(c, clamp(max(c.r, max(c.g, c.b)), 0.0, 1.0));
}
