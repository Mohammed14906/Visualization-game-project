# Contributing

A small team on a university module. The rules are few, but the first one is not negotiable.

## Before you push

```bash
"$GODOT" --headless --path . res://tests/greybox_test.tscn   # 32 checks
"$GODOT" --headless --path . res://tests/combat_test.tscn    # 79 checks
```

Both must exit 0. If you changed anything under `assets/`, run `--import` first.

## The one rule

**No gameplay number and no animation clip name appears in a script.** Numbers live in
`resources/combat_tuning.tres` and `resources/attacks/*.tres`; clip names live in
`scripts/anim_config.gd`. Code reads them.

If you find yourself typing `0.45` or `"great sword slash"` into a `.gd` file, stop and add a field
to the relevant resource instead. This is what lets art and tuning change without touching logic.

A review will send back any PR that hardcodes a tuning value.

## Branches and commits

- Branch off `main`: `feat/boss-second-phase`, `fix/lockon-shoulder-offset`, `docs/setup`.
- Commit subjects in the imperative, under ~70 characters: `add shoulder offset to lock-on camera`.
- Say *why* in the body when the change is not self-evident. The *what* is in the diff.
- Open a PR, let one teammate read it. Do not push straight to `main`.

## Working with assets

The binaries are not in git — see
[Why the assets are not in git](README.md#why-the-assets-are-not-in-git).

- **Never `git add -f` a `.glb`, `.fbx` or `.blend`.** Once a binary is in history it is there
  forever, and the repo is permanently that much bigger for everyone.
- `*.import` files **are** tracked, and matter. They carry bone-map and retarget settings. If a
  merge conflicts in one, do not guess — take the version from `main` and reimport.
- Changed or added an asset? Cut a new pack, commit the refreshed manifest, upload the zip to a
  new Release, and tell the team to re-run `fetch_assets`:

  ```powershell
  .\tools\dev\make_asset_pack.ps1 -Version v2
  ```

## Scene and resource merges

`.tscn` and `.tres` are text, but they are not pleasant to merge: node IDs are positional. Avoid two
people restructuring the same scene at once. If a conflict looks at all confusing, reopen the scene
from `main` and redo your change in the editor — it is faster than resolving by hand, and safer.

## Code style

- Static types where they are obvious: `var speed: float = 0.0`, `func hit(d: DamageInfo) -> void:`.
- Tabs for indentation (Godot's default; `.editorconfig` holds the rest).
- `snake_case` for functions and variables, `PascalCase` for classes and nodes,
  `SCREAMING_SNAKE_CASE` for constants.
- Private helpers get a leading underscore: `func _accepting_input() -> bool:`.
- Prefer signals over polling. Prefer exported properties over `get_node` paths into siblings.

## Gotchas worth not rediscovering

These cost real time once already:

- **GDScript lambdas capture locals by value.** `var hit = false; sig.connect(func(): hit = true)`
  never updates `hit`. Signal observers must write to instance fields.
- `Area3D.area_entered` does not fire for a body already inside the volume when monitoring is
  switched on — `Hitbox.activate()` sweeps `get_overlapping_areas()` explicitly for this reason.
- A synthetic `Input.action_press` must be held for **two** physics frames before release, or
  `is_action_just_pressed` can miss it.
- Deleting `.godot/` is always safe. It is pure cache, and it is the fix for most import weirdness.

## Docs

`docs/API.md` is generated — do not edit it by hand:

```bash
"$GODOT" --headless --path . --script res://tools/gen_api_reference.gd
```

Regenerate it when you add or rename a script, signal or exported property, and commit the result
with the change.
