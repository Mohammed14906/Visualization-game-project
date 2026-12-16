extends SceneTree

## Proves the retarget worked end to end: the imported clips must actually move
## the knight's bones, and every track must resolve against its skeleton.

func _init() -> void:
	var root: Node = load("res://assets/models/knight.glb").instantiate()
	get_root().add_child(root)
	var skel := _find_skel(root)
	print("skeleton node: '%s'  unique=%s  bones=%d"
			% [skel.name, skel.unique_name_in_owner, skel.get_bone_count()])
	print("first bones: %s" % ", ".join(_first_bones(skel, 8)))

	var lib: AnimationLibrary = load("res://rig/knight_anims.res")
	var ap := AnimationPlayer.new()
	root.add_child(ap)
	ap.root_node = ap.get_path_to(root)
	ap.add_animation_library("knight", lib)

	var fails := 0
	var checked := 0
	for clip in lib.get_animation_list():
		var anim: Animation = lib.get_animation(clip)
		# Every track must name a bone this skeleton actually has.
		var bad: Array[String] = []
		for i in anim.get_track_count():
			var p := anim.track_get_path(i)
			var bone := String(p.get_concatenated_subnames())
			if skel.find_bone(bone) == -1:
				bad.append(bone)
		checked += 1
		if not bad.is_empty():
			fails += 1
			print("  FAIL %-26s %d unresolved: %s" % [clip, bad.size(), ", ".join(bad)])

	# And the pose must actually change when a clip plays.
	var rest := skel.get_bone_pose_rotation(skel.find_bone("RightUpperArm"))
	ap.play("knight/great sword slash")
	ap.seek(0.6, true)
	var posed := skel.get_bone_pose_rotation(skel.find_bone("RightUpperArm"))
	var moved := rest.angle_to(posed)
	print("\nRightUpperArm moved %.1f deg at t=0.6s of the slash" % rad_to_deg(moved))

	print("%d clips checked, %d with unresolved tracks" % [checked, fails])
	var ok := fails == 0 and moved > 0.05
	print("RESULT: %s" % ("PASS" if ok else "FAIL"))
	quit(0 if ok else 1)

func _first_bones(s: Skeleton3D, n: int) -> Array[String]:
	var out: Array[String] = []
	for i in mini(n, s.get_bone_count()):
		out.append(s.get_bone_name(i))
	return out

func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skel(c)
		if r != null:
			return r
	return null
