// name: Edge Flames
// author: Bloodmilk
// kind: layer
// param: Height 0.4
// param: Fierce 0.5
// Fire along the bottom of the picture, highest where the sound is.
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); float y = p.y + 1.0, s = spectrum(abs(uv.x * 2.0 - 1.0) * 0.6 + 0.03), tall = (0.20 + 0.9 * param(0)) * (0.35 + 0.35 * u_slow.w + 0.9 * s); if (y > tall * 2.2) return vec4(0.0);
    float fast = 1.0 + 1.6 * param(1); vec2 q = vec2(p.x * 2.6, y * 1.7 - TIME * fast); q.x += (noise(vec2(p.x * 3.0, y * 2.0 - TIME * fast * 0.7)) - 0.5) * 1.3 * y; float n = fbm(q) * 1.15 + 0.35 * noise(q * vec2(3.6, 2.2) + 7.0);
    float heat = clamp(n * 1.35 - y / tall * 0.75 - 0.12, 0.0, 1.2) * smoothstep(tall * 2.2, tall * 1.2, y), k = smoothstep(0.02, 0.5, heat);
    vec3 c = mix(pal(0.0) * 0.8, pal(0.25) * 1.2, smoothstep(0.1, 0.6, heat)); c = mix(c, mix(pal(0.45), vec3(1.0, 0.95, 0.8), 0.6) * 1.7, smoothstep(0.75, 1.25, heat) * 0.8); return vec4(c * k, k);
}
