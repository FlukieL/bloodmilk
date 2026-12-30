// tex 0 = premultiplied page. extra0 = key mode (0 page alpha, 1 colour, 2 luma,
// 3 inverted luma), similarity, softness, spill. extra1 = key rgb, opacity.
// extra2 = crop left, top, right, bottom. extra3 = scheme tint, beat pulse
vec2 chroma(vec3 c) { return vec2(dot(c, vec3(-0.169, -0.331, 0.5)), dot(c, vec3(0.5, -0.419, -0.081))); }
void main() {
    vec2 uv = mix(u_extra[2].xy, 1.0 - u_extra[2].zw, v_uv);
    vec4 t = texture(u_tex[0], uv);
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
    a *= u_extra[1].w;
    o_color = vec4(c * a, a);
}
