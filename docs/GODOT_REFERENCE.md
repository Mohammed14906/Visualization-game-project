# Colosseum Soulslike — Godot reference

Everything built in the Godot project. Companion to [`HANDOFF.md`](HANDOFF.md), which is the chronological log;
this file is the reference. Engine: **Godot 4.8 stable**, Forward+, Jolt, D3D12.

```
godot --path . --resolution 1280x720                     # play
godot --headless --path . --import                       # reimport assets
godot --headless --path . res://tests/greybox_test.tscn  # 32 checks, exit 0 = pass
godot --headless --path . res://tests/combat_test.tscn   # 79 checks
```
Binary: Godot 4.8-stable, the **console** build on Windows so the headless commands print.
Set `$GODOT` to it and substitute below — see [SETUP.md](SETUP.md).

Controls: WASD move, Shift sprint, Space dodge, E attack, R heal, Q lock-on,
Esc release mouse / Esc again quit.

---

## 1. Design rule

**No gameplay number and no clip name is written in a script.** Timings, costs, speeds and
animation names live in resources; code reads them. This is what lets art and tuning change without
touching logic, and it is worth preserving.

| You want to change | Edit |
|---|---|
| Any speed, timing, cost, camera value | `resources/combat_tuning.tres` |
| An attack's windows, damage, reach | `resources/attacks/*.tres` |
| Which clip plays for a state | `scripts/anim_config.gd` (`clips`) |
| Which slice of a clip plays | `scripts/anim_config.gd` (`clip_windows`) |
| Colosseum light levels or colours | `tools/coloso_post_import.gd`, then reimport |

---

## 2. Layout

```
assets/models/      knight.glb, coloso.glb, X Bot.fbx
assets/animations/  54 Mixamo FBX (17 wired; the rest are spare)
assets/textures/    knight baked atlas (basecolor / metalrough / normal)
rig/                bone maps, knight_anims.res, clip_meta.tres
resources/          combat_tuning.tres, anim_config.tres, attacks/
scripts/            gameplay
scenes/             player, boss, arena_greybox, arena_colosseum
tests/              headless suites + screenshot harness
tools/              import, build and inspection scripts
docs/               this file
```

Two playable scenes. `arena_colosseum.tscn` is the real one and the project's main scene.
`arena_greybox.tscn` is a box arena that loads instantly — **both test suites use it**, deliberately,
so tests do not drag in 160 meshes.

---

## 3. Gameplay scripts

| Script | Role |
|---|---|
| `combat_tuning.gd` | Every tunable number, in groups. One resource instance is shared by player, camera and director. |
| `attack_def.gd` | One attack as data: `active_start` / `active_end` / `recovery_end`, `cancel_after`, combo window, damage, poise damage, stamina, knockback, lunge, `hitbox_name`, `next_attack`. `is_valid()` rejects an impossible timeline. |
| `damage_info.gd` | What a hit carries. Built by the attacker, read by the victim. |
| `hitbox.gd` | Area3D, closed by default, opened only for the active window. One hit per victim per activation. Draws a translucent red volume while live. |
| `hurtbox.gd` | Always-monitorable volume; forwards to the owner's `apply_damage()`. |
| `player.gd` | States MOVE / ROLL / ATTACK / HEAL / HIT / STAGGER / DEAD. |
| `boss.gd` | States IDLE / CHASE / ATTACK / STAGGER / DEAD. Picks the shortest-reaching attack that still reaches. |
| `camera_rig.gd` | Follow rig, mouse look, lock-on acquire and drop. |
| `arena_director.gd` | Death, the pause, and the reset of both fighters. |
| `animation_driver.gd` | Instantiates the model, wires the AnimationPlayer, plays a clip per gameplay state. |
| `arena.gd` | `@tool` greybox arena generator (ellipse floor + 64-segment wall). |
| `hud.gd` | Health, stamina, flask, boss health, state readout. |

### The attack timeline

```
0 ─── windup ───┬─── active ───┬─── recovery ───┤
                │              │                │
         active_start     active_end       recovery_end
```
The hitbox exists only between `active_start` and `active_end`. A dodge may cancel from
`cancel_after`. A press inside the combo window chains to `next_attack`.

### Physics layers

