// name: Swirl
// author: Bloodmilk
// param: Turns 0.5
vec3 transition(vec2 uv, float t) {
    vec2 p = centre(uv);
    vec2 q = uncentre(rot(sin(t * PI) * param(0) * 9.0 * exp(-dot(p, p) * 0.8)) * p);
    return mix(from(q), to(q), smoothstep(0.0, 1.0, t));
}
