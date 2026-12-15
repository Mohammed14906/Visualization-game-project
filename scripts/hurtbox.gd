## The volume that can be struck. Always on; it defers the decision about
## whether the hit counts (i-frames, death) to the body that owns it.
class_name Hurtbox
extends Area3D

@export var body_path: NodePath = ^".."

func _ready() -> void:
	monitoring = false   ## hitboxes do the looking
	monitorable = true

func get_body() -> Node3D:
	return get_node_or_null(body_path) as Node3D

## Returns true if the hit actually landed (false = ignored, e.g. i-frames).
func take_hit(info: DamageInfo) -> bool:
	var body := get_body()
	if body == null or not body.has_method("apply_damage"):
		return false
	return body.apply_damage(info)
