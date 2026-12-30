// name: Circuit Rush
// author: Bloodmilk
// tags: energetic, retro
// param: Density 0.4
// param: Speed 0.5
vec4 comp(vec2 uv) {
    vec3 c = pal(0.65) * 0.02;
    for (int l = 0; l < 3; l++) {
        float L = float(l), z = fract(TIME * (0.02 + 0.05 * param(1)) + L / 3.0), s = mix(5.0, 0.9, z) * (0.6 + param(0));
        vec2 p = rot(L * 1.3 + 0.05 * TIME) * centre(uv) * s + L * 31.0, id = floor(p), f = fract(p) - 0.5;
        float k = hash(id);
        if (k > 0.5) f.x = -f.x;
        vec2 q = f.x + f.y > 0.0 ? f - 0.5 : f + 0.5;       // quarter circles join up between tiles
        float d = abs(length(q) - 0.5), a = atan(q.y, q.x) / (PI * 0.5);
        float dir = mod(id.x + id.y, 2.0) * 2.0 - 1.0, run = fract(a * dir - TIME * (0.5 + 1.5 * param(1)) + hash(id + 5.0) * 0.2);
        float e = spectrum(hash(id + 2.0) * 0.8), fade = sin(z * PI), w = s * 0.0016;
        c += pal(k * 0.5 + L * 0.2) * (exp(-d / (0.012 + w)) * 0.22 + exp(-d * 16.0) * 0.03) * fade;
        c += pal(k * 0.5 + 0.35) * exp(-d / 0.03) * pow(run, 7.0) * (0.3 + 3.0 * e) * fade;
        float node = length(fract(p + 0.5) - 0.5);
        c += pal(0.2) * smoothstep(0.09, 0.05, node) * step(0.8, hash(floor(p + 0.5) + BEATS)) * BEAT * fade;
    }
    return vec4(c, 1.0);
}
