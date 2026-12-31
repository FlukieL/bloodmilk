// name: Beating Heart
// author: Bloodmilk
// kind: layer
// frame: 1.5 1.4
// solid: yes
// param: Shine 0.6
// param: Rings 0.6
// A glossy heart that beats with the music and sends out rings.
float heart(vec2 p) { p.x = abs(p.x); p.y += 0.52; if (p.y + p.x > 1.0) return length(p - vec2(0.25, 0.75)) - 0.35355; vec2 a = p - vec2(0.0, 1.0), b = p - 0.5 * max(p.x + p.y, 0.0); return sqrt(min(dot(a, a), dot(b, b))) * sign(p.x - p.y); }
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); float px = 3.0 / u_res.y, big = 0.80 * (1.0 + 0.10 * BEAT + 0.10 * BASS), d = heart(p / big) * big, body = smoothstep(px, -px, d); vec3 ink = mix(pal(0.0), vec3(0.9, 0.02, 0.08), 0.25);
    float deep = clamp(-d / 0.22, 0.0, 1.0), dome = sqrt(1.0 - (1.0 - deep) * (1.0 - deep)); vec2 e = vec2(0.01, 0.0), n = vec2(heart((p + e) / big) - heart((p - e) / big), heart((p + e.yx) / big) - heart((p - e.yx) / big)) * big / 0.02 * (1.0 - deep);
    float lit = clamp(dot(normalize(vec3(n, 0.35 + dome)), normalize(vec3(-0.45, 0.65, 0.7))), 0.0, 1.0); vec3 c = ink * (0.12 + 0.95 * lit) + (mix(pal(0.45), vec3(1.0), 0.6)) * pow(lit, 26.0) * 1.3 * param(0) + pal(0.3) * pow(1.0 - deep, 3.0) * 0.35; c *= body;
    float k = body; vec3 out_ = vec3(0.0); for (int i = 0; i < 2; i++) { float t = fract(1.0 - BEAT + float(i) * 0.5), ring_ = line(d - 0.24 * t, 0.006) * (1.0 - t) * param(1) * step(0.02, BEAT); out_ += pal(0.2 + 0.3 * float(i)) * ring_; }
    out_ += ink * exp(-max(d, 0.0) * 14.0) * (0.15 + 0.5 * BASS); out_ *= (1.0 - body) * smoothstep(0.74, 0.55, max(abs(p.x) * 0.95, abs(p.y))); return vec4(c + out_, clamp(k + luma(out_) * 1.5, 0.0, 1.0));
}
