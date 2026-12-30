// name: Wipe
// author: Bloodmilk
// param: Angle 0.1
// param: Edge light 0.5
vec3 transition(vec2 uv, float t) {
    float a = param(0) * TAU, e = smoothstep(0.0, 1.0, t) * 1.2 - 0.1;
    vec2 n = vec2(cos(a), sin(a));
    float d = dot(centre(uv), n) / (abs(n.x) * ASPECT + abs(n.y)) * 0.5 + 0.5;
    return mix(from(uv), to(uv), smoothstep(-0.03, 0.03, e - d)) + pal(0.1) * exp(-abs(e - d) * 60.0) * param(1) * 2.0;
}
