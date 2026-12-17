class_name AnimationDriver
extends Node3D

## Instantiates the visual model, wires an AnimationPlayer to the consolidated
## library, and plays a clip per gameplay state. Everything is resolved in code
## because the retargeter marks the skeleton as a unique name (%GeneralSkeleton)
## and that resolves far more predictably at runtime than through a .tscn.
##
## Gameplay never calls this: it reads the fighter's state. Swapping the model
## or the clip set is a change to the exported resources, nothing more.

@export var model_scene: PackedScene
@export var library: AnimationLibrary
@export var library_name: StringName = &"knight"
@export var anim: AnimConfig
## Written by tools/build_anim_library.gd. Lets locomotion clips be played at
## the speed the body is actually travelling, instead of sliding.
@export var clip_meta: ClipMeta
@export var match_locomotion_speed: bool = true
## Wide on purpose. The Mixamo clips are authored slow (walk 1.06 m/s, run
## 2.53 m/s) against much faster tuning, and a tight clamp shows as foot slide
## rather than as a sensible stride.
@export var locomotion_speed_range: Vector2 = Vector2(0.6, 3.2)
@export var fighter_path: NodePath = ^".."
## Action clips are stretched or squeezed to fill the gameplay window they
## belong to, so the motion lines up with the hitbox / i-frame timing instead of
## being cut off partway. Turn this off once the clips are authored to length.
@export var fit_attacks_to_timing: bool = true
@export var blend: float = 0.12
@export var run_threshold: float = 3.6     ## m/s above which run plays
@export var walk_threshold: float = 0.35

var model_root: Node3D
var player: AnimationPlayer
var skeleton: Skeleton3D

var _fighter: Node
var _current: String = ""
var _last_state: int = -1
var _last_state_time: float = 0.0

func _ready() -> void:
	_fighter = get_node_or_null(fighter_path)
	if model_scene == null:
		push_error("AnimationDriver: no model_scene")
		return
	model_root = model_scene.instantiate() as Node3D
	add_child(model_root)
	skeleton = _find_skeleton(model_root)

	player = AnimationPlayer.new()
	player.name = "AnimationPlayer"
	model_root.add_child(player)
	player.root_node = player.get_path_to(model_root)
	if library != null:
		player.add_animation_library(library_name, library)
	if anim == null:
		anim = AnimConfig.new()

## Runs on the physics step, not _process: the state machines it reads are
## physics-driven, and deciding a frame later shows as a missed dodge clip.
## Playback itself stays on the idle step, so motion is still interpolated.
func _physics_process(_delta: float) -> void:
	if player == null or _fighter == null:
		return
	var want := _state_clip()
	if want == "":
		return
	# Replay even when the clip is unchanged if the fighter has re-entered a
	# state, otherwise a second dodge (or a repeated attack) never restarts.
	if want == _current and not _restarted():
		return
	_play(want)

## True on the frame the fighter enters a state, including the same one twice.
func _restarted() -> bool:
	if not ("state" in _fighter and "state_time" in _fighter):
		return false
	var st: int = _fighter.state
	var t: float = _fighter.state_time
	var fresh := st != _last_state or t < _last_state_time
	_last_state = st
	_last_state_time = t
	return fresh

## Maps the fighter's current state to an animation state name.
func _note_state() -> void:
	if "state" in _fighter and "state_time" in _fighter:
		_last_state = _fighter.state
		_last_state_time = _fighter.state_time

func _state_clip() -> String:
	if _fighter is Player:
		return _player_state(_fighter as Player)
	if _fighter is Boss:
		return _boss_state(_fighter as Boss)
	return ""

func _player_state(p: Player) -> String:
	match p.state:
		Player.State.DEAD:
			return "death"
		Player.State.STAGGER:
			return "stagger"
		Player.State.HIT:
			return "hit"
		Player.State.ROLL:
			return p.dodge_anim_state
		Player.State.HEAL:
			return "heal"
		Player.State.ATTACK:
			return p.current_attack.anim_state if p.current_attack != null else "idle"
		_:
			return _locomotion(p.velocity, p.lock_target != null, p)

