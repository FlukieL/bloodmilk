#!/usr/bin/env bash
# Builds Bloodmilk on Linux (into build/app) or macOS (into build/Bloodmilk.app).
# Fetches the pinned build tools into .tools the first time. Windows uses build.ps1.
set -euo pipefail
root=$(cd "$(dirname "$0")/.." && pwd); tools=$root/.tools; obj=$root/build/obj
system=$(uname -s)-$(uname -m)
case $system in
  Linux-x86_64)
    blood=linux-x86_64 blood_sha=6722f48ec0407017595c0539682077132385607710f1657e3766884a6483365b
    glslang=linux-x86_64-release.tar.gz glslang_sha=d0b5b4e5c49555481787cbe609dc1852e5b3c2c077d2ff2c1c1286f2d8697b9c ;;
  Darwin-arm64)
    blood=macos-arm64 blood_sha=67037f4b13d6e8eacfd9f320dac2a02f9f6fe393263bed06d02ba281db2d9ee1
    glslang=macos-universal-release.zip glslang_sha=3836a71b3061ae97774564322bf02076d09aa1442cfad8ca304e50c31380ecfd ;;
  *) echo "Bloodmilk cannot be built on $system yet." >&2; exit 1 ;;
esac
export MACOSX_DEPLOYMENT_TARGET=15.0

# ---- Tools: each download is checked against its SHA-256 ----
sha() { if command -v sha256sum >/dev/null; then sha256sum "$1"; else shasum -a 256 "$1"; fi | cut -d' ' -f1; }
get() { # name, url, sha-256: unpacks into .tools/name
  local to=$tools/$1 file=$tools/dl/${2##*/}
  [ "$(cat "$to/.sha256" 2>/dev/null)" = "$3" ] && return
  mkdir -p "$tools/dl"
  if [ ! -f "$file" ] || [ "$(sha "$file")" != "$3" ]; then
    echo "downloading ${2##*/}"
    curl -fsSL --retry 3 -o "$file" "$2"
    [ "$(sha "$file")" = "$3" ] || { rm "$file"; echo "$2 does not match its expected SHA-256" >&2; exit 1; }
  fi
  rm -rf "$to"; mkdir -p "$to"
  case $file in *.zip) unzip -q "$file" -d "$to" ;; *) tar -xf "$file" -C "$to" ;; esac
  echo "$3" > "$to/.sha256"
}
hub=https://github.com
get "blood-$blood" $hub/anomalyco/blood/releases/download/v0.0.28/blood-0.0.28-$blood.tar.gz $blood_sha
get glslang-unix $hub/KhronosGroup/glslang/releases/download/16.7.0/glslang-16.7.0-$glslang $glslang_sha
get sdl $hub/libsdl-org/SDL/releases/download/release-3.4.22/SDL3-3.4.22.tar.gz 60311d7eb782ba4db8dcf29c01c25e04071973a464a31dd96016dcdbe3ec9427
get vulkan-unix $hub/KhronosGroup/Vulkan-Headers/archive/refs/tags/v1.4.372.tar.gz 836b7b577972bbc7b263a0f42471dae3763f73b1c9936c07995abf53daaaa182
[ $system = Darwin-arm64 ] && get moltenvk $hub/KhronosGroup/MoltenVK/releases/download/v1.4.2/MoltenVK-macos.tar f95765a6229cb7b915990a2890ce12ebe36a730b021545d3d52ae69ce4c4024e
export PATH=$tools/blood-$blood:$PATH
glslang=$(find "$tools/glslang-unix" -path '*bin/glslang' | head -1)

sdl=$tools/sdl/built
if [ ! -f "$sdl/lib/libSDL3.a" ]; then
  echo 'building SDL (once)'
  src=$(echo "$tools"/sdl/SDL3-*)
  off=(); for part in SHARED TESTS EXAMPLES TEST_LIBRARY RENDER GPU CAMERA JOYSTICK HAPTIC SENSOR AUDIO; do off+=("-DSDL_$part=OFF"); done
  cmake -S "$src" -B "$tools/sdl/work" -DCMAKE_BUILD_TYPE=Release -DSDL_STATIC=ON "${off[@]}" -DCMAKE_INSTALL_PREFIX="$sdl" -DCMAKE_INSTALL_LIBDIR=lib > "$tools/sdl/log.txt" 2>&1 || { tail -30 "$tools/sdl/log.txt"; exit 1; }
  cmake --build "$tools/sdl/work" --target install -j "$(getconf _NPROCESSORS_ONLN)" >> "$tools/sdl/log.txt" 2>&1 || { tail -30 "$tools/sdl/log.txt"; exit 1; }
fi

