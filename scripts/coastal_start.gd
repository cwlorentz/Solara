@tool
class_name CoastalStart
extends Node3D
## Start area for the coastal solarpunk city: a lawn, a stretch of sea, and the first modular
## layered building (assets/models/coastal/layered_a.glb) with its real textures and props.

# The example buildings made with the modular kit (name, file, position on the lawn).
const BUILDINGS := [
	["LayeredBuilding", "res://assets/models/coastal/layered_a.glb", Vector3(0, 0, 0)],
	["RoundTower", "res://assets/models/coastal/tower_a.glb", Vector3(-24, 0, -16)],
	["DomeHouse", "res://assets/models/coastal/dome_house_a.glb", Vector3(-26, 0, 12)],
]
const GRASS := "res://assets/textures/leafy_grass/"

const LAWN_SHADER := """
shader_type spatial;
render_mode diffuse_lambert, specular_disabled;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform vec3 green_a : source_color = vec3(0.1, 0.3, 0.06);
uniform vec3 green_b : source_color = vec3(0.3, 0.46, 0.08);
uniform vec3 green_c : source_color = vec3(0.06, 0.26, 0.1);
varying vec3 wpos;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 p = wpos.xz;
	vec3 tex = texture(grass_tex, p * 0.25).rgb;
	float big = noise(p * 0.045);
	float mid = noise(p * 0.19 + 7.0);
	vec3 col = mix(green_a, green_b, smoothstep(0.35, 0.75, big));
	col = mix(col, green_c, smoothstep(0.55, 0.85, mid) * 0.5);
	col *= 0.5 + tex * 0.6;
	// scattered wildflowers (cell dots)
	vec2 cell = floor(p * 1.6);
	vec2 f = fract(p * 1.6) - 0.5;
	float r = hash(cell);
	vec2 off = vec2(hash(cell + 3.1), hash(cell + 9.7)) - 0.5;
	float d = length(f - off * 0.6);
	float dot_ = smoothstep(0.1, 0.07, d) * step(0.93, r);
	vec3 fl = r < 0.95 ? vec3(1.0, 0.55, 0.7) : (r < 0.97 ? vec3(1.0, 0.97, 0.85) : (r < 0.985 ? vec3(1.0, 0.85, 0.3) : vec3(0.7, 0.6, 1.0)));
	col = mix(col, fl, dot_);
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
"""

func _ready() -> void:
	_ground()
	_sea()
	if not Engine.is_editor_hint():
		add_child(PainterlyPost.new())
		var sky := PaintedSky.new()
		sky.name = "PaintedSky"
		add_child(sky)
	for d in BUILDINGS:
		var b: Node3D = (load(d[1]) as PackedScene).instantiate()
		b.name = d[0]
		b.position = d[2]
		add_child(b)
		CoastalMaterials.apply(b)
		CoastalProps.apply(b)

func _ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Lawn"
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(110, 1, 110)
	mi.mesh = bm
	var sh := Shader.new()
	sh.code = LAWN_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("grass_tex", load(GRASS + "albedo.jpg"))
	mi.material_override = m
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bm.size
	cs.shape = bs
	body.add_child(cs)
	body.position = Vector3(-40, -0.5 - 0.02, 0)
	add_child(body)
	# distant meadow so the horizon is green, not the sky's grey "ground"
	var far := MeshInstance3D.new()
	far.name = "FarMeadow"
	var pm := PlaneMesh.new()
	pm.size = Vector2(6000, 6000)
	far.mesh = pm
	far.material_override = m
	far.position = Vector3(-40, -1.6, 0)
	add_child(far)

func _sea() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.5, 0.62)
	m.roughness = 0.25
	m.metallic = 0.0
	mi.material_override = m
	# The sea starts at the lawn's +x edge and stretches to the horizon.
	mi.position = Vector3(15 + 450, -1.2, 0)
	add_child(mi)
