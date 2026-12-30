// name: Heart Core
// author: Bloodmilk
// mood: Pulsing, dark
// kind: scene
// feedback: off
// param: Spikes 0.5
// param: Detail 0.5
float shape(vec3 p) {
    float r = length(p);
    vec3 n = p / max(r, 1e-3);
    float a = 4.0 + param(1) * 8.0;
    float d = sin(n.x * a + TIME) * sin(n.y * a * 1.1 - TIME * 0.7) * sin(n.z * a + TIME * 0.4);
    float e = spectrum(abs(n.y) * 0.6 + 0.03);
    return r - 0.85 - 0.18 * BASS - d * (0.06 + 0.45 * param(0) * e + 0.12 * BEAT);
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 ro = vec3(0, 0, -2.7), rd = normalize(vec3(p, 1.7));
    ro.xz = rot(TIME * 0.17) * ro.xz; rd.xz = rot(TIME * 0.17) * rd.xz;
    float t = 0.9, d = 1.0, glow = 0.0;
    for (int i = 0; i < 56 && t < 6.0; i++) { d = shape(ro + rd * t); glow += exp(-max(d, 0.0) * 7.0); if (d < 0.003) break; t += d * 0.55; }
    vec3 c = pal(0.7) * 0.03 / (0.3 + dot(p, p));
    if (d < 0.02) {
        vec3 q = ro + rd * t;
        vec2 e = vec2(0.004, 0.0);
        vec3 n = normalize(vec3(shape(q + e.xyy), shape(q + e.yxy), shape(q + e.yyx)) - shape(q));
        float fr = pow(1.0 - max(dot(n, -rd), 0.0), 3.0), l = max(dot(n, normalize(vec3(0.5, 0.8, -0.4))), 0.0);
        float h = (length(q) - 0.75) * 2.0;
        c = pal(h + 0.05) * (0.12 + 0.6 * l) + pal(h + 0.4) * fr * (1.0 + 2.0 * BEAT);
        c += pow(max(dot(reflect(rd, n), normalize(vec3(0.5, 0.8, -0.4))), 0.0), 30.0) * 0.6;
    }
    c += pal(0.15) * glow * 0.012 * (0.5 + 2.0 * u_slow.x);
    return vec4(c, 1.0);
}
vec2 path(float t) { float r = 1.0 + 0.18 * BASS + 0.10 * BEAT; return ring(t, 1.5 * r / sqrt(7.29 - r * r)); }
