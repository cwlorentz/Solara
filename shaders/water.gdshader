shader_type spatial;
render_mode blend_mix, cull_disabled, unshaded;
// Falling water: scrolling streaks with soft edges and foam at the bottom.
// UV.y runs 0 (bottom) to 1 (top) along the quad.

uniform vec4 deep_color : source_color = vec4(0.05, 0.45, 0.6, 1.0);
uniform vec4 light_color : source_color = vec4(0.7, 1.0, 1.0, 1.0);
uniform float speed = 2.2;
uniform float streaks = 14.0;

float hash21(vec2 p) {
	return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453);
}
float vnoise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash21(i), hash21(i + vec2(1.0, 0.0)), f.x),
			mix(hash21(i + vec2(0.0, 1.0)), hash21(i + vec2(1.0, 1.0)), f.x), f.y);
}

void fragment() {
	float fall = UV.y * 3.0 + TIME * speed;
	float n = vnoise(vec2(UV.x * streaks, fall * 2.0));
	float n2 = vnoise(vec2(UV.x * streaks * 2.3 + 5.0, fall * 3.5));
	float streak = smoothstep(0.35, 0.8, n * 0.65 + n2 * 0.35);
	float foam = smoothstep(0.12, 0.0, UV.y) * (0.6 + 0.4 * n2);
	vec3 col = mix(deep_color.rgb, light_color.rgb, streak);
	col = mix(col, vec3(1.0), foam);
	ALBEDO = col;
	float edge = smoothstep(0.0, 0.12, UV.x) * smoothstep(1.0, 0.88, UV.x);
	ALPHA = clamp((0.5 + 0.4 * streak + foam) * edge, 0.0, 1.0);
}
