# Architecture

This is the Windows version. The Android, Mac and Linux versions are on the [`macos-linux`](https://github.com/FlukieL/bloodmilk/tree/macos-linux) branch, whose [building guide](https://github.com/FlukieL/bloodmilk/blob/macos-linux/docs/BUILDING.md) explains what differs.

Blood decides everything. A thin C++ layer, with a plain C interface, does only what needs a Windows or Vulkan API.

```
desktop sound -> audio_wasapi.cpp -> analysis.blood -+
                                                     v
settings.json <-> config.blood <-> app.blood -> gfx.blood -> gpu_vulkan.cpp -> window
                       ^                ^
      assets/ui (WebView2 panel)   scenes.blood <- .glsl files
```

## Where things are

| File | Job |
| --- | --- |
| `src/main.blood` | Arguments, start-up and the frame loop. |
| `src/app.blood` | The running program: input, playlist, events, drawing order, updates. |
| `src/config.blood` | Every setting and its default. This is also the format of `settings.json`. |
| `src/panel.blood` | Messages to and from the control panel. |
| `src/analysis.blood` | FFT, levels, beats and tempo. Also the `--demo` track. |
| `src/scenes.blood` | Finds, reads and compiles `.glsl` files, and reloads changed ones. |
| `src/gfx.blood` | Render passes and the uniform block. |
| `src/keys.blood` | Every hotkey action, its first key, and the F1 list. `App.perform` does the work. |
| `src/show.blood` | Which scene and transition come next. |
| `src/schedule.blood` | When a dated or daily event is due. |
| `src/theme.blood` | Built-in colour schemes. |
| `src/update.blood`, `src/version.blood` | Choosing a GitHub release, and version order. |
| `src/native.blood` | Blood's declarations of the C interface. |
| `native/include/*.h` | The C interface, with comments. `native/src` implements it. |
| `assets/ui` | The control panel: plain HTML, CSS and JavaScript. |
| `site` | The website, bloodmilk.lukeharper.co.uk. `node site/build.mjs` makes it in `build/site` from the README, the scenes and the panel's own style and code. `live.js` runs the scenes in the page with WebGL 2 and made-up music levels, over a picture of each for browsers that cannot. A push to `main` publishes it. |
| `assets/shaders` | Engine shaders, and `common.glsl`, which every scene gets. |
| `tests/app-test.mjs` | Drives the real app through its control panel. |
| `tests/narrow-test.mjs` | Every settings page at the width of a phone. |
| `tests/overlay-test.mjs` | The same for text, images and web pages, and arranging them with the mouse. |

## A frame

1. `App.poll` handles keys, panel messages, dropped files and finished downloads.
2. `App.advance` analyses the sound, runs events and moves the playlist on.
3. `App.draw` runs each scene (`warp`, then `comp`), mixes two of them during a transition, adds the layer and the event effect, applies the look (`grade.frag`), then draws web pages, images and text, in that order.

A scene with a `path` function also fills a 128-point texture with the curve for text. `text.frag` finds the nearest point on it for each pixel and bends the text there. During a transition it blends the two scenes' curves.

A marquee moves the text sprite in `Stage.scroll`, with the positions from `marquee` in `show.blood`. Only the part on screen is drawn, so its length has no limit.

Pipelines are made by a few worker threads (`make_pipe` in `gpu_vulkan.cpp`), so the first frame waits only for the ones it uses. Until then the picture window paints itself dark. `build.ps1` and `package.ps1` compile the shaders into `cache` beside the program.

Every draw is one triangle covering the target, with one uniform block and up to eight textures.

## Threads

Blood runs on the main thread and owns Vulkan. A second thread owns the windows and WebView2, so dragging a window never stalls the picture. Each open sound device has its own thread. Native code reports back only through `bm_host_poll`, as a kind letter and text:
`K` key, `P` panel message, `D` file dropped or chosen, `B` a message for the user, `H` finished download, `Q` quit, `W` the controls were moved, `F` the driver's frame limit and the installed fonts.

## The panel

The Overlays page arranges text, images and web pages on a small copy of the picture. The page asks for one with `preview`, `bm_gpu_preview` shrinks the finished frame on the graphics card, and a thread makes a JPEG of it. The page asks for the next one when it arrives, about 15 to 20 times a second, and only while it can be seen. Sizes of texts and images come with the live message, so `boxOf` in `panel.js` can put a frame around each. A chosen or dropped file reaches native code as an object, since a page never learns a file's path.

The panel sends `{cmd, id, index, settings}`. It edits a copy of the settings and sends the whole document back, and `App.apply` restarts only what changed. The app sends `full` (everything), `live` (about ten times a second), `note` and `update`.

## Shader cache

Shaders are compiled by the shipped `tools/glslang.exe` and stored under a hash of their full source, in `cache` in the data folder. `tools/package.ps1` ships the built-in ones precompiled.

It opens at once because it is made ready early: `bm_panel_prepare` loads the page behind the hidden window as the app starts. Until the page says `drawn`, a cover window on top shows the launch animation (`paint_opening`), in the colours last saved in `ui.frame`. Two things keep the start fast and must stay: the `--host-resolver-rules` browser argument, without which the made-up host name costs two seconds of network lookup, and `tie_browser`, which ends the browser with the app, because one left behind by a crash blocks the next start.

The panel draws its own title bar: `panel_proc` removes Windows' one, and `app-region: drag` in `style.css` marks what moves the window. The window's place comes back as `W` events and is saved in `controls`, which `App.apply` never takes from the panel.

## Updates

`update.blood` reads the repository's releases and picks the newest whose file name ends in `-setup.exe` or `-portable.zip` and has a SHA-256 digest from GitHub. A download with another hash is deleted. With `updates.auto` on, the checked file waits in `App.staged`, and `App.update_on_exit` hashes it again and installs it after the windows close, so a show is never interrupted. A copy built from source only reports new versions. The installer then runs silently, or the portable version swaps its own files and puts them back if anything fails. The repository is `updates.repo` in `config.blood`, and must be readable without signing in.

## Releasing

1. Set the version in `src/version.blood` and `package.blood`.
2. Run `tools/package.ps1`.
3. Make a GitHub release with the tag `v` plus the version, and attach both files from `dist`.
