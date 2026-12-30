#version 460
// Shared by every Bloodmilk shader. docs/SCENES.md explains the parts scene
// authors use. The block below must match bloodmilk.gfx.Uniforms in src/gfx.blood.
layout(set = 0, binding = 0, std140) uniform Block {
    vec4 u_res;       // width, height, aspect, frame number
    vec4 u_time;      // seconds, frame delta, scene age, progress 0..1
    vec4 u_audio;     // bass, mid, treble, volume (fast, about 0..1)
    vec4 u_slow;      // the same four, smoothed over about a second
    vec4 u_beat;      // beat pulse 1..0, beat count, spectrum row, waveform row
    vec4 u_pal[5];    // colour scheme
    vec4 u_param[2];  // the scene's own sliders
    vec4 u_seed;      // per-scene random 0..1 values
    vec4 u_extra[8];  // engine passes only
};
layout(set = 0, binding = 1) uniform sampler2D u_tex[8];
layout(location = 0) in vec2 v_uv;
layout(location = 0) out vec4 o_color;

#define TIME u_time.x
#define DT u_time.y
#define AGE u_time.z
#define PROGRESS u_time.w
#define ASPECT u_res.z
#define BASS u_audio.x
#define MID u_audio.y
#define TREBLE u_audio.z
#define VOLUME u_audio.w
#define BEAT u_beat.x
#define BEATS u_beat.y
#define SEED u_seed.x
#define STEP (DT * 60.0)                               // 1.0 at 60 frames a second
const float PI = 3.14159265, TAU = 6.2831853;

float param(int i) { return u_param[i / 4][i % 4]; }
vec4 prev(vec2 uv) { return texture(u_tex[0], uv); }
float row(float r, float x) { return texture(u_tex[1], vec2(clamp(x, 0.001, 0.999), (r + 0.5) / 4.0)).r; }
float spectrum(float x) { return row(u_beat.z, x); }   // x 0 = low, 1 = high
float wave(float x) { return row(u_beat.w, x); }       // -1..1
vec3 pal(float t) {                                     // cycles every 1.0
    t = fract(t) * 5.0;
    int i = int(t);
    return mix(u_pal[i].rgb, u_pal[(i + 1) % 5].rgb, smoothstep(0.0, 1.0, fract(t)));
}
float keep(float k) { return pow(k, STEP); }            // k = share left after 1/60 s
vec2 centre(vec2 uv) { return (uv - 0.5) * vec2(2.0 * ASPECT, -2.0); } // y up, -1..1
vec2 uncentre(vec2 p) { return p / vec2(2.0 * ASPECT, -2.0) + 0.5; }
mat2 rot(float a) { float c = cos(a), s = sin(a); return mat2(c, s, -s, c); }
vec2 ring(float t, float r) { return -r * vec2(sin(t * TAU), cos(t * TAU)); } // a circle for path(): clockwise, 0.5 at the top
float hash(float n) { return fract(sin(n * 127.1) * 43758.5453); }
float hash(vec2 p) { vec3 q = fract(p.xyx * 0.1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
vec2 hash2(vec2 p) { return vec2(hash(p), hash(p + 71.7)); }
float noise(vec2 p) {
    vec2 i = floor(p), f = fract(p);
    f = f * f * (3.0 - 2.0 * f);
    return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y);
}
float fbm(vec2 p) {
    float a = 0.5, s = 0.0;
    for (int i = 0; i < 5; i++) { s += a * noise(p); p = rot(0.6) * p * 2.03; a *= 0.5; }
    return s;
}
float luma(vec3 c) { return dot(c, vec3(0.2126, 0.7152, 0.0722)); }
float line(float d, float w) { return exp(-abs(d) / max(w, 1e-4)); } // soft glow around a distance
