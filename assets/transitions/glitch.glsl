// name: Glitch
// author: Bloodmilk
// param: Amount 0.5
vec3 transition(vec2 uv, float t) {
    float g = sin(t * PI) * param(0) * 2.0, r = floor(uv.y * 28.0);
    vec2 q = vec2(fract(uv.x + (hash(vec2(r, floor(TIME * 18.0))) - 0.5) * 0.3 * g), uv.y), c = vec2(0.012 * g, 0.0);
    if (hash(vec2(r, floor(t * 9.0))) < t) return vec3(to(q + c).r, to(q).g, to(q - c).b);
    return vec3(from(q + c).r, from(q).g, from(q - c).b);
}
