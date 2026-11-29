shader_type spatial;
render_mode diffuse_toon, specular_disabled;
// Detailed painted surface: photo textures projected from all three directions (so any box or
// cylinder gets texture without stretching), tinted to the palette, with moss growing up from the
// ground and an optional grid of lit and dark windows.

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_tex : hint_normal, filter_linear_mipmap, repeat_enable;
uniform sampler2D rough_tex : hint_roughness_gray, filter_linear_mipmap, repeat_enable;
uniform sampler2D moss_tex : source_color, filter_linear_mipmap, repeat_enable;

uniform vec4 tint : source_color = vec4(1.0);
uniform float tint_strength = 0.6;
uniform float tex_scale = 0.18;
uniform float normal_strength = 1.0;
uniform float growth = 0.0;        // 0 = no moss, 1 = lots
uniform float moss_height = 16.0;  // how high moss can climb (metres)
uniform float dirt = 0.0;          // darkening near the ground
uniform float seed_value = 1.0;

global uniform float night;
uniform bool windows_on = false;
uniform vec4 window_color_a : source_color = vec4(1.0, 0.85, 0.5, 1.0);
uniform vec4 window_color_b : source_color = vec4(0.1, 0.9, 1.0, 1.0);
uniform float cell_w = 3.0;
uniform float cell_h = 4.0;
uniform vec3 half_size = vec3(1.0);
uniform float round_radius = 0.0;

varying vec3 w_pos;
varying vec3 w_norm;
varying vec3 local_pos;
varying vec3 local_normal;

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
float fbm(vec2 p) {
	return vnoise(p) * 0.55 + vnoise(p * 2.1 + 7.3) * 0.3 + vnoise(p * 4.3 + 3.1) * 0.15;
}

vec4 tri(sampler2D t, vec3 p, vec3 w) {
	return texture(t, p.zy) * w.x + texture(t, p.xz) * w.y + texture(t, p.xy) * w.z;
}

void vertex() {
	w_pos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	w_norm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	local_pos = VERTEX;
	local_normal = NORMAL;
}

void fragment() {
	vec3 w = pow(abs(w_norm), vec3(4.0));
	w /= (w.x + w.y + w.z);
	vec3 p = w_pos * tex_scale;

	vec3 a = tri(albedo_tex, p, w).rgb;
	float lum = dot(a, vec3(0.3, 0.59, 0.11));
	a = mix(a, vec3(lum) * tint.rgb * 1.8, tint_strength);
	// Slow, painterly colour drift so large walls are never flat.
	a *= mix(0.88, 1.1, fbm(w_pos.xz * 0.07 + w_pos.y * 0.05));

	// Moss climbing up from the ground, thicker on ledges and in patches.
	if (growth > 0.0) {
		float n = fbm(w_pos.xz * 0.4 + w_pos.y * 0.25 + seed_value);
		float low = 1.0 - smoothstep(0.0, moss_height, w_pos.y);
		float ledge = step(0.7, w_norm.y) * 0.35;
		float m = growth * smoothstep(0.45, 0.62, low * 1.3 + n * 0.55 - 0.25 + ledge);
		vec3 mc = tri(moss_tex, p * 1.3, w).rgb * vec3(0.85, 1.0, 0.75);
		a = mix(a, mc, clamp(m, 0.0, 1.0));
	}
	a *= mix(1.0 - dirt, 1.0, smoothstep(0.0, 5.0, w_pos.y));

	float r = tri(rough_tex, p, w).r;
	ROUGHNESS = 0.35 + r * 0.55;

	// Bump from the normal map, blended from three directions.
	vec3 tx = texture(normal_tex, p.zy).xyz * 2.0 - 1.0;
	vec3 ty = texture(normal_tex, p.xz).xyz * 2.0 - 1.0;
	vec3 tz = texture(normal_tex, p.xy).xyz * 2.0 - 1.0;
	vec3 off = vec3(0.0, tx.y, tx.x) * w.x + vec3(ty.x, 0.0, ty.y) * w.y + vec3(tz.x, tz.y, 0.0) * w.z;
	vec3 n_world = normalize(w_norm + off * normal_strength);
	NORMAL = normalize((VIEW_MATRIX * vec4(n_world, 0.0)).xyz);

	ALBEDO = a;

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
		float inner = step(0.28, f.x) * step(f.x, 0.72) * step(0.3, f.y) * step(f.y, 0.7);
		float frame = win - inner;
		float rnd = fract(sin(dot(id + vec2(seed_value), vec2(12.9898, 78.233))) * 43758.5453);
		float lit = step(0.45, rnd);
		vec3 col = mix(window_color_a.rgb, window_color_b.rgb, step(0.85, rnd));
		// Frame (a lighter painted trim), dark glass or glowing glass.
		ALBEDO = mix(ALBEDO, ALBEDO * 1.25 + 0.05, frame);
		ALBEDO = mix(ALBEDO, vec3(0.08, 0.14, 0.2), inner * (1.0 - lit) * 0.9);
		EMISSION = col * inner * lit * (0.12 + 1.1 * night);
	}
}
