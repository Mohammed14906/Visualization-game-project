extends SceneTree
func _init() -> void:
	var root: Node = load("res://assets/models/coloso.glb").instantiate()
	var seen := {}
	for m in root.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat == null:
				seen["<null>"] = seen.get("<null>", 0) + 1
				continue
			var key: String = mat.resource_name if mat.resource_name != "" else "<unnamed>"
			if not seen.has(key):
				var desc := key
				if mat is StandardMaterial3D:
					var sm := mat as StandardMaterial3D
					desc += "  albedo=%s metal=%.2f rough=%.2f" % [sm.albedo_color, sm.metallic, sm.roughness]
				seen[key] = 0
				print(desc)
			seen[key] = seen[key] + 1
	print("\n%d distinct materials" % seen.size())
	quit()
