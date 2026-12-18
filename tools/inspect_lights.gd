extends SceneTree
func _init() -> void:
	var root: Node = load("res://assets/models/coloso.glb").instantiate()
	for l in root.find_children("*", "Light3D", true, false):
		var li := l as Light3D
		var extra := ""
		if li is OmniLight3D:
			extra = " range=%.1f" % (li as OmniLight3D).omni_range
		print("%-28s %-18s energy=%.2f color=%s%s"
				% [li.name, li.get_class(), li.light_energy, li.light_color, extra])
	quit()
