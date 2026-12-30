// name: Melt
// author: Bloodmilk
vec3 transition(vec2 uv, float t) {
    float e = smoothstep(0.0, 1.0, t);
    float k = smoothstep(0.0, 0.25, e * 1.25 - (1.0 - clamp(luma(from(uv)), 0.0, 1.0)) * 0.6 - noise(uv * 6.0) * 0.4);
    return mix(from(uv - vec2(0.0, 0.25 * e * noise(vec2(uv.x * 30.0, 0.0)))), to(uv), k);
}
