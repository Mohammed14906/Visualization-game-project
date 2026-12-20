# HANDOFF — Colosseum Soulslike (uni "vis" project)

> **Historical log.** This is the chronological record of how the project was built, Blender work
> included. Paths in it are the original author's machine and the pre-repo folder layout — they are
> left as written rather than rewritten, because the log is a record. For current paths and
> commands read [`SETUP.md`](SETUP.md) and [`RESUME.md`](RESUME.md).

> **Starting cold? Read [`RESUME.md`](RESUME.md) first** — it is the full pick-up-from-nothing guide.
> [`API.md`](API.md) documents every script, signal, exported property and function (generated from
> source by `tools/gen_api_reference.gd`). [`GODOT_REFERENCE.md`](GODOT_REFERENCE.md) is the condensed reference.
> This file is the chronological log, including the Blender work.

Owner: Mohammed. Wants terse, dense answers; code fixes as modified chunks only; interpret stack traces before re-architecting.
Engine: **Godot 4** (confirm exact minor version with the user), **GDScript**. Art pipeline is fully scripted in **Blender 5.3**.

Project root: `D:\UNI BS\Y3S1\vis\proji\`

## 1. Files

| Path | What |
|---|---|
| `coloso.blend` | Colosseum environment (procedural, half-modelled + Mirror, linked-duplicate bays). Has a user-added `Fog` cube with `M_Fog` volume material (old `FOGGY` kept as fake user). |
| `charac.blend` | Knight: armour (`KN_*` collections), rig `KN_Rig`, sword `WPN_Longsword` (parented to bone `RightHand`), preview scene `KN_Scene`. Text blocks: `knight_build.py`, `knight_materials.py`, `knight_rig.py`, `_kn_tools` (reload/build/render views), `_kn_bake` (bake helpers). |
| `env_exports\scripts\knight_build.py` | Generates all armour + sword. **Rerunning deletes and rebuilds the `KN_*` collections** → it also wipes the rig binding and would restore `ARM_Besagew_L`, which the **user deliberately deleted**. Do not rerun casually. |
| `env_exports\scripts\knight_materials.py` | Procedural materials, every node inside labelled numbered frames (user requirement). |
| `env_exports\scripts\knight_rig.py` | Skeleton + skinning. Idempotent. Must run with a VIEW_3D `temp_override` when driven over MCP (edit-mode switch). |
| `env_exports\*.png` | Review renders and pose tests. |
| `godot_assets\knight.glb` | 36.5 MB. Rig + 39 armour meshes + sword (child of `RightHand`). Baked PBR. No animations. |
| `godot_assets\coloso.glb` | 3.1 MB. Full colosseum, modifiers applied, KHR punctual lights (braziers/tunnels), colliders. Materials are **base-colour approximations only** (procedural, not baked). |
| `godot_assets\textures\knight_{basecolor,metalrough,normal}.png` | 4096² atlas on UV map `BakeUV`. basecolor RGBA (A = cloth tatter mask), metalrough G=roughness B=metallic, normal = tangent space (OpenGL/Blender convention, same as Godot). |

Coordinates: Blender Z-up, character faces **−Y** → in Godot (glTF Y-up) the knight faces **+Z** (Godot model convention). Units metres, knight 1.8 m (1.837 to crest). Arena floor ellipse 80 × 40 m (semi-axes 40, 20) at y=0, centred at origin; facade outer ~141 × 101 m, 35 m tall.

## 2. Knight rig (`KN_Rig`, 41 bones, A-pose)

Names = Godot `SkeletonProfileHumanoid` → BoneMap should auto-map.
`Root, Hips, Spine, Chest, UpperChest, Neck, Head,`
`{Left,Right}Shoulder/UpperArm/LowerArm/Hand, {L,R}MiddleProximal/MiddleIntermediate (mitten), {L,R}ThumbMetacarpal/ThumbProximal/ThumbDistal,`
`{L,R}UpperLeg/LowerLeg/Foot/Toes`.
Non-humanoid (leave unmapped, drive with spring bones): `Cape_1..4` (child of UpperChest), `Tabard_F1, Tabard_F2, Tabard_B1, Tabard_B2` (children of Hips).

Binding: plates rigid (each loose part → 1 bone, joint cops fixed 50/50 split: pauldron cop Shoulder/UpperArm, couter UpperArm/LowerArm, poleyn UpperLeg/LowerLeg, tassets graded Hips→UpperLeg). Smooth chain weights for cape, tabards (lower tabard partly follows thighs), mail sleeves/legs/skirt, gambeson. Pose-tested: arms up, lunge, crouch, overhead swing, roll curl — no plate deformation.

## 3. Godot import

Engine confirmed: **Godot 4.8.stable**, binary at
`C:\Users\ROG\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe`.
Project at `game\` (Forward+, Jolt, d3d12). 4.8 has the built-in ufbx importer, so Mixamo FBX import natively.

**Done:** assets copied to `res://assets/{models,textures,animations}` and headless-imported clean
(`godot --headless --path . --import`, 122 files, 0 errors). `X Bot.fbx` (skinned Mixamo placeholder) is in
`assets/models/`; the 51 animation FBX are in `assets/animations/`.

