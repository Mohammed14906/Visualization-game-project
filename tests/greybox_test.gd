extends Node

## Headless logic check for the greybox (run:
##   godot --headless --path . res://tests/greybox_test.tscn)
## Drives the real scene with synthetic input and asserts on movement, stamina,
## i-frame windows, lock-on and arena containment.

const SCENE := "res://scenes/arena_greybox.tscn"

var _fails: Array[String] = []
var _checks: int = 0

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node = load(SCENE).instantiate()
	add_child(scene)
	await get_tree().process_frame

	var player: Player = scene.get_node("Player")
	var boss: Boss = scene.get_node("Boss")
	var rig: CameraRig = scene.get_node("CameraRig")
	var arena: Arena = scene.get_node("Arena")
	var t: CombatTuning = player.tuning
	# This file covers locomotion, dodging and the camera. Park the boss AI so
	# its attacks cannot interrupt those checks; combat_test.gd exercises it.
	var real_aggro := boss.aggro_range
	boss.aggro_range = 0.0

	# --- scene wiring -------------------------------------------------
	_check(arena.get_node_or_null("ArenaFloor") != null, "arena floor built")
	_check(arena.get_node("ArenaWall").get_child_count() == arena.segments * 2,
			"wall has %d segment nodes" % (arena.segments * 2))
	_check(player.is_in_group("player"), "player in 'player' group")
	_check(boss.is_in_group("enemy"), "boss in 'enemy' group")

	# --- settles on the floor ------------------------------------------
	await _steps(40)
	_check(player.is_on_floor(), "player lands on the floor")
	_check(absf(player.global_position.y) < 0.2,
			"player rests near y=0 (y=%.3f)" % player.global_position.y)

	# --- walking --------------------------------------------------------
	var start := player.global_position
	Input.action_press("move_forward")
	await _steps(60)
	Input.action_release("move_forward")
	var walked := start.distance_to(player.global_position)
	_check(walked > 1.0, "walking moves the player (%.2f m in 1 s)" % walked)
	_check(walked < t.walk_speed * 1.3, "walk speed stays near the tuned value")

	# --- sprint drains stamina -------------------------------------------
	await _recover(player)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _steps(60)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	_check(player.stamina < t.stamina_max, "sprinting drains stamina (%.1f)" % player.stamina)

	# --- roll: stamina cost, i-frames, distance ---------------------------
	await _ready_to_act(player)
	var before_stam := player.stamina
	var roll_start := player.global_position
	Input.action_press("dodge")
	await _steps(1)
	Input.action_release("dodge")
	await _steps(1)
	_check(player.state == Player.State.ROLL, "dodge enters the ROLL state")
	_check(is_equal_approx(before_stam - player.stamina, t.roll_stamina)
			or before_stam - player.stamina >= t.roll_stamina,
			"roll charges %.0f stamina" % t.roll_stamina)

	var saw_iframes := false
	var iframe_first := -1.0
	var iframe_last := -1.0
	while player.state == Player.State.ROLL:
		if player.invulnerable:
			saw_iframes = true
			if iframe_first < 0.0:
				iframe_first = player.state_time
			iframe_last = player.state_time
		await _steps(1)
	_check(saw_iframes, "roll grants i-frames")
	_check(iframe_first >= t.roll_iframe_start - 0.02,
			"i-frames start at ~%.2fs (saw %.3f)" % [t.roll_iframe_start, iframe_first])
	_check(iframe_last <= t.roll_iframe_end + 0.02,
			"i-frames end by ~%.2fs (saw %.3f)" % [t.roll_iframe_end, iframe_last])
	_check(not player.invulnerable, "i-frames close when the roll ends")
	var rolled := roll_start.distance_to(player.global_position)
	_check(rolled > t.roll_distance * 0.5, "roll travels %.2f m" % rolled)

	# --- damage respects i-frames -----------------------------------------
	await _ready_to_act(player)
	var hp := player.health
	Input.action_press("dodge")
	await _steps(1)
	Input.action_release("dodge")
	await _steps(1)
	_check(player.state == Player.State.ROLL, "second dodge enters ROLL")
	while not player.invulnerable and player.state == Player.State.ROLL:
		await _steps(1)
	_check(player.invulnerable, "i-frame window reached before the damage test")
	var blocked := not player.take_damage(10.0)
	_check(blocked and is_equal_approx(player.health, hp), "damage during i-frames is ignored")
	while player.state == Player.State.ROLL:
		await _steps(1)
	await _steps(5)
	var landed := player.take_damage(10.0)
	_check(landed and player.health < hp, "damage outside i-frames lands")
	_check(player.state == Player.State.HIT, "taking damage enters HIT")

	# --- roll refused when stamina is short --------------------------------
	player.stamina = 1.0
	await _steps(20)
	var pre := player.global_position
	Input.action_press("dodge")
	await _steps(2)
	Input.action_release("dodge")
	_check(player.state != Player.State.ROLL, "roll is refused on empty stamina")
	_check(pre.distance_to(player.global_position) < 0.5, "refused roll does not launch")

	# --- stamina regenerates -----------------------------------------------
	var low := player.stamina
	await _steps(120)
	_check(player.stamina > low, "stamina regenerates (%.1f -> %.1f)" % [low, player.stamina])

	# --- lock-on -------------------------------------------------------------
	rig._set_lock(null)
	# Deterministic placement: boss ahead of the player, inside lock range.
	player.global_position = Vector3(0.0, 0.2, 10.0)
	boss.global_position = Vector3(0.0, 0.2, -2.0)
	await _steps(2)
	var found: Node3D = rig._find_target()
	_check(found == boss, "lock-on finds the boss in range")
	rig._set_lock(found)
	await _steps(2)
	_check(player.lock_target == boss, "lock target propagates to the player")
	boss.is_dead = true
	await _steps(2)
	_check(rig._find_target() == null, "a dead boss is not targetable")
	boss.is_dead = false

	# A target right behind the player is still lockable (close-range rule).
	boss.global_position = player.global_position - Vector3(0.0, 0.0, 2.0)
	await _steps(2)
	_check(rig._find_target() == boss, "a target just behind the player is lockable up close")
	boss.global_position = Vector3(0.0, 0.2, -2.0)
	rig._set_lock(null)
	await _steps(2)

	# Out of range is not lockable.
	boss.global_position = player.global_position + Vector3(0.0, 0.0, -(t.lockon_range + 8.0))
	await _steps(2)
	_check(rig._find_target() == null, "a target beyond lockon_range is ignored")
	boss.global_position = Vector3(0.0, 0.2, -2.0)
	await _steps(2)

	# --- boss approaches ------------------------------------------------------
	boss.aggro_range = real_aggro
	boss.attacks = []            ## chase only; attacking is combat_test's job
	# Put the player well outside keep_distance so there is a gap to close.
	player.global_position = Vector3(0.0, 0.2, 14.0)
	player.velocity = Vector3.ZERO
	await _steps(5)
	var gap_before := player.global_position.distance_to(boss.global_position)
	_check(gap_before > boss.keep_distance, "boss starts outside keep_distance")
	await _steps(90)
	var gap_after := player.global_position.distance_to(boss.global_position)
	_check(gap_after < gap_before, "boss closes the gap (%.2f -> %.2f)" % [gap_before, gap_after])

	# --- the wall contains the player -------------------------------------------
	player.global_position = Vector3(0.0, 0.2, 18.0)
	player.velocity = Vector3.ZERO
	await _steps(10)
	Input.action_press("move_forward")
	Input.action_press("sprint")
	await _steps(240)
	Input.action_release("sprint")
	Input.action_release("move_forward")
	var p := player.global_position
	var ellipse := (p.x * p.x) / (arena.semi_x * arena.semi_x) + (p.z * p.z) / (arena.semi_z * arena.semi_z)
	_check(ellipse <= 1.15, "player stays inside the arena wall (ellipse=%.3f, z=%.2f)" % [ellipse, p.z])

	_report()

# --- helpers -------------------------------------------------------------

func _steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _recover(player: Player) -> void:
	player.stamina = player.tuning.stamina_max
	player._regen_block = 0.0
	await _steps(10)

## Refill stamina and wait until the player can actually accept input again
## (hit-stun and roll recovery both swallow presses on purpose).
func _ready_to_act(player: Player) -> void:
	player.stamina = player.tuning.stamina_max
	player._regen_block = 0.0
	var guard := 0
	while guard < 300 and not (player.state == Player.State.MOVE and player._accepting_input()):
		guard += 1
		await _steps(1)
	await _steps(2)

func _check(ok: bool, label: String) -> void:
	_checks += 1
	print(("  PASS  " if ok else "  FAIL  ") + label)
	if not ok:
		_fails.append(label)

func _report() -> void:
	print("\n%d checks, %d failed" % [_checks, _fails.size()])
	for f in _fails:
		print("  FAILED: %s" % f)
	get_tree().quit(0 if _fails.is_empty() else 1)
