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

