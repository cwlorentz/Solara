class_name Toon
extends RefCounted
# Shared painterly "cartoon" look: soft cel-shaded surfaces with clean dark outlines.
# Used by buildings, kit pieces, the car and the character.

static var _outline_shader: Shader
static var _wall_shader: Shader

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
static func glow(color: Color, energy: float = 2.5) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

# Painted wall with a grid of lit and dark windows. `size` is the block's size,
# used to line the window grid up with the ground and corners.
static func wall_material(wall_color: Color, size: Vector3, window_a: Color, window_b: Color, seed_value: float, round_radius: float = 0.0, windows: bool = true) -> ShaderMaterial:
	if _wall_shader == null:
		_wall_shader = Shader.new()
		_wall_shader.code = """
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform vec4 wall_color : source_color = vec4(0.9, 0.85, 0.7, 1.0);
uniform vec4 window_color_a : source_color = vec4(1.0, 0.85, 0.5, 1.0);
uniform vec4 window_color_b : source_color = vec4(0.1, 0.9, 1.0, 1.0);
uniform float cell_w = 3.0;
uniform float cell_h = 4.0;
uniform float seed_value = 1.0;
uniform vec3 half_size = vec3(1.0);
uniform float round_radius = 0.0;
uniform bool windows_on = true;
varying vec3 local_pos;
varying vec3 local_normal;
void vertex() {
	local_pos = VERTEX;
	local_normal = NORMAL;
}
void fragment() {
	float height01 = clamp((local_pos.y + half_size.y) / (half_size.y * 2.0), 0.0, 1.0);
	// Painterly: slightly darker toward the ground, lighter toward the top.
	vec3 base = wall_color.rgb * mix(0.72, 1.05, height01);
	ALBEDO = base;
	ROUGHNESS = 0.9;
	if (windows_on && abs(local_normal.y) < 0.5) {
		float across;
		if (round_radius > 0.0) {
			across = atan(local_pos.z, local_pos.x) * round_radius;
		} else if (abs(local_normal.x) > 0.5) {
			across = local_pos.z + half_size.z;
		} else {
			across = local_pos.x + half_size.x;
		}
		vec2 cell = vec2(across / cell_w, (local_pos.y + half_size.y) / cell_h);
		vec2 id = floor(cell);
		vec2 f = fract(cell);
		float win = step(0.2, f.x) * step(f.x, 0.8) * step(0.22, f.y) * step(f.y, 0.78);
		float rnd = fract(sin(dot(id + vec2(seed_value), vec2(12.9898, 78.233))) * 43758.5453);
		float lit = step(0.45, rnd);
		vec3 col = mix(window_color_a.rgb, window_color_b.rgb, step(0.85, rnd));
		// Dark windows are a deeper tint of the wall, lit windows glow.
		ALBEDO = mix(ALBEDO, base * 0.45, win * (1.0 - lit));
		EMISSION = col * win * lit * 1.1;
	}
}
"""
	var m := ShaderMaterial.new()
	m.shader = _wall_shader
	m.set_shader_parameter("wall_color", wall_color)
	m.set_shader_parameter("window_color_a", window_a)
	m.set_shader_parameter("window_color_b", window_b)
	m.set_shader_parameter("seed_value", seed_value)
	m.set_shader_parameter("half_size", size * 0.5)
	m.set_shader_parameter("round_radius", round_radius)
	m.set_shader_parameter("windows_on", windows)
	m.next_pass = outline(0.12, 1 if round_radius > 0.0 else 0)
	return m
