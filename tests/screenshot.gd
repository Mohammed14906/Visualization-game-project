extends Node

## Loads the greybox and saves viewport grabs at fixed frames, so changes can be
## eyeballed without playing. Run:
##   godot --path . --resolution 1280x720 res://tests/screenshot.tscn -- --out=<dir>

const SCENE := "res://scenes/arena_greybox.tscn"

## Override with  -- --scene=res://scenes/arena_colosseum.tscn

var _out_dir: String = "user://shots"
var _scene: String = SCENE

func _ready() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
		elif arg.begins_with("--scene="):
			_scene = arg.substr(8)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	call_deferred("_run")

func _run() -> void:
	var scene: Node = load(_scene).instantiate()
	add_child(scene)
	var player: Node3D = scene.get_node("Player")
	var rig: CameraRig = scene.get_node("CameraRig")

	await _settle(60)
	await _grab("01_wide")

	# Locked on to the boss, mid-range.
	rig._set_lock(scene.get_node("Boss"))
	await _settle(40)
	await _grab("02_lockon")

	# Mid-roll, i-frames active.
	Input.action_press("dodge")
	await get_tree().physics_frame
	Input.action_release("dodge")
	while player.state == Player.State.ROLL and not player.invulnerable:
		await get_tree().physics_frame
	await _settle(2)
	await _grab("03_roll_iframes")

	# Player mid-swing, hitbox open: the red volume is the active window.
	var boss: Boss = scene.get_node("Boss")
	boss.aggro_range = 0.0
	player.global_position = Vector3(0.0, 0.2, 2.2)
	boss.global_position = Vector3(0.0, 0.2, 0.0)
	player.lock_target = boss
	player.stamina = player.tuning.stamina_max
	# Wait out the dodge from the previous shot, or the press is swallowed.
	var guard0 := 0
	while guard0 < 400 and not (player.state == Player.State.MOVE and player._accepting_input()):
		guard0 += 1
		await get_tree().physics_frame
	player.stamina = player.tuning.stamina_max
	await _settle(5)
	Input.action_press("attack_light")
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release("attack_light")
	var guard1 := 0
	while guard1 < 400 and not _hitbox_open(player):
		guard1 += 1
		await get_tree().physics_frame
	await _settle(1)
	await _grab("05_player_hitbox_active")

	# Boss mid-swing, its hitbox open.
	boss.aggro_range = 30.0
	var guard := 0
	while guard < 600 and not _hitbox_open(boss):
		guard += 1
		await get_tree().physics_frame
	await _settle(1)
	await _grab("06_boss_hitbox_active")
	boss.aggro_range = 0.0

	# Drinking: committed, flask spent, health arriving mid-clip.
	boss.aggro_range = 0.0
	await _settle(30)
	player.take_damage(55.0)
	var g := 0
	while g < 400 and player.state != Player.State.MOVE:
		g += 1
		await get_tree().physics_frame
	player.start_heal()
	await _settle(14)
	await _grab("07_heal")

	# Overhead look at the whole arena ellipse.
	var cam := Camera3D.new()
	cam.position = Vector3(0, 70, 0)
	cam.rotation = Vector3(-PI / 2.0, 0, 0)
	cam.fov = 75.0
	add_child(cam)
	cam.make_current()
	await _settle(10)
	await _grab("04_arena_top")

	print("screenshots written to %s" % ProjectSettings.globalize_path(_out_dir))
	get_tree().quit()

## True while the fighter's hitbox is live.
func _hitbox_open(fighter: Node) -> bool:
	for c in fighter.find_children("*", "Hitbox", true, false):
		if (c as Hitbox).is_active():
			return true
	return false

func _settle(frames: int) -> void:
	for i in frames:
		await get_tree().process_frame

func _grab(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var path := "%s/%s.png" % [_out_dir, name]
	img.save_png(path)
	print("saved %s" % path)
