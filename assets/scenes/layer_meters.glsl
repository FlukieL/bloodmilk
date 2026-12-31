// name: Needle Meters
// author: Bloodmilk
// kind: layer
// frame: 2.1 0.8
// solid: yes
// param: Backlight 0.7
// Two old hi-fi meters: low sounds on the left, high ones on the right.
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); float px = 2.0 / u_res.y, side = p.x < 0.0 ? 0.0 : 1.0; vec2 q = vec2(abs(p.x) - 0.52, p.y), b = abs(q) - vec2(0.48, 0.36) + 0.05;
    q.x *= side * 2.0 - 1.0; float d = length(max(b, 0.0)) + min(max(b.x, b.y), 0.0) - 0.05, body = smoothstep(px, -px, d), face = smoothstep(px, -px, d + 0.028);
    vec2 o = q - vec2(0.0, -0.42); float a = atan(o.x, o.y), r = length(o), loud = clamp(side < 0.5 ? mix(BASS, u_slow.x, 0.4) : mix(max(MID, TREBLE), max(u_slow.y, u_slow.z), 0.4), 0.0, 1.15), at = -0.72 + 1.32 * loud;
    vec3 paper = mix(pal(0.45), vec3(1.0, 0.93, 0.80), 0.7) * (0.25 + 0.75 * param(0)) * (0.55 + 0.45 * exp(-dot(q - vec2(0.0, -0.1), q - vec2(0.0, -0.1)) * 5.0)) * (0.8 + 0.25 * BEAT), ink = vec3(0.03, 0.025, 0.03), c = paper;
    float mark = (a + 0.72) / 1.32 * 10.0, near = abs(fract(mark + 0.5) - 0.5) * 0.132 * r, on = step(-0.5, mark) * step(mark, 10.5), big = step(abs(mod(floor(mark + 0.5), 5.0)), 0.1);
    c = mix(c, ink, on * smoothstep(0.004 + px, 0.004, near) * step(0.585, r) * step(r, 0.63 + 0.03 * big));
    c = mix(c, mark > 7.0 ? vec3(0.75, 0.03, 0.03) : ink, step(-0.05, mark) * step(mark, 10.05) * smoothstep(px, 0.0, abs(r - 0.585) - (mark > 7.0 ? 0.010 : 0.003)));
    float needle = abs(sin(a - at)) * r; c = mix(c, c * 0.55, smoothstep(0.02, 0.0, abs(sin(a - at + 0.02)) * r) * step(r, 0.61) * 0.6); c = mix(c, ink, smoothstep(0.004 + px, 0.004, needle) * step(r, 0.62) * step(0.0, o.y));
    c = mix(c, vec3(0.05), smoothstep(px, -px, r - 0.13)); vec2 l = q - vec2(0.36, 0.24); float lamp = smoothstep(px, -px, length(l) - 0.022); // a lamp for peaks
    c = mix(c, vec3(1.0, 0.05, 0.03) * (0.15 + 2.4 * smoothstep(0.75, 0.95, loud)), lamp); c += vec3(1.0, 0.1, 0.05) * exp(-length(l) * 30.0) * smoothstep(0.75, 0.95, loud) * 0.6;
    c += 0.07 * smoothstep(0.02, -0.02, q.x * 0.4 - q.y + 0.18) * step(-0.36, q.y); vec3 edge = mix(pal(0.15), vec3(0.2), 0.6) * (0.12 + 0.35 * smoothstep(-0.36, 0.36, q.y));
    return vec4(mix(edge, c, face) * body, body);
}
