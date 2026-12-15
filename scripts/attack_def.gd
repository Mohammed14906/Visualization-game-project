## One attack, fully described as data. The timings are what you measure off the
## real animation clip later; nothing in the combat code assumes a value.
##
## Timeline, in seconds from the moment the attack starts:
##
##   0 ─── windup ───┬─── active ───┬─── recovery ───┤
##                   │              │                │
##            active_start     active_end       total_time()
##
## The hitbox exists only between active_start and active_end.
class_name AttackDef
extends Resource

@export var id: StringName = &"attack"
@export var anim_state: String = "attack_1"   ## key into AnimConfig.clips

@export_group("Timing (seconds)")
@export var active_start: float = 0.30        ## windup ends, blade goes live
@export var active_end: float = 0.45          ## blade goes dead
@export var recovery_end: float = 0.85        ## control returns
@export var cancel_after: float = 0.50        ## a dodge may cancel from here on
@export var combo_window_start: float = 0.35  ## a buffered press chains from here
@export var combo_window_end: float = 0.85

@export_group("Cost and effect")
@export var damage: float = 22.0
@export var poise_damage: float = 20.0
@export var stamina_cost: float = 22.0
@export var knockback: float = 2.0

@export_group("Motion")
@export var lunge_distance: float = 1.2       ## travelled during the windup
@export var hitbox_name: StringName = &"Hitbox"
@export var next_attack: StringName = &""     ## id of the combo follow-up

func total_time() -> float:
	return recovery_end

## Guards against a resource edited into an impossible order.
func is_valid() -> bool:
	return active_start >= 0.0 \
		and active_end > active_start \
		and recovery_end >= active_end \
		and combo_window_end >= combo_window_start
