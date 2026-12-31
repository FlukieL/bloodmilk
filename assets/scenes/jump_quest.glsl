// name: Jump Quest
// author: Bloodmilk
// tags: retro, playful, bright
// param: Pace 0.5
// param: Coins 0.7
// param: Sky: Day, Dusk, Night
// A platform game that plays itself: a small drop runs, hops over slimes and gaps, and collects coins.
// Everything follows from how far it has run, so nothing has to be remembered. 144 dots high.
const float WIDE = 56.0; // one stretch of ground, in dots
float ground(float c) { return 8.0 * floor(hash(c * 1.31 + 4.0) * 4.0) + 18.0; }
bool slime(float c) { return hash(c + 0.5) > 0.45; }
bool pit(float c) { return hash(c * 2.7 + 9.0) > 0.55; }
float feet(float x) { // how high the drop is at x
    float c = floor(x / WIDE), f = x - c * WIDE, y = ground(c), e = f < WIDE * 0.5 ? f : f - WIDE, k = e / 15.0, m = (f - WIDE * 0.5) / 11.0;
    if (abs(k) < 1.0) { float a = e < 0.0 ? y : ground(c - 1.0), b = e < 0.0 ? ground(c + 1.0) : y; return mix(a, b, smoothstep(-0.7, 0.7, k)) + 20.0 * (1.0 - k * k); }
    return y + (slime(c) && abs(m) < 1.0 ? 17.0 * (1.0 - m * m) : 0.0);
}
float box(vec2 q, vec2 lo, vec2 hi) { return step(lo.x, q.x) * step(q.x, hi.x) * step(lo.y, q.y) * step(q.y, hi.y); }
vec4 drop(vec2 q, float run, float air) { // the hero, standing on 0, 0. Alpha 1 where solid
    float body = max(step(length(q - vec2(0.0, 7.0)), 5.4), step(abs(q.x - floor((q.y - 11.0) * 0.4) * -1.0), max(4.5 - (q.y - 9.0) * 0.72, 0.0)) * step(9.0, q.y) * step(q.y, 16.0));
    float a = air > 0.5 ? 1.0 : step(0.5, fract(run)), legs = max(box(q, vec2(-4.0 + 2.0 * a, 0.0 + a * (1.0 - air)), vec2(-2.0 + 2.0 * a, 2.0)), box(q, vec2(1.0 + 2.0 * a * air, (1.0 - a)), vec2(3.0 + 2.0 * a * air, 2.0)));
    vec3 c = mix(pal(0.0), vec3(0.9, 0.05, 0.08), 0.45) * 1.15; c = mix(c, vec3(1.0, 0.95, 0.9), step(q.y, 6.0 + step(0.5, sin(q.x * 1.3)))); // milk below
    c = mix(c, vec3(1.0), box(q, vec2(-3.0, 9.0), vec2(-2.0, 11.0)) * 0.7); c = mix(c, vec3(0.02), max(box(q, vec2(1.0, 7.0), vec2(1.0, 9.0)), box(q, vec2(4.0, 7.0), vec2(4.0, 9.0))));
    return legs > 0.5 && body < 0.5 ? vec4(vec3(0.10, 0.03, 0.04), 1.0) : vec4(c, body);
}
vec4 comp(vec2 uv) {
    vec2 q = floor(centre(uv) * 72.0) + vec2(0.0, 72.0); float side = floor(ASPECT * 72.0), run = TIME * (32.0 + 60.0 * param(0)) + floor(SEED * 900.0) * WIDE, left = floor(run), at = -floor(side * 0.35);
    float x = q.x + left, day = param(2), y = q.y / 144.0, tick = step(0.5, fract(TIME * 2.0));
    // Sky, sun or moon, stars and clouds.
    vec3 low = mix(pal(0.30), vec3(1.0), 0.35) * 0.85, top = mix(pal(0.62), vec3(0.6, 0.8, 1.0), 0.18) * 0.75; if (day > 0.5) { low = pal(0.12) * 0.7; top = pal(0.68) * 0.22; } if (day > 1.5) { low = pal(0.62) * 0.14; top = pal(0.62) * 0.025; }
    vec3 c = mix(low, top, floor(y * 12.0 + 0.5 * mod(q.x + q.y, 2.0)) / 12.0), white = mix(pal(0.45), vec3(1.0), 0.75);
    if (day > 1.5) c += white * step(0.994, hash(q + floor(left * 0.05))) * step(60.0, q.y) * (0.4 + TREBLE);
    c = mix(c, mix(pal(0.35), vec3(1.0), 0.55) * (1.1 + 0.4 * BASS), step(length(q - vec2(side * 0.55, 112.0)), 13.0 + 2.0 * step(0.6, BEAT)));
    for (int j = 0; j < 2; j++) {
        float f = float(j), sx = x * 0.0 + q.x + floor(run * (0.10 + 0.08 * f)), cell = floor(sx / 74.0), u = sx - cell * 74.0 - 37.0, h = 88.0 + 22.0 * f + floor(14.0 * hash(cell + f * 9.0)); vec2 d = vec2(u - floor(20.0 * (hash(cell + 3.0) - 0.5)), q.y - h);
        float puff = max(max(step(length(d), 8.0), step(length(d - vec2(9.0, -2.0)), 6.0)), step(length(d + vec2(9.0, 2.0)), 5.0)) * step(-4.0, d.y); c = mix(c, white * (day > 1.5 ? 0.12 : 0.85) * (d.y < -1.0 ? 0.8 : 1.0), puff);
    }
    // Hills that play the spectrum, then a row of round trees.
    float hx = floor((q.x + floor(run * 0.22)) / 6.0), m = abs(fract(hx / 48.0) * 2.0 - 1.0), hh = floor((26.0 + 12.0 * noise(vec2(hx * 0.16, 3.0)) + 58.0 * spectrum(m * 0.8 + 0.03)) / 4.0) * 4.0;
    float shade = day > 1.5 ? 0.18 : day > 0.5 ? 0.35 : 0.6; if (q.y < hh) c = mix(pal(0.55), low, 0.35) * shade * (hh - q.y < 4.0 ? 1.35 : 0.85 + 0.12 * step(0.5, fract((hx + floor(q.y / 4.0)) * 0.5)));
    float tx = q.x + floor(run * 0.45), tc = floor(tx / 26.0), tr = 7.0 + floor(5.0 * hash(tc)); vec2 td = vec2(tx - tc * 26.0 - 13.0, q.y - 22.0 - tr * 1.4); vec3 leaf = mix(pal(0.75), pal(0.5), 0.3) * shade;
    if (length(td) < tr) c = leaf * (td.x + td.y > tr * 0.4 ? 1.1 : 0.7); else if (abs(td.x) < 1.5 && td.y < 0.0 || q.y < 16.0 + 5.0 * hash(floor(tx / 5.0))) c = leaf * 0.45;
    // The ground, with bricks and grass.
    float k = floor(x / WIDE), f = x - k * WIDE, g = ground(k); bool hole = pit(k) && f > WIDE - 9.0 || pit(k - 1.0) && f < 7.0;
    if (hole) { if (q.y < 7.0 + step(0.5, sin(x * 0.4 + TIME * 4.0))) c = mix(pal(0.05), vec3(1.0, 0.3, 0.1), 0.3) * (0.9 + 0.8 * BASS); }
    else if (q.y < g) {
        vec2 b = vec2(x + 4.0 * mod(floor(q.y / 4.0), 2.0), q.y); float mortar = max(step(mod(b.x, 8.0), 0.5), step(mod(b.y, 4.0), 0.5));
        c = mix(pal(0.10), vec3(0.5, 0.25, 0.15), 0.35) * (mortar > 0.5 ? 0.16 : 0.42 + 0.10 * hash(floor(b / vec2(8.0, 4.0)))); float blade = 4.0 + step(0.5, hash(x)) + step(0.7, hash(x + 0.5));
        if (g - q.y <= blade) c = mix(pal(0.75), pal(0.5), 0.3) * (g - q.y < 2.0 ? 1.0 : 0.62) * (0.8 + 0.4 * u_slow.x);
        if (f < 1.0 && ground(k - 1.0) < g || f > WIDE - 2.0 && ground(k + 1.0) < g) c *= 0.6;
    }
    float bx = x - (k + 0.5) * WIDE + 12.0, bi = floor(bx / 8.0), hero = run + at; // blocks in the air, which jump on the beat
    if (bi >= 0.0 && bi < 3.0 && hash(k + 2.2) > 0.3) {
        vec2 d = vec2(bx - bi * 8.0, q.y - g - 40.0 - (mod(BEATS, 3.0) == bi ? floor(4.0 * BEAT) : 0.0)); bool gift = bi == 1.0;
        if (d.y >= 0.0 && d.y < 8.0) { float rim = step(min(min(d.x, 7.0 - d.x), min(d.y, 7.0 - d.y)), 0.5); vec3 gold = mix(pal(0.35), vec3(1.0, 0.7, 0.2), 0.45);
            c = gift ? gold * (rim > 0.5 ? 0.35 : 1.0 + 0.8 * BEAT) : pal(0.10) * (rim > 0.5 ? 0.18 : 0.6); if (gift && length(d - 3.5) < 1.8) c = white * 1.3; }
    }
    // Coins along each jump. They go when the drop has been there.
    for (int j = 0; j < 5; j++) {
        float i = float(j), n = floor((x + WIDE * 0.5) / WIDE), cx = n * WIDE + (i - 2.0) * 6.0; if (hash(n + 7.7) > param(1)) break;
        float cy = floor(feet(cx) + 9.0); vec2 d = vec2(x - cx, q.y - cy); vec3 gold = mix(pal(0.35), vec3(1.0, 0.75, 0.2), 0.5);
        if (hero < cx - 3.0) { float w = floor(2.6 * abs(cos(TIME * 5.0 + i * 0.4)) + 0.5); if (abs(d.x) <= w && abs(d.y) <= 3.0 && abs(d.x) + abs(d.y) < w + 3.0) c = gold * (d.x < 0.0 ? 1.5 : 0.9); }
        else { float e = (hero - cx) / 16.0; if (e < 1.0 && abs(abs(d.x) - floor(e * 6.0)) < 0.6 && abs(abs(d.y - 3.0) - floor(e * 6.0)) < 0.6) c = white * 1.6; }
    }
    if (slime(k)) { // squashes in time
        float squash = floor(2.0 * BEAT + 0.5), w = 5.0 + squash, h = 7.0 - squash; vec2 d = vec2(x - floor((k + 0.5) * WIDE), q.y - g); float e = d.x * d.x / (w * w) + d.y * d.y / (h * h);
        if (d.y >= 0.0 && e < 1.0) { c = pal(0.88) * (e > 0.6 ? 0.45 : 0.95) + 0.03; if (abs(abs(d.x + 1.0) - 2.0) < 0.6 && abs(d.y - 3.0) < 1.0) c = white; }
    }
    float up = feet(hero), hc = floor(hero / WIDE), on = up - ground(hc); vec4 me = drop(vec2(q.x - at, q.y - floor(up)), run * 0.09, step(1.5, abs(feet(hero + 1.0) - feet(hero - 1.0)) + step(4.0, on))); c = mix(c, me.rgb, me.a);
    // Coins so far, and hearts.
    vec2 u = q - vec2(-side + 8.0, 132.0); for (int j = 0; j < 3; j++) { vec2 d = u - vec2(4.0 + 11.0 * float(j), 3.0); d.x = abs(d.x); if (d.x < 4.5 && d.y > -4.0 && d.y < 4.0 && d.x < d.y + 4.5 && !(d.y > 2.5 && (d.x < 0.5 || d.x > 3.5))) c = pal(0.0) * (1.0 + (j == int(mod(BEATS, 3.0)) ? BEAT : 0.0)) + 0.03; }
    return vec4(c * 0.95, 1.0);
}
