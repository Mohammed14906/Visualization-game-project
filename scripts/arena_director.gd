class_name ArenaDirector
extends Node

## Owns the fight's lifecycle: death, the pause after it, and the reset that
## puts both fighters back. Keeps that logic out of the player and the boss.

signal fight_reset
signal player_defeated
signal boss_defeated

@export var tuning: CombatTuning
@export var player_path: NodePath
@export var boss_path: NodePath
@export var player_spawn: Vector3 = Vector3(0.0, 0.2, 8.0)
@export var boss_spawn: Vector3 = Vector3(0.0, 0.2, -6.0)
@export var auto_respawn: bool = true

var _player: Player
var _boss: Boss
var _resetting: bool = false
## Bumped by every reset. A scheduled reset whose token is stale has been
## overtaken (by another death, or a manual reset) and must not fire.
var _reset_token: int = 0

func _ready() -> void:
	if tuning == null:
		tuning = CombatTuning.new()
	_player = get_node_or_null(player_path) as Player
	_boss = get_node_or_null(boss_path) as Boss
	if _player != null:
		_player.died.connect(_on_player_died)
	if _boss != null:
		_boss.died.connect(_on_boss_died)

func _on_player_died() -> void:
	player_defeated.emit()
	if auto_respawn:
		_schedule_reset()

func _on_boss_died() -> void:
	boss_defeated.emit()
	if auto_respawn:
		_schedule_reset()

func _schedule_reset() -> void:
	if _resetting:
		return
	_resetting = true
	_reset_token += 1
	var token := _reset_token
	await get_tree().create_timer(tuning.respawn_delay).timeout
	if token != _reset_token:
		return          ## overtaken; whoever replaced us has already reset
	reset_fight()

## Also callable directly, which is what the tests use.
func reset_fight() -> void:
	_reset_token += 1   ## cancels any countdown still in flight
	if _player != null:
		_player.reset(player_spawn)
	if _boss != null:
		_boss.reset(boss_spawn)
	_resetting = false
	fight_reset.emit()
