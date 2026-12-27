#!/bin/bash
# Compile WebcamD15.kext sur un Mac Intel (xcode-select --install suffit). N'installe rien.
set -euo pipefail
cd "$(dirname "$0")"; W="$PWD/compilation"; S="$W/sdk"; O="$W/sortie"
LILU=https://github.com/acidanthera/Lilu/releases/download/1.7.2/Lilu-1.7.2-DEBUG.zip
LILU_SHA=e95df95d82e8b151047abf359ecd9c853755c59293e19dfcc3907da8fbd8cf89
SDK=05094e5e88cec7caedbfb35e8449ed0db94bf95b
if [ ! -f "$S/pret" ]; then
  rm -rf "$S"; mkdir -p "$S/mk"
  curl -fsSL -o "$S/lilu.zip" "$LILU"
  echo "$LILU_SHA  $S/lilu.zip" | shasum -a 256 -c -
  unzip -q "$S/lilu.zip" -d "$S/lilu"
  cp -R "$S/lilu/Lilu.kext/Contents/Resources" "$S/lr"
  git -C "$S/mk" init -q
  git -C "$S/mk" fetch -q --depth 1 https://github.com/acidanthera/MacKernelSDK.git "$SDK"
  git -C "$S/mk" checkout -q --detach FETCH_HEAD
  touch "$S/pret"
fi
rm -rf "$O"; K="$O/WebcamD15.kext/Contents"; mkdir -p "$K/MacOS" "$O/o"
F=(-arch x86_64 -mmacosx-version-min=10.14 -mkernel -nostdinc -isystem "$S/mk/Headers" -I "$S/lr"
 -DKERNEL -DKERNEL_PRIVATE -DDRIVER_PRIVATE -DAPPLE -DNeXT -DPRODUCT_NAME=WebcamD15 -DMODULE_VERSION=1.0.0
 -Os -Wall -fno-builtin -fno-asynchronous-unwind-tables -fvisibility=hidden -fno-common)
X=(-std=gnu++14 -fno-rtti -fno-exceptions -fapple-kext)
clang++ "${F[@]}" "${X[@]}" -c WebcamD15.cpp -o "$O/o/a.o"
clang++ "${F[@]}" "${X[@]}" -c "$S/lr/Library/plugin_start.cpp" -o "$O/o/b.o"
clang   "${F[@]}" -std=gnu11 -c kmod_info.c -o "$O/o/c.o"
clang++ -arch x86_64 -mmacosx-version-min=10.14 -nostdlib -static -Xlinker -kext -Xlinker -dead_strip -Xlinker -export_dynamic \
 "$O"/o/*.o -L"$S/mk/Library/x86_64" -lkmod -o "$K/MacOS/WebcamD15"
cp Info.plist "$K/"; codesign --force --sign - --timestamp=none "$O/WebcamD15.kext"
echo "=== REUSSI : $O/WebcamD15.kext ==="; shasum -a 256 "$K/MacOS/WebcamD15"
