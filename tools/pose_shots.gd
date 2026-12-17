extends Node

## Renders the knight at chosen moments of chosen clips, so the retarget can be
## judged by eye. Run:
##   godot --path . --resolution 1400x800 res://tools/pose_shots.tscn -- --out=<dir>

var _out := "user://poses"

const SHOTS := [
	{"clip": "great sword idle", "t": 0.5, "name": "idle"},
	{"clip": "great sword slash", "t": 0.60, "name": "slash_mid"},
	{"clip": "great sword attack", "t": 0.70, "name": "heavy_mid"},
	{"clip": "Standing Dodge Backward", "t": 0.45, "name": "dodge_back"},
	{"clip": "great sword run", "t": 0.30, "name": "run"},
	{"clip": "two handed sword death", "t": 1.60, "name": "death"},
]

func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			_out = a.substr(6)
	DirAccess.make_dir_recursive_absolute(_out)
	call_deferred("_run")

func _run() -> void:
	var world := Node3D.new()
	add_child(world)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.18, 0.18, 0.2)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.55, 0.56, 0.6)
	e.ambient_light_energy = 1.0
	env.environment = e
	world.add_child(env)

	var key := DirectionalLight3D.new()
	key.rotation = Vector3(deg_to_rad(-40.0), deg_to_rad(40.0), 0.0)
	key.light_energy = 2.0
	world.add_child(key)

	var knight: Node3D = load("res://assets/models/knight.glb").instantiate()
	world.add_child(knight)

	var ap := AnimationPlayer.new()
	knight.add_child(ap)
	ap.root_node = ap.get_path_to(knight)
	ap.add_animation_library("knight", load("res://rig/knight_anims.res"))

	var cam := Camera3D.new()
	cam.position = Vector3(2.6, 1.3, 3.0)
	cam.look_at_from_position(Vector3(2.6, 1.3, 3.0), Vector3(0, 0.95, 0), Vector3.UP)
	cam.fov = 45.0
	world.add_child(cam)
	cam.make_current()

	for s in SHOTS:
		ap.play("knight/%s" % s["clip"])
		ap.seek(s["t"], true)
		ap.pause()
		await _settle(3)
		await _grab(s["name"])

	print("poses written to %s" % ProjectSettings.globalize_path(_out))
	get_tree().quit()

func _settle(n: int) -> void:
	for i in n:
		await get_tree().process_frame

func _grab(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png("%s/%s.png" % [_out, name])
	print("saved %s" % name)
