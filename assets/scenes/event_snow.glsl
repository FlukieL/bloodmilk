// name: Snowfall
// author: Bloodmilk
// kind: event
// feedback: off
// param: Amount 0.6
// param: Wind 0.5
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    float k = 0.0;
    int n = 3 + int(param(0) * 7.0);
    for (int i = 0; i < n; i++) {
        float f = float(i), s = 3.0 + f * 1.8;
        vec2 q = p * s + vec2(TIME * (param(1) - 0.5) * 2.0 + 0.4 * sin(TIME * 0.5 + p.y * 2.0 + f), TIME * (0.9 + 0.15 * f)) + f * 7.7;
        vec2 id = floor(q), g = fract(q) - 0.5 - (hash2(id) - 0.5) * 0.7;
        k += smoothstep(0.10 * hash(id + 5.0) + 0.02, 0.0, length(g)) * step(0.4, hash(id)) * (1.0 - f * 0.07);
    }
    k = clamp(k, 0.0, 1.0) * (0.85 + 0.3 * TREBLE) * smoothstep(0.0, 0.06, PROGRESS) * smoothstep(1.0, 0.9, PROGRESS);
    return vec4(vec3(0.95, 0.97, 1.0) * k, k);
}
