class_name Player
extends CharacterBody3D

signal stamina_changed(current: float, maximum: float)
signal health_changed(current: float, maximum: float)
signal poise_broken
signal heal_changed(charges: int, maximum: int)
signal healed(amount: float)
signal attack_started(attack: AttackDef)
signal hit_landed(victim: Node, info: DamageInfo)
signal died

enum State { MOVE, ROLL, ATTACK, HEAL, HIT, STAGGER, DEAD }

@export var tuning: CombatTuning
@export var anim: AnimConfig
@export var camera_rig_path: NodePath
@export var mesh_path: NodePath = ^"Model"
@export var hitbox_path: NodePath = ^"Model/Hitbox"
## Combo chain, in order. Each entry is an AttackDef resource.
@export var attacks: Array[AttackDef] = []

var state: State = State.MOVE
var state_time: float = 0.0
var invulnerable: bool = false
var stamina: float = 0.0
var health: float = 0.0
var poise: float = 0.0            ## poise damage accumulated, not remaining
var lock_target: Node3D = null
var dodge_anim_state: String = "dodge_forward"
var current_attack: AttackDef = null
var heal_charges: int = 0

var _regen_block: float = 0.0
var _poise_block: float = 0.0
var _roll_dir: Vector3 = Vector3.FORWARD
var _input_locked_until: float = 0.0
var _camera_rig: Node3D
var _model: Node3D
var _hitbox: Hitbox
var _attack_index: int = -1
var _hitbox_open: bool = false
var _buffered_attack_at: float = -1.0
var _attack_dir: Vector3 = Vector3.FORWARD
var _heal_applied: bool = false

func _ready() -> void:
	if tuning == null:
		tuning = CombatTuning.new()
	if anim == null:
		anim = AnimConfig.new()
	stamina = tuning.stamina_max
	health = tuning.player_health
	heal_charges = tuning.heal_charges
	_camera_rig = get_node_or_null(camera_rig_path) as Node3D
	_model = get_node_or_null(mesh_path) as Node3D
	_hitbox = get_node_or_null(hitbox_path) as Hitbox
	if _hitbox != null:
		_hitbox.hit_landed.connect(func(v, i): hit_landed.emit(v, i))
	for a in attacks:
		if a != null and not a.is_valid():
			push_error("AttackDef '%s' has an impossible timeline" % a.id)
	stamina_changed.emit(stamina, tuning.stamina_max)
	health_changed.emit(health, tuning.player_health)

func _physics_process(delta: float) -> void:
	state_time += delta
	_tick_stamina(delta)
	_tick_poise(delta)
	match state:
		State.MOVE:
			_process_move(delta)
		State.ROLL:
			_process_roll(delta)
		State.ATTACK:
			_process_attack(delta)
		State.HEAL:
			_process_heal(delta)
		State.STAGGER:
			_apply_gravity(delta)
			velocity.x = move_toward(velocity.x, 0.0, tuning.deceleration * delta)
			velocity.z = move_toward(velocity.z, 0.0, tuning.deceleration * delta)
			if state_time >= tuning.stagger_duration:
				_set_state(State.MOVE)
		State.HIT:
			if state_time >= tuning.hit_stun:
				_set_state(State.MOVE)
			_apply_gravity(delta)
			velocity.x = move_toward(velocity.x, 0.0, tuning.deceleration * delta)
			velocity.z = move_toward(velocity.z, 0.0, tuning.deceleration * delta)
		State.DEAD:
			_apply_gravity(delta)
			velocity.x = 0.0
			velocity.z = 0.0
	move_and_slide()

# --- input -------------------------------------------------------------

## Raw WASD as a camera-relative world direction on the XZ plane.
func _wish_direction() -> Vector3:
	var raw := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	if raw.length_squared() < 0.0025:
		return Vector3.ZERO
	var basis_node: Node3D = _camera_rig if _camera_rig != null else self
	var fwd := -basis_node.global_basis.z
	var right := basis_node.global_basis.x
	fwd.y = 0.0
	right.y = 0.0
	return (right * raw.x + fwd * -raw.y).normalized()

func _accepting_input() -> bool:
	return state == State.MOVE and state_time >= 0.0 and Time.get_ticks_msec() / 1000.0 >= _input_locked_until

# --- movement ----------------------------------------------------------

