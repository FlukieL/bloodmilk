# Bloodmilk: notes for AI coding tools

A music visualiser in Blood, with a small C++ layer. Windows comes first. Read [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) for the map and [docs/SCENES.md](docs/SCENES.md) before writing shaders.

## Commands (PowerShell 7)

- `tools/setup.ps1` once, to fetch the pinned tools into `.tools`.
- `tools/build.ps1` builds into `build/app`, in seconds. If Bloodmilk is running from there, leave it alone: set `$env:BLOODMILK_APP` to another folder in `build`, and building, testing and packaging all use that.
- `tools/test.ps1` runs the Blood tests, compiles every shader and drives the real app. Run it before saying a change works. It opens windows for about a minute.
- `node tests/overlay-test.mjs` tries only text, images, web pages and the visual editor, in half a minute.
- `node tests/narrow-test.mjs` tries every settings page at phone width. The narrow layout is the `max-width: 560px` block at the end of `style.css`, and must never change wider windows: compare `--wide FILE` from before and after.
- See a change: `build/app/Bloodmilk.exe --data build/testdata --demo --scene ID --seconds 3 --shot build/a.png`, then look at the picture. `--tour DIR` photographs everything, and `tools/contact-sheet.ps1` joins the pictures.
- `node site/build.mjs`, then `node tests/site-test.mjs`, tries the website in Edge and clears up after itself.
- `build` is only for what a script here makes. Put one-off pictures and scripts in one folder there and delete it when done. A browser profile is over 200 MB.
- Always pass `--data` with a folder in `build`, so tests never touch the user's own settings.

## Blood

Blood is new and its compiler is pinned at 0.0.28. Do not guess syntax or library names. The guides are in `.tools/blood/share/blood/guide` (`traps.md` first) and every standard function is in `.tools/blood/share/blood/skill/std.sig`. Load the toolchain with `. ./tools/env.ps1`, then use `blood check`, `blood test` and `blood lint`.

## Rules

- Everything people read is in British English: the app, its installer, the website, scene names, documents and commit messages. Ids, setting names and file names stay as they are.
- Do as much as possible in Blood. Native code only wraps an API and makes no decisions.
- Android, macOS and Linux live on the `macos-linux` branch. Build them only for a release, and ask Luke each time whether to. Their release files must never end in `-setup.exe` or `-portable.zip`, which is how Windows copies find their update.
- A new native function needs three edits: `native/include/bm_native.h` (or `bm_audio.h`), `native/src`, and `src/native.blood`.
- macOS, Linux and Android have their own native layer in `native/src/unix` and `native/src/android`, built by `tools/build.sh` and `tools/build-android.sh`. A native function added or changed for Windows needs the same there. See [docs/BUILDING.md](docs/BUILDING.md). Build Android and macOS only for a release, and ask Luke each time whether to.
- The uniform block is written twice, in `assets/shaders/common.glsl` and by offset in `src/gfx.blood`. Change both.
- New setting: add a field with a default to `src/config.blood`, clamp it in `Settings.tidy`, and add a control in `assets/ui/panel.js`. Never rename a setting, since old files must keep loading.
- New scene or transition: add one file to `assets/scenes` or `assets/transitions`. Nothing else needs to change. For its small picture in the control panel, run `--tour build/shots`, then `tools/thumbs.ps1`.
- New second layer visual: name it `layer_*.glsl` and draw it around the middle, with a `// frame:` line. The app moves, resizes and turns it (`LAYER_MAIN` in `src/scenes.blood`). For its small picture, photograph it over a dark scene, then run `tools/thumbs.ps1 -In FOLDER -Only '^layer_'`.
- New hotkey: add it to `actions()` in `src/keys.blood` and to `App.perform` in `src/app.blood`. Do not rename action ids. Key names are made in both `native/src/host_win32.cpp` and `assets/ui/panel.js`.
- Trails (`warp`) must use `STEP` and `keep()`, so they look the same at every frame rate.
- File names of scenes and transitions are their ids and are saved in people's playlists. Do not rename them.
- Colours in scenes come from `pal()`, so colour schemes work everywhere.
- Panel text from files goes in as text, never as HTML.
- Panel pages are flat lists: `boxes()` starts a box at each `h2`. Colours come from the variables in `style.css`, which `paint()` in `panel.js` sets for light, dark and matched windows, so never write a fixed colour for text or backgrounds.
- The website is made from README.md, `assets/scenes`, `src/theme.blood`, `style.css` and parts of `panel.js`. After changing those, run `node site/build.mjs`: it stops and says so when something it needs has moved. A new scene also needs a 1280 by 720 picture in `site/pictures`.
- The website runs the scene and transition files themselves, through `site/live.js` with WebGL 2. Its GLSL never turns whole numbers into floats by itself, so write `2.0 * x`, not `2 * x`. A scene the browser cannot compile shows its picture instead.
- `site/live.js` follows the passes and uniform offsets in `src/gfx.blood`. Change both.
- Never use an update download whose SHA-256 has not been checked.
