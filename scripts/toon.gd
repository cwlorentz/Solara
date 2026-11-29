class_name Toon
extends RefCounted
# Shared painterly "cartoon" look: soft cel-shaded surfaces with clean dark outlines.
# Used by buildings, kit pieces, the car and the character.

static var _outline_shader: Shader

const OUTLINE_COLOR := Color(0.06, 0.04, 0.14)

# A dark outline drawn behind a surface. Attach it as `next_pass` of a material.
# mode: 0 = boxes, 1 = round (cylinders), 2 = follow surface normals (capsules, smooth shapes)
static func outline(width: float = 0.12, mode: int = 0) -> ShaderMaterial:
	if _outline_shader == null:
		_outline_shader = Shader.new()
		_outline_shader.code = """
shader_type spatial;
render_mode unshaded, cull_front;
uniform float width = 0.12;
uniform int mode = 0;
uniform vec4 line_color : source_color = vec4(0.06, 0.04, 0.14, 1.0);
void vertex() {
	vec3 d = sign(VERTEX);
	if (mode == 1) {
		vec2 n = normalize(VERTEX.xz + vec2(0.0001));
		d = vec3(n.x, sign(VERTEX.y), n.y);
	} else if (mode == 2) {
		d = NORMAL;
	}
	VERTEX += d * width;
}
void fragment() {
	ALBEDO = line_color.rgb;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _outline_shader
	m.set_shader_parameter("width", width)
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("line_color", OUTLINE_COLOR)
	return m

# A soft cel-shaded plain colour with an outline.
static func material(color: Color, outline_width: float = 0.1, outline_mode: int = 0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 0.9
	if outline_width > 0.0:
		m.next_pass = outline(outline_width, outline_mode)
	return m

# A glowing, unlit-looking material (neon).
# Every glow material is remembered so the day-night cycle can dim neon in daylight.
static var glows: Array = []

static func glow(color: Color, energy: float = 2.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	glows.append([weakref(m), energy])
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

# --- Detailed textured surfaces -------------------------------------------------

# Wall looks you can pick from. The name is the folder in res://assets/textures/.
const WALL_TEXTURES := ["blue_metal_plate", "corrugated_iron_03", "painted_metal_shutter", "worn_mossy_plasterwall"]

static func tex(folder: String, file: String) -> Texture2D:
	var path := "res://assets/textures/%s/%s.jpg" % [folder, file]
	if ResourceLoader.exists(path):
		return load(path) as Texture2D
	return null

# A detailed painted/photo surface with moss growth and optional lit windows.
static func surface(texture_folder: String, tint: Color, tint_strength: float = 0.6, tex_scale: float = 0.18, growth: float = 0.0, seed_value: float = 1.0, outline_width: float = 0.0) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/solar_surface.gdshader") as Shader
	m.set_shader_parameter("albedo_tex", tex(texture_folder, "albedo"))
	m.set_shader_parameter("normal_tex", tex(texture_folder, "normal"))
	m.set_shader_parameter("rough_tex", tex(texture_folder, "rough"))
	m.set_shader_parameter("moss_tex", tex("worn_mossy_plasterwall", "albedo"))
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("tint_strength", tint_strength)
	m.set_shader_parameter("tex_scale", tex_scale)
	m.set_shader_parameter("growth", growth)
	m.set_shader_parameter("seed_value", seed_value)
	if outline_width > 0.0:
		m.next_pass = outline(outline_width, 0)
	return m

# Building wall: detailed texture, moss, and a grid of lit and dark windows.
# `size` is the block's size, used to line the window grid up with the ground and corners.
static func wall_material(wall_color: Color, size: Vector3, window_a: Color, window_b: Color, seed_value: float, round_radius: float = 0.0, windows: bool = true, texture_index: int = 0, growth: float = 0.3) -> ShaderMaterial:
	var folder: String = WALL_TEXTURES[clampi(texture_index, 0, WALL_TEXTURES.size() - 1)]
	var scale_for := 0.2
	var m := surface(folder, wall_color, 0.75, scale_for, growth, seed_value)
	m.set_shader_parameter("windows_on", windows)
	m.set_shader_parameter("window_color_a", window_a)
	m.set_shader_parameter("window_color_b", window_b)
	m.set_shader_parameter("half_size", size * 0.5)
	m.set_shader_parameter("round_radius", round_radius)
	m.set_shader_parameter("dirt", 0.25)
	m.next_pass = outline(0.1, 1 if round_radius > 0.0 else 0)
	return m

# Leafy, swaying foliage for trees, bushes and vines.
static func foliage(color_low: Color, color_high: Color, radius: float = 1.0, outline_width: float = 0.05) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/foliage.gdshader") as Shader
	m.set_shader_parameter("leaf_tex", tex("leafy_grass", "albedo"))
	m.set_shader_parameter("color_low", color_low)
	m.set_shader_parameter("color_high", color_high)
	m.set_shader_parameter("radius", radius)
	if outline_width > 0.0:
		m.next_pass = outline(outline_width, 2)
	return m
