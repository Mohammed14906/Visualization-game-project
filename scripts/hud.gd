extends CanvasLayer

## Debug HUD for the greybox: health, stamina, i-frame flag and state name.

@export var player_path: NodePath
@export var boss_path: NodePath

var _player: Player
var _boss: Boss

@onready var _hp: ProgressBar = $Root/Left/Health
@onready var _sta: ProgressBar = $Root/Left/Stamina
@onready var _boss_hp: ProgressBar = $Root/BossHealth
@onready var _state: Label = $Root/Debug/StateLabel
@onready var _flask: Label = $Root/Left/FlaskLabel

func _ready() -> void:
	_player = get_node_or_null(player_path) as Player
	_boss = get_node_or_null(boss_path) as Boss
	if _player != null:
		_player.health_changed.connect(func(c, m): _set_bar(_hp, c, m))
		_player.stamina_changed.connect(func(c, m): _set_bar(_sta, c, m))
		_player.heal_changed.connect(_set_flask)
		_set_flask(_player.heal_charges, _player.tuning.heal_charges)
	if _boss != null:
		_boss.health_changed.connect(func(c, m): _set_bar(_boss_hp, c, m))

func _process(_delta: float) -> void:
	if _player == null:
		return
	var bits: Array[String] = [_player.state_name()]
	if _player.invulnerable:
		bits.append("[I-FRAMES]")
	if _player.current_attack != null:
		bits.append(String(_player.current_attack.id))
	bits.append("poise %d/%d" % [int(_player.poise), int(_player.tuning.player_poise)])
	if _boss != null:
		bits.append("| boss: %s" % _boss.state_name())
		if _boss.current_attack != null:
			bits.append(String(_boss.current_attack.id))
	_state.text = "  ".join(bits)
	_state.modulate = Color(1.0, 0.85, 0.3) if _player.invulnerable else Color.WHITE

func _set_flask(charges: int, maximum: int) -> void:
	_flask.text = "Flask  %d / %d" % [charges, maximum]
	_flask.modulate = Color.WHITE if charges > 0 else Color(0.6, 0.6, 0.6)

func _set_bar(bar: ProgressBar, current: float, maximum: float) -> void:
	bar.max_value = maximum
	bar.value = current
