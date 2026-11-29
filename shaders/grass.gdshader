shader_type spatial;
render_mode diffuse_toon, specular_disabled, cull_disabled;
// Grass blades (crossed triangles) that bend in the wind. Used by GrassPatch.

uniform vec4 base_color : source_color = vec4(0.12, 0.4, 0.18, 1.0);
uniform vec4 tip_color : source_color = vec4(0.7, 0.95, 0.35, 1.0);
uniform float wind = 0.18;

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	float bend = UV.y * UV.y;
	VERTEX.x += sin(TIME * 1.8 + wp.x * 0.7 + wp.z * 0.5) * wind * bend;
	VERTEX.z += cos(TIME * 1.5 + wp.x * 0.5 + wp.z * 0.8) * wind * 0.6 * bend;
}

void fragment() {
	if (abs(UV.x - 0.5) * 2.0 > 1.0 - UV.y) {
		discard;
	}
	ALBEDO = mix(base_color.rgb, tip_color.rgb, UV.y);
	ROUGHNESS = 0.8;
}