func _process_move(delta: float) -> void:
	_apply_gravity(delta)
	var dir := _wish_direction()
	var sprinting := Input.is_action_pressed("sprint") and dir != Vector3.ZERO and stamina > 0.0
	var speed := tuning.walk_speed
	if lock_target != null and not sprinting:
		speed = tuning.strafe_speed
	if sprinting:
		speed = tuning.run_speed
		_spend_stamina(tuning.sprint_drain * delta, false)

	var target := dir * speed
	var rate := tuning.acceleration if dir != Vector3.ZERO else tuning.deceleration
	velocity.x = move_toward(velocity.x, target.x, rate * delta)
	velocity.z = move_toward(velocity.z, target.z, rate * delta)
	_face(dir, delta)

	if Input.is_action_just_pressed("dodge") and _accepting_input():
		_start_roll(dir)
		return
	if Input.is_action_just_pressed("attack_light") and _accepting_input():
		_start_attack(0)
		return
	if Input.is_action_just_pressed("heal") and _accepting_input():
		start_heal()

## Model yaw: toward the target while locked on, toward motion otherwise.
func _face(dir: Vector3, delta: float) -> void:
	if _model == null:
		return
	var look := dir
	var rate := tuning.turn_speed
	if lock_target != null:
		look = lock_target.global_position - global_position
		look.y = 0.0
		rate = tuning.lockon_turn_speed
	if look.length_squared() < 0.0001:
		return
	var want := atan2(look.x, look.z)
	_model.rotation.y = lerp_angle(_model.rotation.y, want, clampf(rate * delta, 0.0, 1.0))

func _apply_gravity(delta: float) -> void:
	if is_on_floor():
		velocity.y = maxf(velocity.y, -0.1)
	else:
		velocity.y = maxf(velocity.y - tuning.gravity * delta, -tuning.terminal_velocity)

# --- roll --------------------------------------------------------------

func _start_roll(dir: Vector3) -> void:
	if not _spend_stamina(tuning.roll_stamina, true):
		return
	_roll_dir = dir
	if _roll_dir == Vector3.ZERO:
		# Neutral input: back-step away from the target, else straight back.
		if lock_target != null:
			var away := global_position - lock_target.global_position
			away.y = 0.0
			_roll_dir = away.normalized()
		else:
			_roll_dir = -(_model.global_basis.z if _model != null else global_basis.z)
			_roll_dir.y = 0.0
			_roll_dir = _roll_dir.normalized()
	# Locked on, the body keeps facing the target and the dodge is directional;
	# free, the body turns into the dodge so the forward clip always fits.
	if lock_target != null:
		var fwd := lock_target.global_position - global_position
		fwd.y = 0.0
		var yaw := atan2(fwd.x, fwd.z) if fwd.length_squared() > 0.0001 else 0.0
		# Express the dodge in the body's frame: +z forward, +x right.
		var body_fwd := Vector3(sin(yaw), 0.0, cos(yaw))
		var body_right := Vector3(cos(yaw), 0.0, -sin(yaw))
		dodge_anim_state = anim.dodge_state(
				Vector3(_roll_dir.dot(body_right), 0.0, _roll_dir.dot(body_fwd)))
		if _model != null:
			_model.rotation.y = yaw
	else:
		dodge_anim_state = "dodge_forward"
		if _model != null:
			_model.rotation.y = atan2(_roll_dir.x, _roll_dir.z)
	_set_state(State.ROLL)

func _process_roll(delta: float) -> void:
	_apply_gravity(delta)
	var t: float = clampf(state_time / tuning.roll_duration, 0.0, 1.0)
	# Ease-out speed curve: fast launch, settles into the recovery.
	var speed := (tuning.roll_distance / tuning.roll_duration) * (1.0 - t) * 2.0
	velocity.x = _roll_dir.x * speed
	velocity.z = _roll_dir.z * speed
	invulnerable = state_time >= tuning.roll_iframe_start and state_time <= tuning.roll_iframe_end
	if Input.is_action_just_pressed("attack_light"):
		_buffered_attack_at = _now()
	if state_time >= tuning.roll_duration:
		invulnerable = false
		_input_locked_until = Time.get_ticks_msec() / 1000.0 + tuning.roll_recovery
		_set_state(State.MOVE)

# --- attacks -----------------------------------------------------------