**Also done, scripted — no editor GUI needed.** `.import` files are plain INI and the importer runs
headlessly, so steps 2 and 3 below were driven from disk. See §8.

1. ~~Copy `godot_assets\` into the Godot project.~~ Done.
2. `knight.glb` → Advanced Import → Skeleton3D → Retarget → BoneMap (profile `SkeletonProfileHumanoid`), verify all green; Rest Fixer: Overwrite Axis on, **Fix Silhouette on** (A-pose vs Mixamo T-pose). Save BoneMap `res://rig/knight_bonemap.tres`.
   Cloth material (`KN_Knight_Baked_Cloth`): ensure transparency = **Alpha Scissor 0.5**, cull disabled. Godot generates tangents (export warned "could not calculate tangents" on n-gons — harmless).
3. Mixamo FBX (user is downloading: Great Sword pack + idle, walk, run [In Place], roll, hit, death; Without Skin, 30 fps): Advanced Import → Skeleton3D → BoneMap with `SkeletonProfileHumanoid` (Mixamo names auto-guess), save `mixamo_bonemap.tres`, reuse; Import As **Animation Library**; loop idle/walk/run.
4. Knight AnimationPlayer → load libraries. Sword already attached to `RightHand` (offset may need tweaking per animation grip).
5. Cape/tabard: `SpringBoneSimulator3D` on `Cape_1..4` and tabard chains if the Godot version has it; else write a small verlet/damped-follow script.
6. `coloso.glb`: nodes `ArenaFloor-colonly`, `ArenaWall-colonly` import as StaticBody colliders (wall = closed ring at the arena edge, height 6 m, gates closed). Visual floor `Arena_Floor` at y≈0.02. Rebuild colosseum materials in Godot (StandardMaterial3D + NoiseTexture2D, triplanar, colours from `coloso.blend`: travertine, seat stone, marble, brick, pavers, sand with dark stains, iron, wood, banners crimson/indigo with gold). Fog: WorldEnvironment volumetric fog, ground-hugging (dense at ground, ~20 % by 30 m), warm dust colour (0.82, 0.78, 0.72), anisotropy ~0.45.

## 4. Game plan (agreed order)

1. ~~Greybox: capsule player + capsule boss in the 80×40 ellipse arena. Third-person camera, lock-on, movement, dodge roll with i-frames, stamina.~~ **DONE** — see §6.
2. ~~Combat: animation-timed hitboxes (Area3D enabled during active windows), damage/poise, boss with 2 attacks, death + respawn.~~ **DONE (logic)** — see §7. Timings are placeholders until the real clips are measured.
3. Placeholder rigged models (Mixamo Y Bot) → tune feel. All timings in one tuning Resource. Animation names mapped through one config so final assets swap in as data.
4. Swap in knight + colosseum, lighting/fog, health/stamina display.
5. Boss model: reuse knight generator with bigger scale/palette/heavy weapon (same skeleton → same animation library).

