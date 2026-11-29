class_name CoastalMaterials
extends RefCounted
## Gives the Blender-made coastal pieces their in-game look: real photographed surfaces
## (Poly Haven, CC0, 2K) tinted toward soft pastels so everything reads as one painted world.
## Call CoastalMaterials.apply(building_node) after instancing a .glb.

const TEX := "res://assets/textures/"

# material name in the .glb -> [texture folder, pastel tint, tiles per metre, roughness scale]
const SURFACES := {
	"concrete": ["concrete_wall_008", Color(1.0, 0.97, 0.9), 0.5, 1.0],
	"concrete_dark": ["brushed_concrete_03", Color(0.84, 0.88, 0.88), 0.45, 1.0],
	"white": ["clay_plaster", Color(1.0, 0.99, 0.95), 0.5, 1.0],
	"metal": ["painted_metal_shutter", Color(0.8, 0.95, 0.95), 1.5, 1.0],
	"wood": ["brown_planks_03", Color(1.0, 0.92, 0.8), 0.9, 1.0],
	"barrel": ["brown_planks_03", Color(0.9, 0.78, 0.62), 1.6, 1.0],
	"fabric": ["cotton_jersey", Color(1.0, 0.78, 0.55), 1.2, 1.0],
	"terracotta": ["patterned_terracotta_tiling", Color(1.0, 0.85, 0.75), 1.0, 1.0],
	"soil": ["farm_soil", Color(0.85, 0.78, 0.7), 1.2, 1.0],
	"leaf": ["leafy_grass", Color(0.8, 1.0, 0.75), 1.0, 1.0],
	"vine_stem": ["bark_brown_01", Color(0.9, 0.85, 0.75), 2.0, 1.0],
}

static var _cache: Dictionary = {}

static func _pbr(key: String) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var d: Array = SURFACES[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(TEX + d[0] + "/albedo.jpg")
	m.albedo_color = d[1]
	m.normal_enabled = true
	m.normal_texture = load(TEX + d[0] + "/normal.jpg")
	m.roughness_texture = load(TEX + d[0] + "/rough.jpg")
	m.roughness = d[3]
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * d[2]
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if key == "leaf" or key == "fabric":
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if key == "metal":
		m.metallic = 0.2
	_cache[key] = m
	return m

static func _special(key: String) -> StandardMaterial3D:
	if _cache.has(key):
		return _cache[key]
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if key == "glass":
		m.albedo_color = Color(0.7, 0.92, 0.95, 0.3)
		m.roughness = 0.04
		m.metallic = 0.2
	else: # water
		m.albedo_color = Color(0.35, 0.75, 0.85, 0.75)
		m.roughness = 0.03
		m.metallic = 0.1
	_cache[key] = m
	return m

static func apply(root: Node) -> void:
	for n in root.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		for s in mi.mesh.get_surface_count():
			var src := mi.mesh.surface_get_material(s)
			if src == null:
				continue
			var nm := src.resource_name
			if SURFACES.has(nm):
				mi.set_surface_override_material(s, _pbr(nm))
			elif nm == "glass" or nm == "water":
				mi.set_surface_override_material(s, _special(nm))
