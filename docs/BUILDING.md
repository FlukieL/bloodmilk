# Building for macOS, Linux and Android

Windows is in the [README](../README.md). These three are newer and less tried.

| | Where to build | Result | Command |
| --- | --- | --- | --- |
| macOS 15 or newer, Apple silicon | GitHub, or a Mac | `dist/…-macos-arm64.zip` | `tools/build.sh` |
| Linux, x64 | Linux | `dist/…-linux-x64.tar.gz` | `tools/build.sh` |
| Android 13 or newer, 64-bit Arm, Vulkan 1.3 | Linux, or GitHub | `dist/…-android.apk` | `tools/build-android.sh` |

The first build downloads the pinned tools into `.tools` and checks each against its SHA-256. Later builds take under a minute.

## macOS, on GitHub

1. On GitHub, open **Actions**, then **macOS**, then **Run workflow**.
2. When it has finished, open the run and download **Bloodmilk-macos-arm64** at the bottom.

This is free for a public repository, and releases nothing. On a Mac of your own, install Xcode's command line tools and CMake, and run `tools/build.sh`.

The app has no paid Apple signature, so macOS blocks it the first time. Try to open it, then go to **System Settings**, **Privacy & Security**, and choose **Open Anyway**. Bloodmilk then asks to hear what the Mac plays.

## Linux

On Ubuntu 24.04 or newer:

```sh
sudo apt install git curl unzip build-essential cmake ninja-build pkg-config \
  libwebkit2gtk-4.1-dev libpulse-dev libcurl4-openssl-dev \
  libwayland-dev libxkbcommon-dev libdecor-0-dev libx11-dev libxext-dev libxcursor-dev \
  libxi-dev libxrandr-dev libxss-dev libxtst-dev libxfixes-dev
git clone https://github.com/FlukieL/bloodmilk && cd bloodmilk
tools/build.sh
build/app/Bloodmilk
```

A Windows PC can build it too, inside WSL: run `wsl --install -d Ubuntu-24.04` in PowerShell, open Ubuntu, and do the same there. Clone into Ubuntu's own folders, not `/mnt/x`, which is slow and changes line endings. WSL is fine for building, but try the result on a real Linux PC, because WSL has no proper Vulkan driver.

To run it elsewhere, a PC needs a graphics driver with Vulkan 1.3, PulseAudio or PipeWire, and `libwebkit2gtk-4.1-0`.

## Android

This continues from Linux or WSL, after the steps above.

1. Install Java: `sudo apt install openjdk-17-jdk-headless`
2. Download **Command line tools only** for Linux from <https://developer.android.com/studio#command-line-tools-only>, then:

   ```sh
   mkdir -p ~/Android/Sdk/cmdline-tools
   unzip commandlinetools-linux-*.zip -d ~/Android/Sdk/cmdline-tools
   mv ~/Android/Sdk/cmdline-tools/cmdline-tools ~/Android/Sdk/cmdline-tools/latest
   ~/Android/Sdk/cmdline-tools/latest/bin/sdkmanager 'platforms;android-35' 'build-tools;35.0.0' 'platform-tools' 'ndk;28.2.13676358'
   ```
3. `tools/build-android.sh`
4. Copy the `.apk` from `dist` to the phone and open it there. Android asks whether to allow apps from that source.

The **Android** workflow on GitHub does the same, if you would rather not install all that.

The app is signed with a test key that your PC makes. Android only updates an app signed with the same key, so one built elsewhere needs the old one uninstalled first.

## What is different

| | macOS | Linux | Android |
| --- | --- | --- | --- |
| Sound of other programs | Yes, after you allow it | Yes | The microphone to begin with. Other apps can be chosen, but Android then asks to share the screen at each start, and many music apps refuse. |
| Browser overlays | Not yet | Not yet | Not yet |
| Updates itself | No, only says there is a new version | No, the same | No, the same |
| Opening the settings | Right-click | Right-click | Tap the picture, then the last button. Or press and hold. |

## How it fits together

`native/include` is the same everywhere. Windows uses `native/src/*.cpp`. The others share `gpu_vulkan.cpp` and `native/src/unix`: SDL for the window, then one file per system for sound, text and the control panel. Files chosen in the settings are copied into `added`, beside the settings, because WebKit does not say where they were. Android adds `native/src/android` and `android`, where `MainActivity.java` does what only Java can and `Controls.java` is the row of buttons that fades out. On a Mac, MoltenVK turns Vulkan into Metal.

A new native function needs a version in each of these, or the other systems stop linking.
