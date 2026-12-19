# Resume from cold — Colosseum Soulslike

Everything needed to pick this project up with no prior context. Read this first, then
[`API.md`](API.md) for per-function detail and [`GODOT_REFERENCE.md`](GODOT_REFERENCE.md) for the
condensed reference. [`HANDOFF.md`](HANDOFF.md) is the chronological log, including the Blender
work. [`SETUP.md`](SETUP.md) gets it running on a new machine.

---

## 0. One-minute orientation

A third-person soulslike for a university "vis" module. A knight fights one boss in a Roman
colosseum. The art is procedurally generated in Blender by scripts; the game is Godot 4.8 + GDScript.

**Working now:** movement, sprint, lock-on, dodge with i-frames, a two-hit combo, poise and stagger,
healing flasks, a boss with two attacks chosen by range, death and respawn, the knight model fully
animated, and the real colosseum with lighting and materials.

**Not done:** attack timings are invented rather than measured; the boss is still a capsule; cape and
tabards do not swing; hitboxes are boxes rather than weapon-shaped.

```
Engine   Godot 4.8.stable, Forward+, Jolt Physics, D3D12
Binary   $GODOT -- the Windows *console* build, so headless commands print. See SETUP.md.
Repo     this directory (the Godot project IS the repo root)
Art src  the Blender files (.blend, env_exports/scripts/*.py) live outside the repo,
         alongside the asset pack. See THIRD_PARTY.md and HANDOFF.md.
```

---

## 1. Every command

```bash
G="$GODOT"            # path to Godot 4.8 console build; see SETUP.md
cd <repo root>        # the folder holding project.godot

# play
"$G" --path . --resolution 1280x720

# import assets after adding or changing any file in assets/
"$G" --headless --path . --import

# tests — exit 0 means pass
"$G" --headless --path . res://tests/greybox_test.tscn   # 32 checks, locomotion + camera
"$G" --headless --path . res://tests/combat_test.tscn    # 79 checks, combat + animation

# asset pipeline (in this order, after changing clips)
"$G" --headless --path . --script res://tools/make_bonemaps.gd
"$G" --headless --path . --script res://tools/build_anim_library.gd
"$G" --headless --path . --script res://tools/verify_retarget.gd

# docs
"$G" --headless --path . --script res://tools/gen_api_reference.gd

# visual checks (these open a window briefly)
"$G" --path . --resolution 1280x720 res://tests/screenshot.tscn -- --out=DIR [--scene=PATH]
"$G" --path . --resolution 1400x800 res://tools/pose_shots.tscn -- --out=DIR
```

Controls: **WASD** move, **Shift** sprint, **Space** dodge, **E** attack, **R** heal, **Q** lock-on,
**Esc** release mouse / **Esc** again quit. From the editor, **F8** stops.

---

## 2. The one rule

**No gameplay number and no animation clip name appears in a script.** They live in resources; code
reads them. Preserve this — it is what lets art and tuning change without touching logic, and it is
the reason the knight could be swapped in without editing the combat code.

| To change | Edit |
|---|---|
| Any speed, timing, cost, camera value | `resources/combat_tuning.tres` |
| An attack's windows, damage, reach, combo link | `resources/attacks/*.tres` |
| Which clip plays for a gameplay state | `scripts/anim_config.gd` → `clips` |
| Which slice of a clip plays | `scripts/anim_config.gd` → `clip_windows` |
| Colosseum lights and material colours | `tools/coloso_post_import.gd`, then reimport |
| Boss reach / attack choice | `scenes/boss.tscn` → `attack_ranges`, hitbox shapes |

---

## 3. Repository map

```
<repo root>/                    the Godot project IS the repo root
├── project.godot               main scene, input map, physics layers
├── README.md                   front door: quick start, commands, the one rule
├── CONTRIBUTING.md             branching, the data-driven rule, asset etiquette
├── THIRD_PARTY.md              Mixamo terms, what is ours, what is not
├── assets/                     binaries NOT in git -- restored by tools/dev
│   ├── assets.sha256           checksum manifest the fetch scripts verify against
│   ├── models/                 knight.glb, coloso.glb, X Bot.fbx
│   └── animations/             51 FBX (18 wired into the library, rest spare)
├── rig/
│   ├── mixamo_bonemap.tres knight_bonemap.tres
│   ├── knight_anims.res        THE consolidated AnimationLibrary (18 clips)
│   └── clip_meta.tres          per-clip length, travel, authored ground speed
├── resources/
│   ├── combat_tuning.tres      every tunable number
│   ├── anim_config.tres
│   └── attacks/                player_light_1/2, boss_overhead, boss_sweep
├── scripts/                    14 gameplay scripts (see API.md)
├── scenes/                     player, boss, arena_greybox, arena_colosseum
├── tests/                      2 headless suites + screenshot harness
├── tools/                      15 editor scripts: import, build, inspection, docs
│   └── dev/                    fetch_assets, setup, make_asset_pack
└── docs/                       RESUME.md (this), SETUP.md, API.md,
                                GODOT_REFERENCE.md, HANDOFF.md
```

