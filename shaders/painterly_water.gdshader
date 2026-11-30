shader_type spatial;
render_mode unshaded, depth_draw_always, cull_back;
// Painterly, semi-realistic water (no simulation):
//  - colour from how deep the water is (needs the depth texture), banded a little like paint
//  - the bed shows through the shallows, bent by the ripples (refraction)
//  - soft shoreline foam that breaks up and washes in and out
//  - sky and cloud reflection that grows toward grazing angles
//  - sun glints drawn as short painted dashes
//  - optional flow for rivers (flow = direction * speed)

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;

uniform vec3 shallow_col : source_color = vec3(0.36, 0.78, 0.78);
uniform vec3 mid_col : source_color = vec3(0.14, 0.55, 0.78);
uniform vec3 deep_col : source_color = vec3(0.06, 0.3, 0.6);
uniform vec3 foam_col : source_color = vec3(0.97, 0.99, 0.96);
uniform vec3 sky_horizon : source_color = vec3(0.78, 0.9, 0.97);
uniform vec3 sky_zenith : source_color = vec3(0.34, 0.62, 0.95);
uniform vec3 sun_dir = vec3(0.4, 0.7, 0.5);      // world space, towards the sun
uniform vec3 sun_col : source_color = vec3(1.0, 0.96, 0.82);
uniform float depth_scale = 5.0;                 // metres until the water reads as deep
uniform float foam_width = 1.1;
uniform float ripple_scale = 0.55;
uniform float ripple_strength = 0.35;
uniform float refraction = 0.05;
uniform vec2 flow = vec2(0.0, 0.0);
uniform float gl_compat = 0.0;                   // 1.0 under the Compatibility renderer

varying vec3 wpos;

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x), mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) {
	float a = 0.5; float s = 0.0;
	for (int i = 0; i < 4; i++) { s += a * vnoise(p); p = p * 2.07 + 11.3; a *= 0.5; }
	return s;
}
// the ripple height field: two layers drifting in different directions
float height(vec2 p, float t) {
	vec2 f = flow * t;
	float h1 = fbm(p * ripple_scale + vec2(t * 0.05, t * 0.03) - f);
	float h2 = fbm(p * ripple_scale * 2.3 + vec2(-t * 0.07, t * 0.04) - f * 1.3);
	return h1 * 0.65 + h2 * 0.35;
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}

void fragment() {
	float t = TIME;
	// --- ripple normal from the height field
	vec2 p = wpos.xz;
	float e = 0.12;
	float h = height(p, t);
	float hx = height(p + vec2(e, 0.0), t);
	float hz = height(p + vec2(0.0, e), t);
	vec3 n_w = normalize(vec3((h - hx) * ripple_strength / e * 0.6, 1.0, (h - hz) * ripple_strength / e * 0.6));
	vec3 n_v = normalize((VIEW_MATRIX * vec4(n_w, 0.0)).xyz);

	// --- how deep is the water under this pixel?
	float d = texture(depth_tex, SCREEN_UV).r;
	float zndc = (gl_compat > 0.5) ? d * 2.0 - 1.0 : d;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zndc, 1.0);
	vp.xyz /= vp.w;
	float depth_m = max(-vp.z - (-VERTEX.z), 0.0);

	// --- painted depth colour, softly banded
	float k = 1.0 - exp(-depth_m / depth_scale);
	float bands = mix(k, floor(k * 4.0) / 4.0 + 0.125, 0.35);
	vec3 col = mix(mix(shallow_col, mid_col, smoothstep(0.0, 0.5, bands)), deep_col, smoothstep(0.45, 1.0, bands));
	// the bed shows through the shallows, bent by the ripples
	vec2 ruv = SCREEN_UV + n_v.xy * refraction * clamp(depth_m, 0.0, 1.2);
	vec3 bed = texture(screen_tex, ruv).rgb;
	float see = exp(-depth_m * 0.9);
	col = mix(col, bed * vec3(0.75, 0.95, 0.95) + shallow_col * 0.25, see * 0.7);

	// --- sky + cloud reflection
	vec3 view_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);   // from surface to camera
	vec3 refl = reflect(-view_w, n_w);
	float horizon = pow(1.0 - clamp(refl.y, 0.0, 1.0), 2.5);
	vec3 sky = mix(sky_zenith, sky_horizon, horizon);
	float cl = fbm(refl.xz / (refl.y + 0.3) * 1.2 + t * 0.01);
	sky = mix(sky, vec3(1.0), smoothstep(0.52, 0.7, cl) * 0.55 * clamp(refl.y * 3.0, 0.0, 1.0));
	float fres = pow(1.0 - clamp(dot(n_v, normalize(VIEW)), 0.0, 1.0), 3.0);
	col = mix(col, sky, clamp(0.12 + fres * 0.85, 0.0, 0.92));

	// --- sun glints: short bright dashes, stepped like brush strokes
	vec3 half_w = normalize(sun_dir + view_w);
	float spec = pow(max(dot(n_w, half_w), 0.0), 140.0);
	float dash = step(0.55, vnoise(vec2(p.x * 1.4, p.y * 4.5) + vec2(t * 0.3, 0.0)));
	col += sun_col * smoothstep(0.15, 0.5, spec) * (0.5 + 0.5 * dash);
	// small cream flecks on the wave crests
	float crest = smoothstep(0.7, 0.8, h + (vnoise(p * 2.7 + t * 0.2) - 0.5) * 0.12);
	col = mix(col, foam_col, crest * 0.22);

	// --- shoreline foam: breaks up with noise and washes in and out
	float wash = sin(t * 0.8 + depth_m * 3.0) * 0.18;
	float fn = fbm(p * 1.6 + vec2(0.0, t * 0.15)) - 0.5;
	float foam_line = depth_m + fn * 0.75 + wash;
	float foam = smoothstep(foam_width, foam_width * 0.45, foam_line);
	float foam_hard = smoothstep(foam_width * 0.5, foam_width * 0.4, foam_line + 0.05);
	foam = max(foam * 0.55, foam_hard);
	// a second, thinner broken line farther out
	float line2 = smoothstep(0.1, 0.0, abs(foam_line - foam_width * 1.5)) * step(0.5, vnoise(p * 3.1 + t * 0.2));
	col = mix(col, foam_col, clamp(max(foam, line2 * 0.6), 0.0, 1.0));

	ALBEDO = col;
	ALPHA = clamp(depth_m * 6.0, 0.0, 1.0);
}