Verification approach: run Godot headless for logic tests; add a debug mode that draws hitboxes and saves screenshots at given frames so they can be inspected. Feel/tuning is the user's call.

## 5. Known issues / notes

- `ARM_Besagew_L` deleted by user on purpose; rig handles 39 pieces.
- Knight ~105k tris (arms ~19k each are the heaviest; first place to cut). Sword ~2k.
- Each armour object has 2–3 material slots pointing at the same baked material → multiple surfaces per mesh on import (minor draw-call cost; can merge in Blender by collapsing slots before export).
- Preview lighting in Blender makes steel read brighter than in-game; judge under game lighting.
- MCP/Blender: long bakes (~150 s each) exceed the call timeout; poll instead of re-sending. Never switch files over MCP while unsaved work exists.

## 6. Greybox status (step 4.1 complete)

Files under `game\`:

| Path | What |
|---|---|
| `scripts/combat_tuning.gd` + `resources/combat_tuning.tres` | The single tuning Resource. Every speed, timing, stamina cost and camera value lives here; nothing else hardcodes a number. |
| `scripts/anim_config.gd` + `resources/anim_config.tres` | State name → clip name mapping, so final clips swap in as data (§4.3). |
| `scripts/player.gd` | `CharacterBody3D`, states MOVE/ROLL/HIT/DEAD. Camera-relative movement, walk/strafe/sprint, dodge roll with timed i-frames and a stamina gate, stamina regen with a spend delay, `take_damage()` honouring i-frames. |
| `scripts/camera_rig.gd` | Top-level follow rig, mouse look, lock-on acquire/drop. |
| `scripts/boss.gd` | Greybox boss: tracks and approaches the player, stops at `keep_distance`, health + `is_dead`. No attacks yet. |
| `scripts/arena.gd` | `@tool` generator: elliptical floor (semi-axes 40 × 20) ringed by a closed 6 m wall in 64 box segments — matches the final `ArenaWall-colonly` shape. |
| `scripts/hud.gd` | Debug HUD: health, stamina, boss health, state name, i-frame flag. |
| `scenes/arena_greybox.tscn` | Main scene (set as `run/main_scene`). Sky, sun, volumetric fog roughed in with the handoff's warm dust colour. |
| `tests/greybox_test.tscn` | Headless logic test, 32 checks, all passing. Run: `godot --headless --path . res://tests/greybox_test.tscn` (exit 0 = pass). |
| `tests/screenshot.tscn` | Saves viewport grabs at fixed frames for eyeballing. Run: `godot --path . --resolution 1280x720 res://tests/screenshot.tscn -- --out=<dir>`. This is where the §4 hitbox debug draw should hang off. |

Input map (in `project.godot`): `move_forward/back/left/right` (WASD), `dodge` (Space / pad B),
`sprint` (Shift / pad L3), `lock_on` (Q / pad R3), `attack_light` (E / pad X). Physics layers named:
1 world, 2 player, 3 enemy, 4 player_hitbox, 5 enemy_hitbox.

Tuned starting values: walk 2.2, strafe 3.4, run 5.5 m/s; roll 0.6 s / 4 m / 25 stamina,
i-frames 0.10–0.45 s; stamina 100, regen 28/s after 0.8 s. All guesses — feel is the user's call.

Decisions made while building:
- Lock-on needs the target roughly on screen, **except** inside `lockon_close_range` (5 m), so a boss
  standing behind you is still grabbable.
- Input during hit-stun and roll recovery is dropped on purpose (`_accepting_input()`).
- Neutral-input roll back-steps away from the lock target, else straight back.

Open gaps:
- Lock-on camera keeps the player dead-centre, so the boss hides behind them at range; wants a shoulder offset.

## 7. Combat status (step 4.2 complete, logic only)

