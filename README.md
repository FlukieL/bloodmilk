# Bloodmilk

A music visualizer for Windows in the spirit of Milkdrop. It listens to whatever your PC is playing and draws it with Vulkan. Written in [Blood](https://blood-lang.org/).

![Every scene, layer, event and transition in Bloodmilk](docs/preview.jpg)

**This is 0.1 alpha.** Expect rough edges.

- 28 scenes, 3 overlay layers, 4 event effects and 10 transitions. Each is [one text file](docs/SCENES.md) you can edit live and share.
- Reacts to any output or input device, with beat detection. A second layer can react to its own input, such as a microphone.
- Colour schemes that apply to every scene, plus your own.
- Text and logos, and web pages as overlays, with transparent pages or a colour, dark or light key.
- Playlists with shuffle, timing and changes on the beat.
- Events by date, by time or by key: New Year fireworks with a countdown, birthdays, snow, hearts.
- Frame rate, render size, automatic quality, sharpening, and NVIDIA Reflex where the card has it.

## Install

You need 64-bit Windows 10 (2004) or later and a graphics card with Vulkan 1.3.

**There are no downloads yet.** For now, [build it yourself](#build). Releases will have these files:

| Download | |
| --- | --- |
| `Bloodmilk-…-setup.exe` | Installs for your user. No administrator needed. |
| `Bloodmilk-…-portable.zip` | Unzip anywhere you can write. Settings stay in its `data` folder. |

The files are not code-signed yet, so Windows SmartScreen may warn about them. Both versions can update themselves from this repository's releases, and check each download against the SHA-256 GitHub publishes for it. Bloodmilk looks for a new version when it starts. Turn on **Update automatically** under **About** to have it downloaded too, and installed when you close Bloodmilk.

## Use

Play some music. The controls open on the first start, and with **F2** or a right-click after that. **F1** shows the hotkeys over the picture.

| Key | |
| --- | --- |
| F1 | Show the hotkeys |
| F2, Tab, right-click | Controls |
| F11, double-click | Full screen |
| Space, Backspace | Next scene, previous scene |
| P | Pause or resume automatic changes |
| S | Shuffle on or off |
| Page Up, Page Down | More or less time per scene |
| Up, Down | Choose one of the scene's sliders |
| Left, Right | Turn it down or up |
| R | Reset the scene's sliders |
| C, Shift+C | Next, previous colour scheme |
| V | New random colours |
| T, B, M | Text, browser overlays, second layer on or off |
| 1 to 9, 0 | Start an event, stop it |
| F12 | Screenshot |

Change any of them under **Keys** in the controls.

**Playlists:** under **Scenes**, drag scenes from the list into the playlist, drag them into order, give it a name and save.

**Tags:** every scene has tags such as calm, retro or trippy. Pick some above the scene list and press **Play these** for a playlist that follows them. Scenes you add later join it by themselves when they have one of its tags.

**UI:** the settings window can be dark, light or follow Windows, take its colours from the visuals, open at startup, stay on top, and be made larger or smaller.

**Colours:** each playlist can keep one colour scheme, go through several, pick at random, or make up new colours, with every scene or on a timer. Beside a scene in the playlist you can also choose the scheme it always uses.

**Text:** under **Text**, set **Shape** to follow the scene, and the words bend around what is on screen, such as the edge of the record or the sun. A circle and a moving wave work in every scene. Straight text can run as a marquee: pick a direction under **Marquee**, then its speed, and whether it repeats without a break. A marquee also loops along a shape, at full size however long the text is. Click the font to search every font installed on the PC, each shown in its own letters.

**Second layer:** under **Audio**, **Only when it is loud** hides it until its input passes the level you set.

**Frame rate:** Bloodmilk follows your display. If it stays lower, look under **Performance**: it says so when NVIDIA's driver is set to limit it.

For streaming, capture the Bloodmilk window in OBS with Window Capture or Game Capture.

Settings, your scenes and screenshots are in `%APPDATA%\Bloodmilk`. Uninstalling leaves that folder.

**Privacy:** sound is analysed in memory and never recorded or sent. The only connection Bloodmilk makes itself is the update check to GitHub, which you can turn off under About. Browser overlays load the pages you add.

## Build

You need Windows, PowerShell 7 and Visual Studio 2019 or 2022 Build Tools with the C++ workload and a Windows SDK.

```powershell
.\tools\setup.ps1      # downloads the pinned tools into .tools, about 1 GB
.\tools\build.ps1      # builds build\app\Bloodmilk.exe
.\tools\test.ps1       # runs every test
.\tools\package.ps1    # makes the installer and the zip in dist
.\tests\update-test.ps1 # tests self-update with the files in dist
```

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) explains the code. [CLAUDE.md](CLAUDE.md) has the short rules for AI coding tools.

macOS, Linux and Android are not supported. Audio capture, windows, text and browser overlays use Windows interfaces, so each would need its own native layer.

## Licence

[MIT](LICENSE). Shipped third-party parts are listed in `packaging/licenses`.
