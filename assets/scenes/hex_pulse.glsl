// name: Hex Pulse
// author: Bloodmilk
// tags: bright, energetic
// kind: scene
// feedback: off
// param: Size 0.4
// param: Ripple 0.6
vec4 comp(vec2 uv) {
    vec2 p = rot(TIME * 0.03) * centre(uv) * mix(12.0, 4.0, param(0));
    const vec2 s = vec2(1.0, 1.7320508);
    vec4 h = floor(vec4(p, p - vec2(0.5, 1.0)) / s.xyxy) + 0.5;
    vec4 g = vec4(p - h.xy * s, p - (h.zw + 0.5) * s);
    bool first = dot(g.xy, g.xy) < dot(g.zw, g.zw);
    vec2 q = first ? g.xy : g.zw, id = first ? h.xy * s : (h.zw + 0.5) * s;
    vec2 a = abs(q);
    float edge = 0.5 - max(dot(a, s * 0.5), a.x), r = length(id);
    float e = spectrum(fract(r * 0.07 + hash(id) * 0.12) * 0.9);
    float ring = exp(-abs(r - (1.0 - BEAT) * 14.0) * 0.9) * param(1);
    float size = smoothstep(0.0, 0.04, edge - 0.25 * (1.0 - clamp(e * 1.3 + ring, 0.0, 1.0)));
    vec3 c = pal(r * 0.05 - TIME * 0.05 + hash(id) * 0.1) * size * (0.06 + 1.2 * e + 0.9 * ring);
    c += pal(0.4 + r * 0.03) * line(edge, 0.015) * (0.06 + 0.5 * ring);
    return vec4(c, 1.0);
}
vec2 path(float t) { return ring(t, 0.55 + 0.10 * BEAT); }
