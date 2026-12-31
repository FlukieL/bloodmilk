// name: Pixel Equaliser
// author: Bloodmilk
// tags: energetic, playful, retro
// param: Columns 0.4
// param: Mirror 0.0
vec4 comp(vec2 uv) {
    float n = floor(18.0 + param(0) * 46.0), rows = floor(n / ASPECT);
    vec2 g = uv * vec2(n, rows), id = floor(g), f = abs(fract(g) - 0.5);
    float x = (id.x + 0.5) / n;
    x = param(1) > 0.5 ? abs(x * 2.0 - 1.0) : x;
    float y = 1.0 - (id.y + 0.5) / rows, h = 0.03 + 0.92 * pow(spectrum(x * 0.9 + 0.01), 0.85);
    float cell = smoothstep(0.46, 0.38, max(f.x, f.y)), lit = step(y, h), top = step(abs(y - h), 0.75 / rows);
    vec3 tint = pal(y * 0.55 + x * 0.2 + TIME * 0.03);
    float back = 0.020 + 0.10 * pow(noise(vec2(x * 9.0 - TIME * 0.6, y * 7.0 + TIME * 0.4)), 3.0);
    vec3 c = tint * cell * (back + lit * (0.35 + 0.5 * y + 0.4 * BEAT)) + (pal(0.4) + 0.25) * cell * top * 1.1;
    float fall = fract(hash(id.x) - TIME * (0.12 + 0.2 * hash(id.x + 3.0)));
    c += tint * cell * exp(-abs(y - fall) * rows * 0.9) * (1.0 - lit) * (0.05 + 0.6 * TREBLE);
    return vec4(c, 1.0);
}
vec2 path(float t) { // rests on the bars
    float y = 0.0, sum = 0.0;
    for (int i = -36; i <= 36; i++) { // smoothed a lot, or the letters could not be read
        float x = clamp(t + float(i) * 0.01, 0.0, 1.0), w = exp(-float(i * i) * 0.0033);
        x = param(1) > 0.5 ? abs(x * 2.0 - 1.0) : x;
        y += w * pow(spectrum(x * 0.9 + 0.01), 0.85); sum += w;
    }
    y /= sum;
    return vec2((t * 2.0 - 1.0) * ASPECT, 1.92 * y - 0.90);
}
