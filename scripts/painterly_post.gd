class_name PainterlyPost
extends CanvasLayer
## Full-screen painterly pass: a Kuwahara brush-stroke filter (flat, painted colour patches that
## still keep edges and texture detail), a warm storybook colour grade, soft-lifted shadows and a
## faint canvas grain. Press P to switch it on and off to compare with the plain render.

const SHADER_CODE := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear;
uniform int radius = 2;
uniform float saturation = 1.12;
uniform float warmth = 0.06;
uniform float contrast = 1.06;
uniform float shadow_lift = 0.07;
uniform float grain = 0.018;
uniform float enabled = 1.0;

float luma(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

void fragment() {
	vec2 px = SCREEN_PIXEL_SIZE;
	vec3 base = texture(screen_tex, SCREEN_UV).rgb;
	vec3 col = base;
	if (enabled > 0.5) {
		vec3 mean0 = vec3(0.0), mean1 = vec3(0.0), mean2 = vec3(0.0), mean3 = vec3(0.0);
		float v0 = 0.0, v1 = 0.0, v2 = 0.0, v3 = 0.0;
		float n = float((radius + 1) * (radius + 1));
		for (int j = -radius; j <= 0; j++) {
			for (int i = -radius; i <= 0; i++) {
				vec3 c = texture(screen_tex, SCREEN_UV + vec2(float(i), float(j)) * px).rgb;
				mean0 += c; v0 += luma(c) * luma(c);
			}
		}
		for (int j = -radius; j <= 0; j++) {
			for (int i = 0; i <= radius; i++) {
				vec3 c = texture(screen_tex, SCREEN_UV + vec2(float(i), float(j)) * px).rgb;
				mean1 += c; v1 += luma(c) * luma(c);
			}
		}
		for (int j = 0; j <= radius; j++) {
			for (int i = -radius; i <= 0; i++) {
				vec3 c = texture(screen_tex, SCREEN_UV + vec2(float(i), float(j)) * px).rgb;
				mean2 += c; v2 += luma(c) * luma(c);
			}
		}
		for (int j = 0; j <= radius; j++) {
			for (int i = 0; i <= radius; i++) {
				vec3 c = texture(screen_tex, SCREEN_UV + vec2(float(i), float(j)) * px).rgb;
				mean3 += c; v3 += luma(c) * luma(c);
			}
		}
		mean0 /= n; mean1 /= n; mean2 /= n; mean3 /= n;
		v0 = abs(v0 / n - luma(mean0) * luma(mean0));
		v1 = abs(v1 / n - luma(mean1) * luma(mean1));
		v2 = abs(v2 / n - luma(mean2) * luma(mean2));
		v3 = abs(v3 / n - luma(mean3) * luma(mean3));
		// Blend the four brush-patch averages by how calm each one is, instead of snapping to the single
		// calmest one. The snapping is what made busy areas such as water look blocky and pixelated.
		float w0 = 1.0 / (1.0 + pow(v0 * 1000.0 + 0.000001, 3.0));
		float w1 = 1.0 / (1.0 + pow(v1 * 1000.0 + 0.000001, 3.0));
		float w2 = 1.0 / (1.0 + pow(v2 * 1000.0 + 0.000001, 3.0));
		float w3 = 1.0 / (1.0 + pow(v3 * 1000.0 + 0.000001, 3.0));
		col = (mean0 * w0 + mean1 * w1 + mean2 * w2 + mean3 * w3) / (w0 + w1 + w2 + w3);
		// keep a little of the original so fine texture survives
		col = mix(col, base, 0.35);
		// storybook grade
		float l = luma(col);
		col = mix(vec3(l), col, saturation);
		col += vec3(warmth, warmth * 0.45, -warmth * 0.7) * (0.4 + l);
		col = (col - 0.5) * contrast + 0.5;
		col = col * (1.0 - shadow_lift) + vec3(0.62, 0.7, 0.95) * shadow_lift * (1.0 - l);
		// canvas grain
		vec2 g = floor(FRAGCOORD.xy / 2.0);
		float h = fract(sin(dot(g, vec2(12.9898, 78.233))) * 43758.5453);
		col += (h - 0.5) * grain;
	}
	COLOR = vec4(clamp(col, 0.0, 1.0), 1.0);
}
"""

var _mat: ShaderMaterial

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	layer = -1   # under the on-screen text, over the 3D picture
	var rect := ColorRect.new()
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = SHADER_CODE
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	rect.material = _mat
	add_child(rect)

func _unhandled_input(event: InputEvent) -> void:
	if _mat and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_P:
		var on: bool = _mat.get_shader_parameter("enabled") < 0.5
		_mat.set_shader_parameter("enabled", 1.0 if on else 0.0)

func tune(param: String, value) -> void:
	if _mat:
		_mat.set_shader_parameter(param, value)

func set_enabled(on: bool) -> void:
	if _mat:
		_mat.set_shader_parameter("enabled", 1.0 if on else 0.0)