Outside the repo, next to the asset pack: the Blender sources (`charac.blend`, `coloso.blend`,
`env_exports/scripts/*.py` -- the generators that produce the art) and the raw Mixamo download.
They are art source, not game source; `HANDOFF.md` documents them.

The knight's baked 4096² atlas is **embedded in `knight.glb`** and extracted into
`assets/models/knight_knight_*.png` on every import -- generated, never committed.

Two playable scenes, on purpose. `arena_colosseum.tscn` is the real one and the project's main
scene. `arena_greybox.tscn` is a generated box arena that loads instantly, and **both test suites
use it** so tests never drag in 160 meshes.

---

## 4. Architecture

```
            combat_tuning.tres ──────┐
            attacks/*.tres ─────┐    │
                                ▼    ▼
  input ──► player.gd ───────► state machine ──► velocity ──► move_and_slide()
                │                   │
                │                   ├──► hitbox.gd  (opens only in the active window)
                │                   │        │ overlaps
                │                   │        ▼
                │                   │    hurtbox.gd ──► victim.apply_damage(DamageInfo)
                │                   │
                │                   └──► animation_driver.gd ──► AnimationPlayer
                │                              ▲                      ▲
                │                   anim_config.tres        rig/knight_anims.res
                │                   clip_meta.tres
                ▼
         camera_rig.gd (lock-on) ──► sets player.lock_target

  boss.gd runs the same hitbox / hurtbox / driver machinery
  arena_director.gd listens for death and resets both fighters
```

`animation_driver.gd` **reads** gameplay state and never writes it. That one-way dependency is why
the visual model can be swapped without touching combat.

---

## 5. State machines

### Player — `scripts/player.gd`

`MOVE · ROLL · ATTACK · HEAL · HIT · STAGGER · DEAD`

| From | To | When |
|---|---|---|
| MOVE | ROLL | `dodge` pressed, stamina ≥ `roll_stamina` |
| MOVE | ATTACK | `attack_light` pressed, stamina ≥ the attack's cost |
| MOVE | HEAL | `heal` pressed, charges > 0, not at full health |
| ROLL | MOVE | after `roll_duration`, then `roll_recovery` of locked input |
| ATTACK | ATTACK | buffered press inside the combo window → `next_attack` |
| ATTACK | ROLL | `dodge` pressed at or after `cancel_after` |
| ATTACK | MOVE | at `recovery_end` |
| any | HIT | damage lands, poise not broken, not hyperarmoured |
| any | STAGGER | accumulated poise ≥ `player_poise`, lasts `stagger_duration` |
| any | DEAD | health reaches 0 → `died` signal |

Notes that matter: i-frames run between `roll_iframe_start` and `roll_iframe_end`, not the whole
dodge. Input is deliberately dropped during hit-stun and roll recovery (`_accepting_input()`).
Hyperarmour means a landed hit will not interrupt an active swing unless it breaks poise. Healing is
committed — no cancel, no i-frames, the charge is spent up front, and being hit before
`heal_apply_at` costs the flask and gives nothing.

### Boss — `scripts/boss.gd`

`IDLE · CHASE · ATTACK · STAGGER · DEAD`

Chases to `keep_distance`, and when off cooldown picks the **shortest-reaching** attack that still
reaches (`_choose_attack`). It tracks the player during the windup, then commits at `active_start`.
Each attack names its own hitbox via `AttackDef.hitbox_name`.

---

## 6. Combat pipeline

```
0 ─── windup ───┬─── active ───┬─── recovery ───┤
                │              │                │
         active_start     active_end       recovery_end
         hitbox opens     hitbox closes    control returns
```