Dodge clips arrived: `Standing Dodge Forward / Left / Right` (bow-grip, closed hand, so the sword grip
reads). **No Backward clip** — `anim_config.gd` maps `dodge_back` to Forward as a stopgap; grab
"Standing Dodge Backward" from Mixamo and repoint it. Tuning defaults were resized from roll values to
standing-dodge values (0.45 s, 2.8 m, i-frames 0.08–0.32).

New files:

| Path | What |
|---|---|
| `scripts/attack_def.gd` + `resources/attacks/*.tres` | **One attack described as data**: `active_start`, `active_end`, `recovery_end`, `cancel_after`, combo window, damage, poise damage, stamina, knockback, lunge, `next_attack`. Four exist: `player_light_1` → `player_light_2`, `boss_overhead`, `boss_sweep`. **These timings are invented** and are exactly what gets replaced once the clips are measured. |
| `scripts/damage_info.gd` | What a hit carries: amount, poise damage, knockback, source, attack id. |
| `scripts/hitbox.gd` | Area3D, closed by default, opened only for the active window. One hit per victim per activation. Sweeps existing overlaps on open, so a point-blank swing cannot whiff. Draws a translucent red volume while live. |
| `scripts/hurtbox.gd` | Always-monitorable volume; forwards to the body's `apply_damage()`. |
| `scripts/arena_director.gd` | Death → pause → reset of both fighters. Signals `player_defeated`, `boss_defeated`, `fight_reset`. |
| `tests/combat_test.tscn` | 43 checks, all passing. |

Player gained `ATTACK` and `STAGGER` states, a 2-hit combo on buffered input, dodge-cancel after
`cancel_after`, poise accumulation with a decay delay, hyperarmour during an active swing, and `reset()`.
Boss gained a full state machine (IDLE/CHASE/ATTACK/STAGGER/DEAD), telegraph-then-commit tracking,
attack choice by distance, poise, cooldown and `reset()`.

Physics layers now: 1 world, 2 player, 3 enemy, 4 player_hitbox, 5 enemy_hitbox, 6 player_hurtbox,
7 enemy_hurtbox. Hitboxes mask the opposing hurtbox layer only.

Both test suites must stay green:
- `godot --headless --path . res://tests/greybox_test.tscn` — 32 checks
- `godot --headless --path . res://tests/combat_test.tscn` — 43 checks
- `godot --path . --resolution 1280x720 res://tests/screenshot.tscn -- --out=<dir>` — 6 stills,
  including both hitboxes mid-swing.

Gotchas found while building, worth not rediscovering:
- **GDScript lambdas capture locals by value.** `var hit = false; sig.connect(func(): hit = true)` never
  updates `hit`. Signal observers must write to instance fields.
- `Area3D.area_entered` does not fire for a body already inside the volume when monitoring is switched
  on, so `Hitbox.activate()` sweeps `get_overlapping_areas()` explicitly.
- A synthetic `Input.action_press` needs to be held for two physics frames before release, or
  `is_action_just_pressed` can miss it.

Dodge clips are now complete: Forward / Backward / Left / Right, all wired in `anim_config.gd`.
Locked on, the body keeps facing the target and `dodge_state()` picks the clip from the dodge
direction in body space; unlocked, the body turns into the dodge and Forward always plays.

Known placeholders:
- Hitbox volumes are crude boxes in front of the capsules (player 1.8 × 1.4 × 2.0, boss 2.6 × 2.0 × 2.8).
  They want re-parenting under a `BoneAttachment3D` on the sword bone and resizing to the blade.
- The boss has no telegraph *tell* beyond the lunge — no wind-up animation is wired yet.
- No blocking, no backstab, no stamina cost on the boss, no i-frames on the boss.

## 8. Animation import and retarget (step 3.2 + 3.3 complete)

Done headlessly. `.import` files are plain INI, the Godot importer runs under `--headless --import`,
and BoneMap resources can be built and saved from a `SceneTree` script. No editor GUI was involved.

