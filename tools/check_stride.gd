extends SceneTree
func _init() -> void:
	var meta: ClipMeta = load("res://rig/clip_meta.tres")
	var t: CombatTuning = load("res://resources/combat_tuning.tres")
	var clamp_hi := 1.8
	for pair in [["great sword walk", t.walk_speed, "walk"],
				 ["great sword run", t.run_speed, "sprint"],
				 ["great sword strafe", t.strafe_speed, "strafe"]]:
		var authored: float = meta.speed_of(pair[0])
		var moving: float = pair[1]
		var want: float = moving / authored
		var got: float = minf(want, clamp_hi)
		var ground: float = authored * got
		print("%-8s body %.2f m/s, clip %.2f m/s -> needs %.2fx, clamped %.2fx = %.2f m/s, slide %+.0f%%"
				% [pair[2], moving, authored, want, got, ground, 100.0 * (moving - ground) / moving])
	quit()
