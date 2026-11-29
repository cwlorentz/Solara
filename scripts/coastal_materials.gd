class_name CoastalMaterials
extends RefCounted
## Gives the Blender-made coastal pieces their in-game look:
## weathered futuristic concrete and see-through glass.
## Call CoastalMaterials.apply(building_node) after instancing a .glb.

static var _concrete: Dictionary = {}

static func _noise_tex(freq: float, seed_: int) -> NoiseTexture2D:
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.seed = seed_
	n.fractal_octaves = 4
	var t := NoiseTexture2D.new()
	t.noise = n
	t.seamless = true
	var g := Gradient.new()
	g.set_color(0, Color(0.8, 0.8, 0.8))
	g.set_color(1, Color(1, 1, 1))
	t.color_ramp = g
	t.width = 512
	t.height = 512
	return t

static func _concrete_mat(base: Color) -> StandardMaterial3D:
	var key := base.to_html()
	if _concrete.has(key):
		return _concrete[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = base
	m.albedo_texture = _noise_tex(0.035, 3)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(0.18, 0.18, 0.18)
	m.roughness = 0.9
	m.normal_enabled = true
	var nt := _noise_tex(0.08, 11)
	nt.color_ramp = null
	nt.as_normal_map = true
	nt.bump_strength = 4.0
	m.normal_texture = nt
	m.normal_scale = 0.6
	_concrete[key] = m
	return m

static func apply(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			if src == null:
				continue
			match src.resource_name:
				"concrete":
					mi.set_surface_override_material(s, _concrete_mat(Color(0.86, 0.84, 0.79)))
				"concrete_dark":
					mi.set_surface_override_material(s, _concrete_mat(Color(0.62, 0.62, 0.60)))
				"glass":
					var g := StandardMaterial3D.new()
					g.albedo_color = Color(0.55, 0.85, 0.9, 0.35)
					g.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					g.roughness = 0.05
					g.metallic = 0.3
					mi.set_surface_override_material(s, g)
