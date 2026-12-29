#!/usr/bin/env bash
# Builds librempeg's shared DLLs for win64 with MSVC, trimmed to what GrayWolf uses, and packages
# them (DLLs, MSVC import libs, headers, licence, source reference) into dist/<name>.zip.
#
# Needs: an MSVC x64 environment (cl, link, lib on PATH: vcvars64.bat / msvc-dev-cmd), an MSYS2
# shell with make + diffutils + pkg-config, nasm, git, curl, zip or 7z, and CMake (for x265).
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

# x265 (HEVC encoder, GPL-2.0-or-later): the release tarball pinned in X265_SOURCE (URL, SHA-256),
# built with MSVC as a static 10-bit library (Main 10: GrayWolf's HDR10 MP4 of HDR films), linked
# into avcodec, with the static CRT (/MT) as librempeg's own objects. Its own pkg-config file, with
# Windows paths cl understands.
read -r x265_url x265_sha < <(tr -d '\r' < "$here/X265_SOURCE")
x265_tar="$here/x265-src/$(basename "$x265_url")"
x265_stage="$here/x265-stage"
mkdir -p "$here/x265-src"
[ -f "$x265_tar" ] || curl -fsSL -o "$x265_tar" "$x265_url"
echo "$x265_sha  $x265_tar" | sha256sum -c -
rm -rf "$here/x265-src/src" "$here/x265-build" "$x265_stage"
mkdir -p "$here/x265-src/src" "$here/x265-build"
tar xzf "$x265_tar" -C "$here/x265-src/src" --strip-components=1
# CMake 4 refuses the OLD behaviour x265 4.1 asks of two policies (CMP0025, CMP0054): NEW instead
sed -i 's/cmake_policy(SET CMP0025 OLD)/cmake_policy(SET CMP0025 NEW)/; s/cmake_policy(SET CMP0054 OLD)/cmake_policy(SET CMP0054 NEW)/' "$here/x265-src/src/source/CMakeLists.txt"
nasm_exe="$(cygpath -m "$(command -v nasm)" 2>/dev/null || command -v nasm)"
x265_stage_w="$(cygpath -m "$x265_stage" 2>/dev/null || echo "$x265_stage")"
(
    cd "$here/x265-build"
    cmake -G "NMake Makefiles" -DCMAKE_BUILD_TYPE=Release -DCMAKE_POLICY_VERSION_MINIMUM=3.5 \
        -DCMAKE_INSTALL_PREFIX="$x265_stage_w" -DCMAKE_ASM_NASM_COMPILER="$nasm_exe" \
        -DHIGH_BIT_DEPTH=ON -DMAIN12=OFF -DENABLE_SHARED=OFF -DENABLE_CLI=OFF -DENABLE_ASSEMBLY=ON \
        -DENABLE_HDR10_PLUS=OFF -DENABLE_LIBNUMA=OFF -DSTATIC_LINK_CRT=ON \
        "$(cygpath -m "$here/x265-src/src/source" 2>/dev/null || echo "$here/x265-src/src/source")"
    cmake --build . --config Release
    cmake --install . --config Release
)
# MSVC names it x265-static.lib; configure links -lx265 (x265.lib)
[ -f "$x265_stage/lib/x265.lib" ] || cp "$x265_stage/lib/x265-static.lib" "$x265_stage/lib/x265.lib"
x265_ver="$(sed -n 's/^#define X265_BUILD \([0-9]*\).*/\1/p' "$x265_stage/include/x265_config.h")"
mkdir -p "$x265_stage/lib/pkgconfig"
cat > "$x265_stage/lib/pkgconfig/x265.pc" <<EOF
prefix=$x265_stage_w
libdir=\${prefix}/lib
includedir=\${prefix}/include

Name: x265
Description: H.265/HEVC video encoder (10-bit, static)
Version: $(basename "$x265_url" .tar.gz | sed 's/^x265_//')
Libs: -L\${libdir} -lx265
Cflags: -I\${includedir}
EOF
echo "x265 build $x265_ver in $x265_stage"
export PKG_CONFIG_PATH="$x265_stage/lib/pkgconfig${PKG_CONFIG_PATH:+:$PKG_CONFIG_PATH}"
ls "$x265_stage/lib" "$x265_stage/include"
pkg-config --print-errors --cflags --libs x265

