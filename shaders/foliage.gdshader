shader_type spatial;
render_mode diffuse_toon, specular_disabled;
// Leafy, painterly foliage that sways in the wind. Meant for rounded blobs (trees, bushes).

uniform sampler2D leaf_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform vec4 color_low : source_color = vec4(0.1, 0.35, 0.2, 1.0);
uniform vec4 color_high : source_color = vec4(0.5, 0.85, 0.3, 1.0);
uniform float tex_scale = 0.35;
uniform float wind = 0.12;
uniform float radius = 1.0;

varying vec3 w_pos;
varying float h01;

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	h01 = clamp(VERTEX.y / radius * 0.5 + 0.5, 0.0, 1.0);
	float ph = w_pos.x * 0.4 + w_pos.z * 0.3;
	VERTEX.x += sin(TIME * 1.4 + ph) * wind * h01;
	VERTEX.z += cos(TIME * 1.1 + ph * 1.3) * wind * 0.7 * h01;
}

void fragment() {
	vec3 t = texture(leaf_tex, w_pos.xz * tex_scale + w_pos.y * 0.2).rgb;
	float lum = dot(t, vec3(0.33, 0.45, 0.22));
	vec3 base = mix(color_low.rgb, color_high.rgb, h01);
	ALBEDO = base * (0.55 + lum * 1.2);
	ROUGHNESS = 0.8;
	RIM = 0.3;
	RIM_TINT = 0.6;
}
