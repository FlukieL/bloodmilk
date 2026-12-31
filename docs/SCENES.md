# Making scenes and transitions

A scene, layer, event effect or transition is one `.glsl` text file. Sharing one means sending that file.

**To add one**, drop it on the picture window, or put it in the folder that **Scenes > Scenes folder** (or **Transitions folder**) shows. It appears at once. Saving the file updates it live. If it has a mistake, the last good version keeps playing and the control panel shows the error with its line number.

A file of yours with the same name as a built-in one replaces it. Delete yours and restart to get the built-in one back.

Shader files run on the graphics card only. They cannot read files or use the network, but a very heavy one can make the PC stutter.

## The header

The file starts with comment lines, with no blank line between them:

```glsl
// name: Neon Highway
// author: Your name
// tags: calm, dreamy
// kind: scene
// param: Speed 0.5
// param: Hill height 0.6
```

| Line | Meaning |
| --- | --- |
| `name` | Shown in the control panel. |
| `author` | Shown when the mouse rests on the scene. |
| `tags` | How it feels, separated by commas, up to eight. People pick tags to make playlists that follow them. Use these where they fit: bright, calm, dark, dreamy, elegant, energetic, hypnotic, moody, playful, retro, spacey, trippy. |
| `kind` | `scene` (the default), `layer` (drawn on top, driven by the second audio input) or `event` (drawn on top while an event runs). Transitions need no `kind`. |
| `param` | A slider: its name, then its starting value from 0 to 1. Up to 8. Read the first with `param(0)`. `Friends 3 from 1 to 7` gives whole numbers, and `Mouth: Smile, Fangs, Cat` gives a list to pick from, where `param` is 0 for the first name. |

## A transition

Define one function. `t` runs from 0 to 1.

```glsl
// name: Soft Wipe
// author: You
// param: Softness 0.3
vec3 transition(vec2 uv, float t) {
    float soft = 0.01 + param(0) * 0.5;
    float k = smoothstep(uv.x - soft, uv.x, t * (1.0 + soft));
    return mix(from(uv), to(uv), k);
}
```

`from(uv)` is the outgoing picture and `to(uv)` the incoming one. Bloodmilk shows exactly `from` at 0 and `to` at 1, so a transition cannot leave a jump behind. The length is the user's setting.

## A scene

`comp` returns the final colour of each pixel.

```glsl
// name: Pulse Ring
// author: You
// param: Thickness 0.3
vec4 comp(vec2 uv) {
    vec2 p = centre(uv);
    float d = length(p) - 0.4 - 0.2 * BASS;
    return vec4(pal(TIME * 0.05) * line(d, 0.01 + 0.05 * param(0)) * (1.0 + BEAT), 1.0);
}
```

For Milkdrop-style trails, also define `warp`. Its result is kept and handed back on the next frame through `prev(uv)`, in `warp` and in `comp`:

```glsl
vec4 warp(vec2 uv) {
    vec2 p = rot(0.01 * STEP) * centre(uv) * keep(0.99);  // turn and zoom the last frame
    vec3 c = prev(uncentre(p)).rgb * keep(0.97);          // and fade it
    float x = centre(uv).x / ASPECT * 0.5 + 0.5;
    c += pal(x) * line(centre(uv).y - wave(x) * 0.5, 0.004) * STEP;
    return vec4(c, 1.0);
}
vec4 comp(vec2 uv) { return vec4(prev(uv).rgb, 1.0); }
```

Text can follow your scene. Define `path` to say where it goes: `t` runs from 0 to 1 along the line, and the answer is a point like the ones `centre` gives. It can use the sound and the sliders, but keep it smooth, or nobody can read the words. Text sits on the left side of the direction of travel, so left to right puts it on top. If the ends meet, text can travel round. Scenes without `path` use a gentle wave.

```glsl
vec2 path(float t) { return ring(t, 0.5 + 0.1 * BASS); } // a circle, clockwise, t = 0.5 at the top
```

Layers and events return alpha: 0 shows the scene below, 1 covers it.

People can move, resize and turn a layer. Bloodmilk does that for you, so draw it in the middle of the picture, or along an edge if it belongs there. Two more lines at the top help:

- `// frame: 2 0.8` is how wide and high the visual is around the middle, in the units of `centre`, where the picture is 2 high. The visual editor puts its frame there. Without it, or with 0, the frame is the whole picture.
- `// solid: yes` is for visuals that should cover the scene, such as a meter. The others add light to it.

## What you can use

`uv` is 0 to 1 from the top left. Colours are linear light and may go above 1, which glows.

| Name | Value |
| --- | --- |
| `BASS` `MID` `TREBLE` `VOLUME` | Loudness now, about 0 to 1. Levels adapt to the volume of the music. |
| `u_slow.x` `.y` `.z` `.w` | The same four, smoothed over about a second. |
| `BEAT` | Jumps to 1 on a beat, then falls to 0. |
| `BEATS` | Number of beats so far. |
| `spectrum(x)` | Loudness at a pitch, x from 0 (low) to 1 (high). |
| `wave(x)` | The sound wave, -1 to 1. |
| `TIME` `DT` | Seconds, and seconds since the last frame. |
| `STEP` | Time since the last frame, counted in 1/60 s. 1.0 at 60 fps, 0.5 at 120. |
| `keep(k)` | How much is left after this frame if `k` is left after 1/60 s. |
| `AGE` | Seconds since this scene started. |
| `PROGRESS` | 0 to 1 through a transition or event. |
| `SEED` | A random number, new each time the scene starts. |
| `ASPECT` | Width divided by height. |
| `param(i)` | Slider `i`, 0 to 1. |
| `pal(x)` | The user's colour scheme, repeating every 1.0. Use it for all colour, so the scene follows the scheme. |
| `prev(uv)` | The last frame of `warp`. |
| `centre(uv)` `uncentre(p)` | To and from centred coordinates: y from -1 (bottom) to 1 (top), x scaled so circles are round. |
| `rot(a)` `hash(x)` `hash2(p)` `noise(p)` `fbm(p)` `luma(c)` `line(d, w)` | Rotation matrix, random values, smooth noise, layered noise, brightness, a soft glow around distance `d`. |

They are defined in [`common.glsl`](../assets/shaders/common.glsl). The rest of the language is GLSL 4.60.

## Tips

- Multiply movement and fading by time, not by frame, or the scene changes with the frame rate. People run this at 60, 120 and 240 fps. In `warp`, multiply what you add and how far you move by `STEP`, and use `keep(0.97)` for fading and zooming instead of a fixed `0.97`.
- Keep `pal`-driven parts dark in places. A picture with no black has no contrast on a beat.
- Test one file with `Bloodmilk.exe --scene pulse_ring --demo` or `Bloodmilk.exe --transition soft_wipe --demo`, using the file name without `.glsl`. `--demo` plays a built-in 120 bpm beat.
