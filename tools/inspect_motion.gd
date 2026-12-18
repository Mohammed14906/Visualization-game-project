extends SceneTree

## Where is the actual movement inside a clip? Samples the Hips track and
## reports displacement per slice, so a dodge can be trimmed to its burst
## instead of being squeezed whole.

const CLIPS := ["Standing Dodge Forward", "Standing Dodge Backward",
	"Standing Dodge Left", "Standing Dodge Right",
	"great sword idle", "great sword walk", "great sword run",
	"great sword strafe", "great sword slash", "great sword slash (2)",
	"great sword attack", "great sword impact", "great sword impact (2)",
	"two handed sword death", "great sword power up", "great sword blocking",
	"great sword turn"]

func _init() -> void:
	var lib: AnimationLibrary = load("res://rig/knight_anims.res")
	for name in CLIPS:
		if not lib.has_animation(name):
			continue
		var a: Animation = lib.get_animation(name)
		var hips := -1
		for i in a.get_track_count():
			if String(a.track_get_path(i).get_concatenated_subnames()) == "Hips" \
					and a.track_get_type(i) == Animation.TYPE_POSITION_3D:
				hips = i
				break
		print("%-26s len=%.2fs" % [name, a.length])
		if hips < 0:
			print("   no Hips position track (clip is in place)")
			continue
		var steps := 4
		var prev: Vector3 = a.position_track_interpolate(hips, 0.0)
		var first: Vector3 = prev
		var total := 0.0
		for i in range(1, steps + 1):
			var t := a.length * float(i) / float(steps)
			var p: Vector3 = a.position_track_interpolate(hips, t)
			var d := (p - prev).length()
			total += d
			pass
			prev = p
		var net_h := Vector2(prev.x - first.x, prev.z - first.z).length()
		print("   net horizontal travel %.3f m  %s"
				% [net_h, "<-- TRAVELS" if net_h > 0.2 else "in place"])
	quit()
