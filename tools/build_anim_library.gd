extends SceneTree

## Merges the per-file imported AnimationLibrary resources into one library
## keyed by clip name, which is what AnimConfig expects. Re-run after adding
## or re-importing a clip.

const OUT := "res://rig/knight_anims.res"
const META_OUT := "res://rig/clip_meta.tres"
const SRC_DIR := "res://assets/animations"
const TARGET := "res://assets/models/knight.glb"

func _init() -> void:
	# The Mixamo rig has full fingers; the knight has mitten hands. Tracks for
	# bones the target skeleton lacks would only log "couldn't resolve" every
	# time a clip plays, so they are dropped here.
	var target_bones := {}
	var tgt: Node = load(TARGET).instantiate()
	var skel := _find_skel(tgt)
	if skel != null:
		for i in skel.get_bone_count():
			target_bones[skel.get_bone_name(i)] = true
	tgt.free()
	var dropped := 0

	var cfg := AnimConfig.new()
	var wanted := {}
	for state in cfg.clips:
		wanted[cfg.clips[state]] = state

	var lib := AnimationLibrary.new()
	var meta := ClipMeta.new()
	var added := 0
	var stripped := 0
	var skipped: Array[String] = []

	var names: Array = wanted.keys()
	names.sort()
	for clip in names:
		var path := "%s/%s.fbx" % [SRC_DIR, clip]
		if not ResourceLoader.exists(path):
			skipped.append("%s (no file)" % clip)
			continue
		var res: Resource = load(path)
		if not (res is AnimationLibrary):
			skipped.append("%s (imported as %s, not AnimationLibrary)" % [clip, res.get_class()])
			continue
		var src: AnimationLibrary = res
		var inner: PackedStringArray = src.get_animation_list()
		if inner.is_empty():
			skipped.append("%s (no animation inside)" % clip)
			continue
		var anim: Animation = src.get_animation(inner[0]).duplicate(true)
		if not target_bones.is_empty():
			for i in range(anim.get_track_count() - 1, -1, -1):
				var bone := String(anim.track_get_path(i).get_concatenated_subnames())
				if not target_bones.has(bone):
					anim.remove_track(i)
					dropped += 1
		# Measure the root travel, then remove it. These clips were not all
		# downloaded "In Place": walk, run, strafe and every dodge carry real
		# hip translation, which fights the code-driven movement and makes the
		# body slide out of its capsule and snap back. Horizontal travel goes;
		# vertical stays, so crouches and collapses still drop.
		var travel := _horizontal_travel(anim)
		meta.length[clip] = anim.length
		meta.travel[clip] = travel
		meta.ground_speed[clip] = travel / anim.length if anim.length > 0.01 else 0.0
		if travel > 0.05:
			_strip_horizontal_root(anim)
			stripped += 1

		lib.add_animation(clip, anim)
		added += 1
		print("  %-28s %5.2fs  %3d tracks  travel %5.2fm (%4.2f m/s)  -> %s"
				% [clip, anim.length, anim.get_track_count(), travel,
				   meta.ground_speed[clip], wanted[clip]])

	var err := ResourceSaver.save(lib, OUT)
	var merr := ResourceSaver.save(meta, META_OUT)
	print("clip metadata -> %s (err=%d)" % [META_OUT, merr])
	print("root travel stripped from %d clips" % stripped)
	print("\n%d clips -> %s (err=%d), %d unmatched tracks dropped" % [added, OUT, err, dropped])
	for s in skipped:
		print("  SKIPPED %s" % s)
	quit(0 if err == OK else 1)

## Index of the Hips position track, or -1.
func _hips_track(a: Animation) -> int:
	for i in a.get_track_count():
		if a.track_get_type(i) == Animation.TYPE_POSITION_3D \
				and String(a.track_get_path(i).get_concatenated_subnames()) == "Hips":
			return i
	return -1

func _horizontal_travel(a: Animation) -> float:
	var t := _hips_track(a)
	if t < 0:
		return 0.0
	var first: Vector3 = a.position_track_interpolate(t, 0.0)
	var last: Vector3 = a.position_track_interpolate(t, a.length)
	return Vector2(last.x - first.x, last.z - first.z).length()

## Pins every Hips key to the clip's starting x/z, keeping y.
func _strip_horizontal_root(a: Animation) -> void:
	var t := _hips_track(a)
	if t < 0:
		return
	var n := a.track_get_key_count(t)
	if n == 0:
		return
	var base: Vector3 = a.track_get_key_value(t, 0)
	for k in n:
		var v: Vector3 = a.track_get_key_value(t, k)
		a.track_set_key_value(t, k, Vector3(base.x, v.y, base.z))

func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skel(c)
		if r != null:
			return r
	return null
