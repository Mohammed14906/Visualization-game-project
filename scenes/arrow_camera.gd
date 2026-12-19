extends Node

## Lets the arrow keys turn the camera by imitating mouse movement.
@export var look_speed: float = 600.0

func _process(delta: float) -> void:
	var direction := Vector2(
		float(Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_UP)))
	if direction == Vector2.ZERO:
		return
	var motion := InputEventMouseMotion.new()
	motion.relative = direction * look_speed * delta
	motion.screen_relative = motion.relative
	Input.parse_input_event(motion)
