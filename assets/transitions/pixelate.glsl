// name: Pixelate
// author: Bloodmilk
vec3 transition(vec2 uv, float t) {
    float n = mix(400.0, 14.0, sin(clamp(t, 0.0, 1.0) * PI));
    vec2 g = vec2(n * ASPECT, n), q = (floor(uv * g) + 0.5) / g;
    return t < 0.5 ? from(q) : to(q);
}