func _boss_state(b: Boss) -> String:
	match b.state:
		Boss.State.DEAD:
			return "death"
		Boss.State.STAGGER:
			return "stagger"
		Boss.State.ATTACK:
			return b.current_attack.anim_state if b.current_attack != null else "idle"
		_:
			return _locomotion(b.velocity, false, null)

## Idle / walk / run, and the strafes when the body is facing a lock target.
func _locomotion(velocity: Vector3, locked: bool, p: Player) -> String:
	var flat := Vector2(velocity.x, velocity.z)
	var speed := flat.length()
	if speed < walk_threshold:
		return "idle"
	var fast := speed >= run_threshold
	if locked and p != null and p.lock_target != null:
		# Travel relative to the way the body is pointing. The driver sits
		# under Model, so its own global yaw is the body's facing.
		var yaw: float = global_rotation.y
		var right := Vector2(cos(yaw), -sin(yaw))
		var fwd := Vector2(sin(yaw), cos(yaw))
		var dir := flat.normalized()
		var side := dir.dot(right)
		if absf(side) > 0.6:
			return "strafe_right" if side > 0.0 else "strafe_left"
		if dir.dot(fwd) < -0.5:
			return "run_rev" if fast else "walk_rev"
	return "run" if fast else "walk"

func _play(state: String) -> void:
	var clip := anim.clip(state)
	if clip == "":
		return
	var path := "%s/%s" % [library_name, clip]
	if not player.has_animation(path):
		push_warning("AnimationDriver: '%s' is not in the library" % path)
		return
	_current = state
	_note_state()
	var length: float = player.get_animation(path).length
	var win := anim.window_for(state, length)
	var speed := _speed_for(state, clip, win)
	if _is_reversed(state):
		player.play(path, blend, -speed, true)
		player.seek(win.y if win.y > 0.0 else length, true)
	else:
		player.play(path, blend, speed)
		if win.x > 0.0:
			player.seek(win.x, true)

## An attack clip is scaled so it finishes exactly when the attack does.
func _speed_for(state: String, clip: String, win: Vector2) -> float:
	# Locomotion loops: play it at the pace the body is actually travelling so
	# the feet keep up with the ground.
	if match_locomotion_speed and _is_locomotion(state) and clip_meta != null:
		var authored := clip_meta.speed_of(clip)
		if authored > 0.05:
			var actual := Vector2(_body_velocity().x, _body_velocity().z).length()
			return clampf(actual / authored, locomotion_speed_range.x, locomotion_speed_range.y)
	if not fit_attacks_to_timing:
		return 1.0
	var want := _window_for(state)
	if want <= 0.01:
		return 1.0
	var slice: float = win.y - win.x
	return slice / want if slice > 0.01 else 1.0

func _is_locomotion(state: String) -> bool:
	return state in ["walk", "run", "walk_rev", "run_rev", "strafe_left", "strafe_right"]

## The reversed locomotion states play their clip backwards.
func _is_reversed(state: String) -> bool:
	return state == "walk_rev" or state == "run_rev"

func _body_velocity() -> Vector3:
	if _fighter != null and "velocity" in _fighter:
		return _fighter.velocity
	return Vector3.ZERO

## How long the gameplay state actually lasts, for clips that must fit it.
## Locomotion returns 0: those loop and should play at their authored speed.
func _window_for(state: String) -> float:
	var attack := _attack_for_state(state)
	if attack != null:
		return attack.total_time()
	if _fighter is Player:
		var p := _fighter as Player
		match state:
			"dodge_forward", "dodge_back", "dodge_left", "dodge_right":
				return p.tuning.roll_duration
			"stagger":
				return p.tuning.stagger_duration
			"hit":
				return p.tuning.hit_stun
			"heal":
				return p.tuning.heal_duration
	elif _fighter is Boss:
		var b := _fighter as Boss
		if state == "stagger":
			return b.stagger_duration
	return 0.0

func _attack_for_state(state: String) -> AttackDef:
	if _fighter is Player:
		var p := _fighter as Player
		if p.current_attack != null and p.current_attack.anim_state == state:
			return p.current_attack
	elif _fighter is Boss:
		var b := _fighter as Boss
		if b.current_attack != null and b.current_attack.anim_state == state:
			return b.current_attack
	return null

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null
