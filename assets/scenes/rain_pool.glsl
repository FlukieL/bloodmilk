// name: Rain Pool
// author: Bloodmilk
// mood: Calm, gentle
// param: Drops 0.5
// param: Ripple 0.5
float water(vec2 p) {
    float h = 0.05 * noise(p * 3.0 + TIME * 0.4);
    for (int i = 0; i < 4 + int(param(0) * 10.0); i++) {
        float f = float(i), len = 2.0 + hash(f) * 1.6, t = TIME / len + hash(f + 9.0), id = floor(t);
        t = fract(t) * len;
        vec2 o = (vec2(hash(id * 7.1 + f), hash(id * 3.3 + f + 40.0)) - 0.5) * vec2(2.2 * ASPECT, 2.2);
        float r = length(p - o), front = t * 0.75;
        h += sin((r - front) * 42.0) * exp(-abs(r - front) * 9.0) * exp(-t * 1.5) * (0.10 + 0.5 * spectrum(hash(f + 2.0) * 0.6)) * (0.3 + param(1));
    }
    float r = length(p);
    return h + sin(r * 30.0 - TIME * 9.0) * exp(-r * 2.5) * 0.10 * BASS * (0.3 + param(1));
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv), e = vec2(0.006, 0.0);
    float h = water(p);
    vec2 g = vec2(water(p + e.xy) - h, water(p + e.yx) - h) / e.x;
    vec2 q = p + g * 0.10;
    vec3 n = normalize(vec3(-g * 0.45, 1.0));
    vec3 c = mix(pal(0.6), pal(0.05), clamp(fbm(q * 1.3 + TIME * 0.05) * 1.5 - 0.2, 0.0, 1.0)) * (0.06 + 0.25 * u_slow.x);
    vec3 l = normalize(vec3(0.5 * sin(TIME * 0.2), 0.7, 0.7));
    c += pal(0.25 + q.x * 0.15) * pow(max(dot(reflect(vec3(0, 0, -1), n), l), 0.0), 14.0) * 1.1;
    c += pal(0.5 + q.y * 0.2) * pow(max(dot(n, normalize(vec3(-0.8, -0.3, 0.5))), 0.0), 7.0) * 0.8;
    c += pal(0.35) * smoothstep(0.03, 0.2, h) * (0.3 + BEAT);
    return vec4(c, 1.0);
}
vec2 path(float t) { return ring(t, 0.50 + 0.06 * BASS + 0.02 * sin(TIME * 2.0)); }
