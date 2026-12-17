extends SceneTree

func _init() -> void:
	var lib: AnimationLibrary = load("res://assets/animations/great sword idle.fbx")
	print("type: %s" % lib.get_class())
	for name in lib.get_animation_list():
		var a: Animation = lib.get_animation(name)
		print("anim '%s'  %.3fs  %d tracks  loop=%d" % [name, a.length, a.get_track_count(), a.loop_mode])
		for i in mini(a.get_track_count(), 8):
			print("   %s" % a.track_get_path(i))
	quit()
