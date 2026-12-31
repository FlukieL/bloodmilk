// tex 0 = premultiplied glyphs. extra0 = colour rgb, opacity. extra1 = outline
// rgb, outline width px. extra2 = glow, colour mode (0 fixed, 1 scheme, 2 picture),
// wobble, shimmer. extra3 = glow rgb, turn in radians when straight. extra4 = shape to follow (0 straight,
// 1 scene, 2 circle, 3 wave), width and height in pixels, distance from the line.
// extra5 = x, y, radius, travel, or when straight the box in pixels. extra6 = repeat, blend from curve tex 2 to 3, and
// whether each of the two exists. extra7 = marquee on the shape: on, how far through
// its loop, text length without the beat, space between repeats.
const int POINTS = 128;

vec2 bend(float t) { // a slow curve across the screen that swells with the music
    float x = (t * 2.0 - 1.0) * ASPECT * 1.08;
    float y = (0.10 + 0.12 * u_slow.x) * sin(x * 1.9 + TIME * 0.7) + (0.05 + 0.10 * u_slow.y) * sin(x * 3.3 - TIME * 0.9);
    return vec2(x, y + 1.0 - 2.0 * u_extra[5].y);
}
vec2 curve(int tex, float has, int i) {
    if (has < 0.5) return bend(float(i) / float(POINTS - 1));
    vec4 p = tex == 2 ? texelFetch(u_tex[2], ivec2(i, 0), 0) : texelFetch(u_tex[3], ivec2(i, 0), 0);
    return p.xy + p.zw / 64.0;
}
vec2 point(int i) {
    if (u_extra[4].x > 2.5) return bend(float(i) / float(POINTS - 1));
    if (u_extra[4].x > 1.5) return centre(u_extra[5].xy) + ring(float(i) / float(POINTS - 1), u_extra[5].z * (1.0 + 0.04 * BASS));
    float m = smoothstep(0.0, 1.0, u_extra[6].y);
    if (m <= 0.0) return curve(2, u_extra[6].z, i);
    return mix(curve(2, u_extra[6].z, i), curve(3, u_extra[6].w, i), m);
}
// Where this pixel falls on a text bent along the curve. False when it is nowhere near.
bool along(out vec2 uv, out float ends) {
    ends = 1.0;
    vec2 p = centre(v_uv), first = point(0), a = first, b = point(1), ab = b - a, before = normalize(ab + 1e-6);
    float len = 0.0, best = 1e9, s = 0.0, d = 0.0;
    vec2 tall = u_extra[4].yz * 2.0 / u_res.y; // sprite size in the curve's units
    bool loop = distance(first, point(POINTS - 1)) < 0.01;
    if (loop) before = normalize(before + normalize(a - point(POINTS - 2) + 1e-6));
    for (int i = 0; i < POINTS - 1; i++) {
        vec2 c = i < POINTS - 2 ? point(i + 2) : loop ? point(1) : b + ab, bc = c - b;
        float l = length(ab);
        // Both ends share a tangent with their neighbour, so letters bend with no seams.
        vec2 after = normalize(normalize(ab + 1e-6) + normalize(bc + 1e-6) + 1e-6);
        float da = dot(p - a, before), db = dot(b - p, after);
        if (da >= 0.0 && db >= 0.0 && da + db > 0.0) {
            float h = da / (da + db);
            vec2 r = p - mix(a, b, h);
            float q = dot(r, r);
            if (q < best) { best = q; s = len + h * l; d = (ab.x * r.y - ab.y * r.x) < 0.0 ? -sqrt(q) : sqrt(q); }
        }
        len += l; a = b; b = c; ab = bc; before = after;
    }
    if (best > 1e8 || len < 0.01) return false;
    if (u_extra[7].x > 0.5) { // full size, passing through however long it is
        float text = u_extra[7].z, every = len + text, phase = u_extra[7].y;
        bool fits = loop && text < len * 0.98;
        if (u_extra[6].x > 0.5) every = fits ? len / max(floor(len / (text + u_extra[7].w)), 1.0) : text + u_extra[7].w;
        else if (fits) every = len;
        float x = s + text * 0.5 - phase * every;
        x -= every * round(x / every);
        // Letters fade at the ends of the line. A ring that the text fits has no ends.
        if (!fits) ends = smoothstep(0.0, tall.y * 0.4, min(s, len - s));
        uv = vec2(x / tall.x + 0.5, 0.5 - (d / tall.y - u_extra[4].w));
        return abs(uv.x - 0.5) < 0.5 && abs(uv.y - 0.5) < 0.5;
    }
    tall *= min(1.0, len * 0.96 / tall.x); // long texts shrink to fit
    float at = u_extra[4].x > 1.5 && u_extra[4].x < 2.5 ? 0.5 : u_extra[5].x, moving = TIME * 0.1 * u_extra[5].w;
    float gap = len; // distance after which the text comes round again
    if (u_extra[6].x > 0.5) gap = len / max(floor(len / (tall.x + tall.y * 0.4)), 1.0);
    else if (!loop && u_extra[5].w != 0.0) gap = len + tall.x;
    float x = s - at * len - moving * len;
    if (loop || u_extra[6].x > 0.5 || u_extra[5].w != 0.0) x -= gap * round(x / gap);
    uv = vec2(x / tall.x + 0.5, 0.5 - (d / tall.y - u_extra[4].w));
    return abs(uv.x - 0.5) < 0.5 && abs(uv.y - 0.5) < 0.5;
}
void main() {
    vec2 size = vec2(textureSize(u_tex[0], 0)), px = 1.0 / size;
    vec2 uv = (gl_FragCoord.xy - u_extra[5].xy) / u_extra[5].zw; // straight: only the part on screen is drawn
    if (u_extra[4].x < 0.5 && u_extra[3].w != 0.0) {
        vec2 p = (uv - 0.5) * u_extra[5].zw; float c = cos(u_extra[3].w), s = sin(u_extra[3].w);
        uv = vec2(p.x * c + p.y * s, p.y * c - p.x * s) / u_extra[5].zw + 0.5;
    }
    float ends = 1.0;
    if (u_extra[4].x > 0.5 ? !along(uv, ends) : any(greaterThan(abs(uv - 0.5), vec2(0.5)))) { o_color = vec4(0.0); return; }
    vec2 spot = uv;
    uv.y += sin(uv.x * 9.0 + TIME * 3.0) * 0.06 * u_extra[2].z * (0.3 + BASS);
    vec4 t = textureLod(u_tex[0], uv, 0.0);
    float o = u_extra[1].w, edge = 0.0, glow = 0.0;
    if (o > 0.0) for (int i = 0; i < 16; i++) { float a = float(i) * TAU / 16.0; edge = max(edge, textureLod(u_tex[0], uv + vec2(cos(a), sin(a)) * o * px, 0.0).a); }
    if (u_extra[2].x > 0.0) {
        // A spiral turned a little differently at each pixel, so no copies of the letters show.
        float turn = fract(52.9829189 * fract(dot(gl_FragCoord.xy, vec2(0.06711056, 0.00583715)))) * TAU, sum = 0.0;
        for (int i = 0; i < 48; i++) {
            float r = sqrt((float(i) + 0.5) / 48.0), a = float(i) * 2.399963 + turn, w = 1.15 - r;
            glow += textureLod(u_tex[0], uv + vec2(cos(a), sin(a)) * r * size.y * 0.15 * px, 0.0).a * w;
            sum += w;
        }
        glow = glow / sum * u_extra[2].x * (0.6 + 0.9 * BEAT);
    }
    vec3 tint = u_extra[2].y < 0.5 ? u_extra[0].rgb : pal(spot.x * 0.35 + TIME * 0.05) * 1.25;
    if (u_extra[2].y > 1.5) tint = vec3(1.0);
    tint *= 1.0 + u_extra[2].w * exp(-abs(fract(TIME * 0.25) * 3.0 - 1.0 - spot.x + spot.y * 0.15) * 14.0) * 1.5;
    vec4 c = vec4(t.rgb * tint, t.a);
    c += vec4(u_extra[1].rgb, 1.0) * edge * (1.0 - c.a);
    vec3 g = u_extra[2].y > 0.5 && u_extra[2].y < 1.5 ? pal(spot.x * 0.35 + TIME * 0.05) : u_extra[3].rgb;
    c += vec4(g * glow, glow * 0.35) * (1.0 - c.a);
    o_color = c * u_extra[0].a * ends;
}
