#!/usr/bin/env bash
# Builds the Android app into dist/, on Linux. Needs the Android SDK and NDK
# (ANDROID_HOME) and Java 17 or newer. See docs/BUILDING.md.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd); tools=$root/.tools; work=$root/build/android; jobs=$(getconf _NPROCESSORS_ONLN)
sdk=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Android/Sdk}}
ndk=${ANDROID_NDK_HOME:-$(ls -d "$sdk"/ndk/* 2>/dev/null | sort -V | tail -1)}
[ -d "$ndk" ] || { echo "No Android NDK was found in $sdk. See docs/BUILDING.md." >&2; exit 1; }
export ANDROID_HOME=$sdk ANDROID_NDK_HOME=$ndk
bin=$(echo "$ndk"/toolchains/llvm/prebuilt/*/bin); api=33

# The desktop version comes first. It fetches the tools and prepares the shaders.
[ -n "${SKIP_DESKTOP:-}" ] || "$root/tools/build.sh"
mkdir -p "$work"
android=(-DCMAKE_TOOLCHAIN_FILE="$ndk/build/cmake/android.toolchain.cmake" -DANDROID_ABI=arm64-v8a -DANDROID_PLATFORM=android-$api -DANDROID_STL=c++_static -DCMAKE_BUILD_TYPE=Release)
quiet() { "$@" > "$work/log.txt" 2>&1 || { tail -40 "$work/log.txt"; exit 1; }; }

sdl=$tools/sdl/android
if [ ! -f "$sdl/lib/libSDL3.a" ]; then
  echo 'building SDL for Android (once)'
  off=(); for part in SHARED TESTS EXAMPLES TEST_LIBRARY RENDER GPU CAMERA HAPTIC AUDIO; do off+=("-DSDL_$part=OFF"); done
  quiet cmake -S "$(echo "$tools"/sdl/SDL3-*)" -B "$work/sdl" "${android[@]}" -DSDL_STATIC=ON "${off[@]}" -DCMAKE_INSTALL_PREFIX="$sdl" -DCMAKE_INSTALL_LIBDIR=lib
  quiet cmake --build "$work/sdl" --target install -j "$jobs"
fi
if [ ! -f "$tools/glslang-android/glslang" ]; then
  echo 'building glslang for Android (once)'
  file=$tools/dl/glslang-16.7.0.tar.gz
  curl -fsSL --retry 3 -o "$file" https://github.com/KhronosGroup/glslang/archive/refs/tags/16.7.0.tar.gz
  echo "68b6beb0d4575fdac61b0530a46a427993543124f751fd08954048b4bf6ec04e  $file" | sha256sum -c --quiet
  mkdir -p "$work/glslang-src" "$tools/glslang-android"; tar -xf "$file" -C "$work/glslang-src" --strip-components=1
  sed -i '/set(ENABLE_GLSLANG_BINARIES OFF)/d' "$work/glslang-src/CMakeLists.txt" # it expects nobody to run it on a phone
  quiet cmake -S "$work/glslang-src" -B "$work/glslang" "${android[@]}" -DENABLE_OPT=OFF -DGLSLANG_TESTS=OFF -DBUILD_SHARED_LIBS=OFF
  quiet cmake --build "$work/glslang" --target glslang-standalone -j "$jobs"
  cp "$(find "$work/glslang/StandAlone" -name glslang -type f | head -1)" "$tools/glslang-android/glslang"
fi

project=$work/project; libs=$project/app/src/main/jniLibs/arm64-v8a; assets=$project/app/src/main/assets/app
rm -rf "$project"; mkdir -p "$project"
cp -R "$root/android/." "$project"
mkdir -p "$libs" "$assets" "$project/app/src/main/java/org"
echo 'building the native layer'
"$bin/aarch64-linux-android$api-clang++" -std=c++17 -O2 -Wall -fPIC -shared -static-libstdc++ -Wl,-soname,libbloodmilk_native.so -Wl,-z,max-page-size=16384 -Wl,-u,JNI_OnLoad \
  -I "$root/native/include" -I "$sdl/include" -I "$(echo "$tools"/vulkan-unix/*/include)" \
  "$root"/native/src/gpu_vulkan.cpp "$root"/native/src/unix/{host_sdl,system_unix,audio_unix,panel_shared}.cpp "$root"/native/src/android/bridge.cpp \
  "$sdl/lib/libSDL3.a" -landroid -llog -lGLESv1_CM -lGLESv2 -lEGL -lOpenSLES -ldl -lm -o "$libs/libbloodmilk_native.so"

# Blood gives an Android program only the libraries under `common`, so a copy of the source gets its own.
echo 'building the Blood part'
rm -rf "$work/blood"; mkdir -p "$work/blood/native/lib"; cp -R "$root/src" "$work/blood/src"; cp -R "$root/packaging" "$work/blood/packaging"
cp "$libs/libbloodmilk_native.so" "$work/blood/native/lib/"
sed -e '/^        macos: Link/,/^    }$/{/^    }$/!d}' -e 's|// Built from native/src by.*|common: Link { lib_dirs: ["native/lib"], libs: ["bloodmilk_native"] }|' "$root/package.blood" > "$work/blood/package.blood"
(cd "$work/blood" && PATH=$tools/blood-linux-x86_64:$PATH BLOOD_CC=$bin/clang blood build bloodmilk.android_main --emit cdylib --target aarch64-unknown-linux-android$api -o "$libs/libbloodmilk.so")

cp "$tools/glslang-android/glslang" "$libs/libglslang.so"
cp -R "$root/assets" "$assets/assets"; cp -R "$root"/build/app/{cache,licenses,LICENSE.txt} "$assets/"
src=$(echo "$tools"/sdl/SDL3-*/android-project)
cp -R "$src/app/src/main/java/org/libsdl" "$project/app/src/main/java/org/"
cp -R "$src/gradle" "$src/gradlew" "$project/"; chmod +x "$project/gradlew"
icon=$project/app/src/main/res/mipmap-xxxhdpi; mkdir -p "$icon"; cp "$root/packaging/android-icon.png" "$icon/ic_launcher.png"

version=$(sed -n 's/^ *version: "\(.*\)"/\1/p' "$root/package.blood")
IFS=. read -r a b c <<< "$version"
(cd "$project" && ./gradlew --no-daemon -q assembleDebug -PbloodmilkVersion="$version" -PbloodmilkCode=$((a * 10000 + b * 100 + c)))
mkdir -p "$root/dist"; out=$root/dist/Bloodmilk-$version-alpha-android.apk
cp "$project/app/build/outputs/apk/debug/app-debug.apk" "$out"
echo "built $out"