# GPU encoders' headers (MIT, header-only; the DLLs come with the user's graphics driver and are
# loaded at run time): NVIDIA's nv-codec-headers (NVENC) and AMD's AMF headers, release tarballs
# pinned in NVCODEC_SOURCE and AMF_SOURCE (URL, SHA-256)
fetch_pinned() {   # <pin file> <dir>: downloads, checks and unpacks the tarball into <dir>
    local url sha tar
    read -r url sha < <(tr -d '\r' < "$1")
    tar="$here/hw-src/$(basename "$url")"
    mkdir -p "$here/hw-src"
    [ -f "$tar" ] || curl -fsSL -o "$tar" "$url"
    echo "$sha  $tar" | sha256sum -c - >&2
    rm -rf "$2"; mkdir -p "$2"
    tar xzf "$tar" -C "$2" --strip-components=1
    echo "$url (SHA-256 $sha)"
}
nv_src="$here/hw-src/nv-codec-headers"
amf_src="$here/hw-src/amf"
nv_stage="$here/hw-stage"
nv_ref="$(fetch_pinned "$here/NVCODEC_SOURCE" "$nv_src")"
amf_ref="$(fetch_pinned "$here/AMF_SOURCE" "$amf_src")"
rm -rf "$nv_stage"
make -C "$nv_src" install PREFIX="$nv_stage"
export PKG_CONFIG_PATH="$nv_stage/lib/pkgconfig:$PKG_CONFIG_PATH"
pkg-config --print-errors --modversion ffnvcodec
grep 'define AMF_VERSION_' "$amf_src/AMF/core/Version.h"
amf_inc_w="$(cygpath -m "$amf_src" 2>/dev/null || echo "$amf_src")"

cd "$build"

# What GrayWolf's video preview reads and writes (VideoMedia.cpp): Bink 1/2, RoQ, WebM/Matroska and
# MP4 in, and WMA sounds (xWMA and WAVE files); MP4 (H.264 through Media Foundation, else MPEG-4 part 2; HEVC Main 10 through x265 for HDR
# films; HEVC and H.264 through NVENC and AMF on GPUs that have them; AAC) out. No programs, no
# network, no libavdevice, nothing autodetected. librempeg's libavcodec needs libavfilter (the
# library; its filters stay off).
/usr/bin/sh "$src/configure" \
    --toolchain=msvc --arch=x86_64 --target-os=win64 \
    --prefix="$(cygpath -m "$stage" 2>/dev/null || echo "$stage")" \
    --enable-shared --disable-static \
    --enable-gpl --enable-libx265 \
    --disable-programs --disable-doc --disable-network --disable-autodetect \
    --disable-avdevice \
    --enable-mediafoundation \
    --enable-ffnvcodec --enable-nvenc --enable-amf \
    --extra-cflags="-I$amf_inc_w" \
    --disable-everything \
    --enable-avfilter --enable-avcodec --enable-avformat \
    --enable-protocol=file \
    --enable-demuxer=bink,roq,matroska,mov,xwma,wav \
    --enable-decoder=bink,bink2,binkaudio_dct,binkaudio_rdft,roq,roq_dpcm,vp8,h264,aac,mp3float,mp3,vorbis,opus,pcm_s16le,wmav1,wmav2,wmapro,wmalossless \
    --enable-parser=h264,aac,vp8,mpegaudio,vorbis,opus \
    --enable-encoder=aac,h264_mf,mpeg4,libx265,hevc_nvenc,h264_nvenc,hevc_amf,h264_amf \
    --enable-muxer=mp4 \
    --enable-bsf=aac_adtstoasc \
    --enable-swscale \
    || { tail -80 ffbuild/config.log; exit 1; }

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
cp "$here/x265-src/src/COPYING" "$pkg/LICENSE-x265.txt"
# the two header sets carry their MIT notices in each header, no licence file
sed -n '1,/\*\//p' "$nv_src/include/ffnvcodec/nvEncodeAPI.h" > "$pkg/LICENSE-nv-codec-headers.txt"
sed -n '1,/THE SOFTWARE\.$/p' "$amf_src/AMF/core/Version.h" > "$pkg/LICENSE-AMF.txt"
[ -z "$applied" ] || cp -r "$here/patches" "$pkg/"
{
    echo "librempeg (https://github.com/librempeg/librempeg), commit $commit"
    echo "Unofficial build: https://github.com/Kenshin9977/librempeg-windows-builds"
    echo "Licence: GPL-3.0-or-later (LICENSE.txt). Source: the commit above${applied:+, plus the patches in patches/}."
    echo "x265 (GPL-2.0-or-later, LICENSE-x265.txt), static 10-bit (Main 10), linked into avcodec: $x265_url (SHA-256 $x265_sha)"
    echo "NVENC: nv-codec-headers (MIT, LICENSE-nv-codec-headers.txt): $nv_ref"
    echo "AMF: AMD AMF headers (MIT, LICENSE-AMF.txt): $amf_ref"
    echo "(header-only: the NVENC and AMF runtimes are the graphics driver's DLLs, loaded at run time)"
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