# ---- The native layer ----
flags=(-c -O2 -Wall -I "$root/native/include" -I "$sdl/include" -I "$(echo "$tools"/vulkan-unix/*/include)")
sources=("$root"/native/src/gpu_vulkan.cpp "$root"/native/src/unix/{host_sdl,system_unix,audio_unix,panel_shared}.cpp)
if [ $system = Darwin-arm64 ]; then
  flags+=(-fobjc-arc -Wno-deprecated-declarations); cxx=clang++
  sources+=("$root"/native/src/unix/{audio_mac,panel_mac,text_mac}.mm)
else
  parts='webkit2gtk-4.1 gtk+-3.0 pangocairo gdk-pixbuf-2.0 libpulse-simple libcurl'
  pkg-config --exists --print-errors $parts || { echo 'See docs/BUILDING.md for the packages to install.' >&2; exit 1; }
  read -ra more <<< "$(pkg-config --cflags $parts)"
  flags+=(-fPIC "${more[@]}"); cxx=${CXX:-c++}
  sources+=("$root"/native/src/unix/{audio_pulse,panel_gtk,text_pango}.cpp)
fi
mkdir -p "$obj" "$root/native/lib"
pids=(); objects=()
for f in "${sources[@]}"; do
  o=$obj/$(basename "$f").o; objects+=("$o")
  [ -f "$o" ] && [ -z "$(find "$f" "$0" "$root/native" -newer "$o" \( -name '*.h' -o -path "$f" -o -path "$0" \) -print -quit)" ] && continue
  $cxx -std=c++17 "${flags[@]}" "$f" -o "$o" & pids+=($!)
done
for p in ${pids[@]+"${pids[@]}"}; do wait "$p"; done
lib=$root/native/lib/libbloodmilk_native.a; rm -f "$lib"
if [ $system = Darwin-arm64 ]; then libtool -static -o "$lib" "${objects[@]}" "$sdl/lib/libSDL3.a"
else printf 'create %s\naddlib %s\naddmod %s\nsave\nend\n' "$lib" "$sdl/lib/libSDL3.a" "$(IFS=,; echo "${objects[*]}")" | ar -M; fi

# ---- The app ----
if [ $system = Darwin-arm64 ]; then
  out=$root/build/Bloodmilk.app; files=$out/Contents/Resources; exe=$out/Contents/MacOS/Bloodmilk
else
  out=$root/build/app; files=$out; exe=$out/Bloodmilk
fi
rm -rf "$out"; mkdir -p "$files/tools" "$files/cache" "$(dirname "$exe")"
(cd "$root" && blood build -o "$exe")
cp -R "$root/assets" "$files/assets"
cp "$glslang" "$files/tools/glslang"; chmod +x "$files/tools/glslang"
mkdir -p "$files/licenses"
cp "$root/LICENSE" "$files/LICENSE.txt"
cp "$root/packaging/licenses/glslang.txt" "$files/licenses/"
cp "$tools"/sdl/SDL3-*/LICENSE.txt "$files/licenses/SDL.txt"
cp "$tools/blood-$blood/LICENSE" "$files/licenses/Blood.txt"
cp "$tools/blood-$blood/THIRD-PARTY-NOTICES.md" "$files/licenses/Blood third-party notices.md"
version=$(sed -n 's/^ *version: "\(.*\)"/\1/p' "$root/package.blood")
if [ $system = Darwin-arm64 ]; then
  cp "$(find "$tools/moltenvk" -name LICENSE | head -1)" "$files/licenses/MoltenVK.txt"
  sed "s/@VERSION@/$version/g" "$root/packaging/macos/Info.plist" > "$out/Contents/Info.plist"
  mkdir -p "$out/Contents/Frameworks"
  cp "$(find "$tools/moltenvk" -name libMoltenVK.dylib -path '*macOS*' | head -1)" "$out/Contents/Frameworks/"
  sips -s format icns "$root/packaging/bloodmilk.ico" --out "$files/bloodmilk.icns" >/dev/null || echo 'warning: the icon could not be made'
fi
# Compile the shaders now, so that the first start does not have to.
# This opens Bloodmilk for a moment, so it needs a screen and a graphics card.
made=$root/build/shader-data
if "$exe" --check --data "$made"; then cp "$made"/cache/*.spv "$files/cache/"
else echo 'warning: the shaders were not all prepared, so the first start will take longer'; fi
if [ $system = Darwin-arm64 ]; then # an ad hoc signature, which Apple silicon insists on
  for part in "$files/tools/glslang" "$out/Contents/Frameworks/libMoltenVK.dylib" "$out"; do codesign --force --sign - "$part"; done
fi
mkdir -p "$root/dist"
if [ $system = Darwin-arm64 ]; then pack=$root/dist/Bloodmilk-$version-alpha-macos-arm64.zip; rm -f "$pack"; ditto -c -k --keepParent "$out" "$pack"
else pack=$root/dist/Bloodmilk-$version-alpha-linux-x64.tar.gz; tar -czf "$pack" -C "$root/build" --transform 's/^app/Bloodmilk/' app; fi
echo "built $out and $pack"
