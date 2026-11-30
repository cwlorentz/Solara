class_name PaintedSky
extends MeshInstance3D
## Big soft storybook clouds on a dome around the world. They follow the day-night clock
## (white by day, warm at dusk, dark and dim at night). Drawn behind everything else.

const SHADER_CODE := """
shader_type spatial;
render_mode unshaded, cull_front, depth_draw_never, blend_mix, fog_disabled;
uniform vec3 lit_color : source_color = vec3(1.0, 0.99, 0.95);
uniform vec3 shade_color : source_color = vec3(0.72, 0.8, 0.93);
uniform float brightness = 1.0;
uniform float cover = 0.5;
varying vec3 dir;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
float fbm(vec2 p) {
	float a = 0.5, s = 0.0;
	for (int i = 0; i < 5; i++) { s += a * noise(p); p *= 2.03; a *= 0.5; }
	return s;
}
void vertex() { dir = normalize(VERTEX); }
void fragment() {
	vec3 d = normalize(dir);
	if (d.y < 0.02) discard;
	vec2 uv = d.xz / (d.y + 0.25) * 1.3 + vec2(TIME * 0.004, 0.0);
	float n = fbm(uv * 1.1);
	float puff = smoothstep(1.0 - cover - 0.05, 1.0 - cover + 0.12, n);
	// painterly lighting: the upper-left of each puff catches the light
	float n2 = fbm(uv * 1.1 + vec2(0.06, -0.08));
	float lit = smoothstep(-0.05, 0.1, n - n2 + 0.02);
	vec3 col = mix(shade_color, lit_color, lit) * brightness;
	float fade = smoothstep(0.02, 0.22, d.y);
	ALBEDO = col;
	ALPHA = puff * fade * 0.95;
}
"""

var _mat: ShaderMaterial
var _daynight: Node

func _ready() -> void:
	var sm := SphereMesh.new()
	sm.radius = 1000.0
	sm.height = 2000.0
	sm.radial_segments = 48
	sm.rings = 24
	mesh = sm
	var sh := Shader.new()
	sh.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	material_override = _mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sorting_offset = -1000.0
	_daynight = get_node_or_null("../DayNight")

func _process(_dt: float) -> void:
	if _mat == null:
		return
	var hour := 13.0
	if _daynight and _daynight.get("hour") != null:
		hour = float(_daynight.get("hour"))
	var elev := sin((hour - 6.0) / 12.0 * PI)
	var day := clampf(elev * 3.0, 0.0, 1.0)
	var dusk := clampf(1.0 - absf(elev) * 3.0, 0.0, 1.0)
	var lit := Color(1.0, 0.99, 0.95).lerp(Color(1.0, 0.72, 0.5), dusk)
	_mat.set_shader_parameter("lit_color", lit)
	_mat.set_shader_parameter("brightness", lerpf(0.18, 1.0, day))
	if get_viewport().get_camera_3d():
		global_position = get_viewport().get_camera_3d().global_position
