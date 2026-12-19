extends Node

## Only shows a message when the fight ends. Does not change gameplay.

func _ready() -> void:
	var boss: Boss = get_parent().get_node("Boss")
	var player: Player = get_parent().get_node("Player")
	boss.died.connect(func(): _show_message("CONGRATULATIONS!\nYou have passed", Color.GOLD))
	player.died.connect(func(): _show_message("GAME OVER", Color.RED))

func _show_message(text: String, color: Color) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 64)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color.BLACK)
	label.add_theme_constant_override("outline_size", 10)
	layer.add_child(label)
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# Remove the message after 4 seconds
	get_tree().create_timer(4.0).timeout.connect(layer.queue_free)