func _now() -> float:
	return Time.get_ticks_msec() / 1000.0

func _start_attack(index: int) -> bool:
	if index < 0 or index >= attacks.size():
		return false
	var a: AttackDef = attacks[index]
	if a == null or not _spend_stamina(a.stamina_cost, true):
		return false
	_attack_index = index
	current_attack = a
	if _hitbox != null:
		_hitbox.deactivate()
	_hitbox = _hitbox_for(a)
	_hitbox = _hitbox_for(a)
	_buffered_attack_at = -1.0
	_hitbox_open = false
	var face := -(_model.global_basis.z if _model != null else global_basis.z)
	if lock_target != null:
		face = lock_target.global_position - global_position
	face.y = 0.0
	_attack_dir = face.normalized() if face.length_squared() > 0.0001 else Vector3.FORWARD
	if _model != null:
		_model.rotation.y = atan2(_attack_dir.x, _attack_dir.z)
	_set_state(State.ATTACK)
	attack_started.emit(a)
	return true

func _process_attack(delta: float) -> void:
	_apply_gravity(delta)
	var a := current_attack
	if a == null:
		_set_state(State.MOVE)
		return

	# Lunge is spent over the windup, then the feet stop.
	if state_time < a.active_start and a.lunge_distance > 0.0 and a.active_start > 0.0:
		var speed := a.lunge_distance / a.active_start
		velocity.x = _attack_dir.x * speed
		velocity.z = _attack_dir.z * speed
	else:
		var drift := tuning.attack_move_speed
		velocity.x = move_toward(velocity.x, _attack_dir.x * drift, tuning.deceleration * delta)
		velocity.z = move_toward(velocity.z, _attack_dir.z * drift, tuning.deceleration * delta)

	# Keep tracking the lock target through the windup only, so a swing cannot
	# be steered onto the target after it has committed.
	if lock_target != null and state_time < a.active_start:
		_face(Vector3.ZERO, delta)

	_drive_hitbox(a)

	if Input.is_action_just_pressed("attack_light"):
		_buffered_attack_at = _now()
	# A dodge may cancel the tail of the swing.
	if Input.is_action_just_pressed("dodge") and state_time >= a.cancel_after:
		_start_roll(_wish_direction())
		return

	if state_time >= a.recovery_end:
		var queued := _has_buffered_attack()
		_end_attack()
		if queued:
			_start_attack(0)
	elif state_time >= a.combo_window_start and _has_buffered_attack():
		var next := _next_attack_index(a)
		if next >= 0 and _start_attack(next):
			return

func _hitbox_for(a: AttackDef) -> Hitbox:
	if a != null and a.hitbox_name != &"":
		var found := find_child(String(a.hitbox_name), true, false)
		if found is Hitbox:
			return found
	return get_node_or_null(hitbox_path) as Hitbox

func _drive_hitbox(a: AttackDef) -> void:
	if _hitbox == null:
		return
	var should_be_open := state_time >= a.active_start and state_time < a.active_end
	if should_be_open and not _hitbox_open:
		_hitbox.activate(DamageInfo.make(a, self))
		_hitbox_open = true
	elif not should_be_open and _hitbox_open:
		_hitbox.deactivate()
		_hitbox_open = false

func _has_buffered_attack() -> bool:
	return _buffered_attack_at >= 0.0 and _now() - _buffered_attack_at <= tuning.attack_buffer

## Follows next_attack by id when set, otherwise the next entry in the array.
func _next_attack_index(a: AttackDef) -> int:
	if a.next_attack != &"":
		for i in attacks.size():
			if attacks[i] != null and attacks[i].id == a.next_attack:
				return i
		return -1
	var n := _attack_index + 1
	return n if n < attacks.size() else -1

func _end_attack() -> void:
	if _hitbox != null and _hitbox_open:
		_hitbox.deactivate()
	_hitbox_open = false
	current_attack = null
	_attack_index = -1
	_set_state(State.MOVE)

# --- healing -----------------------------------------------------------

## Committed: no cancel, no i-frames, and the charge is spent up front. Getting
## hit before heal_apply_at costs the charge and gives nothing, which is the
## whole tension of drinking in a boss fight.
func start_heal() -> bool:
	if heal_charges <= 0 or health >= tuning.player_health:
		return false
	heal_charges -= 1
	_heal_applied = false
	heal_changed.emit(heal_charges, tuning.heal_charges)
	_set_state(State.HEAL)
	return true

