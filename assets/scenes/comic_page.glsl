// name: Comic Page
// author: Bloodmilk
// tags: bright, energetic, playful
// kind: scene
// feedback: off
// param: Dot size 0.4
// param: Ink 0.5
// param: Page turns 0.5
// Four panels with inked outlines and printed dots. The page is cut anew every few beats.
float dots(vec2 p, float v) { // 1 where a printed dot is, for a tone from 0 to 1
    float s = 26.0 - 16.0 * param(0);
    vec2 q = rot(0.6) * p * s;
    return smoothstep(0.10, -0.10, length(fract(q) - 0.5) - 0.72 * sqrt(clamp(v, 0.0, 1.0)));
}
vec3 ink(vec3 c, float d, float w) { float px = 2.5 / u_res.y; return c * smoothstep(w - px, w + px, abs(d)); }
vec3 tone(float x, float white) { return mix(pal(x), vec3(1.0, 0.98, 0.94), white * 0.9); }
float star(vec2 p, float n, float deep) { float a = atan(p.y, p.x) / TAU * n; return length(p) * (1.0 + deep * (abs(fract(a) - 0.5) * 2.0)); }
vec3 bang(vec2 p, float w, float k) { // a blast that jumps with the bass
    float a = atan(p.y, p.x), ray = step(0.5, fract(a / TAU * 14.0 + TIME * 0.05));
    vec3 c = mix(tone(k + 0.35, 0.72), tone(k + 0.12, 0.30), ray);
    c = mix(c, tone(k + 0.6, 0.0), 0.8 * dots(p, smoothstep(0.55, 1.7, length(p))));
    float turn = hash(BEATS) * 2.0, size = 0.42 + 0.35 * BASS + 0.16 * BEAT, r = star(rot(turn) * p, 11.0, 0.55), e = 0.16 * spectrum(0.05 + 0.6 * abs(a) / PI);
    float d = r - size * 1.35 - e;
    c = mix(c, tone(k, 0.0), step(d, 0.0)); c = ink(c, d, w);
    d = star(rot(-turn) * p, 9.0, 0.45) - size * 0.85 - e;
    c = mix(c, mix(tone(k + 0.2, 0.85), tone(k + 0.05, 0.25), dots(p, 0.75 - length(p) / size)), step(d, 0.0)); return ink(c, d, w);
}
vec3 bars(vec2 p, float w, float k) { // blocks as loud as their pitch
    vec3 c = mix(tone(k, 0.65), tone(k + 0.3, 0.15), dots(p, 0.12 + 0.35 * (p.y + 1.0)));
    float n = 3.2, id = floor(p.x * n), x = (fract(p.x * n) - 0.5) / n, h = -0.85 + 1.7 * spectrum(0.03 + 0.8 * fract(hash(id) * 0.35 + abs(id) * 0.09)) + 0.12 * BEAT;
    float d = max(abs(x) - 0.38 / n, p.y - h), s = max(abs(x - 0.045) - 0.38 / n, p.y - h + 0.06);
    c *= 1.0 - 0.75 * step(s, 0.0);
    c = mix(c, mix(tone(k + 0.5 + id * 0.13, 0.1), tone(0.45, 0.9), step(h - 0.12, p.y) + 0.0), step(d, 0.0));
    return ink(c, d, w);
}
vec3 bolt(vec2 p, float w, float k) { // the sound wave as lightning
    vec3 c = mix(tone(k + 0.62, 0.0) * 0.5, tone(k + 0.1, 0.2), dots(p, 0.55 - 0.6 * abs(p.y) + 0.3 * BEAT));
    float x = p.x * 4.0, i = floor(x), y0 = wave(0.5 + i * 0.045), y1 = wave(0.5 + (i + 1.0) * 0.045), zig = (mod(i, 2.0) * 2.0 - 1.0) * (0.12 + 0.35 * MID);
    float y = mix(y0 * 0.7 + zig, y1 * 0.7 - zig, fract(x)), d = abs(p.y - y) * 0.6 - 0.07 - 0.10 * VOLUME;
    c = mix(c, tone(0.45, 0.92), step(d - 0.05, 0.0)); c = ink(c, d - 0.05, w);
    c = mix(c, tone(k + 0.25, 0.1), step(d, 0.0)); return ink(c, d, w * 0.7);
}
vec3 boom(vec2 p, float w, float k) { // rings that leave the middle on every beat
    float a = atan(p.y, p.x), out1 = 1.0 - BEAT, r = length(p) + 0.05 * sin(a * 9.0 + BEATS * 2.0);
    vec3 c = mix(tone(k + 0.45, 0.8), tone(k + 0.2, 0.05), dots(p, 0.65 * fract(r * 1.6 - out1 * 0.8)));
    for (int i = 3; i >= 0; i--) {
        float d = r - (0.16 + 0.27 * float(i)) * (0.75 + 0.55 * out1) - 0.14 * spectrum(0.04 + 0.15 * float(i));
        c = mix(c, i % 2 == 0 ? tone(k + 0.1 * float(i), 0.1) : tone(0.45, 0.9), step(d, 0.0) * (i == 3 ? 0.55 : 1.0)); c = ink(c, d, w);
    }
    return c;
}
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    float page = floor(BEATS / floor(mix(24.0, 4.0, param(2)))), w = 0.008 + 0.022 * param(1), px = 2.0 / u_res.y;
    float x0 = (hash(page) - 0.5) * 0.7 * ASPECT, tilt = (hash(page + 5.0) - 0.5) * 0.7, side = p.x - x0 - tilt * p.y;
    bool right = side > 0.0;
    float y0 = (hash(page + (right ? 11.0 : 17.0)) - 0.5) * 0.7, lean = (hash(page + (right ? 23.0 : 29.0)) - 0.5) * 0.35, up = p.y - y0 - lean * p.x;
    int cell = (right ? 1 : 0) + (up > 0.0 ? 2 : 0);
    float gap = min(min(abs(side) / sqrt(1.0 + tilt * tilt), abs(up) / sqrt(1.0 + lean * lean)), min(ASPECT - abs(p.x), 1.0 - abs(p.y)) + 0.004);
    vec2 mid = vec2(right ? (x0 + ASPECT) * 0.5 : (x0 - ASPECT) * 0.5, up > 0.0 ? (y0 + 1.0) * 0.5 : (y0 - 1.0) * 0.5);
    vec2 q = (p - mid) * (1.35 - 0.10 * BEAT);
    int what = (cell + int(page)) % 4;
    float k = hash(page * 3.0 + float(cell));
    vec3 c = what == 0 ? bang(q, w, k) : what == 1 ? bars(q, w, k) : what == 2 ? bolt(q, w, k) : boom(q, w, k);
    float frame = 0.022;
    c *= smoothstep(frame + w, frame + w + px, gap);
    c = mix(vec3(1.25, 1.2, 1.1), c, smoothstep(frame, frame + px, gap));
    return vec4(c * 1.12 * (0.96 + 0.05 * noise(uv * u_res.xy * 0.4)), 1.0);
}
