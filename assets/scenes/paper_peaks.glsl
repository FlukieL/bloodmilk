// name: Paper Peaks
// author: Bloodmilk
// tags: bright, calm, playful
// kind: scene
// feedback: off
// param: Drift 0.4
// param: Music height 0.6
// Sheets of cut paper, the far ones pale and the near ones strong. Each has its own pitches.
const int SHEETS = 7;
float ridge(float x, float i) {
    float z = x * (1.15 - i * 0.07) + i * 7.3 + SEED * 40.0 + TIME * (0.02 + 0.022 * i) * (0.3 + 2.0 * param(0));
    float u = fract(z * 0.21 + i * 0.17) * 2.0 - 1.0, band = 0.04 + 0.72 * sqrt(u * u + 0.02), s = 0.0; // round, so no hill ends in a needle
    for (int k = -2; k <= 2; k++) s += 0.2 * spectrum(band + 0.022 * float(k));
    return 0.42 - i * 0.215 + 0.5 * (noise(vec2(z * 1.5, i)) - 0.5) + 0.07 * noise(vec2(z * 6.0, i + 9.0)) + (0.1 + 0.95 * param(1)) * s * (0.55 + 0.45 * noise(vec2(z * 3.0, i + 4.0)));
}
float cloud(vec2 p, float i) {
    float d = 9.0;
    for (int k = 0; k < 4; k++) { float f = float(k); d = min(d, length(p - vec2((f - 1.5) * 0.15, 0.05 * sin(f * 2.4 + i))) - 0.09 - 0.05 * hash(f + i * 5.0)); }
    return max(d, -p.y - 0.06);
}
vec3 sheet(vec3 c, float d, float shade, vec3 tint, float px) { // a cut edge, and its shadow on what lies behind
    c *= 1.0 - 0.5 * smoothstep(0.10, -0.03, shade) * smoothstep(-px, px, d);
    return mix(c, tint * (1.0 + 0.35 * smoothstep(-0.014, 0.0, d)), smoothstep(px, -px, d));
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv), off = vec2(-0.03, 0.045);
    float px = 2.0 / u_res.y, grain = 0.93 + 0.09 * noise(uv * u_res.xy * 0.35) + 0.05 * noise(uv * vec2(90.0, 700.0));
    vec3 c = mix(mix(pal(0.62), vec3(1.0), 0.30), mix(pal(0.25), vec3(1.0), 0.45), uv.y);
    vec2 sun = vec2(0.30 * ASPECT + 0.1 * sin(TIME * 0.05), 0.55);
    for (int k = 4; k >= 0; k--) { // the sun is a stack of discs that the bass pushes apart
        float f = float(k), r = 0.17 + f * (0.045 + 0.075 * BASS) + 0.03 * BEAT, a = atan(p.y - sun.y, p.x - sun.x);
        float wob = 0.012 * f * sin(a * (8.0 + f * 2.0) + TIME * (0.4 - 0.2 * f));
        c = sheet(c, length(p - sun) - r - wob, length(p - sun + off) - r - wob, mix(pal(0.12 + f * 0.05), vec3(1.0), 0.05 + f * 0.13), px);
    }
    for (int i = 0; i < SHEETS; i++) {
        float f = float(i);
        if (i < 4) { // clouds hang between the sheets and hop on the beat
            float w = 2.0 * ASPECT + 1.2, x = mod(f * 1.37 + TIME * (0.03 + 0.012 * f), w) - 0.5 * w;
            vec2 q = p - vec2(x, 0.72 - f * 0.13 + 0.05 * BEAT * (mod(BEATS + f, 2.0) < 1.0 ? 1.0 : 0.25));
            c = sheet(c, cloud(q, f), cloud(q + off, f), mix(pal(0.45), vec3(1.0), 0.88) * 1.5, px);
        }
        float near = f / float(SHEETS - 1);
        vec3 tint = mix(mix(pal(0.08 + f * 0.13), vec3(1.0), 0.30 * (1.0 - near)), pal(0.62) * 0.25, near * near * 0.7);
        c = sheet(c, (p.y - ridge(p.x, f)) * 0.75, (p.y + off.y - ridge(p.x + off.x, f)) * 0.75, tint, px);
    }
    return vec4(c * grain * 1.1, 1.0);
}
vec2 path(float t) { float x = mix(-0.8, 0.8, t) * ASPECT; return vec2(x, 0.32 + 0.12 * sin(x * 1.6 + TIME * 0.3) + 0.08 * u_slow.x); }