| Path | What |
|---|---|
| `rig/mixamo_bonemap.tres` | SkeletonProfileHumanoid → `mixamorig_*`. 52/56 profile bones mapped (Root, eyes and jaw have no Mixamo equivalent). |
| `rig/knight_bonemap.tres` | Identity map — the knight rig was already named for the profile. 33/56 mapped; the gaps are the mitten-hand finger bones the rig does not have, and the 8 `Cape_*` / `Tabard_*` spring bones sit outside the profile as intended. |
| `rig/knight_anims.res` | **The consolidated AnimationLibrary.** 17 clips keyed by clip name, exactly matching `AnimConfig.clips`. This is what an AnimationPlayer loads. |
| `tools/make_bonemaps.gd` | Regenerates both BoneMaps. |
| `tools/build_anim_library.gd` | Rebuilds `knight_anims.res` from the imported clips. **Re-run after adding or re-importing any clip.** |
| `tools/verify_retarget.gd` | End-to-end check: every track resolves against the knight skeleton, and a clip actually moves a bone. Exit 0 = pass. |
| `tools/pose_shots.gd` + `.tscn` | Renders the knight at chosen times in chosen clips, for eyeballing the retarget. |
| `tools/inspect_fbx.gd`, `tools/check_lib.gd`, `tools/tree_knight.gd` | One-off introspection helpers, kept because they are how the above was worked out. |

Import settings now applied to the 17 clips and to `knight.glb`: bone map, `rename_bones`,
`apply_node_transforms`, `fix_silhouette`, `normalize_position_tracks`, `overwrite_axis`,
`reset_all_bone_poses_after_import`. Clips import as **AnimationLibrary** (`importer="animation_library"`),
with `settings/loop_mode = 1` on idle, walk, run and both strafes.

Clip lengths, measured (useful for the attack timings in §7):

| State | Clip | Length |
|---|---|---|
| idle | great sword idle | 2.00 s |
| walk | great sword walk | 1.37 s |
| run | great sword run | 0.73 s |
| strafe_left / right | great sword strafe / (2) | 1.10 / 1.17 s |
| turn | great sword turn | 0.73 s |
| dodge_forward / back / left / right | Standing Dodge * | 1.00 / 1.63 / 0.97 / 0.97 s |
| attack_1 | great sword slash | 1.27 s |
| attack_2 | great sword slash (2) | 3.53 s |
| attack_heavy | great sword attack | 1.20 s |
| hit | great sword impact | 0.87 s |
| stagger | great sword impact (2) | 1.20 s |
| block | great sword blocking | 0.50 s |
| death | two handed sword death | 2.40 s |

Things that cost time and should not be rediscovered:
- The retargeter renames the skeleton node to **`GeneralSkeleton`** and marks it unique, so tracks read
  `%GeneralSkeleton:Hips`. The target skeleton must go through the same retarget or no track resolves.
- The `_subresources` key is the node's **path inside the imported scene**. The knight's skeleton is at
  `KN_Rig/Skeleton3D`, not `Skeleton3D`; with the wrong key the settings are silently ignored and
  nothing warns you.
- Mixamo bones arrive as `mixamorig_Hips` (underscore — Godot sanitises the colon).
- Every clip ships full finger tracks. The knight has mitten hands, so 340 tracks across the 17 clips
  would log "couldn't resolve" on every play; `build_anim_library.gd` drops them (53 → 33 tracks/clip).
- `great sword slash (2)` is **3.53 s** — far longer than the others. It is probably a multi-hit combo
  clip rather than a single swing. Worth watching before using it as `attack_2`.

Verified: 17/17 clips resolve against the knight, and `RightUpperArm` rotates 65.2° at t=0.6 s of the
slash. Rendered poses (idle, slash, heavy, back-dodge, run, death) all show a correct silhouette.

Noticed while rendering: under neutral lighting the armour reads **near-black** rather than steel.
The baked atlas may not be fully wired on the glTF materials. Not investigated yet.

## 9. Knight wired into play

The player is no longer a capsule. `scripts/animation_driver.gd` instantiates the model, builds an
AnimationPlayer against `rig/knight_anims.res`, and plays a clip chosen from the fighter's gameplay
state each frame. It is deliberately all done in code: the retargeter marks the skeleton as a unique
name (`%GeneralSkeleton`) and that resolves far more predictably at runtime than through a .tscn.