1 world · 2 player · 3 enemy · 4 player_hitbox · 5 enemy_hitbox · 6 player_hurtbox · 7 enemy_hurtbox

A hitbox masks only the opposing hurtbox layer. Hurtboxes never monitor; hitboxes do the looking.

---

## 4. Animation pipeline

Four stages. Re-run stages 2 and 3 after touching any clip.

**1. Bone maps** — `tools/make_bonemaps.gd` writes `rig/mixamo_bonemap.tres` (profile → `mixamorig_*`,
52/56 bones) and `rig/knight_bonemap.tres` (identity; the rig was named for the profile).
The knight's unmapped bones are the mitten-hand fingers it does not have, plus the 8 `Cape_*` /
`Tabard_*` spring bones, which stay outside the profile on purpose.

**2. Import** — each clip's `.import` sets `importer="animation_library"` plus the bone map and rest
fixer (`fix_silhouette`, `overwrite_axis`, `apply_node_transforms`, `normalize_position_tracks`).
`knight.glb` gets the same retarget treatment so both ends agree.

**3. Build** — `tools/build_anim_library.gd` merges the per-file libraries into
`rig/knight_anims.res`, keyed by clip name to match `AnimConfig`. It also:
- drops tracks for bones the knight lacks (53 → 33 tracks per clip, ~360 tracks total),
- measures each clip's horizontal hip travel into `rig/clip_meta.tres`,
- **strips that horizontal travel** (keeping vertical).

**4. Verify** — `tools/verify_retarget.gd` asserts every track resolves and a clip actually moves a
bone. Exit 0 = pass.

### Why travel is stripped

The clips were **not** all downloaded "In Place". Measured horizontal hip travel:

| Clip | Travel | Clip | Travel |
|---|---|---|---|
| Standing Dodge Forward | 2.07 m | great sword walk | 1.45 m |
| Standing Dodge Backward | 2.10 m | great sword run | 1.85 m |
| Standing Dodge Left / Right | 1.79 / 1.84 m | great sword strafe | 1.24 m |
| great sword slash (2) | 3.03 m | two handed sword death | 0.83 m |

Movement is driven by code, so animated travel is movement applied twice: the body slides out of its
collision capsule and snaps back at the end of the clip. That was the "dodge teleports with no
animation" bug. Idle, both main attacks, the impacts and the power-up were already in place.

### Stride matching

`clip_meta.tres` records each clip's authored ground speed, so locomotion is played at the pace the
body is really travelling instead of sliding. Measured: **walk 1.06 m/s, run 2.53 m/s, strafe
1.13 m/s** — all well below the tuned movement speeds.

`locomotion_speed_range` is deliberately wide (0.6–3.2). A tighter clamp shows up as foot slide,
which reads worse than a fast stride: at 0.7–1.8 the slide was walk +13 %, sprint +17 %,
**strafe +40 %**. At the current range nothing is clamped and slide is zero.

The cost is playback rate: walk runs at 2.08×, sprint 2.17×, **strafe 3.01×**. Zero slide but a
hurried stride. The real fix is slower movement — roughly `walk_speed` 1.4, `run_speed` 3.8,
`strafe_speed` 1.5 would put every clip near 1.3× — but that is a large feel change and belongs to
whoever is tuning. Check the trade with `tools/check_stride.gd`.

**Backing away while locked on** plays the walk/run clip in reverse (`walk_rev`, `run_rev` in
`AnimConfig`), because there is no backward locomotion clip. Unlocked the body turns to face its
direction of travel, so forward clips always fit.

### Clip windows

A gameplay state is often shorter than its clip. A dodge lasts 0.45 s against a 1.0–1.63 s clip, and
the opening fifth of those clips is the body settling, so playing from t=0 showed only a wind-up.
`AnimConfig.clip_windows` names the slice worth playing; the driver seeks to its start and scales
speed so the slice fills the state. Measured with `tools/inspect_motion.gd`.

---

## 5. Colosseum import

`coloso.glb` needs two fixes, both applied by `tools/coloso_post_import.gd` (wired through
`import_script/path`, so they bake into the imported scene):

- **Light units.** The glTF carries Blender watt values: braziers at ~13,600 energy with a 4096 m
  range, sun at ~1,500. Godot wants ~1 for a sun and single digits for an omni. Without rescaling
  the scene renders pure white. Omni shadows are also switched off — 14 shadow-casting lights in an
  open arena is not worth the cost.
