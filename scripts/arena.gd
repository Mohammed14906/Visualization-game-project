@tool
class_name Arena
extends Node3D

## Greybox stand-in for coloso.glb: an elliptical floor (semi-axes from the
## handoff: 40 x 20 m) ringed by a closed 6 m wall, built from segments so the
## collision matches the final ArenaWall-colonly shape.

@export var semi_x: float = 40.0
@export var semi_z: float = 20.0
@export var wall_height: float = 6.0
@export var wall_thickness: float = 1.0
@export var segments: int = 64
@export var rebuild: bool = false:
	set(v):
		rebuild = false
		if v:
			build()

func _ready() -> void:
	if get_child_count() == 0:
		build()

func build() -> void:
	for c in get_children():
		c.queue_free()
	_add_floor()
	_add_wall()
	if Engine.is_editor_hint():
		_assign_owner(self)

func _add_floor() -> void:
	var body := StaticBody3D.new()
	body.name = "ArenaFloor"
	var mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(semi_x * 2.0 + 8.0, semi_z * 2.0 + 8.0)
	mesh.mesh = plane
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.46, 0.42, 0.35)
	mat.roughness = 0.95
	mesh.material_override = mat
	body.add_child(mesh)
	var col := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(semi_x * 2.0 + 8.0, 1.0, semi_z * 2.0 + 8.0)
	col.shape = box
	col.position.y = -0.5
	body.add_child(col)
	add_child(body)

func _add_wall() -> void:
	var body := StaticBody3D.new()
	body.name = "ArenaWall"
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.38, 0.35, 0.31)
	mat.roughness = 0.9
	for i in segments:
		var a0 := TAU * float(i) / float(segments)
		var a1 := TAU * float(i + 1) / float(segments)
		var p0 := Vector3(cos(a0) * semi_x, 0.0, sin(a0) * semi_z)
		var p1 := Vector3(cos(a1) * semi_x, 0.0, sin(a1) * semi_z)
		var mid := (p0 + p1) * 0.5
		var span := p1 - p0
		var size := Vector3(span.length() + wall_thickness, wall_height, wall_thickness)

		var seg := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = size
		seg.mesh = bm
		seg.material_override = mat
		seg.position = mid + Vector3.UP * (wall_height * 0.5)
		seg.rotation.y = atan2(-span.z, span.x)
		body.add_child(seg)

		var col := CollisionShape3D.new()
		var shape := BoxShape3D.new()
		shape.size = size
		col.shape = shape
		col.position = seg.position
		col.rotation = seg.rotation
		body.add_child(col)
	add_child(body)

## Generated nodes only need an owner when built inside the editor, so that the
## scene they belong to saves them. At runtime they are throwaway children.
func _assign_owner(node: Node) -> void:
	var root: Node = get_tree().edited_scene_root if is_inside_tree() else null
	if root == null:
		return
	for c in node.get_children():
		c.owner = root
		_assign_owner(c)
