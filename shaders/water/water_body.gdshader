shader_type spatial;
render_mode depth_draw_always, cull_disabled;
// One shader for every kind of water. The WaterBody node bakes the ground under the water and sets `kind` and the
// look/motion parameters from the size of the body, so nothing is set up by hand.
//   kind 0  puddle : still, thin, clear; the wet ground shows through
//   kind 1  lake   : mild wind waves, calm lapping at the shore, natural freshwater colour
//   kind 2  ocean  : swell that steepens and breaks on the shore, runs up and drains back, chop and whitecaps offshore,
//                    Caribbean colours
#include "res://shaders/water/water_common.gdshaderinc"

uniform sampler2D depth_tex : hint_depth_texture, repeat_disable, filter_nearest;
uniform sampler2D screen_tex : hint_screen_texture, repeat_disable, filter_linear;
uniform sampler2D normal_a : filter_linear_mipmap, repeat_enable;
uniform sampler2D normal_b : filter_linear_mipmap, repeat_enable;
uniform sampler2D foam_tex : filter_linear_mipmap, repeat_enable;
uniform sampler2D reflect_tex : filter_linear, repeat_disable;
uniform float planar_on = 0.0;      // 1 = mirror of the real scenery, 0 = sky reflection only
uniform float gl_compat = 0.0;

uniform int kind = 1;
uniform mat3 xform_basis;   // body-local directions -> world
uniform int shape_mode = 0;            // 0 rectangle, 1 ellipse
uniform vec4 hole = vec4(0.0, 0.0, -1.0, 0.0);   // finer ring inside this one: world x, z, half size
uniform vec2 wind_dir = vec2(0.8, 0.6);
uniform float detail_strength = 0.3;   // fine ripple normals
uniform float detail_scale = 0.12;
uniform float edge_soft = 0.15;        // metres of depth over which the water edge fades in
uniform float wet_dark = 0.0;          // puddles: how much the wet ground darkens

uniform vec3 scatter_col : source_color = vec3(0.02, 0.2, 0.2);
uniform vec3 scatter_shallow : source_color = vec3(0.1, 0.5, 0.45);   // the glow of light-bottomed shallows
uniform vec3 shallow_tint : source_color = vec3(0.6, 0.85, 0.8);
uniform vec3 absorb = vec3(0.4, 0.1, 0.07);
uniform vec3 foam_col : source_color = vec3(0.96, 0.98, 0.97);
uniform vec3 sky_col : source_color = vec3(0.6, 0.78, 0.95);       // sky at the horizon
uniform vec3 sky_top : source_color = vec3(0.2, 0.46, 0.85);       // sky overhead

// lake
uniform float lake_amp = 0.05;
// ocean
uniform float swell_period = 7.0;
uniform float swell_height = 1.6;
uniform float chop_amp = 0.35;
uniform float chop_far = 45.0;      // travel time (s) from the shore at which the sea is fully choppy
uniform float runup = 0.35;
uniform float break_ratio = 0.78;

varying vec3 wpos;
varying vec3 wnorm;
varying float v_foam;
varying float v_chop;     // chop height (ocean), for whitecaps

struct Surf {
	vec3 off;     // displacement of the point
	float foam;
	float chop;   // wind-chop steepness, 0 at the shore and growing offshore
};

