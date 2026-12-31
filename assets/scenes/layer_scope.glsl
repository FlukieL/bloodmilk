// name: Wave Ring
// author: Bloodmilk
// kind: layer
// frame: 1.9 1.9
// param: Amount 0.5
// param: Lines 3 from 1 to 5
// The sound wave itself, bent into a ring that closes without a seam.
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); float a = atan(p.y, p.x) / TAU + 0.5, r = length(p); vec3 c = vec3(0.0);
    for (int i = 0; i < 5; i++) {
        float f = float(i); if (f + 0.5 > param(1)) break;
        float x = fract(a + f * 0.07 + TIME * 0.015 * (f + 1.0));
        float w = wave(x * 0.9 + 0.05) * smoothstep(0.0, 0.06, x) * smoothstep(1.0, 0.94, x);
        c += pal(a * 1.0 + f * 0.16 + TIME * 0.04) * line(r - 0.60 - 0.05 * BASS - w * 0.55 * param(0) * (1.0 - 0.14 * f), 0.006 + 0.003 * f) * (1.2 - 0.18 * f);
    }
    c *= smoothstep(0.95, 0.85, r); return vec4(c, clamp(max(c.r, max(c.g, c.b)), 0.0, 1.0));
}
