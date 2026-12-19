# Setup — from nothing to a running game

For a teammate on a fresh machine. If you just want to play, jump to
[the zip route](#route-a--you-were-handed-a-zip). If you are going to change code, take
[the clone route](#route-b--you-cloned-the-repo).

---

## 0. Install Godot 4.8-stable

[Download archive → 4.8-stable](https://godotengine.org/download/archive/4.8-stable/).
Take **Godot Engine** (the standard build, not .NET — this project has no C#).

It is a single executable; there is nothing to install. Put it somewhere you will find again.

On Windows the download contains **two** executables:

| File | Use it for |
|---|---|
| `Godot_v4.8-stable_win64.exe` | Playing and the editor. No console window. |
| `Godot_v4.8-stable_win64_console.exe` | **Every command in this document** — it prints to stdout, so you can read test output and import logs. |

Make the console build easy to reach:

```powershell
# PowerShell -- this session only
$env:GODOT = "C:\Users\you\Downloads\Godot_v4.8-stable_win64_console.exe"

# PowerShell -- permanently
[Environment]::SetEnvironmentVariable('GODOT', 'C:\Users\you\Downloads\Godot_v4.8-stable_win64_console.exe', 'User')
```
```bash
# bash / git-bash -- add to ~/.bashrc to keep it
export GODOT="/c/Users/you/Downloads/Godot_v4.8-stable_win64_console.exe"
```

Check it:

```bash
"$GODOT" --version      # expect 4.8.stable.official...
```

### Hardware

The renderer is **Forward+** with volumetric fog, so it needs a GPU with Vulkan or D3D12 — any
discrete card from the last decade, or a recent integrated Intel/AMD. `project.godot` asks for the
D3D12 driver on Windows; on macOS and Linux Godot falls back to Vulkan on its own, no edit needed.

Disk: about **250 MB** once imported (the import cache is larger than the source assets).

---

## Route A — you were handed a zip

1. Unzip `colosseum-<version>-full.zip` anywhere. **Not** inside OneDrive or Dropbox — the
   import cache is tens of thousands of small files and sync tools choke on it.
2. Launch Godot, click **Import**, pick the `project.godot` inside the unzipped folder.
3. Wait. The first import bakes a 4096² texture atlas and 51 animation clips: **2–6 minutes**,
   and the window may look frozen. This happens once.
4. Press **F5** to play.

That is all. You can ignore the rest of this document unless something breaks —
see [Troubleshooting](#troubleshooting).

---

## Route B — you cloned the repo

```powershell
git clone <repo-url> colosseum
cd colosseum
```

The repo deliberately does **not** contain the ~64 MB of models and animation clips
(the README explains [why](../README.md#why-the-assets-are-not-in-git)). You need to put them back.

### The one-liner

```powershell
.\tools\dev\setup.ps1
```

That restores the assets, imports the project, and runs both test suites. If it ends with
`All suites passed`, you are done.

Useful switches:

```powershell
.\tools\dev\setup.ps1 -From D:\Downloads\colosseum-assets-v1.zip   # pack on disk, no download
.\tools\dev\setup.ps1 -Godot C:\Godot\Godot_v4.8-stable_win64_console.exe
.\tools\dev\setup.ps1 -SkipTests
```

### The same thing by hand

Useful on macOS and Linux, or when a step failed and you want to repeat just that one:

```bash
# 1. assets -- from a local zip, or from the release URL
./tools/dev/fetch_assets.sh ~/Downloads/colosseum-assets-v1.zip
./tools/dev/fetch_assets.sh --verify-only          # check without changing anything

# 2. import -- several minutes the first time. Run it TWICE: the first pass can
#    report errors for resources imported out of dependency order, and the
#    second resolves them. The second pass should be silent.
"$GODOT" --headless --path . --import
"$GODOT" --headless --path . --import

# 3. tests -- exit 0 means pass
"$GODOT" --headless --path . res://tests/greybox_test.tscn   # 32 checks
"$GODOT" --headless --path . res://tests/combat_test.tscn    # 79 checks

# 4. play
"$GODOT" --path . --resolution 1280x720
```

**Order matters.** Restore the assets *before* opening the project in the editor. If Godot opens a
project whose `.import` files point at files that are not there, it logs load failures and can
rewrite import settings — and those settings are exactly what makes the knight's animations bind.
If you did open it early, no harm done: restore the assets, delete `.godot/`, and import again.

### Where the asset pack lives

`tools/dev/fetch_assets.ps1` looks, in order, at:

1. `-From <path-or-url>` on the command line
2. `$env:COLOSSEUM_ASSETS_URL`
3. the URL written in [`tools/dev/assets_source.txt`](../tools/dev/assets_source.txt)

Once the pack is attached to a GitHub Release, put its download URL into that file and commit it —
then `setup.ps1` works with no arguments for everyone.

---

## Troubleshooting

**`godot: command not found` / the scripts cannot find Godot**
`$GODOT` is not set, or points at the folder rather than the `.exe`. On Windows the download
extracts to a *directory* whose name also ends in `.exe`; the executable is inside it.

**The first `--import` prints errors**
Expected, and not a problem: resources get imported out of dependency order on a cold cache. Run
`--import` a second time; the second pass should print nothing. Only worry if errors survive it.

**Import takes forever / the window looks frozen**
Normal on the first run. It is compressing a 13 MB basecolor, an 11 MB metal-roughness and a 6 MB
normal map into GPU formats. Leave it. Only worry past ~10 minutes.

**`Failed loading resource: res://assets/...`**
The assets are missing or the import cache is stale. Fix:

```powershell
.\tools\dev\fetch_assets.ps1 -VerifyOnly    # what is actually missing?
```

If everything verifies and it still fails, the cache is stale — delete `.godot/` and reimport.
That directory is pure cache and is safe to delete at any time.

**The knight is a T-pose, or limbs are detached**
The retarget settings in `assets/models/knight.glb.import` were lost — usually by opening the
project before restoring the assets, or by a merge that dropped the `.import` file. Restore it:

```bash
git checkout -- assets/models/knight.glb.import
```

then delete `.godot/` and reimport.

**The knight is untextured / solid grey**
`assets/models/knight_knight_*.png` are extracted from `knight.glb` during import, so a half-finished
import leaves them missing. Delete `.godot/` and import again.

**Checksum mismatch from `fetch_assets`**
The download truncated, or the pack is a different version from the commit you are on. Re-download;
if it still mismatches, you need the pack that matches this commit's `assets/assets.sha256`.

**Tests fail on a clean clone**
First check the import finished cleanly (`--import` again, look for `ERROR`). Both suites load
`scenes/arena_greybox.tscn`, which pulls in the player scene and therefore `knight.glb`. Missing
assets show up as test failures, not as obvious load errors.

**Git shows hundreds of modified files right after cloning**
Line endings. The repo normalises to LF via `.gitattributes`; if your clone predates it,
`git add --renormalize .` sorts it out.

---

## What to read next

- [RESUME.md](RESUME.md) — the architecture and the state of play, from cold.
- [../CONTRIBUTING.md](../CONTRIBUTING.md) — how to make a change without breaking the data-driven rule.
- [API.md](API.md) — every script, signal and function.
