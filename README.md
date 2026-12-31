# Bloodmilk

A music visualiser for Windows in the spirit of Milkdrop. It listens to whatever your PC is playing and draws it with Vulkan. Written in [Blood](https://blood-lang.org/). There are early test versions for Android, Mac and Linux.

**[Download](https://github.com/FlukieL/bloodmilk/releases)** · **[Website](https://bloodmilk.lukeharper.co.uk)** · **[Make a scene](docs/SCENES.md)**

![Every scene in Bloodmilk](docs/preview.jpg)

## What it does

This is an alpha version. Expect rough edges.

- 41 scenes, 13 second layer visuals, 4 event effects and 10 transitions. Each is [one text file](docs/SCENES.md) you can edit live and share.
- Reacts to any output or input device, with beat detection. A second layer can react to its own input, such as a microphone.
- 10 colour schemes that apply to every scene, plus your own and random ones.
- Text, images and web pages on top, arranged with the mouse on a live preview: drag, resize and turn. Images and pages can be see-through, or lose a coloured, dark or light background.
- Text and images can follow a circle, a wave or the shapes in a scene, scroll as a marquee, and come and go. Web pages can come and go too.
- Playlists with shuffle, timing, changes on the beat, and tags that fill them for you.
- Events by date, by time or by key: New Year fireworks with a countdown, birthdays, snow, hearts.
- Runs at your display's own frame rate, with render size, automatic quality, sharpening, and NVIDIA Reflex where the card has it.

![The settings window](docs/settings.jpg)

## Download

Every file is on the [releases page](https://github.com/FlukieL/bloodmilk/releases). On Windows you need 64-bit Windows 10 (2004) or later and a graphics card with Vulkan 1.3.

| Download | For | |
| --- | --- | --- |
| `Bloodmilk-…-setup.exe` | Windows | Installs for your user. No administrator needed. |
| `Bloodmilk-…-portable.zip` | Windows | Unzip anywhere you can write. Settings stay in its `data` folder. |
| `Bloodmilk-…-android.apk` | Android, early test | Android 13 or later, 64-bit, with Vulkan 1.3. |
| `Bloodmilk-…-macos-arm64.zip` | Mac, early test | Apple silicon, macOS 15 or later. |
| `Bloodmilk-…-linux-x64.tar.gz` | Linux, early test | 64-bit Intel or AMD, Ubuntu 24.04 or as new, with Vulkan 1.3. |

### Windows warning

The files are not code-signed yet, so Windows SmartScreen may warn about them. GitHub shows the SHA-256 of each file on the releases page if you want to check your download.

### Android

Open the `.apk` on the phone, and allow apps from that source when Android asks. Tap the picture for the touch controls, which fade out by themselves. Press and hold it to open the settings.

To keep up, it starts at a smaller size and at most 60 frames a second. You can change both under **Performance**.

It listens to the microphone. To show what other apps play instead, choose that under **Audio**. Android then asks to share the screen each time Bloodmilk starts, and many music apps do not allow it.

### Mac

This version has no paid Apple signature, so macOS blocks it the first time. Try to open it, then go to **System Settings**, **Privacy & Security**, and choose **Open Anyway**. Right-click the picture to open the settings.

### Linux

This version has not been tried with a real graphics card yet. It needs PulseAudio or PipeWire, and WebKit for the settings window. On Ubuntu, install that with `sudo apt install libwebkit2gtk-4.1-0`. Unpack the file anywhere you can write and run `Bloodmilk` in its folder. Right-click the picture to open the settings.

### Not in the test versions

On Android, Mac and Linux, web pages on top of the visuals do not work yet. These versions tell you about a new release but do not install it: download it here again.

### Updates

Both Windows versions can update themselves from this repository's releases, and check each download against the SHA-256 GitHub publishes for it. Bloodmilk looks for a new version when it starts. Turn on **Update automatically** under **About** to have it downloaded too, and installed when you close Bloodmilk.

## Use

### Start

Play some music. The settings open on the first start, and with **F2** or a right-click after that. **F1** shows the hotkeys over the picture.

For streaming, capture the Bloodmilk window in OBS with Window Capture or Game Capture.

### Hotkeys

| Key | |
| --- | --- |
| F1 | Show the hotkeys |
| F2, Tab, right-click | Open or close the settings |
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
| T, B, M | Text and images, web pages, second layer on or off |
| 1 to 9, 0 | Start an event, stop it |
| F12 | Screenshot |

Change any of them under **Keys** in the settings.

### Playlists and tags

Under **Scenes**, drag scenes from the list into the playlist, drag them into order, give it a name and save. Two playlists are there from the start: **All scenes**, and **Default**, which leaves out Fuzzy Friends and Jump Quest.

Every scene has tags such as calm, retro or trippy. Pick some above the scene list and press **Play these** for a playlist that follows them. Scenes you add later join it by themselves when they have one of its tags.

Right-click a scene and pick **Leave out of All scenes** to stop it coming up by itself, also in playlists made from tags. It still plays when you pick it or put it in a playlist by hand.

### Colours

Each playlist can keep one colour scheme, go through several, pick at random, or make up new colours, with every scene or on a timer. Beside a scene in the playlist you can also choose the scheme it always uses.

### Text

Under **Text**, set **Shape** to follow the scene, and the words bend around what is on screen, such as the edge of the record or the sun. A circle and a moving wave work in every scene. Straight text can run as a marquee: pick a direction under **Marquee**, then its speed, and whether it repeats without a break. A marquee also loops along a shape, at full size however long the text is. Click the font to search every font installed on the PC, each shown in its own letters. Turn on **Come and go** to have a text fade in for a while and leave again, such as one minute every five minutes.

### Images and web pages

Under **Overlays**, an image can follow a shape or run as a marquee in the same ways as text. To crop an image or a web page, hold the right mouse button on it. Drag an edge to pull it in or back out, or drag across the middle to draw round the part you want to keep. **Come and go** works for both, as it does for text. A web page keeps running while it is away, and so does its sound unless you mute it.

### Second layer

An extra visual on top of the scene, such as singing lips, needle meters or a neon frame, with its own sound. Under **Overlays**, press **Second layer**, pick a visual, then drag it where you want it. Its corners resize it and the round handle turns it.

Under **Audio**, choose what it listens to. **Only when it is loud** hides the second layer until its input passes the level you set.

### The settings window

It can be dark, light or follow Windows, take its colours from the visuals, open at startup, stay on top, and be made larger or smaller. It loads in the background so that it opens at once. That uses about 280 MB of memory, and you can turn it off under **UI**.

### Frame rate

Bloodmilk follows your display. If it stays lower, look under **Performance**: it says so when NVIDIA's driver is set to limit it.

### Your files

Settings, your scenes, screenshots and exports are in `%APPDATA%\Bloodmilk`. Uninstalling leaves that folder.

**Export settings** under **About** puts every setting in one file, including playlists, text, overlays and events. To use it here or on another PC, press **Import settings** or drop the file onto the picture. Your settings from before are kept in the exports folder. Pictures and your own scenes are not in the file. Web page addresses are, so check for private links before you share it.

## Privacy

Sound is analysed in memory and never recorded or sent. The only connection Bloodmilk makes itself is the update check to GitHub, which you can turn off under About. Browser overlays load the pages you add.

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

The Android, Mac and Linux versions are built from the [`macos-linux`](https://github.com/FlukieL/bloodmilk/tree/macos-linux) branch, which has a native layer for each. [Its building guide](https://github.com/FlukieL/bloodmilk/blob/macos-linux/docs/BUILDING.md) covers all three.

## Licence

[MIT](LICENSE). Shipped third-party parts are listed in `packaging/licenses`.
