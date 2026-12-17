extends SceneTree
func _init() -> void:
	var root: Node = load("res://assets/models/knight.glb").instantiate()
	_walk(root, 0, root)
	quit()
func _walk(n: Node, d: int, root: Node) -> void:
	if d < 3:
		print("%s- %s (%s)  path='%s'" % ["  ".repeat(d), n.name, n.get_class(), root.get_path_to(n)])
	for c in n.get_children():
		_walk(c, d + 1, root)
