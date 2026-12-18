@tool
extends EditorScenePostImport

## coloso.glb carries KHR_lights_punctual values straight out of Blender, in
## watts: the braziers import at ~13,600 energy with a 4096 m range and the sun
## at ~1,500. Godot wants roughly 1 for a sun and single digits for an omni, so
## the scene renders pure white without this. Rescaling here bakes the fix into
## the imported scene instead of patching it every time it loads.

const SUN_ENERGY := 1.05
const BRAZIER_ENERGY := 3.2
const BRAZIER_RANGE := 13.0
const TUNNEL_ENERGY := 5.0
const TUNNEL_RANGE := 18.0

## The glTF carries material names, roughness and metallic, but every base
## colour is pure white: the colours lived in Blender procedural node graphs,
## which glTF cannot export. They are reapplied here by name, with a mild
## triplanar noise so large stone faces are not flat.
##   name -> [albedo, roughness, metallic, noise scale (0 = no noise)]
const PALETTE := {
	"M_Travertine":     [Color(0.74, 0.67, 0.54), 0.88, 0.0, 0.35],
	"M_SeatStone":      [Color(0.67, 0.63, 0.55), 0.90, 0.0, 0.30],
	"M_Marble":         [Color(0.86, 0.84, 0.80), 0.35, 0.0, 0.18],
	"M_Brick":          [Color(0.49, 0.31, 0.25), 0.92, 0.0, 0.55],
	"M_Pavers":         [Color(0.55, 0.52, 0.47), 0.82, 0.0, 0.45],
	"M_Sand":           [Color(0.78, 0.67, 0.48), 0.97, 0.0, 0.70],
	"M_Ground":         [Color(0.40, 0.36, 0.30), 0.95, 0.0, 0.60],
	"M_Iron":           [Color(0.24, 0.24, 0.26), 0.55, 0.90, 0.0],
	"M_Wood":           [Color(0.32, 0.22, 0.13), 0.80, 0.0, 0.40],
	"M_Banner_Crimson": [Color(0.52, 0.09, 0.12), 0.85, 0.0, 0.0],
	"M_Void":           [Color(0.08, 0.07, 0.06), 1.00, 0.0, 0.0],
}

func _post_import(scene: Node) -> Object:
	var omnis := 0
	var suns := 0
	for node in scene.find_children("*", "Light3D", true, false):
		if node is DirectionalLight3D:
			var d := node as DirectionalLight3D
			d.light_energy = SUN_ENERGY
			d.shadow_enabled = true
			d.directional_shadow_max_distance = 120.0
			suns += 1
		elif node is OmniLight3D:
			var o := node as OmniLight3D
			var tunnel := o.name.begins_with("L_Tunnel")
			o.light_energy = TUNNEL_ENERGY if tunnel else BRAZIER_ENERGY
			o.omni_range = TUNNEL_RANGE if tunnel else BRAZIER_RANGE
			o.omni_attenuation = 1.4
			# 14 shadow-casting omnis is not worth the cost in an open arena.
			o.shadow_enabled = false
			omnis += 1
	var painted := _paint_materials(scene)
	print("coloso post-import: %d directional, %d omni lights rescaled, %d materials coloured"
			% [suns, omnis, painted])
	return scene

func _paint_materials(scene: Node) -> int:
	var done := {}
	for node in scene.find_children("*", "MeshInstance3D", true, false):
		var mi := node as MeshInstance3D
		if mi.mesh == null:
			continue
		for i in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(i)
			if mat == null or not (mat is StandardMaterial3D):
				continue
			var name: String = mat.resource_name
			if done.has(name) or not PALETTE.has(name):
				continue
			done[name] = true
			var spec: Array = PALETTE[name]
			var sm := mat as StandardMaterial3D
			sm.albedo_color = spec[0]
			sm.roughness = spec[1]
			sm.metallic = spec[2]
			var noise_scale: float = spec[3]
			if noise_scale > 0.0:
				sm.albedo_texture = _stone_noise()
				sm.uv1_triplanar = true
				sm.uv1_scale = Vector3.ONE * noise_scale
	return done.size()

## Grey mottling kept in a narrow band so it shades the colour rather than
## darkening it: the texture multiplies albedo_color.
func _stone_noise() -> NoiseTexture2D:
	var noise := FastNoiseLite.new()
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.012
	noise.fractal_octaves = 4

	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.72, 0.72, 0.72))
	ramp.set_color(1, Color(1.0, 1.0, 1.0))

	var tex := NoiseTexture2D.new()
	tex.width = 512
	tex.height = 512
	tex.seamless = true
	tex.noise = noise
	tex.color_ramp = ramp
	return tex
