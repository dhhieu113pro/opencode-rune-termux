# Termux Repack Pipeline Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (inline). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Produce a Termux-installable OpenCode (Rune) bundle from the official `linux-arm64` AppImage in a GitHub Action.

**Architecture:** One shell helper downloads nothing — it takes an AppImage path, extracts it, patches the ELF interpreter/rpath for Termux glibc, and writes a launcher plus install docs. One workflow fetches the official dev AppImage, calls the helper, uploads the artifact and publishes a GitHub release in this fork. No Rust code changes.

**Tech Stack:** bash, patchelf, tar/xz, GitHub Actions, `gh` CLI.

**Spec:** `docs/superpowers/specs/2026-12-03-termux-repack-design.md`

## Global Constraints

- No automated tests in this repo (AGENTS.md: "Application code is truth"). Assertions live in a throwaway script outside the repo.
- Fixed Termux prefix: `/data/data/com.termux/files/usr`.
- Target is `aarch64` Linux glibc binaries only; no Android APK, no Rust rebuild.
- One concern per PR: Termux repackaging only.

## Review Focus

- Patched ELF must request `/data/data/com.termux/files/usr/glibc/lib/ld-linux-aarch64.so.1` and carry that glibc lib dir as RUNPATH — asserted in Task 1.
- Launcher must unset bionic `LD_PRELOAD`/`LD_LIBRARY_PATH`, set `VK_ICD_FILENAMES` to the glibc lavapipe ICD, and create the `libxml2.so.2` compatibility link — asserted in Task 1.
- Workflow must fetch the requested version (`dev` default), pass it through to the artifact name, and publish with a token — asserted in Task 2.
- Helper must fail loudly when `patchelf` or the AppImage is missing — asserted in Task 1.
- Bundle must contain the patched binary, launcher, install script and README — asserted in Task 1.

---

### Task 1: Repack helper script

**Files:**
- Create: `scripts/termux-repack.sh`
- Test (throwaway, outside repo): `$SCRATCH/termux-repack-assert.sh`

**Interfaces:**
- Consumes: AppImage path, output directory, version label, as `$1`, `$2`, `$3`.
- Produces: `$2/opencode-rune-termux-$3.tar.xz`; staging at `$2/stage/`.
- Task 2 calls `bash scripts/termux-repack.sh <appimage> <out-dir> <version>`.

- [ ] **Step 1: Write failing assertions**

`$SCRATCH/termux-repack-assert.sh` asserts, after running the helper on a stub
AppImage that emits a fake `usr/bin/opencode-rune` ELF:
  - exit code 0 and `$OUT/opencode-rune-termux-vtest.tar.xz` exists;
  - `readelf -l` on the staged binary shows the Termux glibc interpreter and
    `readelf -d` shows RUNPATH `/data/data/com.termux/files/usr/glibc/lib`;
  - staged `opencode-rune-termux` contains `unset LD_PRELOAD LD_LIBRARY_PATH`,
    `VK_ICD_FILENAMES`, and `libxml2.so.2`;
  - staged `install.sh` and `README.md` exist;
  - running the helper without arguments exits non-zero.

- [ ] **Step 2: Run assertions to confirm RED**

Run: `bash $SCRATCH/termux-repack-assert.sh`
Expected: FAIL (helper script missing).

- [ ] **Step 3: Implement `scripts/termux-repack.sh`**

Use `set -euo pipefail`; resolve absolute input/output paths; require `patchelf`
and a readable AppImage; extract in `mktemp -d` with
`<appimage> --appimage-extract`; patch
`squashfs-root/usr/bin/opencode-rune` with
`--set-interpreter <PREFIX>/glibc/lib/ld-linux-aarch64.so.1 --force-rpath
--set-rpath <PREFIX>/glibc/lib`; stage `opencode-rune.termux`, launcher,
`install.sh` and `README.md`; `tar -cJf` the bundle. Write the literal Termux
prefix into the launcher so no templating step is needed.

- [ ] **Step 4: Run assertions to confirm GREEN**

Run: `bash $SCRATCH/termux-repack-assert.sh`
Expected: PASS (all assertions printed OK).

- [ ] **Step 5: Commit**

```bash
git add scripts/termux-repack.sh
git commit -m "feat: add Termux AppImage repack helper"
```

### Task 2: GitHub Actions workflow

**Files:**
- Create: `.github/workflows/termux-repack.yml`
- Test (throwaway): `$SCRATCH/termux-workflow-assert.sh`

**Interfaces:**
- Consumes: Task 1's `scripts/termux-repack.sh`.
- Produces: artifact `opencode-rune-termux-<version>` and a `termux-<version>-<run>` release asset.

- [ ] **Step 1: Write failing assertions**

Assertions check the workflow file contains: `workflow_dispatch`, a `version`
input defaulting to `dev`, the `linux-arm64-appimage` URL with the input
substituted, `patchelf` install, a call to `scripts/termux-repack.sh`,
`actions/upload-artifact@v4`, and `gh release create` with `GH_TOKEN`.

- [ ] **Step 2: Run assertions to confirm RED**

Run: `bash $SCRATCH/termux-workflow-assert.sh`
Expected: FAIL (workflow missing).

- [ ] **Step 3: Implement `.github/workflows/termux-repack.yml`**

`runs-on: ubuntu-latest`; `permissions: contents: write`; steps: checkout@v4,
install `patchelf xz-utils`, download with `curl -fL` to `$RUNNER_TEMP`, call
the helper into `$RUNNER_TEMP/out`, upload artifact with
`path: ${{ runner.temp }}/out/*.tar.xz`, publish via
`gh release create termux-${VERSION}-${GITHUB_RUN_NUMBER} ...` using
`GH_TOKEN: ${{ github.token }}`.

- [ ] **Step 4: Run assertions to confirm GREEN**

Run: `bash $SCRATCH/termux-workflow-assert.sh`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add .github/workflows/termux-repack.yml
git commit -m "ci: add manual Termux repack workflow"
```
