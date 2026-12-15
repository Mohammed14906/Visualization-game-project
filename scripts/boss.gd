class_name Boss
extends CharacterBody3D

## Greybox boss. Chases the player, and when in range and off cooldown picks
## one of its attacks by distance. Attack timing comes entirely from AttackDef
## resources, so the windows can be matched to real clips without touching this.

signal health_changed(current: float, maximum: float)
signal poise_broken
signal attack_started(attack: AttackDef)
signal died

enum State { IDLE, CHASE, ATTACK, STAGGER, DEAD }

@export var max_health: float = 600.0
@export var max_poise: float = 60.0
@export var poise_regen_delay: float = 3.0
@export var stagger_duration: float = 1.6
@export var move_speed: float = 2.6
@export var turn_speed: float = 3.0
@export var attack_turn_speed: float = 1.4     ## how hard it can track mid-windup
@export var keep_distance: float = 2.6
@export var aggro_range: float = 30.0
@export var attack_cooldown: float = 1.8
@export var gravity: float = 22.0
@export var target_group: StringName = &"player"
@export var hitbox_path: NodePath = ^"Hitbox"
@export var attacks: Array[AttackDef] = []
## Max distance at which each attack in `attacks` may be chosen, same order.
@export var attack_ranges: Array[float] = [3.2, 5.0]
## Node that takes the hit squash. Falls back to a child named Body (greybox).
@export var squash_path: NodePath = ^"Model"

var state: State = State.IDLE
var state_time: float = 0.0
var health: float = 0.0
var poise: float = 0.0
var is_dead: bool = false
var current_attack: AttackDef = null

var _target: Node3D
var _hitbox: Hitbox
var _cooldown: float = 0.0
var _poise_block: float = 0.0
var _hitbox_open: bool = false
var _attack_dir: Vector3 = Vector3.FORWARD
var _home: Vector3
var _squash_node: Node3D
var _squash_base: Vector3 = Vector3.ONE
var _squash_tween: Tween

func _ready() -> void:
	health = max_health
	_home = global_position
	add_to_group("enemy")
	_hitbox = get_node_or_null(hitbox_path) as Hitbox
	_squash_node = get_node_or_null(squash_path) as Node3D
	if _squash_node == null:
		_squash_node = get_node_or_null("Body") as Node3D
	if _squash_node != null:
		_squash_base = _squash_node.scale
	for a in attacks:
		if a != null and not a.is_valid():
			push_error("Boss AttackDef '%s' has an impossible timeline" % a.id)
	health_changed.emit(health, max_health)

func _physics_process(delta: float) -> void:
	state_time += delta
	_cooldown = maxf(_cooldown - delta, 0.0)
	_tick_poise(delta)

	if not is_on_floor():
		velocity.y = maxf(velocity.y - gravity * delta, -40.0)
	else:
		velocity.y = maxf(velocity.y, -0.1)

	match state:
		State.DEAD:
			_brake(delta)
		State.STAGGER:
			_brake(delta)
			if state_time >= stagger_duration:
				_set_state(State.CHASE)
		State.ATTACK:
			_process_attack(delta)
		_:
			_process_chase(delta)
	move_and_slide()

func _brake(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 12.0 * delta)
	velocity.z = move_toward(velocity.z, 0.0, 12.0 * delta)

func _acquire() -> void:
	if _target == null or not is_instance_valid(_target):
		_target = get_tree().get_first_node_in_group(target_group) as Node3D

func _distance_to_target() -> float:
	if _target == null:
		return INF
	var to := _target.global_position - global_position
	to.y = 0.0
	return to.length()

func _face_target(delta: float, rate: float) -> void:
	if _target == null:
		return
	var to := _target.global_position - global_position
	to.y = 0.0
	if to.length_squared() > 0.0001:
		rotation.y = lerp_angle(rotation.y, atan2(to.x, to.z), clampf(rate * delta, 0.0, 1.0))

# --- chase ---------------------------------------------------------------

func _process_chase(delta: float) -> void:
	_acquire()
	if _target == null:
		_brake(delta)
		return
	if "state" in _target and _target.state == Player.State.DEAD:
		_brake(delta)
		return

	var dist := _distance_to_target()
	_face_target(delta, turn_speed)

	if dist < aggro_range and _cooldown <= 0.0:
		var pick := _choose_attack(dist)
		if pick >= 0:
			_begin_attack(pick)
			return

	if dist < aggro_range and dist > keep_distance:
		var to := _target.global_position - global_position
		to.y = 0.0
		var dir := to.normalized()
		velocity.x = dir.x * move_speed
		velocity.z = dir.z * move_speed
		if state != State.CHASE:
			_set_state(State.CHASE)
	else:
		_brake(delta)
		if state != State.IDLE and dist >= aggro_range:
			_set_state(State.IDLE)

