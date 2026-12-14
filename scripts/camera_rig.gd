class_name CameraRig
extends Node3D

@export var tuning: CombatTuning
@export var target_path: NodePath                 ## the player
@export var lockon_group: StringName = &"enemy"

var lock_target: Node3D = null

var _target: Node3D
var _yaw: float = 0.0
var _pitch: float = -0.15
var _arm: SpringArm3D

func _ready() -> void:
	if tuning == null:
		tuning = CombatTuning.new()
	_target = get_node_or_null(target_path) as Node3D
	_arm = $SpringArm3D
	_arm.spring_length = tuning.cam_distance
	top_level = true
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if lock_target == null:
			_yaw -= event.relative.x * tuning.cam_sensitivity
			_pitch = clampf(_pitch - event.relative.y * tuning.cam_sensitivity,
					tuning.cam_pitch_min, tuning.cam_pitch_max)
	elif event.is_action_pressed("lock_on"):
		_toggle_lock()
	elif event.is_action_pressed("ui_cancel"):
		# First Esc hands the mouse back, a second one quits. Running from the
		# editor, F8 stops the scene as usual.
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			get_tree().quit()

func _physics_process(delta: float) -> void:
	if _target == null:
		return
	# Drop the lock if the target dies or walks out of range.
	if lock_target != null and (not is_instance_valid(lock_target)
			or _target.global_position.distance_to(lock_target.global_position) > tuning.lockon_range * 1.3):
		_set_lock(null)

	var pivot := _target.global_position + Vector3.UP * tuning.cam_height
	global_position = global_position.lerp(pivot, clampf(tuning.cam_follow_lag * delta, 0.0, 1.0))

	if lock_target != null:
		var to_target := lock_target.global_position - _target.global_position
		to_target.y = 0.0
		if to_target.length_squared() > 0.0001:
			var want := atan2(-to_target.x, -to_target.z)
			_yaw = lerp_angle(_yaw, want, clampf(tuning.lockon_turn_speed * delta, 0.0, 1.0))
		var flat := _target.global_position.distance_to(lock_target.global_position)
		_pitch = lerp(_pitch, clampf(-atan2(tuning.lockon_height_bias, maxf(flat, 0.5)), tuning.cam_pitch_min, 0.0),
				clampf(6.0 * delta, 0.0, 1.0))
	rotation = Vector3(_pitch, _yaw, 0.0)

# --- lock-on -----------------------------------------------------------

func _toggle_lock() -> void:
	_set_lock(null if lock_target != null else _find_target())

func _set_lock(t: Node3D) -> void:
	lock_target = t
	if _target != null and "lock_target" in _target:
		_target.lock_target = t

## Nearest enemy in range, weighted toward the centre of the screen.
func _find_target() -> Node3D:
	if _target == null:
		return null
	var best: Node3D = null
	var best_score := -INF
	var view := -global_basis.z
	view.y = 0.0
	view = view.normalized()
	for node in get_tree().get_nodes_in_group(lockon_group):
		var n := node as Node3D
		if n == null or not is_instance_valid(n):
			continue
		if "is_dead" in n and n.is_dead:
			continue
		var to := n.global_position - _target.global_position
		var dist := to.length()
		if dist > tuning.lockon_range:
			continue
		to.y = 0.0
		var facing := view.dot(to.normalized())
		# Targets must be roughly on screen, except very close ones: a boss
		# two metres behind you should still be grabbable.
		if facing < -0.2 and dist > tuning.lockon_close_range:
			continue
		var score := facing * 2.0 - dist / tuning.lockon_range
		if score > best_score:
			best_score = score
			best = n
	return best
