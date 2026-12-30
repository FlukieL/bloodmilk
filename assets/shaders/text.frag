// tex 0 = premultiplied glyphs. extra0 = colour rgb, opacity. extra1 = outline
// rgb, outline width px. extra2 = glow, colour mode (0 fixed, 1 scheme, 2 picture),
// wobble, shimmer. extra3 = glow rgb
void main() {
    vec2 size = vec2(textureSize(u_tex[0], 0)), px = 1.0 / size;
    vec2 uv = v_uv;
    uv.y += sin(uv.x * 9.0 + TIME * 3.0) * 0.06 * u_extra[2].z * (0.3 + BASS);
    vec4 t = texture(u_tex[0], uv);
    float o = u_extra[1].w, edge = 0.0, glow = 0.0;
    if (o > 0.0) for (int i = 0; i < 16; i++) { float a = float(i) * TAU / 16.0; edge = max(edge, texture(u_tex[0], uv + vec2(cos(a), sin(a)) * o * px).a); }
    if (u_extra[2].x > 0.0) {
        // A spiral turned a little differently at each pixel, so no copies of the letters show.
        float turn = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) * TAU, sum = 0.0;
        for (int i = 0; i < 48; i++) {
            float r = sqrt((float(i) + 0.5) / 48.0), a = float(i) * 2.399963 + turn, w = 1.15 - r;
            glow += texture(u_tex[0], uv + vec2(cos(a), sin(a)) * r * size.y * 0.15 * px).a * w;
            sum += w;
        }
        glow = glow / sum * u_extra[2].x * (0.6 + 0.9 * BEAT);
    }
    vec3 tint = u_extra[2].y < 0.5 ? u_extra[0].rgb : pal(v_uv.x * 0.35 + TIME * 0.05) * 1.25;
    if (u_extra[2].y > 1.5) tint = vec3(1.0);
    tint *= 1.0 + u_extra[2].w * exp(-abs(fract(TIME * 0.25) * 3.0 - 1.0 - v_uv.x + v_uv.y * 0.15) * 14.0) * 1.5;
    vec4 c = vec4(t.rgb * tint, t.a);
    c += vec4(u_extra[1].rgb, 1.0) * edge * (1.0 - c.a);
    vec3 g = u_extra[2].y > 0.5 && u_extra[2].y < 1.5 ? pal(v_uv.x * 0.35 + TIME * 0.05) : u_extra[3].rgb;
    c += vec4(g * glow, glow * 0.35) * (1.0 - c.a);
    o_color = c * u_extra[0].a;
}
