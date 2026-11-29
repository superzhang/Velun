#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

# This revision exposes gpu-next through the embedded OpenGL render API.
revision=33b4c0511245924df90071f9302c4eb74b0282f8
prefix="$PWD/.build/velun-mpv"
work="$PWD/.build/velun-mpv-source"
patch="$PWD/scripts/mpv-macos-subtitle-upload.patch"
patch_hash=$(shasum -a 256 < "$patch" | cut -d ' ' -f 1)
build_revision="$revision $patch_hash"
if [[ -f "$prefix/lib/libmpv.dylib" && -f "$prefix/revision" && $(cat "$prefix/revision") == "$build_revision" ]]; then
    exit 0
fi

command -v meson >/dev/null && command -v ninja >/dev/null || {
    echo 'Building the embedded Dolby Vision renderer requires Meson and Ninja (brew install meson ninja).' >&2
    exit 1
}

mkdir -p "$work"
if [[ ! -d "$work/mpv/.git" ]]; then
    git init -q "$work/mpv"
fi
if ! git -C "$work/mpv" cat-file -e "$revision^{commit}" 2>/dev/null; then
    git -C "$work/mpv" fetch --depth 1 https://github.com/mpv-player/mpv.git "$revision"
fi
git -C "$work/mpv" checkout -q --detach "$revision"
git -C "$work/mpv" restore --source="$revision" -- video/out/gpu_next/video.c
git -C "$work/mpv" apply "$patch"
meson setup --wipe "$work/build" "$work/mpv" --prefix="$prefix" --libdir=lib --buildtype=release \
    -Dlibmpv=true -Dcplayer=false -Dgl=enabled -Dvulkan=disabled -Dlua=disabled
meson compile -C "$work/build"
meson install -C "$work/build" --no-rebuild
mkdir -p "$prefix/share/licenses/mpv"
cp "$work/mpv"/LICENSE.* "$work/mpv/Copyright" "$prefix/share/licenses/mpv/"
printf '%s\n' "$build_revision" > "$prefix/revision"
