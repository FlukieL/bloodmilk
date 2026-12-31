// name: Space Raid
// author: Bloodmilk
// tags: retro, playful, energetic
// param: Pace 0.4
// param: Stars 0.5
// param: Screen lines 0.4
// An arcade game that plays itself on a screen 160 dots high. Each wave is worked out from the clock alone:
// the ship shoots the raiders one by one from the bottom row up, always aiming where the target will be.
const int COLS = 11, ROWS = 5, ALL = 55;
// Half of each raider, eight rows of six dots from the top, two pictures each. The other half is its mirror.
const int ART[48] = int[48](48,60,62,38,62,40,20,2,48,60,62,38,62,40,36,8,33,50,62,59,63,61,5,24,33,50,62,59,63,61,5,4,32,48,56,60,54,62,20,34,32,48,56,60,54,62,40,4);
const int DIGIT[10] = int[10](31599, 11415, 29671, 29647, 23497, 31183, 31215, 29257, 31727, 31695);
float number(ivec2 q, int value, int many) { // three by five dots each, from the left
    if (q.x < 0 || q.y < 0 || q.y > 4 || q.x >= many * 4 || q.x % 4 == 3) return 0.0;
    int d = value; for (int i = many - 1; i > q.x / 4; i--) d /= 10;
    return float((DIGIT[d % 10] >> (q.y * 3 + 2 - q.x % 4)) & 1);
}
float raider(ivec2 q, int kind, int pose) {
    if (q.x < 0 || q.x > 11 || q.y < 0 || q.y > 7) return 0.0;
    return float((ART[kind * 16 + pose * 8 + 7 - q.y] >> (q.x < 6 ? q.x : 11 - q.x)) & 1);
}
float gap() { return 0.62 - 0.34 * param(0); }                          // seconds between shots
float swarm(float t) { float s = floor(t / 0.5), w = ASPECT * 80.0 - 96.0; return floor((abs(mod(s * 3.0 / w + 1.0, 4.0) - 2.0) - 1.0) * w); } // steps from side to side
float aim(int k) { return swarm(float(k + 1) * gap()) + float((k % COLS * 5 + 3) % COLS - 5) * 16.0; } // where target k is when it is hit
float dots(vec2 q) { return step(max(abs(q.x), abs(q.y)), 0.5); }
vec4 comp(vec2 uv) {
    vec2 p = centre(uv), q = floor(p * 80.0), full = vec2(floor(ASPECT * 80.0), 80.0);
    float wave_ = float(ALL) * gap() + 4.0, all_ = TIME + SEED * 400.0, turn = floor(all_ / wave_), t = all_ - turn * wave_ - 2.0, g = gap();
    vec3 c = vec3(0.0), ink = pal(0.05), white = mix(pal(0.45), vec3(1.0), 0.6);
    for (int j = 0; j < 3; j++) { // stars at three speeds
        float f = float(j); vec2 s = vec2(q.x, q.y + floor(TIME * (5.0 + 9.0 * f))); float k = hash(s + f * 31.0);
        c += mix(pal(k * 40.0), vec3(1.0), 0.4) * step(1.0 - 0.006 * param(1), k) * (0.15 + 0.22 * f) * (0.6 + 0.8 * TREBLE);
    }
    float hill = abs(q.x) / full.x; hill = floor(hill * 40.0) / 40.0; // a skyline that dances
    float tall = floor(4.0 + 26.0 * spectrum(hill * 0.85 + 0.03)); if (q.y < -66.0 + tall && q.y >= -66.0) c += pal(0.55 + hill * 0.3) * (0.05 + 0.10 * step(0.5, fract((q.y + tall) * 0.25)));
    // The raiders.
    float enter = max(0.0, -t) * 45.0, off = t < 0.0 ? swarm(0.0) : swarm(t), hop = BEAT > 0.6 ? 1.0 : 0.0, sink = floor(mod(turn, 3.0)) * 4.0; int pose = int(mod(BEATS + floor(t), 2.0));
    vec2 b = q - vec2(off - 88.0, -8.0 - sink + floor(enter) + hop); ivec2 cell = ivec2(floor(b / vec2(16.0, 13.0)));
    if (cell.x >= 0 && cell.x < COLS && cell.y >= 0 && cell.y < ROWS) {
        ivec2 d = ivec2(b) - cell * ivec2(16, 13) - ivec2(2, 2); int k = cell.y * COLS + ((cell.x - 3 + COLS) * 9) % COLS, kind = cell.y < 2 ? 2 : cell.y < 4 ? 1 : 0;
        float gone = t - float(k + 1) * g; vec3 tint = pal(0.08 + 0.17 * float(cell.y));
        if (gone < 0.0) c = mix(c, tint * (0.55 + 1.3 * spectrum(0.04 + 0.08 * float(cell.x)) + 0.35 * BEAT) + 0.05, raider(d, kind, pose));
        else if (gone < 0.32) { vec2 e = vec2(d) - vec2(5.5, 3.5); float r = length(e); c += (tint + white) * step(abs(r - gone * 30.0), 1.8) * step(0.45, hash(floor(e) + turn)) * (1.6 - 4.0 * gone); }
    }
    // The ship slides to the next aim, then shoots.
    int next = clamp(int(floor((t + 0.30) / g)), 0, ALL - 1); float was = next == 0 ? 0.0 : aim(next - 1), due = float(next + 1) * g - 0.30;
    float x = floor(mix(was, aim(next), smoothstep(due - g + 0.02, due - 0.04, t))); if (t > float(ALL) * g) x = floor(aim(ALL - 1) * exp(-(t - float(ALL) * g) * 2.0));
    vec2 s = q - vec2(x, -62.0); s.x = abs(s.x);
    float ship = step(0.0, s.y) * max(step(s.x, 6.0) * step(s.y, 3.0) * step(s.x - 5.0, 2.0 - s.y), max(step(s.x, 1.0) * step(s.y, 5.0), step(s.x, 0.0) * step(s.y, 7.0)));
    c = mix(c, mix(ink, white, 0.35) * (1.0 + 0.8 * BASS), ship);
    for (int j = 0; j < 2; j++) { // the shot in the air, and the one that has just left
        int k = clamp(int(floor(t / g)) + j, 0, ALL - 1); float left = float(k + 1) * g - t; if (left < 0.0 || left > 0.30) continue;
        float y = mix(-4.0 - sink + float(k / COLS) * 13.0, -54.0, left / 0.30); c += white * step(abs(q.x - aim(k)), 0.0) * step(abs(q.y - floor(y)), 3.0) * 2.0;
        c += white * step(length(q - vec2(aim(k), -53.0)), 3.0) * smoothstep(0.24, 0.30, left);
    }
    for (int j = 0; j < 4 && t > 0.0; j++) { // their zigzag bombs, which the shields and the ground stop
        float f = float(j), n = t / 1.9 + f * 0.27, id = floor(n), y = -10.0 - sink - fract(n) * 90.0, bx = floor((hash(id * 3.1 + f + turn) - 0.5) * 2.0 * 80.0 + off * 0.6); vec2 d = q - vec2(bx, floor(y));
        if (abs(bx - x) < 9.0) continue; // they always just miss
        if (y > -64.0) c += pal(0.75) * 1.4 * step(0.0, d.y) * step(d.y, 6.0) * step(abs(d.x - (abs(mod(d.y + floor(y), 4.0) - 2.0) - 1.0)), 0.5);
        else c += pal(0.75) * step(length(q - vec2(bx, -65.0)), 5.0) * step(0.5, hash(q + id)) * step(y, -64.0) * step(-76.0, y);
    }
    // Shields wear away while the wave lasts.
    float each_ = floor(full.x * 0.46), sx = q.x; vec2 d = vec2(mod(sx, each_) - each_ * 0.5, q.y + 50.0);
    if (abs(sx) < each_ * 2.0 && abs(d.x) < 11.0 && d.y >= 0.0 && d.y < 13.0 && abs(d.x) + d.y < 20.0 && !(abs(d.x) < 5.0 && d.y < 5.0)) c = mix(c, pal(0.30) * (0.55 + 0.5 * MID), step(0.55 * clamp(t / wave_, 0.0, 1.0), hash(floor(q * 0.5) + turn)));
    // A saucer now and then.
    float un = TIME / 11.0, ux = floor((fract(un) * 3.0 - 1.0) * 2.0 * full.x * (hash(floor(un)) < 0.5 ? 1.0 : -1.0)); vec2 u = q - vec2(ux, 60.0); u.x = abs(u.x);
    float saucer = max(step(u.x, 8.0 - abs(u.y) * 2.0) * step(abs(u.y), 2.0), step(length(u - vec2(0.0, 2.0)), 3.6) * step(2.0, u.y)); c = mix(c, pal(0.9) * 1.2 + 0.1, saucer); c += white * saucer * step(abs(u.y), 0.0) * step(mod(u.x + floor(TIME * 8.0), 4.0), 0.0);
    c += pal(0.30) * (0.7 + BEAT) * step(abs(q.y + 67.0), 0.0);
    // Score, record and lives.
    int hits = clamp(int(floor(t / g)), 0, ALL), score = int(mod(turn, 90.0)) * 1100 + hits * 20; ivec2 iq = ivec2(q);
    c += white * 0.9 * number(iq - ivec2(-int(full.x) + 8, 71), score, 5) + pal(0.2) * 0.9 * number(iq - ivec2(int(full.x) - 28, 71), 99900, 5);
    for (int j = 0; j < 3; j++) { vec2 l = q - vec2(-full.x + 14.0 + 11.0 * float(j), -76.0); l.x = abs(l.x); c = mix(c, ink, step(0.0, l.y) * max(step(l.x, 4.0) * step(l.y, 2.0), step(l.x, 0.0) * step(l.y, 4.0))); }
    vec2 fr = fract(p * 80.0) - 0.5; c *= 1.0 - param(2) * smoothstep(0.15, 0.5, abs(fr.y)) * smoothstep(2.5, 5.0, u_res.y / 160.0); // the gaps between the lines of an old screen
    return vec4(c * 1.15, 1.0);
}
vec2 path(float t) { float x = mix(-0.75, 0.75, t) * ASPECT; return vec2(x, -0.62); }
