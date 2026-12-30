// name: Iris
// author: Bloodmilk
vec3 transition(vec2 uv, float t) {
    float d = length(centre(uv)) - smoothstep(0.0, 1.0, t) * (ASPECT + 1.0) * 1.1 + 0.04;
    return mix(to(uv), from(uv), smoothstep(-0.02, 0.02, d)) + pal(0.3) * exp(-abs(d) * 30.0) * smoothstep(0.0, 0.05, t) * smoothstep(1.0, 0.95, t);
}
