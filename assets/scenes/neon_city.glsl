// name: Neon City
// author: Bloodmilk
// mood: Night drive, retro
// param: Speed 0.4
// param: Towers 0.6
float tower(vec2 id) {
    float h = hash(id);
    return (0.25 + 2.0 * h * h + 2.2 * param(1) * spectrum(h * 0.8 + 0.02)) * smoothstep(0.4, 1.6, abs(id.x + 0.5));
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    vec3 ro = vec3(0.0, 1.05 + 0.15 * sin(TIME * 0.2), TIME * (0.4 + 2.2 * param(0))), rd = normalize(vec3(p.x, p.y - 0.18, 1.25));
    rd.xy = rot(0.08 * sin(TIME * 0.17)) * rd.xy;
    vec2 id = floor(ro.xz), st = sign(rd.xz), inv = 1.0 / max(abs(rd.xz), 1e-4), side = ((st * 0.5 + 0.5) - st * fract(ro.xz)) * inv;
    vec3 c = pal(0.65) * 0.05 * exp(-abs(rd.y) * 5.0), glow = vec3(0.0);
    float t = 0.0;
    vec2 n = vec2(0.0);
    bool hit = false;
    for (int i = 0; i < 70 && t < 34.0; i++) {
        float h = tower(id), leave = min(side.x, side.y), top = (h - ro.y) / rd.y, y = ro.y + rd.y * t;
        if (y < h && t > 0.01) { hit = true; break; }
        if (rd.y < 0.0 && top > t && top < leave) { t = top; n = vec2(0.0); hit = true; break; }
        t = leave;
        if (side.x < side.y) { side.x += inv.x; id.x += st.x; n = vec2(1, 0); } else { side.y += inv.y; id.y += st.y; n = vec2(0, 1); }
    }
    float fog = exp(-t * 0.11);
    if (hit) {
        vec3 q = ro + rd * t;
        float h = tower(id), k = hash(id + 3.0);
        vec3 tint = pal(k * 0.8 + 0.1);
        if (n.x + n.y > 0.5) {
            vec2 w = vec2(n.x > 0.5 ? q.z : q.x, q.y) * vec2(7.0, 11.0), cell = floor(w), f = abs(fract(w) - 0.5);
            float on = step(0.45, hash(cell + id * 17.0)) * smoothstep(0.42, 0.3, max(f.x, f.y));
            c += tint * on * (0.12 + 1.1 * spectrum(k * 0.8 + 0.02)) * fog;
            c += tint * exp(-abs(q.y - h) * 26.0) * (0.5 + 1.8 * BEAT) * fog;
        } else {
            vec2 f = abs(fract(q.xz) - 0.5);
            c += tint * smoothstep(0.44, 0.5, max(f.x, f.y)) * (0.35 + 1.4 * BEAT) * fog;
        }
        if (h < 0.16 && abs(id.x + 0.5) < 1.0) c += pal(0.3) * exp(-abs(abs(q.x) - 0.03) * 60.0) * step(0.4, fract(q.z * 0.8)) * fog;
    }
    c += pal(0.2) * exp(-abs(p.y - 0.22) * 9.0) * (0.03 + 0.12 * u_slow.x) * (hit ? 1.0 - fog : 1.0);
    return vec4(c, 1.0);
}