It drives either a `Player` or a `Boss` — so the step 4.5 boss model needs no new code, only a
different `model_scene` and palette.

- States map through `AnimConfig`, so no clip name is written in gameplay code.
- Locomotion picks idle / walk / run by speed, and the strafes when locked on and travelling sideways.
- **Attack clips are time-scaled to fill their `AttackDef` timeline** (`fit_attacks_to_timing`), so the
  swing lines up with the hitbox window despite the timings being invented. Once the real timings are
  measured this can be switched off, and the clips will play at their authored speed.

Esc now releases the mouse, and a second Esc quits.

Still a capsule: **the boss**. That is step 4.5 of the plan, not an oversight.

Not yet done on the knight: spring bones for `Cape_1..4` and the tabard chains (the cape is rigid
while moving), and the hitbox is still a box in front of the body rather than hung off the sword bone.

## 10. Playtest round 1 — fixes

From the first play session.

**Dodge played no animation and the knight "teleported".** Two causes, both fixed in
`animation_driver.gd`:
1. Only *attacks* were time-scaled. The dodge clips are 0.97–1.63 s but a dodge lasts 0.45 s, so you
   saw the first third of a wind-up and then a snap back to walk. Scaling now covers dodges, stagger,
   hit and heal via `_window_for()`; locomotion still plays at authored speed because it loops.
2. The driver only replayed when the *clip name* changed, so a second dodge in a row never restarted.
   It now detects state re-entry (`_restarted()`) by watching for `state_time` resetting.

**The boss hitbox was enormous** — 14.6 m³ reaching 3.2 m. `AttackDef.hitbox_name` existed but was
never read; it is now. The boss has two volumes instead of one shared box:
`HitboxOverhead` (1.2 × 1.8 × 1.4, 3.0 m³) and `HitboxSweep` (2.2 × 0.9 × 1.2, 2.4 m³) — about 80 %
smaller. `attack_ranges` came down from `[3.2, 5.0]` to `[2.8, 3.4]` so the boss no longer commits
from outside its own reach. The player resolves hitboxes by name the same way, for when the volume
moves onto the sword bone.

**Stamina rebalanced** as asked: dodge 22 → **32**, light_1 22 → **12**, light_2 26 → **16**.
Attacking is now cheap and dodging is the expensive habit.

**Healing added.** `R` (or pad X). Four charges, 45 HP, 1.1 s committed — no cancel, no i-frames, and
the charge is spent up front, so being caught mid-drink costs the flask and gives nothing. Respawn
refills. Clip is `great sword power up` mapped to the `heal` state, time-scaled into the 1.1 s window;
there is no drink animation in the pack and it reads as a chug-and-brace. HUD shows `Flask ***-`.

**Found while testing:** a respawn countdown already in flight was not cancelled by a manual
`reset_fight()`, so the stale timer fired later and reset the fight a second time. `ArenaDirector`
now carries a `_reset_token` that stale countdowns check before firing.

**Also found:** `animation_driver` decided clips in `_process` while the state machines run in
`_physics_process`, so the choice could land a frame late — intermittently showing idle instead of the
dodge. It now decides on the physics step; playback stays on the idle step so motion is still
interpolated. This surfaced as a flaky test, which is the only reason it was caught.

Suites now: greybox 32, combat **62** (stable over 5 consecutive runs), retarget PASS.

## 11. Playtest round 2 — fixes

**The dodge was never the animation driver's fault.** `tools/inspect_motion.gd` showed the clips
carry real hip translation: dodges 1.8-2.1 m, and **walk 1.45 m, run 1.85 m, strafe 1.24 m** as well.
They were not all downloaded "In Place". Movement is code-driven, so that travel was being applied
twice: the body slid out of its capsule and snapped back. `build_anim_library.gd` now measures the
travel into `rig/clip_meta.tres` and strips the horizontal component (keeping vertical).

