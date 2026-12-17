#!/usr/bin/env bash
# Builds librempeg's shared DLLs for win64 with MSVC, trimmed to what GrayWolf uses, and packages
# them (DLLs, MSVC import libs, headers, licence, source reference) into dist/<name>.zip.
#
# Needs: an MSVC x64 environment (cl, link, lib on PATH: vcvars64.bat / msvc-dev-cmd), an MSYS2
# shell with make + diffutils + pkg-config, nasm, git, zip or 7z.
# Usage: ./build.sh [<librempeg source dir>]   (default: clones the commit in LIBREMPEG_COMMIT)
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
commit="$(tr -d ' \r\n' < "$here/LIBREMPEG_COMMIT")"
# LIBREMPEG_REF (a branch, tag or commit) overrides the pin: the weekly canary builds master with it
ref="${LIBREMPEG_REF:-$commit}"
src="${1:-$here/src}"
build="$here/build"
stage="$here/stage"
name="librempeg-${commit:0:10}-win64-shared"

if [ ! -d "$src/.git" ] && [ ! -f "$src/configure" ]; then
    git clone --filter=blob:none https://github.com/librempeg/librempeg.git "$src"
fi
if [ -d "$src/.git" ]; then
    git -C "$src" fetch -q origin "$ref" 2>/dev/null || true
    git -C "$src" -c advice.detachedHead=false checkout "$ref" 2>/dev/null || git -C "$src" -c advice.detachedHead=false checkout FETCH_HEAD
    got="$(git -C "$src" rev-parse HEAD)"
    if [ -z "${LIBREMPEG_REF:-}" ] && [ "$got" != "$commit" ]; then echo "source is at $got, pinned $commit" >&2; exit 1; fi
    commit="$got"
fi
# the source edits below are applied for the build and undone after
if [ -d "$src/.git" ]; then trap 'git -C "$src" checkout -- .' EXIT; fi

# patches/*.patch: fixes not yet in librempeg (each skipped once the source already has it)
applied=""
for p in "$here"/patches/*.patch; do
    [ -f "$p" ] || continue
    if git -C "$src" apply --reverse --check "$p" 2>/dev/null; then echo "already in the source: $(basename "$p")"; continue; fi
    git -C "$src" apply "$p"
    applied="$applied $(basename "$p")"
done
name="librempeg-${commit:0:10}${applied:+-patched}-win64-shared"

# configure finds MSVC by its banner starting with "Microsoft", which a non-English cl does not print
# (VSLANG=1033 does nothing without the English language pack): the same fix as vcpkg's ffmpeg
# port (0046-fix-msvc-detection.patch)
sed -i 's/grep -q ^Microsoft/grep -qi Microsoft/g; s/grep ^Microsoft/grep -i Microsoft/g' "$src/configure"
# libavfilter declares no dependency on libavutil (and libavcodec only on libavfilter), so their
# DLLs would not link avutil: a .so tolerates the undefined symbols, a Windows DLL does not
grep -q '^avfilter_deps=' "$src/configure" || sed -i '/^avfilter_suggest=/i avfilter_deps="avutil"' "$src/configure"

rm -rf "$build" "$stage"
mkdir -p "$build" "$stage"
cd "$build"

# What GrayWolf's video preview reads and writes (VideoMedia.cpp): Bink 1/2, RoQ, WebM/Matroska and
# MP4 in; MP4 (H.264 through Media Foundation, else MPEG-4 part 2; AAC) out. No programs, no
# network, no libavdevice, nothing autodetected. librempeg's libavcodec needs libavfilter (the library;
# its filters stay off).
/usr/bin/sh "$src/configure" \
    --toolchain=msvc --arch=x86_64 --target-os=win64 \
    --prefix="$(cygpath -m "$stage" 2>/dev/null || echo "$stage")" \
    --enable-shared --disable-static \
    --disable-programs --disable-doc --disable-network --disable-autodetect \
    --disable-avdevice \
    --enable-mediafoundation \
    --disable-everything \
    --enable-avfilter --enable-avcodec --enable-avformat \
    --enable-protocol=file \
    --enable-demuxer=bink,roq,matroska,mov \
    --enable-decoder=bink,bink2,binkaudio_dct,binkaudio_rdft,roq,roq_dpcm,vp8,h264,aac,mp3float,mp3,vorbis,opus,pcm_s16le \
    --enable-parser=h264,aac,vp8,mpegaudio,vorbis,opus \
    --enable-encoder=aac,h264_mf,mpeg4 \
    --enable-muxer=mp4 \
    --enable-bsf=aac_adtstoasc \
    --enable-swscale

# MSYS's own shell, explicitly: a minimal MSYS2 (vcpkg's) has no /bin/sh for the shebangs, and an
# inherited Windows PATH may put a native sh first
make SHELL=/usr/bin/sh -j"$(nproc)"
make SHELL=/usr/bin/sh install

# the package: bin (DLLs), lib (MSVC import libs), include, licence, where it comes from
pkg="$here/dist/$name"
rm -rf "$pkg" "$here/dist/$name.zip"
mkdir -p "$pkg/bin" "$pkg/lib" "$pkg/include"
cp "$stage"/bin/*.dll "$pkg/bin/"
cp "$stage"/bin/*.lib "$pkg/lib/" 2>/dev/null || true
cp "$stage"/lib/*.lib "$pkg/lib/" 2>/dev/null || true
cp -r "$stage"/include/* "$pkg/include/"
cp "$src/COPYING.GPLv3" "$pkg/LICENSE.txt"
cp "$src/LICENSE.md" "$pkg/LICENSE-librempeg.md"
[ -z "$applied" ] || cp -r "$here/patches" "$pkg/"
{
    echo "librempeg (https://github.com/librempeg/librempeg), commit $commit"
    echo "Unofficial build: https://github.com/Kenshin9977/librempeg-windows-builds"
    echo "Licence: GPL-3.0-or-later (LICENSE.txt). Source: the commit above${applied:+, plus the patches in patches/}."
    [ -n "$applied" ] && echo "Patches:$applied"
    echo
    echo "configure:"
    sed -n 's/^FFMPEG_CONFIGURATION=//p; s/^#define FFMPEG_CONFIGURATION "\(.*\)"$/\1/p' "$build/config.h" | head -1
} > "$pkg/SOURCE.txt"

cd "$here/dist"
if command -v zip >/dev/null; then zip -qr9 "$name.zip" "$name"
elif command -v 7z >/dev/null; then 7z a -tzip -mx=9 "$name.zip" "$name" >/dev/null
else powershell -NoProfile -Command "Compress-Archive -Path '$name' -DestinationPath '$name.zip' -CompressionLevel Optimal"
fi
ls -l "$here/dist/$name.zip"
echo "name=$name" >> "${GITHUB_OUTPUT:-/dev/null}"
