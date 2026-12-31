// name: Plasma Orb
// author: Bloodmilk
// kind: layer
// frame: 1.6 1.6
// param: Lightning 0.6
// param: Glass 0.5
// A glass ball full of lightning, which reaches further when it is louder.
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); float r = length(p), R = 0.70, a = atan(p.y, p.x); if (r > 0.79) return vec4(0.0);
    vec3 c = vec3(0.0); float inside = smoothstep(R, R - 0.01, r), far = r / R;
    for (int i = 0; i < 7; i++) { // each bolt leaves the middle one way and wanders
        float f = float(i), way = f / 7.0 * TAU + 1.2 * sin(TIME * (0.23 + 0.05 * f) + f * 2.0), loud = spectrum(0.03 + f * 0.09);
        float bend = (noise(vec2(far * 4.0 - TIME * 1.6, f * 9.0 + TIME * 0.7)) - 0.5) * 1.3 * far + (noise(vec2(far * 15.0 - TIME * 4.0, f * 5.0)) - 0.5) * 0.35 * far, d = a - way - bend; d = abs(mod(d + PI, TAU) - PI) * r;
        c += (pal(f * 0.13 + TIME * 0.03) + 0.25) * (line(d, 0.007 + 0.006 * loud) + 0.12 * line(d, 0.05)) * param(0) * (0.25 + 2.2 * loud) * smoothstep(0.0, 0.2, far);
    }
    c += (pal(0.4) + 0.6) * exp(-r * r * 110.0) * (0.8 + 1.4 * BASS) + pal(0.1) * exp(-r * 6.0) * 0.4; c *= inside;
    float rim = pow(clamp(far, 0.0, 1.0), 7.0) * inside, shine = smoothstep(0.17, 0.0, length((p - vec2(-0.27, 0.38)) * vec2(1.0, 1.6))) * 0.5;
    c += (pal(0.6) * rim * (0.5 + VOLUME) + shine) * param(1) * inside + pal(0.2) * line(r - R, 0.012) * 0.35;
    return vec4(c, clamp(max(luma(c) * 1.5, inside * 0.30), 0.0, 1.0));
}
