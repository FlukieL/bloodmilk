// name: Pixel Racer
// author: Bloodmilk
// tags: retro, energetic, bright
// param: Speed 0.5
// param: Bends 0.5
// param: Traffic 3 from 0 to 5
// A racing game from the time when roads were drawn one line at a time.
const int DIGIT[10] = int[10](31599, 11415, 29671, 29647, 23497, 31183, 31215, 29257, 31727, 31695);
float number(ivec2 q, int value, int many) {
    if (q.x < 0 || q.y < 0 || q.y > 4 || q.x >= many * 4 || q.x % 4 == 3) return 0.0;
    int d = value; for (int i = many - 1; i > q.x / 4; i--) d /= 10;
    return float((DIGIT[d % 10] >> (q.y * 3 + 2 - q.x % 4)) & 1);
}
const float HOR = 0.10, CAM = 0.62;
float bend() { return (sin(TIME * 0.31) + 0.6 * sin(TIME * 0.173 + 1.0)) * param(1) * 1.5; }
float turned() { return (-cos(TIME * 0.31) / 0.31 - 0.6 * cos(TIME * 0.173 + 1.0) / 0.173) * param(1) * 1.5; } // all the bends so far
float middle(float z) { float k = z / (z + 9.0); return bend() * k * k * k; }
vec3 lit(vec3 c, float k) { return c * (0.35 + k); }
// A car from behind, u from -0.5 to 0.5 and v up from the road. Alpha is 1 where it is solid.
vec4 car(vec2 q, vec3 paint, float brake) {
    float x = abs(q.x); if (x > 0.56 || q.y < -0.04 || q.y > 0.46) return vec4(0.0);
    vec4 c = vec4(0.0); 
    if (q.y < 0.02) c = vec4(0.0, 0.0, 0.0, step(x, 0.54));                                          // shadow
    if (x > 0.30 && x < 0.48 && q.y >= 0.0 && q.y < 0.14) c = vec4(vec3(0.015), 1.0);                // tyres
    if (x < 0.50 && q.y > 0.07 && q.y < 0.26) c = vec4(paint * (q.y > 0.22 ? 1.25 : q.y < 0.11 ? 0.35 : 0.75), 1.0);
    if (x < 0.40 - (q.y - 0.24) * 0.7 && q.y >= 0.25 && q.y < 0.42) c = vec4(x < 0.33 - (q.y - 0.24) * 0.7 && q.y < 0.38 ? mix(pal(0.6) * 0.10, vec3(0.5), step(0.33, q.y - x * 0.15) * 0.4) : paint, 1.0);
    if (x > 0.27 && x < 0.46 && q.y > 0.14 && q.y < 0.21) c = vec4(vec3(1.0, 0.10, 0.06) * (0.6 + 2.6 * brake), 1.0);
    if (x < 0.13 && q.y > 0.11 && q.y < 0.18) c = vec4(vec3(0.55), 1.0);
    if (x < 0.52 && q.y > 0.29 && q.y < 0.32) c = vec4(paint * 0.45, 1.0);                           // a wing
    return c;
}
vec4 roadside(vec2 q, float k, float id) { // palms, lamps and boards. q is in road units, up from the ground
    if (k < 0.55) { // a palm
        float lean = 0.10 * sin(id) * q.y * q.y; vec2 h = q - vec2(0.10 * sin(id) * 3.6, 1.9); float a = atan(h.y, h.x), r = length(h);
        if (abs(q.x - lean) < 0.055 && q.y < 1.9 && q.y > 0.0) return vec4(mix(pal(0.18), pal(0.0), 0.3) * (0.16 + 0.14 * step(0.5, fract(q.y * 5.0))), 1.0);
        float leaf = 0.80 * (0.35 + 0.65 * abs(cos(a * 3.5 + 0.4))) - 0.22 * step(h.y, -0.2);
        if (r < leaf && h.y > -0.62) return vec4(mix(pal(0.72), pal(0.55), step(0.5, fract(a * 5.0))) * (0.22 + 0.35 * step(0.0, h.y) + 0.5 * MID), 1.0);
    } else if (k < 0.80) { // a board that shows the music
        vec2 b = vec2(abs(q.x), q.y - 1.35); if (b.x < 1.0 && abs(b.y) < 0.50) {
            if (b.x > 0.93 || abs(b.y) > 0.43) return vec4(pal(0.35) * (0.8 + BEAT), 1.0);
            float n = floor((q.x + 0.93) / 0.233); return vec4(b.y + 0.43 < 0.10 + 0.95 * sqrt(spectrum(n / 9.0 + 0.04)) ? pal(n * 0.09 + 0.1) * 1.3 : pal(0.6) * 0.03, 1.0);
        }
        if (abs(b.x - 0.7) < 0.05 && q.y > 0.0 && q.y < 0.9) return vec4(vec3(0.12), 1.0);
    } else { // a lamp
        if (abs(q.x) < 0.035 && q.y > 0.0 && q.y < 2.3) return vec4(vec3(0.10), 1.0);
        if (abs(q.x) < 0.30 && abs(q.y - 2.3) < 0.06) return vec4(mix(pal(0.4), vec3(1.0), 0.5) * (1.2 + 2.0 * BEAT), 1.0);
    }
    return vec4(0.0);
}
// The other cars between two distances, far to near. All go at one speed, so none drives through another, and each
// stays until it has left the picture. One in the middle lane moves aside in time to let us past.
vec3 traffic(vec3 c, vec2 p, float gone, float from, float to) {
    float many = floor(param(2) + 0.5), slot = 66.0 / max(many, 1.0);
    for (int i = 4; i >= 0; i--) {
        float f = float(i), way = (f + 1.0 - fract(gone / slot)) * slot, id = floor(gone / slot) + f; if (f >= many || way < max(from, 0.15) || way >= to) continue;
        float lane = floor(hash(id * 1.3 + 9.0) * 3.0) - 1.0, side = lane == 0.0 ? (hash(id + 4.0) < 0.5 ? -1.0 : 1.0) : lane; lane = mix(lane * 0.94, side * 1.05, 1.0 - smoothstep(6.0, 17.0, way));
        vec4 s = car(vec2((p.x - middle(way)) * way - lane, (p.y - HOR) * way + CAM) * 1.25, pal(0.15 + hash(id + 2.0)) * 0.9 + 0.04, 0.2); c = mix(c, s.rgb, s.a * (1.0 - smoothstep(48.0, 65.0, way)));
    }
    return c;
}
vec4 comp(vec2 uv) {
    float R = 90.0; vec2 q = floor(centre(uv) * R), p = (q + 0.5) / R; float pace = 7.0 + 22.0 * param(0), gone = TIME * pace;
    vec3 c;
    if (p.y > HOR) {
        float y = (p.y - HOR) / (1.0 - HOR), band = floor(y * 11.0 + 0.6 * mod(q.x + q.y, 2.0)) / 11.0, pan = turned() * 0.10; // two dots make a third colour
        c = mix(mix(pal(0.12), vec3(1.0), 0.12) * 0.75, pal(0.62) * 0.16, pow(band, 0.7));
        vec2 s = p - vec2(0.15 - 0.25 * bend(), HOR + 0.34); float r = length(s); if (r < 0.27) c = mix(mix(pal(0.30), vec3(1.0), 0.35), pal(0.05), step(0.0, -s.y) * 0.45) * (1.1 + 0.5 * BASS);
        for (int j = 0; j < 2; j++) { // clouds
            float f = float(j); vec2 w = floor(vec2(q.x + pan * R * 0.6 + TIME * (1.0 + f), q.y * 2.4) / 3.0) * 3.0 / R; float n = noise(w * vec2(1.5, 2.2) + f * 9.0) + 0.45 * noise(w * vec2(4.0, 5.0) + 3.0); c = mix(c, mix(pal(0.25), vec3(1.0), 0.6) * (0.85 - 0.25 * f), step(1.02 + 0.03 * f, n) * step(0.35, y));
        }
        float far = floor((q.x + pan * R) / 4.0), near = floor((q.x + pan * R * 1.8) / 6.0);
        float a = floor((0.10 + 0.20 * noise(vec2(far * 0.21, 2.0)) + 0.05 * noise(vec2(far * 0.9, 7.0))) * R / 2.0) * 2.0 / R; if (p.y - HOR < a) c = mix(pal(0.55), pal(0.12), 0.35) * (0.30 + 0.25 * step(a - 0.035, p.y - HOR));
        float m = fract(near * 0.031) * 2.0; m = abs(m - 1.0); float b = floor((0.02 + 0.05 * hash(near) + 0.22 * spectrum(m * 0.8 + 0.03)) * R / 2.0) * 2.0 / R; // a town that plays the spectrum
        if (p.y - HOR < b) c = pal(0.70) * 0.10 + pal(0.2 + hash(near) * 0.4) * step(0.45, hash(vec2(near, floor(q.y / 2.0)))) * step(1.0, mod(q.x + floor(pan * R * 1.8), 3.0)) * 0.55;
    } else {
        float z = CAM / (HOR - p.y), x = (p.x - middle(z)) * z, dist = z + gone, sharp = smoothstep(46.0, 16.0, z), stripe = mix(0.5, step(0.5, fract(dist * 0.18)), sharp), quick = mix(0.5, step(0.5, fract(dist * 0.55)), sharp), ax = abs(x);
        c = mix(pal(0.72), pal(0.55), 0.35) * mix(0.30, 0.50, stripe) * (0.9 + 0.5 * u_slow.x);
        c += pal(0.4) * step(0.985, hash(vec2(floor(x * 4.0), floor(dist * 1.5)))) * 0.5 * sharp; // flowers
        if (ax < 1.62) c = mix(mix(pal(0.0), vec3(0.6, 0.05, 0.05), 0.3) * 0.9, vec3(0.85), quick) * (0.8 + 0.5 * BEAT);
        if (ax < 1.42) { c = mix(pal(0.62), vec3(luma(pal(0.62))), 0.6) * 0.10 + vec3(mix(0.055, 0.075, stripe)); if (abs(ax - 0.47) < 0.035 && fract(dist * 0.25) < 0.5 || abs(ax - 1.32) < 0.03) c = vec3(0.75); }
        c = mix(c, mix(pal(0.12), vec3(1.0), 0.12) * 0.55, smoothstep(12.0, 60.0, z) * 0.75);
    }
    // What stands beside the road, far to near.
    float slot = 4.5; for (int i = 14; i >= 0; i--) {
        float n = float(i) + 1.0 - fract(gone / slot), z = n * slot, id = floor(gone / slot) + float(i), far = smoothstep(72.0, 50.0, z); if (z < 0.25 || hash(id) < 0.06) continue;
        for (int j = 0; j < 2; j++) { float side = float(j) * 2.0 - 1.0, k = hash(id * 1.7 + float(j) * 5.0); vec2 o = vec2((p.x - middle(z)) * z - side * (k > 0.55 && k < 0.80 ? 3.1 : 2.1 + 1.6 * hash(id + 3.0)), (p.y - HOR) * z + CAM); if (abs(o.x) > 1.3) continue; if (k < 0.55 || k > 0.80) o.x *= side; vec4 s = roadside(o, k, id); c = mix(c, s.rgb, s.a * far); }
    }
    c = traffic(c, p, TIME * pace * 0.22, 0.92, 99.0);
    float steer = bend(), z = 0.92, jolt = floor(BASS * 2.0 + 0.5 * step(0.5, fract(TIME * 9.0))) / R; vec2 o = vec2((p.x + clamp(0.14 * steer, -0.17, 0.17)) * z, (p.y - HOR - jolt) * z + CAM); o.x += steer * 0.10 * max(o.y, 0.0);
    vec4 me = car(o * 1.18, mix(pal(0.03), vec3(1.0), 0.06) * 1.15, BEAT); c = mix(c, me.rgb, me.a);
    vec2 puff = vec2(abs(o.x) - 0.52, o.y - 0.03); if (length(puff * vec2(1.0, 1.4)) < 0.13 && abs(steer) > 1.5 * param(1)) c = mix(c, vec3(0.6), step(0.55 + 2.5 * length(puff), hash(q + floor(TIME * 20.0)))); // smoke from the tyres
    c = traffic(c, p, TIME * pace * 0.22, 0.0, 0.92); // those beside and behind us are nearer
    ivec2 iq = ivec2(q), corner = ivec2(-int(ASPECT * R) + 9, 77); vec3 ink = mix(pal(0.4), vec3(1.0), 0.6);
    c = mix(c, ink, number((iq - corner) / 2 - ivec2(lessThan(iq - corner, ivec2(0))), int(120.0 + 160.0 * param(0) + 24.0 * u_slow.x + 6.0 * sin(TIME)), 3));
    float gauge = float(iq.x - corner.x) / 60.0; if (iq.y >= corner.y - 6 && iq.y < corner.y - 2 && gauge >= 0.0 && gauge < 1.0 && (iq.x - corner.x) % 4 < 3) c = gauge < 0.15 + 0.85 * u_slow.w ? pal(gauge * 0.5) * 1.2 : c * 0.35;
    return vec4(c, 1.0);
}
