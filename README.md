# librempeg-windows-builds

Unofficial Windows x64 builds of [librempeg](https://github.com/librempeg/librempeg), Paul B Mahol's
FFmpeg fork. They are made for [GrayWolf](https://github.com/Kenshin9977/GrayWolf), whose video preview
needs librempeg's decoders that upstream FFmpeg lacks, Bink 2 video (`bink2`) above all.

This is not a general-purpose FFmpeg: the build is trimmed to what GrayWolf reads and writes.

Fixes not yet merged in librempeg are applied from `patches/` (each one is skipped once librempeg has it); a patched build is named `librempeg-<commit>-patched-win64-shared.zip` and carries its patches. Current: Bink 2 slices decoded on several threads, for 4K films (librempeg PR #223); Bink 2 files with header flag 0x4 (KB2m, HDR films: fifth plane, ICtCp chroma order and colour tags, librempeg PR #224).

- In: the Bink, RoQ, Matroska/WebM and MP4 demuxers; the Bink 1, Bink 2, Bink audio, RoQ, VP8,
  H.264, AAC, MP3, Vorbis, Opus and PCM decoders.
- Out: the MP4 muxer, AAC, H.264 through Media Foundation (`h264_mf`) and MPEG-4 part 2 encoders.
- Libraries: `avcodec`, `avformat`, `avutil`, `swscale`. No programs, no network.

## What a release holds

`librempeg-<commit>-win64-shared.zip`:

- `bin/`: the DLLs;
- `lib/`: their MSVC import libs;
- `include/`: the headers;
- `LICENSE.txt`, `LICENSE-librempeg.md`, `SOURCE.txt` (the librempeg commit and the configure line).

Each release also carries a `.sha256` of the zip.

## Reproduce

The librempeg commit is pinned in `LIBREMPEG_COMMIT`. To build on Windows you need:

- an MSVC x64 environment (`vcvars64.bat`);
- MSYS2 with `make diffutils pkgconf nasm zip git`, with MSVC's `link.exe` ahead of MSYS's on PATH.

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

librempeg is GPL-3.0-or-later (see its `LICENSE.md`), and so are these builds (`LICENSE`). The
source for each build is the librempeg commit named in its `SOURCE.txt` and release notes, plus
this repository's `build.sh`.
