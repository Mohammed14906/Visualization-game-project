## Single mapping layer between gameplay states and animation clip names, so
## final assets swap in as data (handoff 4.3). Keys are gameplay state names;
## values are the clip name inside the loaded AnimationLibrary.
class_name AnimConfig
extends Resource

@export var library: StringName = &"knight"
@export var clips: Dictionary = {
	"idle": "great sword idle",
	"walk": "great sword walk",
	"run": "great sword run",
	# Same clips, played in reverse: used when locked on and backing away, so
	# the knight retreats instead of moonwalking forward.
	"walk_rev": "great sword walk",
	"run_rev": "great sword run",
	"strafe_left": "great sword strafe",
	"strafe_right": "great sword strafe (2)",
	"turn": "great sword turn",
	# Standing dodges (bow-grip clips: closed hand, so the sword grip reads).
	"dodge_forward": "Standing Dodge Forward",
	"dodge_back": "Standing Dodge Backward",
	"dodge_left": "Standing Dodge Left",
	"dodge_right": "Standing Dodge Right",
	"stagger": "great sword impact (2)",
	"attack_1": "great sword slash",
	"attack_2": "great sword slash (2)",
	"attack_heavy": "great sword attack",
	"hit": "great sword impact",
	"death": "two handed sword death",
	"block": "great sword blocking",
	# No drink clip in the pack; the power-up reads as a chug-and-brace.
	"heal": "great sword power up",
}

## Picks a dodge clip from the dodge direction in the dodger's local space.
## Unlocked the model is turned to face the dodge, so Forward always wins;
## locked on, the body keeps facing the target and the direction matters.
func dodge_state(local_dir: Vector3) -> String:
	if local_dir.length_squared() < 0.0001:
		return "dodge_back"
	var d := local_dir.normalized()
	if absf(d.x) > absf(d.z):
		return "dodge_right" if d.x > 0.0 else "dodge_left"
	return "dodge_forward" if d.z > 0.0 else "dodge_back"

## The slice of a clip worth playing, in seconds, for states whose gameplay
## window is shorter than the clip. Measured with tools/inspect_motion.gd:
## the dodges spend their opening fifth settling before the body actually goes.
## Absent -> play the whole clip.
@export var clip_windows: Dictionary = {
	"dodge_forward": Vector2(0.20, 0.88),
	"dodge_back": Vector2(0.15, 1.00),
	"dodge_left": Vector2(0.12, 0.90),
	"dodge_right": Vector2(0.10, 0.88),
}

## Start and end time to play for a state, given the clip's full length.
func window_for(state: String, clip_length: float) -> Vector2:
	var w: Vector2 = clip_windows.get(state, Vector2.ZERO)
	if w == Vector2.ZERO or w.y <= w.x:
		return Vector2(0.0, clip_length)
	return Vector2(clampf(w.x, 0.0, clip_length), clampf(w.y, 0.0, clip_length))

func clip(state: String) -> String:
	var name: String = clips.get(state, "")
	if name == "":
		push_warning("AnimConfig: no clip mapped for state '%s'" % state)
	return name

func anim_path(state: String) -> String:
	var c := clip(state)
	return "" if c == "" else "%s/%s" % [library, c]
