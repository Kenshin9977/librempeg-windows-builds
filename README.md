# librempeg-windows-builds

Unofficial Windows x64 builds of [librempeg](https://github.com/librempeg/librempeg), Paul B Mahol's
FFmpeg fork. They are made for [GrayWolf](https://github.com/Kenshin9977/GrayWolf), whose video preview
needs librempeg's decoders that upstream FFmpeg lacks, Bink 2 video (`bink2`) above all.

This is not a general-purpose FFmpeg: the build is trimmed to what GrayWolf reads and writes.

Fixes not yet merged in librempeg are applied from `patches/` (each one is skipped once librempeg has it); a patched build is named `librempeg-<commit>-patched-win64-shared.zip` and carries its patches. Current: Bink 2 slices decoded on several threads, for 4K films (librempeg PR #223); Bink 2 files with header flag 0x4 (KB2m, HDR films: fifth plane, ICtCp chroma order and colour tags, librempeg PR #224); x265 4.1 linked in (10-bit, static) for HEVC Main 10 encoding of HDR films; the NVIDIA NVENC and AMD AMF GPU encoders (HEVC, H.264), from their header-only SDKs.

- In: the Bink, RoQ, Matroska/WebM, MP4, xWMA and WAVE demuxers; the Bink 1, Bink 2, Bink audio, RoQ, VP8,
  H.264, AAC, MP3, Vorbis, Opus, PCM and WMA (v1, v2, Pro, Lossless) decoders.
- Out: the MP4 muxer, AAC, H.264 through Media Foundation (`h264_mf`), MPEG-4 part 2, HEVC
  Main 10 through x265 (`libx265`, 10-bit only), and HEVC and H.264 on the GPU through NVIDIA NVENC
  (`hevc_nvenc`, `h264_nvenc`) and AMD AMF (`hevc_amf`, `h264_amf`) encoders. The GPU encoders need the
  graphics driver's runtime at run time (NVIDIA 570 or newer for NVENC; a recent AMD driver for AMF); without it they fail to open and a caller falls back to another encoder.
- Libraries: `avcodec`, `avformat`, `avutil`, `swscale`. No programs, no network.

## What a release holds

`librempeg-<commit>-win64-shared.zip`:

- `bin/`: the DLLs;
- `lib/`: their MSVC import libs;
- `include/`: the headers;
- `LICENSE.txt`, `LICENSE-librempeg.md`, `LICENSE-x265.txt`, `LICENSE-nv-codec-headers.txt`, `LICENSE-AMF.txt`,
  `SOURCE.txt` (the librempeg commit, the x265 source, the two header tarballs and the configure line).

Each release also carries a `.sha256` of the zip.

## Reproduce

The librempeg commit is pinned in `LIBREMPEG_COMMIT`, the x265 release tarball (URL and SHA-256) in
`X265_SOURCE`, NVIDIA's nv-codec-headers and AMD's AMF headers release tarballs in `NVCODEC_SOURCE` and
`AMF_SOURCE`. To build on Windows you need:

- an MSVC x64 environment (`vcvars64.bat`);
- MSYS2 with `make diffutils pkgconf nasm zip git curl`, with MSVC's `link.exe` ahead of MSYS's on PATH;
- CMake (x265 is built with it, NMake generator).

Then run:

```
./build.sh                # clones librempeg at the pinned commit into ./src
./build.sh <source dir>   # or uses a checkout you already have
```

The zip lands in `dist/`. `LIBREMPEG_REF=<branch|tag|commit>` builds another librempeg revision
instead of the pin.

CI (`.github/workflows/build.yml`) runs the same script:

- every push and pull request builds the pinned commit and uploads the zip as an artifact;
- a `v*` tag also publishes it as a release, with its SHA-256;
- a weekly job builds librempeg's `master` to catch breakage early (artifact only, never published);
- a manual run can name a librempeg ref.

To move to a newer librempeg, update `LIBREMPEG_COMMIT`, push, and tag once the build is green.

## Licence

librempeg is GPL-3.0-or-later (see its `LICENSE.md`), and so are these builds (`LICENSE`), which are
built with `--enable-gpl`. They link x265 (GPL-2.0-or-later, `LICENSE-x265.txt`), combined here under
GPL-3.0, and are compiled against NVIDIA's nv-codec-headers and AMD's AMF headers (both MIT,
`LICENSE-nv-codec-headers.txt` and `LICENSE-AMF.txt`); no NVIDIA or AMD binary is shipped, the drivers'
DLLs are loaded at run time. The source for each build is the librempeg commit and the x265 and
header tarballs named in its `SOURCE.txt` and release notes, plus this repository's `build.sh` and `patches/`.
