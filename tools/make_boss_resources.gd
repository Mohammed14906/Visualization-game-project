@tool
extends EditorScript

## One-shot generator. Open this file in the Script editor and press
## Ctrl+Shift+X (File > Run). It writes the boss's AnimConfig and its two
## AttackDefs into res://resources/boss/. Running it again overwrites them, so
## once you start tuning, edit the .tres files in the Inspector and stop
## running this.

const OUT_DIR := "res://resources/boss/"

## Placeholder: the knight's own clips, so the boss moves on day one. When the
## real boss library exists, change LIBRARY and the right-hand clip names.
## (The AnimationDriver plays "<its library_name>/<clip>", so the driver's
## library_name has to match the library the clips live in.)
const LIBRARY := &"knight"
const CLIPS := {
	"idle": "great sword idle",
	"walk": "great sword walk",
	"attack_overhead": "great sword attack",
	"attack_sweep": "great sword slash",
	"stagger": "great sword impact (2)",
	"death": "two handed sword death",
}

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_DIR)

	var cfg := AnimConfig.new()
	cfg.library = LIBRARY
	cfg.clips = CLIPS.duplicate()
	_save(cfg, "boss_anim.tres")

	# Order matters in Boss.attacks: index 0 is the short-reach attack
	# (attack_ranges[0] = 3.2), index 1 the long-reach one (5.0).
	# Timings are x = active_start, y = active_end, z = recovery_end (seconds).
	_save(_attack(&"boss_overhead", "attack_overhead", &"HitboxOverhead",
			Vector3(0.70, 0.95, 1.80), 35.0, 35.0, 4.0, 0.8), "boss_overhead.tres")
	_save(_attack(&"boss_sweep", "attack_sweep", &"HitboxSweep",
			Vector3(0.55, 0.85, 1.50), 25.0, 25.0, 3.0, 0.4), "boss_sweep.tres")

	EditorInterface.get_resource_filesystem().scan()
	print("Boss resources written to ", OUT_DIR)

func _attack(id: StringName, anim_state: String, hitbox: StringName, t: Vector3,
		dmg: float, poise_dmg: float, knock: float, lunge: float) -> AttackDef:
	var a := AttackDef.new()
	a.id = id
	a.anim_state = anim_state
	a.hitbox_name = hitbox
	a.active_start = t.x
	a.active_end = t.y
	a.recovery_end = t.z
	# The boss never cancels or chains, but the timeline must stay valid.
	a.cancel_after = t.z
	a.combo_window_start = t.z
	a.combo_window_end = t.z
	a.damage = dmg
	a.poise_damage = poise_dmg
	a.stamina_cost = 0.0
	a.knockback = knock
	a.lunge_distance = lunge
	if not a.is_valid():
		push_error("AttackDef '%s' has an impossible timeline" % id)
	return a

func _save(res: Resource, file: String) -> void:
	var err := ResourceSaver.save(res, OUT_DIR + file)
	if err != OK:
		push_error("Could not save %s (error %d)" % [file, err])
