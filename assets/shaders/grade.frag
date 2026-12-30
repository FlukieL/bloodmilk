// The last look at the picture before text and overlays: bloom, colour scheme,
// colour controls. tex 0 = scene, tex 1 = bloom.
// extra0 = bloom, scheme strength, saturation, contrast
// extra1 = brightness, hue turn, vignette, grain
// extra2 = sharpen, upscaled flag, beat flash, fade to black
vec3 hue(vec3 c, float a) {
    const vec3 k = vec3(0.57735);
    float s = sin(a), n = cos(a);
    return c * n + cross(k, c) * s + k * dot(k, c) * (1.0 - n);
}
void main() {
    vec2 px = 1.0 / vec2(textureSize(u_tex[0], 0));
    vec3 c = texture(u_tex[0], v_uv).rgb;
    if (u_extra[2].x > 0.0) {
        vec3 n = texture(u_tex[0], v_uv + vec2(0, -px.y)).rgb, s = texture(u_tex[0], v_uv + vec2(0, px.y)).rgb;
        vec3 w = texture(u_tex[0], v_uv + vec2(-px.x, 0)).rgb, e = texture(u_tex[0], v_uv + vec2(px.x, 0)).rgb;
        vec3 lo = min(c, min(min(n, s), min(w, e))), hi = max(c, max(max(n, s), max(w, e)));
        c = clamp(c + (c * 4.0 - n - s - w - e) * 0.25 * u_extra[2].x, lo, hi); // clamped, so no halos
    }
    c += texture(u_tex[1], v_uv).rgb * u_extra[0].x;
    c *= u_extra[1].x * (1.0 + BEAT * u_extra[2].z);
    c = 1.0 - exp(-max(c, 0.0) * 1.35); // soft shoulder, keeps bright colours from clipping
    float l = luma(c);
    c = mix(c, pal(0.02 + l * 0.75) * l * 1.6, u_extra[0].y);
    c = hue(c, u_extra[1].y * TAU);
    c = mix(vec3(luma(c)), c, u_extra[0].z);
    c = (c - 0.5) * u_extra[0].w + 0.5;
    vec2 q = v_uv - 0.5;
    c *= 1.0 - u_extra[1].z * smoothstep(0.2, 0.9, dot(q, q) * 2.2);
    c += (hash(v_uv * u_res.xy + fract(TIME) * 91.0) - 0.5) * (u_extra[1].w * 0.15 + 1.0 / 255.0); // grain, or just dither
    o_color = vec4(clamp(c, 0.0, 1.0) * u_extra[2].w, 1.0);
}
