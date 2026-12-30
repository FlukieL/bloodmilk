// name: Fractal Gate
// author: Bloodmilk
// tags: dark, hypnotic, trippy
// param: Fold 0.5
// param: Speed 0.4
vec2 shape(vec3 p) { // distance, colour
    p.z = mod(p.z, 4.0) - 2.0;
    float s = 1.0, trap = 9.0;
    p.xy = rot(0.3 * sin(TIME * 0.1)) * p.xy;
    for (int i = 0; i < 6; i++) {
        p = abs(p) - vec3(0.55, 0.85, 0.5) - vec3(0.12 * param(0), 0.0, 0.1 * BASS);
        p.xy = rot(0.62 + 0.5 * param(0)) * p.xy;
        p.yz = rot(0.35) * p.yz;
        p *= 1.42; s *= 1.42;
        trap = min(trap, length(p.xy) / s * 2.0);
    }
    vec3 q = abs(p) - vec3(0.65, 0.1, 0.8);
    return vec2((length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0)) / s, trap);
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 ro = vec3(0.12 * sin(TIME * 0.3), 0.12 * cos(TIME * 0.23), TIME * (0.25 + 1.4 * param(1))), rd = normalize(vec3(rot(TIME * 0.06) * p, 1.1));
    float t = 0.05;
    vec3 glow = vec3(0.0);
    vec2 d = vec2(1.0);
    for (int i = 0; i < 72 && t < 14.0; i++) {
        d = shape(ro + rd * t);
        d.x = max(d.x, 0.22 - length((ro + rd * t).xy)); // keeps the way through clear
        glow += pal(d.y * 0.6 + t * 0.05) * exp(-max(d.x, 0.0) * 60.0) * exp(-t * 0.35) * 0.011;
        if (d.x < 0.0015 * t) break;
        t += max(d.x * 0.75, 0.004);
    }
    vec3 q = ro + rd * t, e = vec3(0.003, 0.0, 0.0);
    vec3 n = normalize(vec3(shape(q + e.xyy).x, shape(q + e.yxy).x, shape(q + e.yyx).x) - shape(q).x + 1e-6);
    float rim = pow(1.0 - abs(dot(n, rd)), 3.0), lit = max(dot(n, normalize(vec3(0.4, 0.7, -0.6))), 0.0);
    vec3 c = glow * (0.35 + 1.6 * u_slow.x + 0.8 * BEAT);
    c += pal(d.y + 0.1) * exp(-t * 0.35) * step(t, 13.9) * (0.04 + 0.35 * lit * lit + 1.3 * rim) * (0.35 + 1.3 * spectrum(clamp(d.y * 0.5, 0.0, 1.0)));
    c += pal(0.3) * exp(-length(p) * 3.5) * smoothstep(3.0, 12.0, t) * (0.2 + BASS);
    return vec4(c, 1.0);
}
vec2 path(float t) { return rot(-0.3 * sin(TIME * 0.2)) * ring(t, 0.50 + 0.06 * BASS); }
