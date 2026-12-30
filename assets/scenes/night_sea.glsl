// name: Night Sea
// author: Bloodmilk
// tags: calm, dreamy, moody
// kind: scene
// feedback: off
// param: Waves 0.5
// param: Glow 0.6
// Open water under a big moon. Bass raises the swell, beats light rings in the water.
float sea(vec2 p, int n) { // sharp crests, wide troughs, each wave pushed along by the ones before
    float f = 0.55, w = 1.0, s = 0.0, all = 0.0, sp = 1.1, a = 0.4;
    for (int i = 0; i < n; i++) {
        vec2 d = vec2(sin(a), cos(a)); float x = dot(d, p) * f + TIME * sp, k = exp(sin(x) - 1.0);
        p -= d * k * cos(x) * w * 0.32; s += k * w; all += w; w *= 0.80; f *= 1.21; sp *= 1.08; a += 2.399;
    }
    return s / all;
}
vec3 heaven(vec3 rd, vec3 moon) {
    float y = max(rd.y, 0.0), m = dot(rd, moon);
    vec3 c = mix(pal(0.05) * 0.38, pal(0.62) * 0.05, smoothstep(0.0, 0.5, y)) + pal(0.25) * 0.25 * exp(-y * 14.0);
    vec2 q = rd.xz / (y + 0.12);
    float cl = smoothstep(0.45, 0.8, fbm(q * 0.55 + vec2(TIME * 0.02, 0.0))) * smoothstep(0.02, 0.2, y);
    vec3 pale = mix(pal(0.45), vec3(1.0), 0.6);
    c += pale * (0.10 + 0.25 * BASS) * pow(max(m, 0.0), 24.0) + pale * cl * (0.03 + 0.3 * pow(max(m, 0.0), 10.0));
    vec2 st = rd.xy / max(rd.z, 0.1) * 60.0; float h = hash(floor(st));
    c += step(0.985, h) * smoothstep(0.35, 0.0, length(fract(st) - 0.5)) * (0.4 + 2.0 * spectrum(fract(h * 777.0))) * (1.0 - cl) * smoothstep(0.03, 0.2, y);
    return c + pale * 1.9 * smoothstep(0.9945, 0.9950, m) * (0.25 + 0.75 * smoothstep(0.25, 0.7, fbm(rd.xy * 26.0 + 3.0))) * (1.0 - 0.45 * cl);
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    float deep = 0.55 + 1.5 * param(0) * (0.35 + 1.1 * u_slow.x);
    vec3 ro = vec3(0.0, 1.25 + 0.12 * sin(TIME * 0.5), TIME * 0.7), rd = normalize(vec3(p.x, p.y - 0.12, 1.7)), moon = normalize(vec3(0.33, 0.31, 1.0));
    rd.xy = rot(0.035 * sin(TIME * 0.4)) * rd.xy;
    if (rd.y > -0.004) return vec4(heaven(rd, moon), 1.0);
    float t = ro.y / -rd.y, back = (ro.y + deep) / -rd.y; vec3 q = ro + rd * t; // between the highest crest and the lowest trough
    for (int i = 0; i < 48; i++) { q = ro + rd * t; float h = sea(q.xz, 9) * deep - deep; if (q.y < h + 0.004 * t || t > back) break; t += (q.y - h) * 0.75 + 0.002; }
    float e = 0.012 + 0.0022 * t, h0 = sea(q.xz, 22);
    vec3 n = normalize(vec3((h0 - sea(q.xz + vec2(e, 0.0), 22)) * deep, e, (h0 - sea(q.xz + vec2(0.0, e), 22)) * deep));
    n = normalize(mix(n, vec3(0, 1, 0), 0.85 * min(1.0, sqrt(t * 0.012))));
    float fr = 0.03 + 0.97 * pow(1.0 - max(dot(n, -rd), 0.0), 5.0); vec3 r = reflect(rd, n); r.y = abs(r.y);
    vec3 c = heaven(r, moon) * fr + pal(0.68) * (0.02 + 0.16 * h0 * h0);
    c += mix(pal(0.45), vec3(1.0), 0.6) * pow(max(dot(r, moon), 0.0), 220.0) * 2.5;
    float g = param(1), far = exp(-t * 0.05);
    float spark = noise(q.xz * 9.0 + TIME * 0.4) * noise(q.xz * 23.0 - TIME * 0.6);
    vec2 drop = vec2((hash(BEATS) - 0.5) * 5.0, ro.z + 4.0 + 4.0 * hash(BEATS + 3.0)); // the water glows where something touched it
    float ring = length(q.xz - drop) - 5.5 * (1.0 - BEAT);
    c += g * mix(pal(0.3), vec3(1.0), 0.1) * (exp(-ring * ring * 14.0) + 0.25 * exp(-ring * ring * 1.5) * h0) * BEAT * (0.3 + 3.0 * h0 * h0) * (0.5 + spark * 1.6) * 1.6 * far;
    c += g * pal(0.35 + 0.05 * q.x) * smoothstep(0.42, 0.85, h0) * (0.25 + 3.5 * spectrum(0.1 + 0.6 * fract(q.x * 0.11 + 0.5))) * smoothstep(0.15, 0.6, spark) * far;
    return vec4(mix(c, heaven(normalize(vec3(rd.x, 0.004, rd.z)), moon), smoothstep(25.0, 130.0, t)), 1.0);
}
vec2 path(float t) { float x = mix(-0.8, 0.8, t) * ASPECT; return vec2(x, -0.1 + 0.07 * sin(x * 2.2 + TIME * 0.8) + 0.05 * u_slow.x); }
