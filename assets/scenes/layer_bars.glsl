// name: Edge Bars
// author: Bloodmilk
// kind: layer
// feedback: off
// param: Count 0.5
// param: Height 0.4
vec4 comp(vec2 uv) {
    float n = floor(16.0 + 80.0 * param(0)), x = abs(uv.x * 2.0 - 1.0), i = floor(x * n) / n;
    float h = 0.006 + spectrum(i * 0.85) * param(1) * 0.7, y = 1.0 - uv.y;
    float k = step(y, h) * smoothstep(0.5, 0.36, abs(fract(x * n) - 0.5));
    return vec4(pal(i * 0.5 + y + TIME * 0.03) * k * (0.6 + y / max(h, 0.01) * 0.8), k * 0.9);
}
