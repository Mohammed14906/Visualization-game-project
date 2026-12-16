## Per-clip facts measured at library build time, before the root travel is
## stripped out. The driver uses ground_speed to match a locomotion clip's
## stride to how fast the body is actually moving.
class_name ClipMeta
extends Resource

@export var length: Dictionary = {}        ## clip name -> seconds
@export var travel: Dictionary = {}        ## clip name -> metres of horizontal hip travel
@export var ground_speed: Dictionary = {}  ## clip name -> travel / length, m/s

func speed_of(clip: String) -> float:
	return ground_speed.get(clip, 0.0)
