# Termux repack pipeline for OpenCode (Rune)

Date: 2026-12-03

## Problem

OpenCode (Rune) publishes desktop binaries for macOS, Windows and Linux
desktop only. Termux users have no supported build. A previous check showed
the browser/WebGPU build is unusable on Termux (no GPU adapter in Chromium),
and a native Rust cross-build has no X11 window-system integration on Android
targets.

## Finding that drives the design

The published `linux-arm64` AppImage runs on Termux after two changes, both
verified on a MediaTek Dimensity device (Android 13, Termux glibc 2.44):

1. `patchelf --set-interpreter <PREFIX>/glibc/lib/ld-linux-aarch64.so.1
   --force-rpath --set-rpath <PREFIX>/glibc/lib` on the bundled binary.
2. A launcher that unsets Android's `LD_PRELOAD`/`LD_LIBRARY_PATH` and points
   `VK_ICD_FILENAMES` at Termux's glibc Mesa lavapipe ICD.

With those, `--version` works and `--snap` renders the real app UI to PNG.
Only a companion X11 server is missing for interactive windows; headless
rendering is fully functional.

## Approaches

- **A. Repackage the official arm64 AppImage in GitHub Actions (chosen).**
  No Rust compilation; a workflow downloads the dev AppImage, patches its ELF
  interpreter/rpath, adds a launcher and compatibility symlink, and uploads a
  tar.xz plus a launcher README. Runs in minutes on a hosted runner.
- **B. Cross-compile the Rust workspace to `aarch64-linux-android` with NDK.**
  Rejected: winit's Android backend needs a Java activity, the app uses the
  X11 backend and wgpu-hal Vulkan surfaces, and release builds need ~10 GB RAM.
- **C. Build `apps/web` wasm/WebGPU.** Rejected: `navigator.gpu.requestAdapter()`
  returns `null` on the target device, so the renderer has no adapter.

## Design

One workflow (`.github/workflows/termux-repack.yml`) and one helper script
(`scripts/termux-repack.sh`) in this fork. The workflow is manual
(`workflow_dispatch`) with an optional pinned version, so it never runs
unasked. It uses only the official `anoma.ly` dev artifact and produces a
`opencode-rune-termux-<version>.tar.xz` artifact attached to the run and to a
`termux-<version>` GitHub release in the fork.

The bundle contains the patched binary, a `opencode-rune-termux` launcher, an
install script, and a README covering the Termux packages needed
(`libxkbcommon-glibc`, `vulkan-icd-loader-glibc`,
`mesa-vulkan-icd-swrast-glibc`, `termux-x11-nightly`). The launcher sets
`VK_ICD_FILENAMES` to lavapipe, unsets the bionic loader variables, and
creates the `libxml2.so.2` compatibility symlink Mesa 24.2 expects from
Termux's libxml2 2.16.

## Non-goals

- Interactive X11 windows (needs the Termux:X11 companion APK on the device).
- Android APK/JNI packaging, hardware Mali Vulkan, and upstream publication.
- Changes to any Rust application code.

## Constraints and risks

- Fork-only: no upstream PR is expected; this is a convenience pipeline.
- The artifact tracks whatever `dev` publishes; a pinned version input makes
  builds reproducible.
- The repack relies on Termux's glibc variant packages; if their paths change,
  the launcher needs updating.
- This repository forbids automated tests by policy. Verification is the
  repo's own guardrails plus a local run of the produced binary (`--version`
  and `--snap`) and an external throwaway assertion script, not committed.
