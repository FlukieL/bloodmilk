// name: Neon Frame
// author: Bloodmilk
// kind: layer
// param: Inset 0.15
// param: Thickness 0.4
// param: Chase 0.5
// A neon tube round the edge of the picture. Light runs along it, and it flares on beats.
vec4 comp(vec2 uv) {
    vec2 p = centre(uv), size = vec2(ASPECT, 1.0) - 0.03 - 0.35 * param(0), b = abs(p) - size + 0.12; float d = abs(length(max(b, 0.0)) + min(max(b.x, b.y), 0.0) - 0.12), a = atan(p.y / size.y, p.x / size.x) / TAU + 0.5;
    float s = spectrum(abs(fract(a * 2.0) * 2.0 - 1.0) * 0.7 + 0.03), w = 0.004 + 0.012 * param(1), run = pow(0.5 + 0.5 * cos((a * 3.0 - TIME * 0.35) * TAU), 6.0) * param(2); vec3 ink = pal(a * 2.0 + TIME * 0.04);
    float tube = smoothstep(w + 3.0 / u_res.y, w, d), glow = exp(-d / (0.03 + 0.09 * s + 0.03 * BEAT)); vec3 c = mix(ink, vec3(1.0), 0.55) * tube * (0.55 + 0.9 * s + 0.6 * BEAT + run) + ink * glow * (0.18 + 0.6 * s + 0.3 * BEAT + 0.4 * run);
    return vec4(c, clamp(max(tube, glow * 0.6), 0.0, 1.0));
}
