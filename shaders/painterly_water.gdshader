shader_type spatial;
render_mode depth_draw_always, cull_disabled, specular_disabled;
// Realistic water with a painterly finish (the painterly filter does the brush work on top).
//  - smooth wave normals from two scrolling seamless normal maps plus a few long swells
//  - planar reflection of the real scenery (mirror camera), strength by Fresnel
//  - depth absorption: red light dies first, so shallows are clear and deep water goes blue-green
//  - the bed shows through the shallows, bent by the ripples
//  - a clean curved waterline from the smooth heightmap, waves that settle toward the shore
//  - smooth sun glitter

#include "res://shaders/shore.gdshaderinc"
uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D normal_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_b : filter_linear_mipmap, repeat_enable;
uniform sampler2D height_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D height_b : filter_linear_mipmap, repeat_enable;   // fine ripples, same noise as normal_b
uniform float ripple_height = 1.0;   // real height of the small ripples near the camera
uniform sampler2D foam_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D reflect_tex : filter_linear, repeat_disable;
uniform float use_reflection = 1.0;

uniform vec3 scatter_col : source_color = vec3(0.02, 0.26, 0.3);   // light scattered back from deep water
uniform vec3 shallow_tint : source_color = vec3(0.5, 0.78, 0.7);
uniform vec3 absorb = vec3(0.42, 0.11, 0.06);                      // per metre: red, green, blue
uniform vec3 foam_col : source_color = vec3(0.95, 0.98, 0.96);
uniform vec3 sky_col : source_color = vec3(0.6, 0.78, 0.95);
uniform float glint = 1.0;
uniform float wave_strength = 0.75;      // ripple detail: 0.1 = glassy, 0.9 = breezy
uniform float foam_width = 0.7;
uniform float refraction = 0.1;
uniform float parallax = 0.4;       // how deep the ripple troughs look (metres of apparent depth)
uniform float wave_height_scale = 0.55; // swell height: 0.07 = glassy, 0.5 = calm lake, 1.0 = rolling
uniform vec2 flow = vec2(0.0, 0.0);
uniform float gl_compat = 0.0;

uniform vec4 hole = vec4(0.0, 0.0, -1.0, 0.0);   // the finer ring inside this one: x, z, half-size
varying vec3 wpos;
varying float shore_k;   // 0 right at the shore, 1 in open water (waves grow with the depth)

// long swells as travelling sines; the same function gives the height (vertex) and the slope (fragment)
const vec2 D1 = vec2(0.9439, 0.3303);
const vec2 D2 = vec2(-0.3714, 0.9285);
const vec2 D3 = vec2(0.6644, -0.7474);

float swell_h(vec2 p, float t) {
	return 0.16 * sin(dot(p, D1) * 0.52 - t * 0.75)
		+ 0.10 * sin(dot(p, D2) * 0.88 - t * 0.95 + 1.3)
		+ 0.055 * sin(dot(p, D3) * 1.45 - t * 1.25 + 2.1);
}

vec2 swell(vec2 p, float t) {
	return D1 * 0.16 * 0.52 * cos(dot(p, D1) * 0.52 - t * 0.75)
		+ D2 * 0.10 * 0.88 * cos(dot(p, D2) * 0.88 - t * 0.95 + 1.3)
		+ D3 * 0.055 * 1.45 * cos(dot(p, D3) * 1.45 - t * 1.25 + 2.1);
}

void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	// real wave geometry; calmer toward the horizon where the mesh is coarse
	float far_fade = 1.0 / (1.0 + length(wpos.xz - CAMERA_POSITION_WORLD.xz) / 260.0);
	// near the beach the swell and the ripples die away: the water settles flat and the lapping is done at the
	// water's edge by the shore swash instead of the whole surface heaving over the sand
	vec2 vg;
	float vin;
	float vgh = ground_smooth(wpos.xz, vg, vin);
	shore_k = mix(1.0, smoothstep(0.1, 2.6, wpos.y - vgh), vin);
	VERTEX.y += swell_h(wpos.xz, TIME) * wave_height_scale * far_fade * shore_k;
	// the small ripples are real geometry close to the camera (so they show up when you swim or kneel at the
	// water), and fade back to the painted normal-map look in the distance
	float near_d = length(wpos.xz - CAMERA_POSITION_WORLD.xz);
		float near_r = 1.0 - smoothstep(8.0, 40.0, near_d);
		float near_s = 1.0 - smoothstep(3.0, 14.0, near_d);
	if (near_r > 0.0) {
		vec2 fl = flow * TIME;
		float ra = textureLod(height_tex, wpos.xz * 0.035 + vec2(TIME * 0.006, TIME * 0.004) - fl * 0.035, 0.0).r - 0.5;
		float rb = textureLod(height_b, wpos.xz * 0.11 + vec2(-TIME * 0.009, TIME * 0.007) - fl * 0.11, 0.0).r - 0.5;
		VERTEX.y += (ra * 0.22 + rb * 0.14 * near_s) * wave_strength * ripple_height * near_r * shore_k;
	}
}