Surf surface_at(vec3 wp, float t) {
	Surf s;
	s.off = vec3(0.0);
	s.foam = 0.0;
	s.chop = 0.0;
	if (kind == 0) {
		return s;
	}
	float ins;
	float gh = ground_h(wp, ins);
	float d = mix(40.0, water_level - gh, ins);
	vec2 wd = normalize(wind_dir);
	vec2 pw = wp.xz;
	if (kind == 1) {
		float r = smoothstep(0.1, 2.2, d);
		float h = 0.0;
		h += sin(dot(pw, wd) * 0.9 - t * 1.2);
		h += 0.6 * sin(dot(pw, vec2(-wd.y, wd.x) * 0.8 + wd * 0.6) * 1.7 - t * 1.7 + 1.3);
		h += 0.35 * sin(dot(pw, vec2(wd.y, -wd.x) * 0.5 + wd * 0.87) * 3.1 - t * 2.3 + 2.1);
		s.off.y = h * lake_amp * r;
		// calm lapping: the edge breathes in and out by a few centimetres
		float ph = t * 0.8 + sin(pw.x * 0.31 + pw.y * 0.17) * 2.0;
		s.off.y += (1.0 - smoothstep(0.0, 0.6, d)) * 0.035 * (swash_saw(ph) - 0.3);
		s.foam = (1.0 - smoothstep(0.0, 0.18, d)) * smoothstep(0.1, 0.5, swash_saw(ph)) * 0.6;
		return s;
	}
	// ---- ocean
	vec2 lp = (inv_xform * vec4(wp, 1.0)).xz;
	vec2 uv = (lp - dom_origin) / dom_size;
	vec4 wt = textureLod(wave_tex, clamp(uv, vec2(0.0), vec2(1.0)), 0.0);
	float T = wt.r;
	vec2 dir = wt.gb;
	if (dot(dir, dir) < 0.01) {
		dir = wd;
	}
	dir = normalize((xform_basis * vec3(dir.x, 0.0, dir.y)).xz);
	float omega = 6.2831853 / swell_period;
	float far = smoothstep(6.0, chop_far, T);
	// shoaling (Green's law), then the breaking limit
	float shoal = pow(clamp(14.0 / max(d, 0.3), 1.0, 9.0), 0.25);
	float along = textureLod(foam_tex, wp.xz * 0.012, 0.0).r;     // the sea is never even along a wave
	float Hs = swell_height * shoal * (0.8 + 0.5 * along);
	float ratio = Hs / max(d, 0.08);
	float steep = smoothstep(0.2, break_ratio, ratio);
	float H = min(Hs, break_ratio * max(d, 0.0) * 1.05);
	float th = omega * (t + T);
	float a = 0.5 * H;
	float hs = a * wave_profile(th, steep);
	float lean = steep * 0.9;
	float conv = mix(0.35, 0.0, steep);
	vec2 disp = dir * (-conv * a * cos(th) + lean * max(hs, 0.0));
	float h = hs;
	// the bore runs up the beach and the water is pulled back out
	float shore_w = 1.0 - smoothstep(0.0, 2.2, d);
	float sw = swash_saw(omega * (t + T) + 0.8);
	h += shore_w * runup * swell_height * (sw - 0.3);
	// wind chop, growing with the distance from shore
	float chop_g = mix(0.18, 1.0, far) * smoothstep(0.1, 1.5, d);
	float wl[3] = float[3](9.0, 4.6, 2.3);
	float am[3] = float[3](0.16, 0.085, 0.045);
	float rot[3] = float[3](0.0, 0.55, -0.7);
	float chop_h = 0.0;
	for (int i = 0; i < 3; i++) {
		float k = 6.2831853 / wl[i];
		vec2 di = vec2(wd.x * cos(rot[i]) - wd.y * sin(rot[i]), wd.x * sin(rot[i]) + wd.y * cos(rot[i]));
		float c = sqrt(G / k);
		float tt = k * dot(pw, di) - k * c * t + float(i) * 2.1;
		float ai = am[i] * chop_amp * chop_g;
		h += ai * sin(tt);
		disp += di * (ai * 0.9 * cos(tt));
		chop_h += ai * sin(tt) / max(am[i] * chop_amp, 0.001);
	}
	s.off = vec3(disp.x, h, disp.y);
	// foam: breaking crests and their wash, plus whitecaps out at sea
	float crest = smoothstep(0.35, 0.95, 0.5 + 0.5 * sin(th));
	float tail = smoothstep(0.1, 0.9, 0.5 + 0.5 * sin(th - 1.1));
	float brk = smoothstep(0.5, 0.8, ratio);
	s.foam = brk * (0.75 * crest + 0.55 * tail) * (1.0 - smoothstep(0.0, 0.1, 0.1 - d));
	s.chop = far * chop_h;
	s.foam += (1.0 - smoothstep(0.0, 0.35, d)) * (0.35 + 0.5 * sw);
	return s;
}