The hitbox is an `Area3D` that is **closed by default**. The attack state machine opens it for the
active window only, with a `DamageInfo` built from the `AttackDef`. Each activation can hit a given
victim once — `_already_hit` holds instance IDs.

Damage flow: `Hitbox` detects a `Hurtbox` → `Hurtbox.take_hit()` → `victim.apply_damage(info)`. The
victim decides whether the hit counts, so i-frames and death live in one place and the attacker
learns whether it connected from the return value.

**Physics layers:** 1 world · 2 player · 3 enemy · 4 player_hitbox · 5 enemy_hitbox ·
6 player_hurtbox · 7 enemy_hurtbox. A hitbox masks only the opposing hurtbox layer. Hurtboxes never
monitor; hitboxes do the looking.

---

## 7. Animation pipeline — the part with all the technique

Four stages. Re-run 2–4 after touching any clip.

### Stage 1 — bone maps (`tools/make_bonemaps.gd`)

Retargeting works by mapping both skeletons onto `SkeletonProfileHumanoid`. The script reads each
skeleton's real bone names and writes a `BoneMap`:

- `rig/mixamo_bonemap.tres` — profile → `mixamorig_*`. 52/56 bones; Root, eyes and jaw have no
  Mixamo equivalent.
- `rig/knight_bonemap.tres` — identity, because the rig was deliberately named for the profile.
  33/56; the gaps are the mitten-hand finger bones the knight does not have, and the eight
  `Cape_*` / `Tabard_*` bones sit outside the profile **on purpose** — they are for spring bones.

### Stage 2 — import settings

`.import` files are plain INI and the importer runs headlessly, so none of this needs the editor.
Each clip's `.import` carries:

```ini
importer="animation_library"
_subresources={
"animations": { "mixamo_com": { "settings/loop_mode": 1 } },
"nodes": { "PATH:Skeleton3D": {
  "retarget/bone_map": Resource("res://rig/mixamo_bonemap.tres"),
  "retarget/bone_renamer/rename_bones": true,
  "retarget/rest_fixer/apply_node_transforms": true,
  "retarget/rest_fixer/fix_silhouette/enable": true,
  "retarget/rest_fixer/normalize_position_tracks": true,
  "retarget/rest_fixer/overwrite_axis": true,
  "retarget/rest_fixer/reset_all_bone_poses_after_import": true
}}}
```

`fix_silhouette` is what reconciles the knight's A-pose against Mixamo's T-pose. `knight.glb` gets
the same retarget block, with the key `PATH:KN_Rig/Skeleton3D`.

### Stage 3 — build (`tools/build_anim_library.gd`)

Merges the per-file libraries into `rig/knight_anims.res`, keyed by clip name to match `AnimConfig`,
and does three jobs along the way:

1. **Drops unmatched tracks.** Mixamo rigs have full fingers; the knight has mittens. 53 → 33 tracks
   per clip, ~360 tracks removed, no more "couldn't resolve" spam on every play.
2. **Measures root travel** into `rig/clip_meta.tres` (length, travel, authored ground speed).
3. **Strips horizontal root travel**, keeping vertical.

### Why stripping travel matters

The clips were **not** all downloaded "In Place":

| Clip | Travel | Clip | Travel |
|---|---|---|---|
| Standing Dodge Forward | 2.07 m | great sword walk | 1.45 m |
| Standing Dodge Backward | 2.10 m | great sword run | 1.85 m |
| Standing Dodge Left / Right | 1.79 / 1.84 m | great sword strafe | 1.24 m |
| great sword slash (2) | 3.03 m | two handed sword death | 0.83 m |

Movement is code-driven, so animated travel is movement applied **twice**: the body slides out of
its collision capsule and snaps back when the clip ends. That was the "dodge teleports with no
animation" bug. Idle, both main attacks, the impacts and the power-up were already in place.

### Stage 4 — verify (`tools/verify_retarget.gd`)

Asserts every track resolves against the knight skeleton and that a clip actually moves a bone
(`RightUpperArm` rotates 65.2° at t=0.6 s of the slash). Exit 0 = pass.

### Runtime: three techniques in `animation_driver.gd`

**Clip windows.** A gameplay state is usually shorter than its clip — a dodge lasts 0.45 s against a
1.0–1.63 s clip whose opening fifth is the body settling. Playing from t=0 showed only a wind-up.
`AnimConfig.clip_windows` names the slice worth playing; the driver seeks to its start and scales
speed so the slice exactly fills the state. Measure new windows with `tools/inspect_motion.gd`.

