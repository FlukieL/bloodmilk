// name: Burn
// author: Bloodmilk
vec3 transition(vec2 uv, float t) {
    float d = fbm(uv * vec2(ASPECT, 1.0) * 5.0) - t * 1.15 + 0.08;
    return mix(to(uv), from(uv), smoothstep(-0.01, 0.01, d)) + (pal(0.05) * 2.0 + 0.4) * exp(-abs(d) * 55.0) * smoothstep(0.0, 0.1, t) * smoothstep(1.0, 0.9, t);
}
