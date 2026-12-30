// name: Cube Dance
// author: Bloodmilk
// tags: bright, energetic, hypnotic
// kind: scene
// feedback: off
// param: Height 0.55
// param: Camera 0.4
// param: Gloss 0.5
// A floor of blocks in daylight. Low notes lift the middle, high notes the edge.
const float HALF = 0.43, TOP = 5.6; // half a block's width, and higher than any block gets
float high(vec2 id) {
    float r = length(id + 0.5), ring = (r - 12.0 * (1.0 - BEAT)) * 0.6, turn = 0.5 + 0.5 * sin(id.x * 0.45 + TIME * 0.7) * cos(id.y * 0.45 - TIME * 0.5);
    float s = spectrum(0.02 + r * 0.05);
    return 0.2 + (0.6 + 5.2 * param(0)) * s * s * (0.35 + 0.9 * turn) * exp(-r * 0.03) + 1.3 * exp(-ring * ring) * BEAT + 0.35 * hash(id);
}
// Walks from cell to cell and meets each block exactly. n is the side that was hit.
bool walk(vec3 ro, vec3 rd, int most, out float t, out vec3 n, out vec2 id, out float h) {
    vec3 inv = 1.0 / (abs(rd) + 1e-5), st = sign(rd) + step(abs(rd), vec3(0.0));
    t = rd.y < 0.0 ? max(0.0, (ro.y - TOP) * inv.y) : 0.0;
    id = floor(ro.xz + rd.xz * t); n = vec3(0, 1, 0); h = 0.0;
    for (int i = 0; i < most; i++) {
        h = high(id);
        vec3 mid = vec3(id.x + 0.5, h * 0.5 - 2.0, id.y + 0.5), box = vec3(HALF, h * 0.5 + 2.0, HALF), m = (ro - mid) * inv * st, k = box * inv, a = -m - k, b = -m + k;
        float near = max(a.x, max(a.y, a.z)), far = min(b.x, min(b.y, b.z));
        if (near < far && near > 0.0) { t = near; n = -st * step(a.yzx, a.xyz) * step(a.zxy, a.xyz); return true; }
        vec2 side = ((id + 0.5 + 0.5 * st.xz) - ro.xz) * inv.xz * st.xz;
        t = min(side.x, side.y);
        if (rd.y < 0.0 && ro.y * inv.y < t) { t = ro.y * inv.y; return true; } // the ground between two blocks
        if (rd.y > 0.0 && ro.y + rd.y * t > TOP) return false;
        if (side.x < side.y) id.x += st.x; else id.y += st.z;
    }
    return false;
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    float a = TIME * (0.03 + 0.25 * param(1)) + SEED * TAU, t, h, h2, t2;
    vec3 ro = vec3(sin(a) * 9.5, 7.0 + 1.5 * sin(TIME * 0.13), cos(a) * 9.5) * (1.0 - 0.035 * BEAT), fw = normalize(vec3(0.0, 0.6, 0.0) - ro), rt = normalize(cross(fw, vec3(0, 1, 0)));
    vec3 rd = normalize(fw * 1.9 + rt * p.x + cross(rt, fw) * p.y), l = normalize(vec3(0.62, 0.62, 0.35)), n, n2; vec2 id, id2;
    vec3 sky = mix(pal(0.2), vec3(1.0), 0.25) * mix(0.9, 0.35, clamp(0.5 - 0.5 * p.y, 0.0, 1.0)), c = sky;
    if (walk(ro, rd, 60, t, n, id, h)) {
        vec3 q = ro + rd * t; vec2 f = q.xz - id - 0.5;
        vec3 edge = smoothstep(vec3(HALF - 0.07, h - 0.07, HALF - 0.07), vec3(HALF, h, HALF), vec3(abs(f.x), q.y, abs(f.y))); // soft corners
        vec3 b = normalize(n + 0.7 * edge * vec3(sign(f.x), 1.0, sign(f.y)));
        float r = length(id + 0.5), low = 0.0;
        for (int i = 0; i < 4; i++) { vec2 s = i < 2 ? vec2(i * 2 - 1, 0) : vec2(0, i * 2 - 5); low += clamp((high(id + s) - q.y) * 0.8, 0.0, 1.0) * smoothstep(-0.55, 0.5, dot(f, s)); } // taller neighbours take light away
        float sun = max(dot(b, l), 0.0); if (sun > 0.0 && walk(q + n * 0.002 + l * 0.001, l, 9, t2, n2, id2, h2)) sun *= 0.12;
        vec3 tint = pal(r * 0.075 + hash(id) * 0.10 - 0.03 * TIME); tint = mix(tint, vec3(1.0), 0.05);
        float fr = pow(1.0 - max(dot(b, -rd), 0.0), 4.0);
        c = tint * (0.95 * sun + (0.22 + 0.16 * b.y) * exp(-low * 1.1));
        c += param(2) * (sky * fr * 0.7 + 1.6 * step(0.2, sun) * pow(max(dot(reflect(rd, b), l), 0.0), 50.0));
        c += tint * max(n.y, 0.0) * smoothstep(0.9, 2.6, h) * (0.35 + 1.2 * BEAT);
        c = mix(c, sky, smoothstep(17.0, 34.0, t));
    }
    return vec4(c, 1.0);
}
