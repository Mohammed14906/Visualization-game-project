## A weapon's damaging volume. Off by default; the attack state machine opens it
## for the active window only. Each activation can hit a given victim once.
##
## For the greybox this sits in front of the capsule. When the knight comes in,
## re-parent it under a BoneAttachment3D on the sword bone — nothing else changes.
class_name Hitbox
extends Area3D

signal hit_landed(victim: Node, info: DamageInfo)

@export var debug_draw: bool = true

var _info: DamageInfo = null
var _already_hit: Array[int] = []
var _debug_mesh: MeshInstance3D

func _ready() -> void:
	monitoring = false
	monitorable = false
	area_entered.connect(_on_area_entered)
	if debug_draw:
		_build_debug_mesh()

func is_active() -> bool:
	return monitoring

func activate(info: DamageInfo) -> void:
	_info = info
	_already_hit.clear()
	monitoring = true
	if _debug_mesh != null:
		_debug_mesh.visible = true
	# Catch victims already standing inside the volume: area_entered will not
	# fire for them, which is how an attack started point-blank whiffs.
	call_deferred("_sweep_overlaps")

func deactivate() -> void:
	monitoring = false
	_info = null
	if _debug_mesh != null:
		_debug_mesh.visible = false

func _sweep_overlaps() -> void:
	if not monitoring:
		return
	for a in get_overlapping_areas():
		_on_area_entered(a)

func _on_area_entered(area: Area3D) -> void:
	if not monitoring or _info == null:
		return
	var hurt := area as Hurtbox
	if hurt == null:
		return
	var victim := hurt.get_body()
	if victim == null or victim == _info.source:
		return
	var key := victim.get_instance_id()
	if key in _already_hit:
		return
	_already_hit.append(key)
	if hurt.take_hit(_info):
		hit_landed.emit(victim, _info)

func _build_debug_mesh() -> void:
	var shape_node := get_node_or_null("CollisionShape3D") as CollisionShape3D
	if shape_node == null or shape_node.shape == null:
		return
	var mesh := MeshInstance3D.new()
	mesh.name = "DebugVolume"
	if shape_node.shape is BoxShape3D:
		var bm := BoxMesh.new()
		bm.size = (shape_node.shape as BoxShape3D).size
		mesh.mesh = bm
	elif shape_node.shape is SphereShape3D:
		var sm := SphereMesh.new()
		sm.radius = (shape_node.shape as SphereShape3D).radius
		sm.height = sm.radius * 2.0
		mesh.mesh = sm
	else:
		return
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(1.0, 0.25, 0.2, 0.18)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.material_override = mat
	mesh.transform = shape_node.transform
	mesh.visible = false
	add_child(mesh)
	_debug_mesh = mesh