- **Material colours.** Material names, roughness and metallic survive the export, but every
  `albedo_color` is white, because the colours lived in Blender procedural node graphs that glTF
  cannot represent. The palette is reapplied by material name, with a narrow-band triplanar noise so
  large stone faces are not flat. Nothing is "unbaked" here — the colour was never exportable.

The glb already contains `ArenaFloor` and `ArenaWall` StaticBody3D colliders from the `-colonly`
suffixes, on layer 1, which is what the player masks.

---

## 6. Tools

| Command | Does |
|---|---|
| `--script res://tools/make_bonemaps.gd` | Regenerate both bone maps |
| `--script res://tools/build_anim_library.gd` | Rebuild `knight_anims.res` + `clip_meta.tres` |
| `--script res://tools/verify_retarget.gd` | Assert the retarget still works |
| `--script res://tools/inspect_motion.gd` | Per-clip root travel and where the motion sits |
| `--script res://tools/check_stride.gd` | Foot slide vs playback rate at the current tuning |
| `--script res://tools/inspect_lights.gd` / `inspect_materials.gd` | What the colosseum actually imported |
| `--script res://tools/inspect_fbx.gd` / `check_lib.gd` / `tree_knight.gd` | Introspection helpers |
| `--script res://tools/add_heal_action.gd` | Example of adding an input action the safe way |
| `res://tools/pose_shots.tscn -- --out=DIR` | Render the knight at chosen clip times |
| `res://tests/screenshot.tscn -- --out=DIR [--scene=PATH]` | In-game stills, hitbox volumes included |

---

## 7. Gotchas

Each of these cost real time. They are here so they cost it once.

- **GDScript lambdas capture locals by value.** `var hit = false; sig.connect(func(): hit = true)`
  never updates `hit`. Signal observers must write to instance fields.
- **`Area3D.area_entered` does not fire for a body already inside** when monitoring switches on.
  `Hitbox.activate()` sweeps `get_overlapping_areas()` explicitly, or a point-blank swing whiffs.
- **Do not hand-edit `project.godot` with text markers.** Godot reorders sections when it rewrites
  the file. The `heal` action silently landed under `[input_devices]` and the action did not exist
  at runtime. Use `ProjectSettings.set_setting("input/<name>", …)` — see `tools/add_heal_action.gd`.
- **The retargeter renames the skeleton to `GeneralSkeleton`** and marks it unique, so tracks read
  `%GeneralSkeleton:Hips`. Both the clips and the target model must go through the retarget.
- **`_subresources` keys are node paths inside the imported scene.** The knight's skeleton is at
  `KN_Rig/Skeleton3D`, not `Skeleton3D`; with the wrong key the settings are ignored and nothing
  warns you. It looks like a successful import.
- **Mixamo bones arrive as `mixamorig_Hips`** — underscore; Godot sanitises the colon.
- **Animation decisions belong on the physics step.** The driver originally chose clips in
  `_process` while the state machines run in `_physics_process`, so the choice could land a frame
  late and show the wrong clip. This surfaced only as an intermittent test failure.
- **A VBoxContainer sizes to its widest child.** Health and stamina bars shared a container with the
  debug state label; when the label's text grew the bars physically stretched, which read as the
  maximum increasing. Keep bars and variable-length text in separate containers.
- **Synthetic input needs two physics frames** held before release, or `is_action_just_pressed`
  can miss it.
- `great sword slash (2)` is **3.53 s** and travels 3 m — it is a multi-hit combo clip, not a single
  swing. It is currently mapped to `attack_2`; watch it before trusting it.

---

## 8. Still open

- **Attack timings are invented.** Measuring them against the real clips is the one job that needs
  eyes. Four files in `resources/attacks/`.
- Cape and tabards are rigid — no spring bones yet (`Cape_1..4`, `Tabard_F1/F2/B1/B2`).
- Hitboxes are boxes in front of the body, not hung off the sword bone, so reach does not match the
  blade.
- The boss is a capsule with no wind-up animation; its only telegraph is the lunge.
- Lock-on keeps the player centred, so the boss can hide behind them at range.
- Knight armour reads very dark under neutral light; the baked atlas may not be fully wired.
