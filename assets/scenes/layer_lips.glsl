// name: Singing Lips
// author: Bloodmilk
// kind: layer
// frame: 1.9 1.2
// solid: yes
// param: Openness 0.6
// param: Smile 0.5
// Lips that open with the sound. Made for a microphone: they sing along with you.
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); float px = 3.0 / u_res.y, open = clamp(mix(VOLUME, MID, 0.4) * 1.1, 0.0, 1.0) * param(0), wide = 0.78 - 0.16 * open; p.y -= (0.16 * param(1)) * (p.x * p.x / 0.5 - 0.35);
    float x = clamp(abs(p.x) / wide, 0.0, 1.0), e = sqrt(max(1.0 - x * x, 0.0)), taper = pow(1.0 - x * x, 0.8);
    float bow = 0.05 * exp(-x * x * 60.0), topIn = open * 0.26 * pow(e, 1.4) + 0.006, topOut = topIn + 0.17 * taper + 0.05 * exp(-pow((x - 0.22) * 5.0, 2.0)) - bow, lowIn = -open * 0.44 * pow(e, 1.3) - 0.006, lowOut = lowIn - 0.23 * pow(1.0 - x * x, 0.7);
    float all_ = smoothstep(-px, px, topOut - p.y) * smoothstep(-px, px, p.y - lowOut) * step(abs(p.x), wide), hole = smoothstep(-px, px, topIn - p.y) * smoothstep(-px, px, p.y - lowIn);
    vec3 red = mix(pal(0.0), vec3(0.85, 0.03, 0.08), 0.35), c; bool upper = p.y > (topIn + lowIn) * 0.5; float t = upper ? (p.y - topIn) / max(topOut - topIn, 1e-3) : (lowIn - p.y) / max(lowIn - lowOut, 1e-3); t = clamp(t, 0.0, 1.0);
    float round_ = sin(clamp(t, 0.02, 0.98) * PI), lines_ = noise(vec2(p.x * 42.0 + (upper ? 0.0 : 9.0), t * 1.5)); c = red * (0.20 + 0.75 * round_) * (upper ? 0.75 : 1.0) * (0.86 + 0.22 * lines_);
    c += (upper ? 0.25 : 0.75) * exp(-pow((t - 0.42) * 6.0, 2.0) - pow((x - 0.25) * 3.2, 2.0)) * (0.5 + 0.6 * lines_) * vec3(1.0, 0.9, 0.9);
    vec3 in_ = vec3(0.05, 0.0, 0.01); vec2 g = vec2(p.x, p.y + 0.44 * open + 0.10 - 0.10 * open); float tongue = smoothstep(px * 3.0, -px * 3.0, length(g * vec2(1.0, 1.5)) - 0.30); in_ = mix(in_, vec3(0.75, 0.12, 0.17) * (0.45 + 1.3 * max(g.y, 0.0)) * (1.0 - 0.3 * exp(-abs(p.x) * 40.0)), tongue);
    float tooth = abs(fract(p.x / 0.115 + 0.5) - 0.5), edge = topIn - min(0.115, open * 0.3) - 0.012 * (1.0 - smoothstep(0.30, 0.5, tooth)) + 0.02 * x; vec3 white = vec3(0.92, 0.89, 0.84) * (0.55 + 0.45 * smoothstep(0.5, 0.36, tooth)) * (1.0 - 0.7 * x * x); in_ = mix(in_, white, smoothstep(-px, px, p.y - edge) * step(x, 0.86));
    c = mix(c, in_ * smoothstep(0.0, 0.05, topIn - p.y + 0.02), hole); return vec4(c * all_, all_);
}