**Stride matching.** Locomotion loops, so instead it is played at the pace the body is really
travelling, using the authored speeds in `clip_meta.tres`. The clips are slow — walk 1.06, run 2.53,
strafe 1.13 m/s — against tuning of 2.2 / 5.5 / 3.4, so `locomotion_speed_range` is wide (0.6–3.2).
A tighter clamp shows as foot slide, which reads worse than a fast stride; at 0.7–1.8 the slide was
walk +13 %, sprint +17 %, strafe +40 %. Current cost: walk plays at 2.08×, strafe at 3.01×.
Slower movement speeds (walk ≈1.4, run ≈3.8, strafe ≈1.5) would put everything near 1.3×, but that
is a feel decision. `tools/check_stride.gd` prints the trade.

**Reverse locomotion.** There is no backward walk clip, so backing away while locked on plays the
forward clip in reverse (`walk_rev`, `run_rev`). Unlocked the body turns to face its direction of
travel, so forward clips always fit.

---

## 8. Colosseum import

`coloso.glb` needs two fixes, both in `tools/coloso_post_import.gd`, wired through
`import_script/path` so they bake into the imported scene rather than being patched at load:

- **Light units.** The glTF carries Blender watt values — braziers at ~13,600 energy with a 4096 m
  range, sun at ~1,500, where Godot wants about 1. Without rescaling the scene renders pure white.
  Omni shadows are also disabled; 14 shadow-casting lights in an open arena is not worth the cost.
- **Material colours.** Names, roughness and metallic survive the export but every `albedo_color` is
  white, because the colours lived in Blender **procedural node graphs** that glTF cannot represent.
  There was nothing to bake — the colour was never exportable. The palette is reapplied by material
  name with a narrow-band triplanar noise so large stone faces are not flat.

The glb already contains `ArenaFloor` and `ArenaWall` StaticBody3D colliders from the `-colonly`
suffixes, on layer 1, which is what the player masks. Geometry is 160 meshes; bounds 400 × 400 m;
the arena ellipse is 80 × 40 m.

---

## 9. Testing

Headless, deterministic, and the only reason most of the bugs above were found. Each suite builds
the real scene, drives it with synthetic input, and asserts. Exit 0 = pass.

- `tests/greybox_test.gd` — 32 checks: landing, walking, sprint drain, dodge distance and i-frame
  window, stamina gating and regen, lock-on acquisition and range, arena containment.
- `tests/combat_test.gd` — 79 checks: hitbox windows against the data, one hit per swing, point-blank
  connection, combo chaining, poise and stagger, hyperarmour, i-frames vs the boss, boss attack
  choice, death and respawn, healing including interruption, root travel removal, locomotion mapping.

Writing one: instance the scene, `await get_tree().physics_frame`, drive with
`Input.action_press` / `action_release`, assert through a `_check(ok, label)` helper that collects
failures and `quit(1)` on any.

Two rules learned the hard way: **hold a synthetic press for two physics frames** before releasing,
and **never capture a local in a signal lambda** (see gotchas). Run a changed suite three times —
several real bugs showed only as intermittent failures.

Visual checks are separate: `tests/screenshot.tscn` saves stills at fixed moments with hitbox volumes
drawn, and `tools/pose_shots.tscn` renders the knight at chosen times in chosen clips.

---

## 10. Gotchas

Each of these cost real time.

- **GDScript lambdas capture locals by value.** `var hit = false; sig.connect(func(): hit = true)`
  never updates `hit`. Signal observers must write to instance fields. This silently broke every
  observer in the first combat test.
- **`Area3D.area_entered` does not fire for a body already inside** when monitoring switches on.
  `Hitbox.activate()` sweeps `get_overlapping_areas()` explicitly, or a point-blank swing whiffs.
- **Do not hand-edit `project.godot` with text markers.** Godot reorders sections when it rewrites
  the file. The `heal` action silently landed under `[input_devices]` and did not exist at runtime;
  the tests called `start_heal()` directly and never caught it. Use
  `ProjectSettings.set_setting("input/<name>", …)` — see `tools/add_heal_action.gd`.
- **The retargeter renames the skeleton to `GeneralSkeleton`** and marks it unique, so tracks read
  `%GeneralSkeleton:Hips`. Both the clips and the target model must go through the retarget or no
  track resolves.
