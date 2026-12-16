extends SceneTree

## Builds the two BoneMap resources the retargeter needs, by matching each
## SkeletonProfileHumanoid bone to the real bone name in each skeleton.
## Saves res://rig/mixamo_bonemap.tres and res://rig/knight_bonemap.tres.

## Profile bone -> Mixamo bone, minus the "mixamorig_" prefix.
const MIXAMO := {
	"Hips": "Hips", "Spine": "Spine", "Chest": "Spine1", "UpperChest": "Spine2",
	"Neck": "Neck", "Head": "Head",
	"LeftShoulder": "LeftShoulder", "LeftUpperArm": "LeftArm",
	"LeftLowerArm": "LeftForeArm", "LeftHand": "LeftHand",
	"RightShoulder": "RightShoulder", "RightUpperArm": "RightArm",
	"RightLowerArm": "RightForeArm", "RightHand": "RightHand",
	"LeftThumbMetacarpal": "LeftHandThumb1", "LeftThumbProximal": "LeftHandThumb2",
	"LeftThumbDistal": "LeftHandThumb3",
	"LeftIndexProximal": "LeftHandIndex1", "LeftIndexIntermediate": "LeftHandIndex2",
	"LeftIndexDistal": "LeftHandIndex3",
	"LeftMiddleProximal": "LeftHandMiddle1", "LeftMiddleIntermediate": "LeftHandMiddle2",
	"LeftMiddleDistal": "LeftHandMiddle3",
	"LeftRingProximal": "LeftHandRing1", "LeftRingIntermediate": "LeftHandRing2",
	"LeftRingDistal": "LeftHandRing3",
	"LeftLittleProximal": "LeftHandPinky1", "LeftLittleIntermediate": "LeftHandPinky2",
	"LeftLittleDistal": "LeftHandPinky3",
	"RightThumbMetacarpal": "RightHandThumb1", "RightThumbProximal": "RightHandThumb2",
	"RightThumbDistal": "RightHandThumb3",
	"RightIndexProximal": "RightHandIndex1", "RightIndexIntermediate": "RightHandIndex2",
	"RightIndexDistal": "RightHandIndex3",
	"RightMiddleProximal": "RightHandMiddle1", "RightMiddleIntermediate": "RightHandMiddle2",
	"RightMiddleDistal": "RightHandMiddle3",
	"RightRingProximal": "RightHandRing1", "RightRingIntermediate": "RightHandRing2",
	"RightRingDistal": "RightHandRing3",
	"RightLittleProximal": "RightHandPinky1", "RightLittleIntermediate": "RightHandPinky2",
	"RightLittleDistal": "RightHandPinky3",
	"LeftUpperLeg": "LeftUpLeg", "LeftLowerLeg": "LeftLeg",
	"LeftFoot": "LeftFoot", "LeftToes": "LeftToeBase",
	"RightUpperLeg": "RightUpLeg", "RightLowerLeg": "RightLeg",
	"RightFoot": "RightFoot", "RightToes": "RightToeBase",
}

func _init() -> void:
	DirAccess.make_dir_recursive_absolute("res://rig")
	_build("res://assets/animations/great sword idle.fbx", "res://rig/mixamo_bonemap.tres",
			func(p: String) -> String:
				return "mixamorig_" + MIXAMO[p] if MIXAMO.has(p) else "")
	# The knight rig was named for the profile, so it is an identity match.
	_build("res://assets/models/knight.glb", "res://rig/knight_bonemap.tres",
			func(p: String) -> String: return p)
	quit()

func _build(scene_path: String, out_path: String, pick: Callable) -> void:
	var packed: PackedScene = load(scene_path)
	if packed == null:
		push_error("could not load %s" % scene_path)
		return
	var root: Node = packed.instantiate()
	var skel := _find_skeleton(root)
	if skel == null:
		push_error("no Skeleton3D in %s" % scene_path)
		return

	var present := {}
	for i in skel.get_bone_count():
		present[skel.get_bone_name(i)] = true

	var profile := SkeletonProfileHumanoid.new()
	var map := BoneMap.new()
	map.profile = profile

	var mapped := 0
	var missing: Array[String] = []
	for i in profile.bone_size:
		var pname := profile.get_bone_name(i)
		var want: String = pick.call(pname)
		if want != "" and present.has(want):
			map.set_skeleton_bone_name(pname, want)
			mapped += 1
		else:
			map.set_skeleton_bone_name(pname, "")
			missing.append(pname)

	var err := ResourceSaver.save(map, out_path)
	print("%s -> %s : %d/%d profile bones mapped, err=%d"
			% [scene_path.get_file(), out_path, mapped, profile.bone_size, err])
	if not missing.is_empty():
		print("   unmapped: %s" % ", ".join(missing))

	# Report skeleton bones the profile does not cover, so nothing is a surprise.
	var extra: Array[String] = []
	for i in skel.get_bone_count():
		var b := skel.get_bone_name(i)
		var used := false
		for j in profile.bone_size:
			if map.get_skeleton_bone_name(profile.get_bone_name(j)) == b:
				used = true
				break
		if not used:
			extra.append(b)
	if not extra.is_empty():
		print("   skeleton bones outside the profile (%d): %s" % [extra.size(), ", ".join(extra)])
	root.free()

func _find_skeleton(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n
	for c in n.get_children():
		var r := _find_skeleton(c)
		if r != null:
			return r
	return null