void fragment() {
	// the next finer ring covers this patch: leave it to that one
	if (hole.z > 0.0 && max(abs(wpos.x - hole.x), abs(wpos.z - hole.y)) < hole.z) {
		discard;
	}
	float t = TIME;
	vec2 p = wpos.xz;
	float cam_dist = length((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - INV_VIEW_MATRIX[3].xyz);

	// --- smooth wave normal; fades out with distance so far water doesn't shimmer
	vec2 fl = flow * t;
	// ripple parallax: troughs look deeper by sliding the lookups along the view direction
	vec3 vdir_w = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
	vec2 poff = -vdir_w.xz / max(vdir_w.y, 0.25) * parallax;
	float ph = texture(height_tex, p * 0.035 + vec2(t * 0.006, t * 0.004) - fl * 0.035).r - 0.5;
	ph += texture(height_tex, (p + poff * ph) * 0.035 + vec2(t * 0.006, t * 0.004) - fl * 0.035).r - 0.5;
	p += poff * ph * 0.5 * (1.0 / (1.0 + cam_dist * 0.02));
	vec3 na = texture(normal_a, p * 0.035 + vec2(t * 0.006, t * 0.004) - fl * 0.035).xyz * 2.0 - 1.0;
	vec3 nb = texture(normal_b, p * 0.11 + vec2(-t * 0.009, t * 0.007) - fl * 0.11).xyz * 2.0 - 1.0;
	vec3 nc = texture(normal_b, p * 0.37 + vec2(t * 0.02, -t * 0.015) - fl * 0.37).xyz * 2.0 - 1.0;
	float fade = 1.0 / (1.0 + cam_dist * 0.012);
	vec2 grad = (na.xy * 0.55 + nb.xy * 0.28 + nc.xy * 0.07 * fade) * wave_strength * mix(0.35, 1.0, fade) + swell(p, t) * wave_height_scale;
	vec3 n_w = normalize(vec3(-grad.x, 1.0, -grad.y));
	vec3 n_v = normalize((VIEW_MATRIX * vec4(n_w, 0.0)).xyz);

	// --- seen from underneath: a bright window of sky straight up, and a dark mirror beyond it
	float cosu = clamp(-dot(n_v, normalize(VIEW)), 0.0, 1.0);
	float uwin = smoothstep(0.5, 0.72, cosu);
	float flick = 0.5 + 0.5 * sin(p.x * 1.7 + p.y * 1.3 + t * 2.0) * sin(p.x * 0.9 - p.y * 1.1 + t * 1.4);
	vec3 under_em = mix(vec3(0.03, 0.2, 0.26), sky_col * (1.25 + 0.45 * flick), uwin * 0.95);

	// --- how deep is the water under this pixel?
	float d = texture(depth_tex, SCREEN_UV).r;
	float zndc = (gl_compat > 0.5) ? d * 2.0 - 1.0 : d;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zndc, 1.0);
	vp.xyz /= vp.w;
	float surf_z = -VERTEX.z;
	float depth_m = max(-vp.z - surf_z, 0.0);
	// at the shore the depth comes from the smooth heightmap instead of the triangle mesh: a clean curved waterline
	vec2 sg;
	float sin_;
	float sgh = ground_smooth(wpos.xz, sg, sin_);
	float depth_sm = mix(depth_m, max(wpos.y - sgh, 0.0), sin_);
	float shore_w = 1.0 - smoothstep(0.0, 0.9, depth_sm);

	// --- what is under the water: the bed, seen through a ripple-bent lens
	vec2 ruv = SCREEN_UV + n_v.xy * refraction * clamp(depth_m * 0.5, 0.0, 1.0) * fade;
	float d2 = texture(depth_tex, ruv).r;
	float zndc2 = (gl_compat > 0.5) ? d2 * 2.0 - 1.0 : d2;
	vec4 vp2 = INV_PROJECTION_MATRIX * vec4(ruv * 2.0 - 1.0, zndc2, 1.0);
	vp2.xyz /= vp2.w;
	if (-vp2.z < surf_z) ruv = SCREEN_UV;   // never drag in things that stand in front of the water
	vec3 bed = texture(screen_tex, ruv).rgb;

	// --- absorption + scattering (Beer-Lambert)
	float thick = depth_m / max(abs(dot(normalize(VIEW), n_v)), 0.25);
	vec3 trans = exp(-absorb * thick);
	vec3 under = bed * trans * mix(vec3(1.0), shallow_tint, 1.0 - trans.r);
	under = mix(under, under * vec3(0.85, 1.08, 1.02) + vec3(0.015, 0.09, 0.08), shore_w * 0.5);   // glowing turquoise shallows
	vec3 scatter = scatter_col * (1.0 - exp(-thick * 0.18));

	// --- reflection of the real scenery, strength by Fresnel
	float cosv = clamp(dot(n_v, normalize(VIEW)), 0.0, 1.0);
	float fresnel = 0.02 + 0.98 * pow(1.0 - cosv, 5.0);
	vec2 rf = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + n_v.xy * 0.015 * fade * vec2(1.0, -1.0);
	vec3 refl = mix(sky_col, texture(reflect_tex, clamp(rf, vec2(0.002), vec2(0.998))).rgb, use_reflection);
	float F = clamp(fresnel * 1.2 + 0.06, 0.0, 0.97);

	// --- stylised ripple patches: broad bands stretched along the flow, like painted strokes,
	// that catch the sky while the water between them stays clear and shows the bed
	vec2 sp = p * vec2(0.07, 0.24) + vec2(t * 0.012, t * 0.004);
	float pa = texture(foam_tex, sp).r;
	float pb = texture(foam_tex, p * vec2(0.17, 0.52) - vec2(t * 0.02, -t * 0.006) + pa * 0.15).r;
	float pc = texture(foam_tex, p * vec2(0.45, 1.3) + vec2(t * 0.03, 0.0)).r;
	float patches = smoothstep(0.46, 0.62, pa * 0.55 + pb * 0.33 + pc * 0.12) * mix(0.55, 1.0, fade) * mix(0.4, 1.0, smoothstep(0.3, 2.0, depth_sm));
	F = clamp(F + patches * 0.3 * (1.0 - F), 0.0, 0.95);
	refl = mix(refl, sky_col, patches * 0.25);

	// --- foam: only a faint lace along the waterline (the swash on the sand carries the leading edge), and the odd
	// crest far from shore
	float fn = texture(foam_tex, p * 0.28 + vec2(0.0, t * 0.012)).r;
	float fn2 = texture(foam_tex, p * 0.9 - vec2(t * 0.02, 0.0)).r;
	float lace = smoothstep(0.5, 0.75, fn * 0.55 + fn2 * 0.55);
	float edge_band = smoothstep(0.22, 0.0, depth_sm);
	float foam = edge_band * lace * 0.55;
	float crest = smoothstep(0.24, 0.34, swell_h(wpos.xz, t)) * smoothstep(0.5, 0.75, fn * 0.7 + fn2 * 0.4 + 0.1);
	foam = max(foam, crest * 0.4 * wave_height_scale * (1.0 - shore_w));
	foam = clamp(foam, 0.0, 0.8);
	// what is already lit (the bed and the mirrored scenery) glows from the surface;
	// the scattered body colour and the foam are lit by the real lights, so they follow the sun, shadows and dusk
	vec3 lit_part = scatter * (1.0 - F);
	vec3 seen_part = mix(under, refl, F);
	ALBEDO = mix(lit_part, foam_col * 0.85, foam);
	EMISSION = seen_part * (1.0 - foam);
	NORMAL = n_v;
	ROUGHNESS = 0.05;
	ALPHA = smoothstep(0.0, 0.3, depth_sm);
	if (!FRONT_FACING) {
		ALBEDO = vec3(0.0);
		EMISSION = under_em;
		ALPHA = 1.0;
	}
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI;
	// sun and moon glints: sharp, shadowed by towers and trees
	vec3 h = normalize(LIGHT + VIEW);
	float nh = max(dot(NORMAL, h), 0.0);
	float s = pow(nh, 300.0) * 2.5 + pow(nh, 60.0) * 0.12;
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * s * glint * step(0.001, ndl);
}
