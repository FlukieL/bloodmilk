// name: Zoom Blur
// author: Bloodmilk
// param: Strength 0.6
vec3 transition(vec2 uv, float t) {
    float e = smoothstep(0.0, 1.0, t);
    vec3 s = vec3(0.0);
    for (int i = 0; i < 12; i++) {
        float k = (float(i) + hash(uv * 913.0)) / 12.0;
        vec2 a = 0.5 + (uv - 0.5) * (1.0 - e * param(0) * k), b = 0.5 + (uv - 0.5) * (1.0 - (1.0 - e) * param(0) * 0.7 * k);
        s += mix(from(a), to(b), e);
    }
    return s / 12.0;
}
