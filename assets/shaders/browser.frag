// tex 0 = premultiplied page. extra0 = key mode (0 page alpha, 1 colour, 2 luma,
// 3 inverted luma), similarity, softness, spill. extra1 = key rgb, opacity.
// extra2 = crop left, top, right, bottom. extra3 = scheme tint, turn in radians,
// and the size in pixels before turning
vec2 chroma(vec3 c) { return vec2(dot(c, vec3(-0.169, -0.331, 0.5)), dot(c, vec3(0.5, -0.419, -0.081))); }
void main() {
    vec2 size = u_extra[3].zw, at = v_uv, pixel = fwidth(v_uv);
    float in1 = 1.0;
    if (u_extra[3].y != 0.0) { // the drawing area is the upright box around the turned page
        float c = cos(u_extra[3].y), s = sin(u_extra[3].y);
        vec2 p = (v_uv - 0.5) / pixel;
        p = vec2(p.x * c + p.y * s, p.y * c - p.x * s);
        vec2 e = size * 0.5 - abs(p) + 0.5; // pixels inside the edge
        in1 = clamp(min(e.x, e.y), 0.0, 1.0);
        if (in1 <= 0.0) { o_color = vec4(0.0); return; }
        at = clamp(p / size + 0.5, 0.0, 1.0);
    }
    vec2 span = 1.0 - u_extra[2].xy - u_extra[2].zw, uv = u_extra[2].xy + at * span;
    // Large pictures shown small take the average of what falls on each pixel.
    vec2 foot = span * vec2(textureSize(u_tex[0], 0)) / max(size, vec2(1.0));
    int n = clamp(int(ceil(max(foot.x, foot.y) * 0.75)), 1, 8);
    vec4 t = vec4(0.0);
    for (int y = 0; y < n; y++) for (int x = 0; x < n; x++) {
        vec2 o = (vec2(x, y) + 0.5) / float(n) - 0.5;
        t += textureLod(u_tex[0], uv + o / max(size, vec2(1.0)) * span, 0.0);
    }
    t /= float(n * n);
    vec3 c = t.a > 0.0 ? t.rgb / t.a : vec3(0.0);
    float a = t.a;
    int mode = int(u_extra[0].x + 0.5);
    vec3 key = u_extra[1].rgb;
    if (mode == 1) {
        vec2 kc = chroma(key);
        // A grey or black key has no hue to match, so compare the full colour.
        float d = length(kc) > 0.08 ? distance(chroma(c), kc) : distance(c, key) * 0.6;
        a *= smoothstep(u_extra[0].y, u_extra[0].y + max(u_extra[0].z, 0.001), d);
        if (length(kc) > 0.08) {
            float spill = clamp(1.0 - (d - u_extra[0].y) / max(u_extra[0].w, 0.001), 0.0, 1.0) * step(0.001, u_extra[0].w);
            c = mix(c, vec3(luma(c)), spill);
        }
    } else if (mode >= 2) {
        float l = mode == 2 ? luma(c) : 1.0 - luma(c);
        a *= smoothstep(u_extra[0].y, u_extra[0].y + max(u_extra[0].z, 0.001), l);
    }
    c = mix(c, pal(luma(c) * 0.75) * luma(c) * 1.6, u_extra[3].x);
    a *= u_extra[1].w * in1;
    o_color = vec4(c * a, a);
}
