// name: Fade
// author: Bloodmilk
vec3 transition(vec2 uv, float t) { return mix(from(uv), to(uv), smoothstep(0.0, 1.0, t)); }