func _process_heal(delta: float) -> void:
	_apply_gravity(delta)
	velocity.x = move_toward(velocity.x, 0.0, tuning.deceleration * delta)
	velocity.z = move_toward(velocity.z, 0.0, tuning.deceleration * delta)
	if lock_target != null:
		_face(Vector3.ZERO, delta)
	if not _heal_applied and state_time >= tuning.heal_apply_at:
		_heal_applied = true
		var before := health
		health = minf(health + tuning.heal_amount, tuning.player_health)
		health_changed.emit(health, tuning.player_health)
		healed.emit(health - before)
	if state_time >= tuning.heal_duration:
		_set_state(State.MOVE)

# --- stamina / damage --------------------------------------------------

func _tick_stamina(delta: float) -> void:
	_regen_block = maxf(_regen_block - delta, 0.0)
	if _regen_block > 0.0 or stamina >= tuning.stamina_max:
		return
	var before := stamina
	stamina = minf(stamina + tuning.stamina_regen * delta, tuning.stamina_max)
	if not is_equal_approx(before, stamina):
		stamina_changed.emit(stamina, tuning.stamina_max)

## `gated` = the action is refused outright when stamina is short.
func _spend_stamina(amount: float, gated: bool) -> bool:
	if gated and stamina < amount:
		return false
	stamina = maxf(stamina - amount, 0.0)
	_regen_block = tuning.stamina_regen_delay
	stamina_changed.emit(stamina, tuning.stamina_max)
	return true

func _tick_poise(delta: float) -> void:
	_poise_block = maxf(_poise_block - delta, 0.0)
	if _poise_block <= 0.0 and poise > 0.0:
		poise = 0.0

## The one entry point for taking a hit. Returns false when the hit is ignored,
## so the attacker can tell a whiff from a block.
func apply_damage(info: DamageInfo) -> bool:
	if invulnerable or state == State.DEAD:
		return false
	health = maxf(health - info.amount, 0.0)
	health_changed.emit(health, tuning.player_health)

	if info.knockback > 0.0 and info.source != null:
		var away := global_position - info.source.global_position
		away.y = 0.0
		if away.length_squared() > 0.0001:
			velocity += away.normalized() * info.knockback

	if health <= 0.0:
		_end_attack_silently()
		_set_state(State.DEAD)
		died.emit()
		return true

	# A hit during the drink ends it; the charge is already gone.
	if state == State.HEAL:
		_heal_applied = true

	poise += info.poise_damage
	_poise_block = tuning.poise_regen_delay
	if poise >= tuning.player_poise:
		poise = 0.0
		_end_attack_silently()
		_set_state(State.STAGGER)
		poise_broken.emit()
	elif not (state == State.ATTACK and tuning.hyperarmour_in_active):
		_end_attack_silently()
		_set_state(State.HIT)
	return true

## Convenience for tests and scripted damage.
func take_damage(amount: float, source: Node3D = null) -> bool:
	var info := DamageInfo.new()
	info.amount = amount
	info.poise_damage = 0.0
	info.source = source
	return apply_damage(info)

func _end_attack_silently() -> void:
	for c in find_children("*", "Hitbox", true, false):
		(c as Hitbox).deactivate()
	_hitbox_open = false
	current_attack = null
	_attack_index = -1

## Full reset for respawn.
func reset(at: Vector3) -> void:
	_end_attack_silently()
	global_position = at
	velocity = Vector3.ZERO
	health = tuning.player_health
	stamina = tuning.stamina_max
	poise = 0.0
	heal_charges = tuning.heal_charges
	_heal_applied = false
	_regen_block = 0.0
	_poise_block = 0.0
	_buffered_attack_at = -1.0
	_input_locked_until = 0.0
	invulnerable = false
	lock_target = null
	_set_state(State.MOVE)
	health_changed.emit(health, tuning.player_health)
	stamina_changed.emit(stamina, tuning.stamina_max)
	heal_changed.emit(heal_charges, tuning.heal_charges)

func _set_state(next: State) -> void:
	state = next
	state_time = 0.0
	if next != State.ROLL:
		invulnerable = false

func state_name() -> String:
	return State.keys()[state]
