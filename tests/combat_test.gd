extends Node

## Headless checks for step 4.2: attack windows, hitbox activation, one hit per
## swing, poise and stagger, boss attacks, death and respawn.
##   godot --headless --path . res://tests/combat_test.tscn

const SCENE := "res://scenes/arena_greybox.tscn"

var _fails: Array[String] = []
var _checks: int = 0

# Signal observers write here, not into locals: a GDScript lambda captures
# locals by value, so `var x = false; sig.connect(func(): x = true)` never fires.
var _hits: int = 0
var _player_defeated: bool = false
var _boss_defeated: bool = false

func _ready() -> void:
	call_deferred("_run")

func _run() -> void:
	var scene: Node = load(SCENE).instantiate()
	add_child(scene)
	await get_tree().process_frame

	var player: Player = scene.get_node("Player")
	var boss: Boss = scene.get_node("Boss")
	var director: ArenaDirector = scene.get_node("Director")
	var t: CombatTuning = player.tuning
	var p_hitbox: Hitbox = player.get_node("Model/Hitbox")
	var b_overhead: Hitbox = boss.get_node("HitboxOverhead")
	var b_sweep: Hitbox = boss.get_node("HitboxSweep")

	boss.aggro_range = 0.0        ## boss held still unless a section wants it
	await _steps(30)

	# --- data sanity ----------------------------------------------------
	_check(player.attacks.size() == 2, "player has 2 attacks loaded")
	_check(boss.attacks.size() == 2, "boss has 2 attacks loaded")
	for a in player.attacks + boss.attacks:
		_check(a.is_valid(), "attack '%s' has a sane timeline" % a.id)
	_check(player.attacks[0].next_attack == &"light_2", "light_1 chains into light_2")

	# --- the hitbox opens exactly in the active window --------------------
	await _ready_to_act(player)
	var a0: AttackDef = player.attacks[0]
	_check(not p_hitbox.is_active(), "hitbox is closed at rest")
	await _tap("attack_light")
	await _steps(1)
	_check(player.state == Player.State.ATTACK, "attack input enters ATTACK")
	_check(player.current_attack == a0, "the first attack is light_1")

	var open_at := -1.0
	var close_at := -1.0
	var was_open := false
	while player.state == Player.State.ATTACK and player.current_attack == a0:
		var now := p_hitbox.is_active()
		if now and not was_open:
			open_at = player.state_time
		if was_open and not now:
			close_at = player.state_time
		was_open = now
		await _steps(1)
	_check(open_at >= 0.0, "the hitbox opened")
	_check(absf(open_at - a0.active_start) <= 0.04,
			"hitbox opens at active_start %.2f (saw %.3f)" % [a0.active_start, open_at])
	_check(close_at > 0.0 and absf(close_at - a0.active_end) <= 0.04,
			"hitbox closes at active_end %.2f (saw %.3f)" % [a0.active_end, close_at])

	# --- a swing damages the boss, once -----------------------------------
	await _reset_pair(director, player, boss)
	boss.aggro_range = 0.0
	player.global_position = Vector3(0.0, 0.2, 2.0)
	boss.global_position = Vector3(0.0, 0.2, 0.0)
	player.lock_target = boss     ## so the swing commits toward the boss
	await _steps(10)
	var boss_hp := boss.health
	_hits = 0
	player.hit_landed.connect(func(_v, _i): _hits += 1)
	await _ready_to_act(player)
	await _tap("attack_light")
	await _await_state(player, Player.State.MOVE, 200)
	_check(_hits == 1, "one swing registers exactly one hit (saw %d)" % _hits)
	_check(is_equal_approx(boss.health, boss_hp - player.attacks[0].damage),
			"boss took %.0f damage (%.1f -> %.1f)" % [player.attacks[0].damage, boss_hp, boss.health])

	# --- a hit landed point-blank still registers ---------------------------
	# (the victim is already inside the volume, so area_entered never fires)
	await _reset_pair(director, player, boss)
	boss.aggro_range = 0.0
	player.global_position = Vector3(0.0, 0.2, 1.2)
	boss.global_position = Vector3(0.0, 0.2, 0.0)
	player.lock_target = boss
	await _steps(10)
	var hp2 := boss.health
	await _ready_to_act(player)
	await _tap("attack_light")
	await _await_state(player, Player.State.MOVE, 200)
	_check(boss.health < hp2, "a point-blank swing connects")

	# --- combo chains on a buffered press ------------------------------------
	await _reset_pair(director, player, boss)
	boss.aggro_range = 0.0
	player.global_position = Vector3(0.0, 0.2, 2.0)
	await _steps(10)
	await _ready_to_act(player)
	await _tap("attack_light")
	# press again inside the combo window
	while player.state == Player.State.ATTACK and player.state_time < a0.combo_window_start + 0.02:
		await _steps(1)
	await _tap("attack_light")
	var chained := false
	var guard := 0
	while guard < 200 and player.state == Player.State.ATTACK:
		if player.current_attack != null and player.current_attack.id == &"light_2":
			chained = true
			break
		guard += 1
		await _steps(1)
	_check(chained, "a buffered press chains light_1 into light_2")

	# --- attacks cost stamina and are refused when empty ----------------------
	await _await_state(player, Player.State.MOVE, 300)
	player.stamina = 1.0
	await _steps(5)
	await _tap("attack_light")
	_check(player.state != Player.State.ATTACK, "attack is refused on empty stamina")

	# --- poise: small hits do not stagger, a big one does ----------------------
	await _reset_pair(director, player, boss)
	boss.aggro_range = 0.0
	await _steps(10)
	var small := DamageInfo.new()
	small.amount = 1.0
	small.poise_damage = t.player_poise * 0.4
	player.apply_damage(small)
	await _steps(2)
	_check(player.state == Player.State.HIT, "a light hit flinches but does not stagger")
	_check(player.poise > 0.0, "poise damage accumulates (%.0f)" % player.poise)

	await _await_state(player, Player.State.MOVE, 200)
	var big := DamageInfo.new()
	big.amount = 1.0
	big.poise_damage = t.player_poise
	player.apply_damage(big)
	await _steps(2)
	_check(player.state == Player.State.STAGGER, "a heavy hit breaks poise into STAGGER")
	var stagger_frames := 0
	while player.state == Player.State.STAGGER and stagger_frames < 400:
		stagger_frames += 1
		await _steps(1)
	var stagger_secs := stagger_frames / 60.0
	_check(absf(stagger_secs - t.stagger_duration) < 0.1,
			"stagger lasts ~%.2fs (saw %.2f)" % [t.stagger_duration, stagger_secs])

	# --- poise accumulation decays ----------------------------------------------
	await _reset_pair(director, player, boss)
	boss.aggro_range = 0.0
	await _steps(10)
	player.apply_damage(small)
	await _steps(2)
	var acc := player.poise
	await _steps(int(t.poise_regen_delay * 60.0) + 20)
	_check(acc > 0.0 and player.poise == 0.0, "accumulated poise clears after the delay")

	# --- hyperarmour: a light hit does not break an active swing -------------------
	await _reset_pair(director, player, boss)
	boss.aggro_range = 0.0
	player.global_position = Vector3(0.0, 0.2, 2.0)
	await _steps(10)
	await _ready_to_act(player)
	await _tap("attack_light")
	await _steps(2)
	player.apply_damage(small)
	await _steps(2)
	_check(player.state == Player.State.ATTACK, "a light hit does not interrupt a swing (hyperarmour)")

	# --- i-frames beat the boss's hitbox ---------------------------------------------
	await _reset_pair(director, player, boss)
	boss.aggro_range = 0.0
	await _steps(10)
	var hp_before := player.health
	await _ready_to_act(player)
	await _tap("dodge")
	while player.state == Player.State.ROLL and not player.invulnerable:
		await _steps(1)
	var binfo := DamageInfo.make(boss.attacks[0], boss)
	var ignored := not player.apply_damage(binfo)
	_check(ignored and is_equal_approx(player.health, hp_before),
			"the boss's attack is ignored during i-frames")

	# --- the boss actually attacks and connects -----------------------------------------
	await _reset_pair(director, player, boss)
	player.global_position = Vector3(0.0, 0.2, 2.2)
	boss.global_position = Vector3(0.0, 0.2, 0.0)
	boss.aggro_range = 30.0
	await _steps(5)
	var php := player.health
	var saw_attack := false
	var saw_open := false
	guard = 0
	while guard < 600 and player.health >= php:
		if boss.state == Boss.State.ATTACK:
			saw_attack = true
		if b_overhead.is_active() or b_sweep.is_active():
			saw_open = true
		guard += 1
		await _steps(1)
		# Sample again after the step: the hit can land on the same frame the
		# window opens, and the loop would otherwise exit without looking.
		if b_overhead.is_active() or b_sweep.is_active():
			saw_open = true
	_check(saw_attack, "the boss enters ATTACK on its own")
	_check(saw_open, "the boss's hitbox opens during its active window")
	_check(player.health < php, "the boss's attack damages the player (%.1f -> %.1f)" % [php, player.health])

	# --- boss picks the long attack at range, the short one up close ------------------
	boss.aggro_range = 0.0
	await _steps(5)
	_check(boss._choose_attack(2.0) == 0, "up close the boss picks the overhead")
	_check(boss._choose_attack(3.2) == 1, "at reach the boss picks the sweep")
	_check(boss._choose_attack(6.0) == -1, "out of range the boss picks nothing")

	# --- death and respawn --------------------------------------------------------------
	await _reset_pair(director, player, boss)
	boss.aggro_range = 0.0
	await _steps(10)
	_player_defeated = false
	director.player_defeated.connect(func(): _player_defeated = true)
	player.take_damage(9999.0)
	await _steps(2)
	_check(player.state == Player.State.DEAD, "lethal damage kills the player")
	_check(_player_defeated, "the director hears the death")
	_check(not player.apply_damage(small), "a dead player takes no further damage")

	director.reset_fight()
	await _steps(5)
	_check(is_equal_approx(player.health, t.player_health), "respawn restores health")
	_check(is_equal_approx(player.stamina, t.stamina_max), "respawn restores stamina")
	_check(player.state == Player.State.MOVE, "respawn returns control")
	_check(player.global_position.distance_to(director.player_spawn) < 0.5, "respawn moves to the spawn point")

	# --- boss death ------------------------------------------------------------------------
	_boss_defeated = false
	director.boss_defeated.connect(func(): _boss_defeated = true)
	boss.take_damage(99999.0)
	await _steps(2)
	_check(boss.is_dead and boss.state == Boss.State.DEAD, "the boss dies")
	_check(_boss_defeated, "the director hears the boss die")
	_check(not boss.apply_damage(small), "a dead boss takes no further damage")
	_check(not b_overhead.is_active() and not b_sweep.is_active(),
			"the boss's hitboxes are closed on death")

	director.reset_fight()
	await _steps(5)
	_check(not boss.is_dead and is_equal_approx(boss.health, boss.max_health), "reset revives the boss")

	# --- each boss attack opens its own volume ------------------------------------
	await _reset_pair(director, player, boss)
	boss.aggro_range = 0.0
	await _steps(5)
	_check(boss._hitbox_for(boss.attacks[0]) == b_overhead, "the overhead uses HitboxOverhead")
	_check(boss._hitbox_for(boss.attacks[1]) == b_sweep, "the sweep uses HitboxSweep")
	_check(b_overhead != b_sweep, "the two boss volumes are distinct nodes")

	# --- healing --------------------------------------------------------------------
	await _reset_pair(director, player, boss)
	boss.aggro_range = 0.0
	await _steps(10)
	_check(player.heal_charges == t.heal_charges, "flask starts full (%d)" % player.heal_charges)
	_check(not player.start_heal(), "healing at full health is refused")
	_check(player.heal_charges == t.heal_charges, "a refused heal costs no charge")

	player.take_damage(60.0)
	await _await_state(player, Player.State.MOVE, 300)
	var hurt := player.health
	_check(player.start_heal(), "healing is allowed when hurt")
	_check(player.state == Player.State.HEAL, "healing enters the HEAL state")
	_check(player.heal_charges == t.heal_charges - 1, "the charge is spent up front")
	await _steps(2)
	_check(is_equal_approx(player.health, hurt), "health does not arrive instantly")
	await _await_state(player, Player.State.MOVE, 300)
	_check(is_equal_approx(player.health, minf(hurt + t.heal_amount, t.player_health)),
			"the heal restores %.0f (%.1f -> %.1f)" % [t.heal_amount, hurt, player.health])

	# interrupted before heal_apply_at: charge gone, no health
	player.take_damage(40.0)
	await _await_state(player, Player.State.MOVE, 300)
	var hurt2 := player.health
	var charges2 := player.heal_charges
	var began := player.start_heal()
	await _steps(2)
	var state_at_jab := player.state_name()
	var jab := DamageInfo.new()
	jab.amount = 1.0
	jab.poise_damage = t.player_poise
	player.apply_damage(jab)
	await _await_state(player, Player.State.MOVE, 400)
	_check(player.heal_charges == charges2 - 1,
			"an interrupted heal still costs the charge (began=%s, %d -> %d, state at jab=%s)"
			% [began, charges2, player.heal_charges, state_at_jab])
	_check(player.health < hurt2 + t.heal_amount - 0.01,
			"an interrupted heal grants no health (%.1f -> %.1f, full heal would be %.1f)"
			% [hurt2, player.health, hurt2 + t.heal_amount])

	# charges run out, and respawn refills them
	player.heal_charges = 0
	player.take_damage(10.0)
	await _await_state(player, Player.State.MOVE, 300)
	_check(not player.start_heal(), "healing with no charges is refused")
	director.reset_fight()
	await _steps(5)
	_check(player.heal_charges == t.heal_charges, "respawn refills the flask")

	# --- the dodge animation restarts on a repeat dodge --------------------------------
	var driver: AnimationDriver = player.get_node("Model/Visual")
	_check(driver.player != null, "the knight's AnimationPlayer is wired")
	await _ready_to_act(player)
	await _tap("dodge")
	await _steps(3)
	_check(driver.player.current_animation.ends_with("Standing Dodge Forward"),
			"dodging plays the dodge clip (saw '%s')" % driver.player.current_animation)
	# the clip is squeezed into the dodge window rather than cut off partway
	var dodge_len: float = driver.player.get_animation(driver.player.current_animation).length
	var win: Vector2 = driver.anim.window_for("dodge_forward", dodge_len)
	var want_speed: float = (win.y - win.x) / t.roll_duration
	_check(absf(driver.player.get_playing_speed() - want_speed) < 0.05,
			"the dodge plays its %.2f-%.2fs slice scaled to the %.2fs window (speed %.2f, want %.2f)"
			% [win.x, win.y, t.roll_duration, driver.player.get_playing_speed(), want_speed])
	_check(win.x > 0.0 and driver.player.current_animation_position >= win.x - 0.02,
			"the dodge skips the wind-up and starts at %.2fs (at %.2fs)"
			% [win.x, driver.player.current_animation_position])

	# --- root travel is gone, so animation cannot fight code-driven movement ----------
	var meta: ClipMeta = driver.clip_meta
	_check(meta != null, "clip metadata is wired")
	if meta != null:
		_check(meta.speed_of("great sword walk") > 0.5,
				"walk's authored ground speed was recorded (%.2f m/s)" % meta.speed_of("great sword walk"))
	for clip_name in ["Standing Dodge Forward", "great sword walk", "great sword run"]:
		var a: Animation = driver.player.get_animation("knight/%s" % clip_name)
		var hips := -1
		for i in a.get_track_count():
			if a.track_get_type(i) == Animation.TYPE_POSITION_3D \
					and String(a.track_get_path(i).get_concatenated_subnames()) == "Hips":
				hips = i
				break
		var moved := 0.0
		if hips >= 0:
			var p0: Vector3 = a.position_track_interpolate(hips, 0.0)
			var p1: Vector3 = a.position_track_interpolate(hips, a.length)
			moved = Vector2(p1.x - p0.x, p1.z - p0.z).length()
		_check(moved < 0.02, "'%s' has no horizontal root travel left (%.3f m)" % [clip_name, moved])
	await _await_state(player, Player.State.MOVE, 200)
	await _ready_to_act(player)
	await _tap("dodge")
	await _steps(3)
	_check(driver.player.current_animation.ends_with("Standing Dodge Forward")
			and driver.player.current_animation_position < t.roll_duration,
			"a second dodge restarts the clip instead of holding the old one")

	# --- locomotion clip choice ---------------------------------------------------
	# Unit-level: feed the mapper a velocity and a facing and see what it picks.
	player.get_node("Model").rotation.y = 0.0     ## body faces +Z
	player.lock_target = boss                     ## the locked branch needs a real target
	await _steps(2)
	_check(driver._locomotion(Vector3(0, 0, 3), true, player) == "walk",
			"locked + forward at 3 m/s -> walk")
	_check(driver._locomotion(Vector3(0, 0, 5), true, player) == "run",
			"locked + forward at 5 m/s -> run")
	_check(driver._locomotion(Vector3(0, 0, -3), true, player) == "walk_rev",
			"locked + backing away -> reversed walk, not a moonwalk")
	_check(driver._locomotion(Vector3(0, 0, -5), true, player) == "run_rev",
			"locked + backing away fast -> reversed run")
	_check(driver._locomotion(Vector3(3, 0, 0), true, player) == "strafe_right",
			"locked + sideways right -> strafe_right")
	_check(driver._locomotion(Vector3(-3, 0, 0), true, player) == "strafe_left",
			"locked + sideways left -> strafe_left")
	_check(driver._locomotion(Vector3(0, 0, 0.1), true, player) == "idle",
			"barely moving -> idle")
	# Unlocked the body turns into the direction of travel, so it is always forward.
	player.lock_target = null
	_check(driver._locomotion(Vector3(0, 0, -3), false, player) == "walk",
			"unlocked never reverses: the body turns instead")
	_check(driver._is_reversed("walk_rev") and not driver._is_reversed("dodge_back"),
			"only the _rev states play backwards")

	# Stride matching leaves no foot slide at the tuned speeds.
	var cm: ClipMeta = driver.clip_meta
	for pair in [["great sword walk", t.walk_speed], ["great sword run", t.run_speed]]:
		var authored: float = cm.speed_of(pair[0])
		var needed: float = float(pair[1]) / authored
		_check(needed >= driver.locomotion_speed_range.x and needed <= driver.locomotion_speed_range.y,
				"'%s' stride fits without clamping (needs %.2fx, range %.1f-%.1f)"
				% [pair[0], needed, driver.locomotion_speed_range.x, driver.locomotion_speed_range.y])

	_report()

# --- helpers ---------------------------------------------------------------------

## Holds the action down long enough for one physics step to see it pressed.
func _tap(action: String) -> void:
	Input.action_press(action)
	await _steps(2)
	Input.action_release(action)

func _steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame

func _await_state(player: Player, want: int, limit: int) -> void:
	var guard := 0
	while guard < limit and player.state != want:
		guard += 1
		await _steps(1)

func _ready_to_act(player: Player) -> void:
	player.stamina = player.tuning.stamina_max
	player._regen_block = 0.0
	var guard := 0
	while guard < 400 and not (player.state == Player.State.MOVE and player._accepting_input()):
		guard += 1
		await _steps(1)
	await _steps(2)

func _reset_pair(director: ArenaDirector, player: Player, boss: Boss) -> void:
	director.reset_fight()
	player.stamina = player.tuning.stamina_max
	await _steps(5)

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