## Shortest-range attack that still reaches; -1 when nothing is in range.
func _choose_attack(dist: float) -> int:
	var best := -1
	var best_range := INF
	for i in attacks.size():
		if attacks[i] == null:
			continue
		var r: float = attack_ranges[i] if i < attack_ranges.size() else 3.0
		if dist <= r and r < best_range:
			best = i
			best_range = r
	return best

# --- attacking -------------------------------------------------------------

func _begin_attack(index: int) -> void:
	current_attack = attacks[index]
	_hitbox = _hitbox_for(current_attack)
	_hitbox_open = false
	var to := (_target.global_position - global_position) if _target != null else Vector3.FORWARD
	to.y = 0.0
	_attack_dir = to.normalized() if to.length_squared() > 0.0001 else Vector3.FORWARD
	_set_state(State.ATTACK)
	attack_started.emit(current_attack)

func _process_attack(delta: float) -> void:
	var a := current_attack
	if a == null:
		_set_state(State.CHASE)
		return

	# Tracks the player during the telegraph, then commits.
	if state_time < a.active_start:
		_face_target(delta, attack_turn_speed)
		if a.lunge_distance > 0.0 and a.active_start > 0.0:
			var speed := a.lunge_distance / a.active_start
			velocity.x = _attack_dir.x * speed
			velocity.z = _attack_dir.z * speed
	else:
		_brake(delta)

	if _hitbox != null:
		var open := state_time >= a.active_start and state_time < a.active_end
		if open and not _hitbox_open:
			_hitbox.activate(DamageInfo.make(a, self))
			_hitbox_open = true
		elif not open and _hitbox_open:
			_hitbox.deactivate()
			_hitbox_open = false

	if state_time >= a.recovery_end:
		_close_hitbox()
		current_attack = null
		_cooldown = attack_cooldown
		_set_state(State.CHASE)

## Each attack may name its own volume, so a chop and a sweep do not share one
## oversized box. Falls back to hitbox_path when the name matches nothing.
func _hitbox_for(a: AttackDef) -> Hitbox:
	if a != null and a.hitbox_name != &"":
		var found := find_child(String(a.hitbox_name), true, false)
		if found is Hitbox:
			return found
	return get_node_or_null(hitbox_path) as Hitbox

func _close_hitbox() -> void:
	for c in find_children("*", "Hitbox", true, false):
		(c as Hitbox).deactivate()
	_hitbox_open = false

# --- damage ------------------------------------------------------------------

func _tick_poise(delta: float) -> void:
	_poise_block = maxf(_poise_block - delta, 0.0)
	if _poise_block <= 0.0 and poise > 0.0:
		poise = 0.0

func apply_damage(info: DamageInfo) -> bool:
	if is_dead:
		return false
	health = maxf(health - info.amount, 0.0)
	_squash()
	health_changed.emit(health, max_health)
	if health <= 0.0:
		is_dead = true
		_close_hitbox()
		current_attack = null
		_set_state(State.DEAD)
		died.emit()
		return true

	poise += info.poise_damage
	_poise_block = poise_regen_delay
	if poise >= max_poise:
		poise = 0.0
		_close_hitbox()
		current_attack = null
		_set_state(State.STAGGER)
		poise_broken.emit()
	return true

## Quick squash on hit. Relative to the node's own scale, so a Model scaled up
## for a big boss does not snap back to 1.
func _squash() -> void:
	if _squash_node == null:
		return
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	_squash_node.scale = _squash_base * Vector3(1.25, 0.8, 1.25)
	_squash_tween = create_tween()
	_squash_tween.tween_property(_squash_node, "scale", _squash_base, 0.2)

func take_damage(amount: float, source: Node3D = null) -> bool:
	var info := DamageInfo.new()
	info.amount = amount
	info.source = source
	return apply_damage(info)

func reset(at: Vector3 = Vector3.INF) -> void:
	_close_hitbox()
	global_position = _home if at == Vector3.INF else at
	velocity = Vector3.ZERO
	health = max_health
	poise = 0.0
	is_dead = false
	current_attack = null
	_cooldown = 0.0
	_poise_block = 0.0
	_target = null
	if _squash_tween != null and _squash_tween.is_valid():
		_squash_tween.kill()
	if _squash_node != null:
		_squash_node.scale = _squash_base
	_set_state(State.IDLE)
	health_changed.emit(health, max_health)

func _set_state(next: State) -> void:
	state = next
	state_time = 0.0

func state_name() -> String:
	return State.keys()[state]