void vertex() {
	vec3 wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wpos = wp;
	wnorm = vec3(0.0, 1.0, 0.0);
	v_foam = 0.0;
	v_chop = 0.0;
	if (kind != 0) {
		float t = TIME;
		float e = 0.35;
		Surf s0 = surface_at(wp, t);
		Surf sx = surface_at(wp + vec3(e, 0.0, 0.0), t);
		Surf sz = surface_at(wp + vec3(0.0, 0.0, e), t);
		vec3 p0 = wp + s0.off;
		vec3 px = wp + vec3(e, 0.0, 0.0) + sx.off;
		vec3 pz = wp + vec3(0.0, 0.0, e) + sz.off;
		wnorm = normalize(cross(pz - p0, px - p0));
		v_foam = s0.foam;
		v_chop = s0.chop;
		// move the vertex (in world space, through the model matrix)
		VERTEX += (inverse(MODEL_MATRIX) * vec4(s0.off, 0.0)).xyz;
	}
}

void fragment() {
	// only the part of the ring that lies inside the body's shape, and not where a finer ring covers it
	vec2 flp = (inv_xform * vec4(wpos, 1.0)).xz - (dom_origin + dom_size * 0.5);
	vec2 fq = flp / (dom_size * 0.5);
	bool outside = (shape_mode == 1) ? (dot(fq, fq) > 1.0) : (max(abs(fq.x), abs(fq.y)) > 1.0);
	if (outside || (hole.z > 0.0 && max(abs(wpos.x - hole.x), abs(wpos.z - hole.y)) < hole.z)) {
		discard;
	}
	float t = TIME;
	vec2 p = wpos.xz;
	float ins;
	float gh = ground_h(wpos, ins);
	float surf_y = (INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).y;
	float depth = mix(40.0, surf_y - gh, ins);
	float cam_dist = length((INV_VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz - INV_VIEW_MATRIX[3].xyz);
	float fade = 1.0 / (1.0 + cam_dist * 0.02);

	// ---- normal: the big shape from the vertices, fine ripples from two scrolling normal maps
	vec2 wdn = normalize(wind_dir);
	vec3 na = texture(normal_a, p * detail_scale * 0.3 + wdn * t * 0.012).xyz * 2.0 - 1.0;
	vec3 nb = texture(normal_b, p * detail_scale + vec2(-wdn.y, wdn.x) * t * 0.02).xyz * 2.0 - 1.0;
	vec2 grad = (na.xy * 0.6 + nb.xy * 0.4) * detail_strength * mix(0.4, 1.0, fade);
	vec3 base_n = (kind == 0) ? vec3(0.0, 1.0, 0.0) : normalize(wnorm);
	vec3 n_w = normalize(base_n + vec3(grad.x, 0.0, grad.y));
	vec3 n_v = normalize((VIEW_MATRIX * vec4(n_w, 0.0)).xyz);

	// ---- seen from below: just a dark mirror
	vec3 under_em = vec3(0.02, 0.12, 0.15);

	// ---- the bed seen through the water, bent a little by the ripples
	float d1 = texture(depth_tex, SCREEN_UV).r;
	float zn = (gl_compat > 0.5) ? d1 * 2.0 - 1.0 : d1;
	vec4 vp = INV_PROJECTION_MATRIX * vec4(SCREEN_UV * 2.0 - 1.0, zn, 1.0);
	vp.xyz /= vp.w;
	float surf_z = -VERTEX.z;
	float buf_depth = max(-vp.z - surf_z, 0.0);
	float refr = (kind == 0) ? 0.004 : 0.05;
	vec2 ruv = SCREEN_UV + n_v.xy * refr * clamp(depth * 0.6, 0.0, 1.0) * fade;
	float d2 = texture(depth_tex, ruv).r;
	float zn2 = (gl_compat > 0.5) ? d2 * 2.0 - 1.0 : d2;
	vec4 vp2 = INV_PROJECTION_MATRIX * vec4(ruv * 2.0 - 1.0, zn2, 1.0);
	vp2.xyz /= vp2.w;
	if (-vp2.z < surf_z) {
		ruv = SCREEN_UV;
	}
	vec3 bed = texture(screen_tex, ruv).rgb;

	// ---- absorption: red light dies first
	float thick = depth / max(abs(dot(normalize(VIEW), n_v)), 0.25);
	vec3 trans = exp(-absorb * thick);
	vec3 under = bed * trans * mix(vec3(1.0), shallow_tint, (1.0 - trans.r) * 0.8);
	under *= 1.0 - wet_dark;
	vec3 scatter = mix(scatter_col, scatter_shallow, exp(-depth * 0.13)) * (1.0 - exp(-thick * 0.16));

	// ---- reflection
	float cosv = clamp(dot(n_v, normalize(VIEW)), 0.0, 1.0);
	float fres = 0.02 + 0.98 * pow(1.0 - cosv, 5.0);
	vec3 rdir = reflect(-normalize(VIEW), n_v);
	rdir = normalize((INV_VIEW_MATRIX * vec4(rdir, 0.0)).xyz);
	vec3 refl = mix(sky_col, sky_top, clamp(rdir.y * 1.6, 0.0, 1.0));
	if (planar_on > 0.5) {
		vec2 rf = vec2(SCREEN_UV.x, 1.0 - SCREEN_UV.y) + n_v.xy * 0.02 * fade * vec2(1.0, -1.0);
		refl = texture(reflect_tex, clamp(rf, vec2(0.002), vec2(0.998))).rgb;
	}
	float F = clamp((fres * 1.05 + 0.02) * ((kind == 0) ? 1.7 : 1.0), 0.0, 0.95);

	// ---- foam
	float fn = texture(foam_tex, p * 0.35 + wdn * t * 0.02).r;
	float fn2 = texture(foam_tex, p * 1.3 - wdn * t * 0.03).r;
	float lace = fn * 0.65 + fn2 * 0.55;
	float foam = clamp(v_foam, 0.0, 1.0) * smoothstep(0.3, 0.62, lace + 0.1);
	// whitecaps: streaks on the steepest wind chop
	foam = max(foam, smoothstep(2.4, 3.4, v_chop) * smoothstep(0.45, 0.7, lace) * 0.7);
	foam = clamp(foam, 0.0, 0.9);

	vec3 body = mix(under, refl, F);
	ALBEDO = mix(scatter, foam_col * 0.88, foam);
	EMISSION = body * (1.0 - foam);
	NORMAL = n_v;
	ROUGHNESS = (kind == 0) ? 0.04 : 0.07;
	METALLIC = 0.0;
	SPECULAR = 0.0;
	ALPHA = smoothstep(0.0, edge_soft, depth) * ins + (1.0 - ins);
	if (kind == 0) {
		// a puddle is a thin film: it darkens and shines but you see straight through to the ground
		ALPHA = smoothstep(0.0, edge_soft, depth) * 0.94;
	}
	if (!FRONT_FACING) {
		ALBEDO = vec3(0.0);
		EMISSION = under_em;
		ALPHA = 1.0;
	}
}

void light() {
	float ndl = clamp(dot(NORMAL, LIGHT), 0.0, 1.0);
	DIFFUSE_LIGHT += ndl * ATTENUATION * LIGHT_COLOR / PI * 0.6;
	// sun and moon glints, shadowed by whatever stands in the way
	vec3 h = normalize(LIGHT + VIEW);
	float nh = max(dot(NORMAL, h), 0.0);
	float sp = pow(nh, 400.0) * 3.0 + pow(nh, 70.0) * 0.18;
	SPECULAR_LIGHT += LIGHT_COLOR * ATTENUATION * sp * step(0.001, ndl);
}
