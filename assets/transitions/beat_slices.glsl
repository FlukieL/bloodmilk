// name: Beat Slices
// author: Bloodmilk
// param: Slices 0.4
vec3 transition(vec2 uv, float t) {
    float n = floor(4.0 + param(0) * 20.0), i = floor(uv.x * n), s = mod(i, 2.0) * 2.0 - 1.0;
    float e = smoothstep(0.0, 1.0, clamp(t * 1.5 - hash(i) * 0.5, 0.0, 1.0));
    float y = uv.y + s * e;
    vec3 c = y < 0.0 || y > 1.0 ? to(vec2(uv.x, y - s)) : from(vec2(uv.x, y));
    return c * (1.0 + BEAT * 0.5 * sin(e * PI));
}
