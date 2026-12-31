// name: Stage Lights
// author: Bloodmilk
// kind: layer
// param: Beams 5 from 2 to 8
// param: Swing 0.6
// param: Smoke 0.5
// Moving spotlights along the top of the picture. Each follows its own part of the sound.
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); vec3 c = vec3(0.0); float haze = mix(1.0, 0.35 + 1.3 * noise(p * 2.4 + vec2(TIME * 0.12, TIME * 0.05)) * (0.5 + noise(p * 5.5 - TIME * 0.1)), param(2));
    for (int i = 0; i < 8; i++) {
        float f = float(i); if (f + 0.5 > param(0)) break; float x = ((f + 0.5) / param(0) * 2.0 - 1.0) * ASPECT * 0.9, a = param(1) * 0.75 * sin(TIME * (0.55 + 0.07 * f) + f * 1.9 + 0.8 * floor(BEATS * 0.25)), loud = spectrum(0.03 + 0.10 * f);
        vec2 q = rot(a) * (p - vec2(x, 1.0)); float down = -q.y; vec3 ink = pal(f * 0.17 + 0.2 * floor(BEATS * 0.25)) + 0.06;
        if (down > 0.0) { float w = 0.025 + 0.15 * down; c += ink * exp(-q.x * q.x / (w * w) * 2.2) * (0.12 + 1.1 * loud + 0.35 * BEAT) * exp(-down * 0.75) * haze; }
        c += (ink + 0.5) * exp(-dot(q, q) * 420.0) * (0.4 + 1.8 * loud);
    }
    return vec4(c, clamp(max(c.r, max(c.g, c.b)), 0.0, 1.0));
}
