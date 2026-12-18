extends Node

## Makes every torch light in the arena flicker while the game runs.
@export var flicker_amount: float = 0.25

var _lights: Array[Node] = []
var _base_energy: Array[float] = []
var _time: float = 0.0

func _ready() -> void:
	# Wait one frame so the whole arena is loaded
	await get_tree().process_frame
	_lights = get_parent().find_children("*", "OmniLight3D", true, false)
	for light in _lights:
		_base_energy.append(light.light_energy)
	print("Torches found: ", _lights.size())

func _process(delta: float) -> void:
	_time += delta
	for i in _base_energy.size():
		# The offset (i) stops all torches from flickering in sync
		var wave := sin(_time * 11.0 + i) * sin(_time * 7.0 + i * 2.0)
		_lights[i].light_energy = _base_energy[i] * (1.0 + wave * flicker_amount)
