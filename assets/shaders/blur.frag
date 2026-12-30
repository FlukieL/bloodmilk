// tex 0 = source. extra0 = direction in texels, bright-pass threshold (below 0 = off)
void main() {
    vec2 px = u_extra[0].xy / vec2(textureSize(u_tex[0], 0));
    vec3 s = vec3(0.0);
    float w = 0.0;
    for (int i = -6; i <= 6; i++) {
        float k = exp(-float(i * i) / 14.0);
        vec3 c = min(texture(u_tex[0], v_uv + px * float(i)).rgb, vec3(8.0));
        if (u_extra[0].z >= 0.0) c *= smoothstep(u_extra[0].z, u_extra[0].z + 0.5, max(c.r, max(c.g, c.b)));
        s += c * k;
        w += k;
    }
    o_color = vec4(s / w, 1.0);
}
