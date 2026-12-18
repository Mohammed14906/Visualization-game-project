extends SceneTree
func _init() -> void:
	var root: Node = load("res://assets/models/coloso.glb").instantiate()
	var counts := {}
	var lights := 0
	var cols: Array[String] = []
	var tris := 0
	_walk(root, counts, cols)
	for c in root.get_children():
		print("- %s (%s)" % [c.name, c.get_class()])
	print("\nnode class counts: %s" % counts)
	print("collision-ish nodes (%d): %s" % [cols.size(), ", ".join(cols)])
	var aabb := _bounds(root)
	print("bounds: pos %s size %s" % [aabb.position, aabb.size])
	quit()

func _walk(n: Node, counts: Dictionary, cols: Array[String]) -> void:
	counts[n.get_class()] = counts.get(n.get_class(), 0) + 1
	var low := n.name.to_lower()
	if "colonly" in low or n is StaticBody3D or n is CollisionShape3D:
		if cols.size() < 24:
			cols.append("%s(%s)" % [n.name, n.get_class()])
	for c in n.get_children():
		_walk(c, counts, cols)

func _bounds(n: Node) -> AABB:
	var out := AABB()
	var first := true
	for m in n.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		var a := mi.global_transform * mi.get_aabb() if mi.is_inside_tree() else mi.transform * mi.get_aabb()
		if first:
			out = a
			first = false
		else:
			out = out.merge(a)
	return out
