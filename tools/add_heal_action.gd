extends SceneTree

## Adds the "heal" input action through ProjectSettings rather than by editing
## project.godot as text: Godot reorders sections when it rewrites the file, so
## a text marker can drop the entry into the wrong section silently.

func _init() -> void:
	if ProjectSettings.has_setting("input_devices/heal"):
		ProjectSettings.set_setting("input_devices/heal", null)
		print("removed stray input_devices/heal")

	var key := InputEventKey.new()
	key.physical_keycode = KEY_R
	var pad := InputEventJoypadButton.new()
	pad.button_index = JOY_BUTTON_X

	ProjectSettings.set_setting("input/heal", {
		"deadzone": 0.2,
		"events": [key, pad],
	})
	var err := ProjectSettings.save()
	print("input/heal saved, err=%d" % err)
	quit(0 if err == OK else 1)
