// name: Voice Halo
// author: Bloodmilk
// kind: layer
// frame: 2 2
// feedback: off
// param: Radius 0.45
// param: Thickness 0.4
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    float a = abs(atan(p.x, p.y)) / PI, r = length(p), s = spectrum(a * 0.7);
    float base = 0.25 + 0.6 * param(0), bars = abs(fract(a * 64.0) - 0.5);
    float bar = step(base, r) * step(r, base + 0.02 + 0.42 * s) * smoothstep(0.42, 0.30, bars);
    float ring = line(r - base + 0.015, 0.003 + 0.01 * param(1) * (1.0 + 2.0 * VOLUME));
    float k = clamp(bar * 0.9 + ring, 0.0, 1.0);
    return vec4(pal(a * 0.5 + TIME * 0.04) * k * 1.4, k);
}