- **`_subresources` keys are node paths inside the imported scene.** The knight's skeleton is at
  `KN_Rig/Skeleton3D`, not `Skeleton3D`; with the wrong key the settings are ignored, nothing warns
  you, and it looks like a successful import.
- **Mixamo bones arrive as `mixamorig_Hips`** — underscore; Godot sanitises the colon.
- **Animation decisions belong on the physics step.** Choosing clips in `_process` while the state
  machines run in `_physics_process` lets the choice land a frame late and show the wrong clip.
- **A VBoxContainer sizes to its widest child.** Health and stamina bars shared a container with the
  debug state label; when the text grew the bars physically stretched, reading as the maximum
  increasing. Keep bars and variable-length text in separate containers.
- **A scheduled reset must be cancellable.** A respawn countdown already in flight ignored a manual
  `reset_fight()` and fired later, resetting a second time. `ArenaDirector._reset_token` guards it.
- **Re-import does not always rerun a post-import script.** Touch the source file, or delete
  `.godot/imported/<name>-*.scn`, then `--import`.
- `great sword slash (2)` is **3.53 s** and travels 3 m — a multi-hit combo clip, not a single swing.
  It is currently `attack_2`; watch it before trusting it.

---

## 11. Current tuning snapshot

Starting values, all guesses unless marked measured. Live in `resources/combat_tuning.tres`.

| | Value | | Value |
|---|---|---|---|
| walk / strafe / run | 2.2 / 3.4 / 5.5 m/s | dodge duration | 0.45 s |
| dodge distance | 2.8 m | i-frames | 0.08 – 0.32 s |
| dodge stamina | 32 | light_1 / light_2 stamina | 12 / 16 |
| stamina max / regen | 100 / 28 per s | regen delay | 0.8 s |
| health / poise | 100 / 30 | stagger | 0.9 s |
| flask charges / heal | 4 / 45 HP | heal commit | 1.1 s |
| boss health / poise | 600 / 60 | boss attack cooldown | 1.8 s |
| boss reach (overhead / sweep) | 2.8 / 3.4 m | respawn delay | 2.5 s |

Measured, not guessed: clip lengths and authored ground speeds in `rig/clip_meta.tres`.

---

## 12. What to do next, in order

1. **Measure the attack timings.** The single highest-value job, and the only one that needs eyes on
   the animation. Scrub each attack clip, note when the blade enters and leaves its arc, write those
   into `active_start` / `active_end` in `resources/attacks/*.tres`. Everything about whether the
   boss feels fair follows from these four files. Once done, consider turning off
   `fit_attacks_to_timing` so clips play at authored speed.
2. **Decide the movement-speed question** (section 7, stride matching). One edit, large feel impact.
3. **Boss model** — reuse the knight generator at larger scale with a different palette and a heavy
   weapon. `animation_driver.gd` already drives a `Boss`, so this needs no new code: a different
   `model_scene` and the shared skeleton.
4. **Spring bones** for `Cape_1..4` and `Tabard_F1/F2/B1/B2` — `SpringBoneSimulator3D` if the Godot
   build has it, otherwise a damped-follow script.
5. **Weapon-shaped hitboxes** — re-parent under a `BoneAttachment3D` on the sword bone and size to
   the blade. `AttackDef.hitbox_name` already resolves by name, so only the scene changes.
6. **Boss wind-up animation** — its only telegraph is the lunge, which is the main reason it reads as
   unfair.
7. **Lock-on shoulder offset** — the player sits dead-centre, so the boss hides behind them at range.
8. **Knight material check** — the armour reads very dark under neutral light; the baked atlas may
   not be fully wired onto the glTF materials.

---

## 13. Why things are the way they are

- **Two arena scenes** so tests stay fast and deterministic.
- **The driver reads state and never writes it**, so the model is swappable.
- **Import-time fixes over runtime patches** for the colosseum, so the cost is paid once.
- **Root travel stripped rather than used as root motion.** Root motion would look better and remove
  the need for stride matching, but it would mean rewriting the controller around it. Worth
  revisiting if locomotion keeps feeling off.
- **Generated API docs** (`tools/gen_api_reference.gd`) so the reference cannot drift from the code.
- **Lock-on ignores the view cone inside 5 m**, so a boss standing behind you is still targetable.
- **Dodge is a standing dodge, not a roll** — the clips available are standing dodges, and the tuning
  (0.45 s, 2.8 m) was sized to them rather than to Souls roll values.
