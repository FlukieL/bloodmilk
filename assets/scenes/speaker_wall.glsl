// name: Speaker Wall
// author: Bloodmilk
// tags: dark, energetic, retro
// kind: scene
// feedback: off
// param: Push 0.6
// param: Camera 0.4
// param: Lights 0.6
// A wall of loudspeakers. Each cone moves with its own pitch, big ones low, small ones high.
// Whole numbers, so every place in this file agrees on which box is which.
float pick(vec2 id, uint n) { uvec2 u = uvec2(ivec2(id) + 5000); uint h = u.x * 374761393u + u.y * 668265263u + n * 2246822519u + uint(SEED * 1000.0) * 3266489917u; h = (h ^ (h >> 13)) * 1274126177u; return float((h ^ (h >> 16)) & 1023u) / 1024.0; }
struct Cell { vec2 at, id; float size, band; };
Cell cell(vec2 p) { // some places hold one big speaker, others four small ones
    Cell c; c.id = floor(p); c.size = 1.0; 
    if (pick(c.id, 1u) > 0.55) { c.size = 0.5; c.id = floor(p * 2.0) + 400.0; c.at = (fract(p * 2.0) - 0.5) * 0.5; c.band = 0.42 + 0.5 * pick(c.id, 2u); }
    else { c.at = fract(p) - 0.5; c.band = 0.02 + 0.22 * pick(c.id, 2u); }
    return c;
}
float push(Cell c) { return (0.02 + 0.30 * param(0)) * spectrum(c.band) + (c.size > 0.9 ? 0.10 : 0.03) * param(0) * BEAT; }
float relief(vec2 p) { // how far the wall stands out
    Cell c = cell(p); float s = c.size, r = length(c.at) / s, k = push(c), box = max(abs(c.at.x), abs(c.at.y)) / s;
    float h = -0.12 * smoothstep(0.475, 0.492, box) * s;                                           // gaps between the boxes
    h += 0.022 * s * smoothstep(0.012, 0.0, abs(r - 0.435) - 0.022);                               // metal ring
    if (r < 0.41) {
        float roll = 0.035 * sqrt(max(0.0, 1.0 - pow((r - 0.365) / 0.045, 2.0)));                  // rubber edge
        float cone = r > 0.32 ? roll + k * smoothstep(0.41, 0.32, r) : k - 0.17 * (0.32 - max(r, 0.12)) / 0.20 + (r < 0.12 ? 0.075 * sqrt(max(0.0, 1.0 - r * r / 0.0144)) : 0.0);
        h = s * cone - 0.012 * s;
    }
    return h;
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv); float w = 0.25 + 1.2 * param(1);
    vec3 ro = vec3(TIME * 0.12 * w + SEED * 20.0, 0.5 * sin(TIME * 0.09 * w), 2.25 - 0.10 * BEAT), rd = normalize(vec3(p, -1.35));
    float yaw = 0.42 * sin(TIME * 0.13 * w), pit = 0.22 * sin(TIME * 0.10 * w + 1.0); rd.yz = rot(pit) * rd.yz; rd.xz = rot(yaw) * rd.xz;
    float t = (0.36 - ro.z) / rd.z, end = (-0.2 - ro.z) / rd.z, go = (end - t) / 52.0, d = 0.0; vec3 q = ro;
    for (int i = 0; i < 52; i++) { q = ro + rd * t; d = q.z - relief(q.xy); if (d < 0.0) break; t += go; }
    for (int i = 0; i < 7; i++) { go *= 0.5; t += d < 0.0 ? -go : go; q = ro + rd * t; d = q.z - relief(q.xy); }
    Cell c = cell(q.xy); float s = c.size, r = length(c.at) / s, loud = spectrum(c.band), z = relief(q.xy); vec2 e = vec2(0.003, 0.0);
    vec3 n = normalize(vec3(relief(q.xy - e.xy) - relief(q.xy + e.xy), relief(q.xy - e.yx) - relief(q.xy + e.yx), 2.0 * e.x));
    vec3 tint = pal(pick(c.id, 3u) * 0.9 + 0.05), look = -rd, mat; float gloss = 25.0, shine = 0.25;
    float ang = atan(c.at.y, c.at.x);
    if (r < 0.12) { mat = mix(tint, vec3(1.0), 0.1) * 0.55; gloss = 70.0; shine = 0.9; }
    else if (r < 0.32) { mat = vec3(0.075) + tint * 0.10 + 0.02 * sin(r * 260.0 / s); shine = 0.18; }
    else if (r < 0.41) { mat = vec3(0.025); shine = 0.35; }
    else if (r < 0.46) { mat = vec3(0.42) * (0.8 + 0.2 * sin(ang * 120.0)); gloss = 40.0; shine = 1.1; mat *= smoothstep(0.012, 0.018, abs(length(vec2(fract(ang / TAU * 8.0) - 0.5, 0.0)) * 0.35 + abs(r - 0.435))); }
    else { mat = mix(tint * 0.20, tint * 0.11, fbm(c.at * vec2(4.0, 60.0) + c.id)); shine = 0.3; }
    vec3 col = vec3(0.0);
    for (int i = 0; i < 3; i++) { // stage lamps sweep over the wall
        float f = float(i); vec3 lamp = vec3(ro.x + 2.4 * sin(TIME * (0.5 + 0.13 * f) + f * 2.1), 1.3 * cos(TIME * (0.41 + 0.1 * f) + f * 1.7), 1.0 + 0.25 * f), l = lamp - q; float fall = 1.0 / (0.35 + dot(l, l)); l = normalize(l);
        float sh = 1.0; for (int j = 1; j < 9; j++) { vec3 u = q + l * 0.045 * float(j); sh = min(sh, 1.0 - smoothstep(0.0, 0.05, relief(u.xy) - u.z)); }
        vec3 lc = mix(pal(f * 0.31 + 0.1 + 0.02 * TIME), vec3(1.0), 0.35) * (1.0 + 2.6 * param(2)) * (0.55 + 0.9 * BEAT * (mod(BEATS + f, 3.0) < 1.0 ? 1.0 : 0.2));
        col += sh * lc * fall * (mat * max(dot(n, l), 0.0) * 2.2 + shine * pow(max(dot(n, normalize(l + look)), 0.0), gloss) * 0.55);
    }
    col += mat * 0.10 * smoothstep(-0.25, 0.1, z);
    float led = smoothstep(0.018, 0.010, abs(r - 0.472)); // a ring of light round every speaker
    col += tint * led * (0.05 + 2.6 * loud * loud + 0.4 * BEAT) + tint * loud * loud * 0.35 * exp(-abs(r - 0.472) * 14.0);
    return vec4(col, 1.0);
}
