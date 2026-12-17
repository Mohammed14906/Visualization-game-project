extends SceneTree

func _init() -> void:
	var path := "res://assets/animations/great sword idle.fbx"
	var scene: Node = load(path).instantiate()
	print("root: %s (%s)" % [scene.name, scene.get_class()])
	_walk(scene, 0)
	var skel := _find_skeleton(scene)
	if skel != null:
		print("\nskeleton path from root: %s" % scene.get_path_to(skel))
		print("bone count: %d" % skel.get_bone_count())
		for i in mini(skel.get_bone_count(), 60):
			print("  %d %s" % [i, skel.get_bone_name(i)])
	var ap := _find_player(scene)
	if ap != null:
		print("\nAnimationPlayer: %s" % scene.get_path_to(ap))
		for l in ap.get_animation_library_list():
			print("  library '%s'" % l)
			for a in ap.get_animation_library(l).get_animation_list():
				var anim := ap.get_animation_library(l).get_animation(a)
				print("    '%s'  %.3fs  %d tracks" % [a, anim.length, anim.get_track_count()])
	print("\nprofile bones:")
	var prof := SkeletonProfileHumanoid.new()
	var names: Array[String] = []
	for i in prof.bone_size:
		names.append(prof.get_bone_name(i))
	print("  %d: %s" % [names.size(), ", ".join(names)])
	quit()

func _walk(n: Node, d: int) -> void:
	print("%s- %s (%s)" % ["  ".repeat(d), n.name, n.get_class()])
	for c in n.get_children():
		_walk(c, d + 1)

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null

func _find_player(n: Node) -> AnimationPlayer:
	if n is AnimationPlayer:
		return n
	for c in n.get_children():
		var r := _find_player(c)
		if r != null:
			return r
	return null