Two supporting fixes:
- **Clip windows.** A dodge lasts 0.45 s against a 1.0-1.63 s clip whose first fifth is the body
  settling, so playing from t=0 showed only a wind-up. `AnimConfig.clip_windows` names the slice to
  play; the driver seeks to its start and scales so the slice fills the state.
- **Stride matching.** `clip_meta` records authored ground speeds (walk 1.06 m/s, run 2.53 m/s) so
  locomotion plays at the pace the body travels. Clamped to 0.7-1.8x, so some sliding remains at
  full sprint - lowering `run_speed` toward ~2.5x the clip speed is the real fix, but that is a
  feel call.

**Health bar "maximum increasing"** was a layout bug, not a value bug. The bars shared a
`VBoxContainer` with the debug state label; a VBoxContainer sizes to its widest child, so when the
state text grew ("HEAL ... boss: ATTACK boss_overhead") the bars physically stretched while the fill
fraction stayed put. Bars and variable-length text are now in separate containers.

**The colosseum is in** - `scenes/arena_colosseum.tscn`, now the main scene. The greybox stays, and
both test suites still use it so they load instantly. Two import problems, both fixed in
`tools/coloso_post_import.gd` and baked at import:
- glTF carried **Blender watt values**: braziers at 13,588 energy / 4096 m range, sun at 1,502. The
  scene rendered pure white. Rescaled to 3.2 / 5.0 / 1.05, omni shadows off.
- Every `albedo_color` was white. Material names, roughness and metallic survived, but the colours
  lived in Blender procedural node graphs that glTF cannot export - so there was nothing to bake.
  The palette from section 3 is reapplied by material name with narrow-band triplanar noise.

**Found by running the game, not by the tests:** the `heal` action was missing from the input map.
The earlier text insert into `project.godot` landed it under `[input_devices]`, because Godot
reorders sections when it rewrites that file. The tests called `start_heal()` directly and never
touched the binding. Added properly via `ProjectSettings` (`tools/add_heal_action.gd`).

Suites: greybox 32, combat **68**, retarget PASS.

## 12. Playtest round 3 — fixes

**Walk looked off: it was my clamp.** `locomotion_speed_range` was 0.7-1.8, which was too tight for
clips authored far slower than the tuning, so the feet slid: walk +13 %, sprint +17 %, strafe +40 %.
Widened to 0.6-3.2, so nothing clamps and slide is zero. The trade is playback rate - strafe now runs
at 3.01x, which is a hurried stride. Slower movement speeds (walk ~1.4, run ~3.8, strafe ~1.5) would
put every clip near 1.3x; that is a feel call, not mine to make. `tools/check_stride.gd` prints the
trade-off.

**Second walk problem: moonwalking again.** Locked on and backing away, the forward walk clip played.
There is no backward locomotion clip, so `walk_rev` / `run_rev` play the same clips in reverse.
Unlocked is unaffected - the body turns to face its direction of travel.

**Flask readout** was not a bug: it was pips (`****` held, `-` spent) by design, and it read badly.
Now `Flask 3 / 4`.

Suites: greybox 32, combat **79**, retarget PASS.

## 13. Documentation

Three documents under `game/docs/`, written so the project can be resumed with no prior context:

| File | What | Lines |
|---|---|---|
| `RESUME.md` | **Start here.** Orientation, every command, architecture diagram, both state machines, the combat pipeline, the full animation pipeline with the reasoning behind each technique, colosseum import, testing approach, gotchas, a tuning snapshot, a prioritised next-steps list, and a decision log explaining why things are as they are. | 422 |
| `API.md` | Every script, class, signal, enum, constant, exported property and function with its doc comment. **Generated from source** by `tools/gen_api_reference.gd`, so it cannot drift. Re-run it after changing any script. | 857 |
| `GODOT_REFERENCE.md` | Condensed reference: layout, script roles, layers, pipeline summary, tool table. | 231 |

Current state at time of writing: greybox 32 checks, combat 79 checks, retarget PASS, 18 clips in
the library, 14 gameplay scripts, 15 tools, 4 attack definitions.
