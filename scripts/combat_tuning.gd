## All gameplay timings and magnitudes live here. Nothing in the player/boss
## scripts hardcodes a number that a designer would want to tweak.
class_name CombatTuning
extends Resource

@export_group("Locomotion")
@export var walk_speed: float = 2.2
@export var run_speed: float = 5.5
@export var strafe_speed: float = 3.4          ## used while locked on
@export var acceleration: float = 14.0
@export var deceleration: float = 18.0
@export var turn_speed: float = 12.0           ## rad/s of model yaw lerp
@export var gravity: float = 22.0
@export var terminal_velocity: float = 40.0

@export_group("Dodge")
## Values sized for a standing dodge (the clips we have), not a full roll:
## shorter, less travel, a tighter i-frame window than a Souls roll.
@export var roll_duration: float = 0.45
@export var roll_distance: float = 2.8
@export var roll_iframe_start: float = 0.08    ## seconds into the dodge
@export var roll_iframe_end: float = 0.32
@export var roll_stamina: float = 32.0
@export var roll_recovery: float = 0.10        ## input-locked tail after the dodge

@export_group("Stamina")
@export var stamina_max: float = 100.0
@export var stamina_regen: float = 28.0        ## per second
@export var stamina_regen_delay: float = 0.80  ## after the last spend
@export var sprint_drain: float = 12.0         ## per second while sprinting

@export_group("Health / poise")
@export var player_health: float = 100.0
@export var player_poise: float = 30.0         ## poise damage absorbed before a stagger
@export var poise_regen_delay: float = 2.0     ## after which accumulated poise damage clears
@export var hit_stun: float = 0.35
@export var invuln_after_hit: float = 0.25
@export var stagger_duration: float = 0.90
@export var respawn_delay: float = 2.5

@export_group("Healing")
@export var heal_charges: int = 4           ## refilled on respawn
@export var heal_amount: float = 45.0
@export var heal_duration: float = 1.10     ## committed, no cancel
@export var heal_apply_at: float = 0.55     ## health arrives here, not at the end

@export_group("Attacks")
@export var attack_buffer: float = 0.35        ## how long an early press is remembered
@export var attack_move_speed: float = 0.0     ## drift allowed while swinging
@export var hyperarmour_in_active: bool = true ## a landed hit will not interrupt an active swing

@export_group("Camera")
@export var cam_distance: float = 4.2
@export var cam_height: float = 1.55
@export var cam_sensitivity: float = 0.0032
@export var cam_pitch_min: float = -1.05
@export var cam_pitch_max: float = 0.60
@export var cam_follow_lag: float = 12.0
@export var lockon_range: float = 22.0
@export var lockon_close_range: float = 5.0   ## inside this, ignore the view cone
@export var lockon_turn_speed: float = 8.0
@export var lockon_height_bias: float = 0.9    ## how far up the target to aim
