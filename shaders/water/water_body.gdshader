shader_type spatial;
render_mode depth_draw_always, cull_disabled;
// One shader for every kind of water. The WaterBody node bakes the ground under the water and sets `kind` and the
// look/motion parameters from the size of the body, so nothing is set up by hand.
//   kind 0  puddle : still, thin, clear; the wet ground shows through
//   kind 1  lake   : mild wind waves, calm lapping at the shore, natural freshwater colour
//   kind 3  river : flows along its course (baked flow field), around rocks; freshwater colour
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
uniform int shape_mode = 0;            // 0 rectangle, 1 ellipse, 2 none (rivers are cut by their own mesh)
uniform sampler2D flow_tex : filter_linear, repeat_disable;   // rivers: rg = velocity (m/s, world x/z), b = water, a = turbulence
uniform float flow_speed_scale = 1.0;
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
uniform float tide_height = 0.5;    // ocean: how far the tide raises and lowers the sea (m)
uniform float tide_period = 600.0;  // ocean: seconds for a full ebb and flow

varying vec3 wpos;
varying vec3 wnorm;
varying float v_foam;
varying float v_chop;     // chop height (ocean), for whitecaps

struct Surf {
	vec3 off;     // displacement of the point
	float foam;
	float chop;   // wind-chop steepness, 0 at the shore and growing offshore
};

float wr_len(float s, float w) {
	return textureLod(foam_tex, vec2(s * 0.003 + w * 0.173, w * 0.071 + 0.3), 0.0).r;
}
float wr_bend(float s, float w) {
	return textureLod(foam_tex, vec2(s * 0.0045 + w * 0.37, w * 0.113 + 0.55), 0.0).r;
}

Surf surface_at(vec3 wp, float t) {
	Surf s;
	s.off = vec3(0.0);
	s.foam = 0.0;
	s.chop = 0.0;
	if (kind == 0) {
		return s;
	}
	if (kind == 3) {
		// a river's surface has real height: water piles up and rolls in standing waves around rocks, and
		// runs in travelling waves down the steep stretches (the baked flow gives speed, distance to rocks, rapids)
		vec2 fuv = (wp.xz - dom_origin) / dom_size;
		vec4 fl = textureLod(flow_tex, clamp(fuv, vec2(0.0), vec2(1.0)), 0.0);
		vec2 u = fl.rg * flow_speed_scale;
		float sp = length(u);
		float ds = fl.b;
		float rap = fl.a;
		vec2 fd = (sp > 0.02) ? u / sp : vec2(0.0, 1.0);
		float nz = textureLod(foam_tex, wp.xz * 0.06 + vec2(0.0, -t * 0.01), 0.0).r;
		float nz2 = textureLod(foam_tex, wp.xz * 0.19 - fd * t * 0.05, 0.0).r;
		float live = smoothstep(0.02, 0.3, sp);
		float h = 0.0;
		h += 0.11 * clamp(sp, 0.0, 2.0) * exp(-ds * 0.4) * sin(ds * 3.0 - t * 0.5) * live;
		h += 0.09 * exp(-ds * 1.2) * live;
		h += rap * (0.10 + 0.1 * nz) * sin(dot(wp.xz, fd) * 2.1 - t * (1.0 + sp * 1.6) + nz * 7.0) * live;
		h += rap * 0.12 * (nz2 - 0.5) * live;
		h += 0.015 * sin(dot(wp.xz, fd) * 3.3 - t * sp * 2.0 + nz * 5.0) * live;
		h = (h == h) ? clamp(h, -0.5, 0.5) : 0.0;
		s.off.y = h;
		s.foam = smoothstep(0.05, 0.13, h) * clamp(0.35 + rap, 0.0, 1.0) * live;
		return s;
	}
	float ins;
	float gh = ground_h(wp, ins);
	float tide = (kind == 2) ? tide_height * sin(6.2831853 * t / tide_period) : 0.0;
	float d = mix(40.0, water_level + tide - gh, ins);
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
	// ---- every wave is its own wave: a finite crest with its own size and timing, so the sea never repeats
	vec2 perp = vec2(-dir.y, dir.x);
	float s_al = dot(wp.xz, perp);                          // position along the crest line
	float th0 = omega * (t + T);
	float u0 = (th0 + 1.5707963) / 6.2831853;
	float widx = floor(u0);
	float wblend = smoothstep(0.7, 1.0, fract(u0));          // ease into the next wave's character before the trough: no jump
	float r_len = mix(wr_len(s_al, widx), wr_len(s_al, widx + 1.0), wblend);
	float r_bend = mix(wr_bend(s_al, widx), wr_bend(s_al, widx + 1.0), wblend);
	float env = smoothstep(0.3, 0.7, r_len);                // 0 = this stretch of the wave is barely there
	float size_w = mix(0.12, 1.5, env);
	float th = th0 + (r_bend - 0.5) * 3.2;                  // crests bend and wander instead of running straight
	// shoaling (Green's law), then the breaking limit
	float shoal = pow(clamp(14.0 / max(d, 0.3), 1.0, 9.0), 0.25);
	float Hs = swell_height * shoal * size_w;
	float ratio = Hs / max(d, 0.08);
	float steep = smoothstep(0.2, break_ratio, ratio);
	float H = min(Hs, break_ratio * max(d, 0.0) * 1.05);
	float a = 0.5 * H;
	float a_base = 0.5 * min(swell_height * shoal * 0.5, break_ratio * max(d, 0.0) * 1.05);
	float s01 = pow(0.5 + 0.5 * sin(th), mix(1.0, 3.2, steep));
	float hs = a * 2.0 * s01 - a_base * 0.6;                // flat trough, peaky crest of this wave's own height
	float lean = steep * 0.9;
	float conv = mix(0.3, 0.0, steep);
	vec2 disp = dir * (-conv * a * cos(th) + lean * max(hs, 0.0)) * smoothstep(0.05, 1.4, d);
	float h = hs + tide;
	// the bore runs up the beach and the water is pulled back out; each wave runs up its own distance
	float shore_w = 1.0 - smoothstep(0.0, 2.2, d);
	float th_s = th0 + 0.8;
	float sw_idx = floor(th_s / 6.2831853);
	float r_sw = textureLod(foam_tex, vec2(s_al * 0.004 + sw_idx * 0.29, sw_idx * 0.17 + 0.8), 0.0).r;
	float sw = swash_saw(th_s) * mix(0.35, 1.25, smoothstep(0.25, 0.75, r_sw));
	h += shore_w * runup * swell_height * (sw - 0.3);
	// ---- open sea: a second, longer swell from another direction, and wind chop in patches
	float gust = 0.35 + 1.1 * textureLod(foam_tex, wp.xz * 0.0025 + vec2(t * 0.002, 0.0), 0.0).r;
	float chop_g = mix(0.15, 1.0, far) * smoothstep(0.1, 1.5, d) * gust;
	vec2 wob = (vec2(textureLod(foam_tex, pw * 0.011, 0.0).r, textureLod(foam_tex, pw * 0.011 + 0.5, 0.0).r) - 0.5) * 5.0;
	vec2 pq = pw + wob;                                     // warping the position breaks up regular rows
	float k2 = 6.2831853 / 61.0;
	vec2 d2 = vec2(wd.x * 0.906 - wd.y * 0.423, wd.x * 0.423 + wd.y * 0.906);
	float sw2 = sin(k2 * dot(pq, d2) - k2 * sqrt(G / k2) * t + 1.7);
	h += far * 0.42 * sw2 * (0.6 + 0.8 * r_len);
	disp += d2 * (far * 0.42 * 0.5 * cos(k2 * dot(pq, d2) - k2 * sqrt(G / k2) * t + 1.7));
	float wl[5] = float[5](11.3, 7.1, 4.3, 2.9, 1.7);
	float am[5] = float[5](0.2, 0.13, 0.08, 0.05, 0.03);
	float rot[5] = float[5](0.0, 0.62, -0.77, 1.15, -1.4);
	float chop_h = 0.0;
	for (int i = 0; i < 5; i++) {
		float k = 6.2831853 / wl[i];
		vec2 di = vec2(wd.x * cos(rot[i]) - wd.y * sin(rot[i]), wd.x * sin(rot[i]) + wd.y * cos(rot[i]));
		float c = sqrt(G / k);
		float tt = k * dot(pq, di) - k * c * t + float(i) * 2.1;
		float ai = am[i] * chop_amp * chop_g;
		h += ai * sin(tt);
		disp += di * (ai * 0.9 * cos(tt));
		chop_h += ai * sin(tt) / max(am[i] * chop_amp, 0.001) * (0.7 + 0.3 * float(i % 2));
	}
	if (ins > 0.5) {
		h = max(h, gh + 0.004 - wp.y);   // the sheet never floats above dry sand: the water's edge hugs the ground
	}
	s.off = vec3(disp.x, h, disp.y);
	// ---- foam: the breaking wave's crest, the spill down its face and the white water it leaves behind
	float sn = sin(th);                                     // +1 at the crest
	float cs = cos(th);                                     // >0 on the shoreward face, <0 behind the crest
	float brk = smoothstep(0.45, 0.8, ratio);
	float crestz = smoothstep(0.5, 0.9, sn);
	float facez = smoothstep(0.1, 0.7, sn) * smoothstep(0.0, 0.5, cs);
	float trailz = smoothstep(-0.2, 0.7, sn) * smoothstep(0.0, 0.5, -cs);
	s.foam = brk * (1.0 * crestz + 0.7 * facez + 0.75 * trailz) * (1.0 - smoothstep(0.0, 0.1, 0.1 - d));
	// a little foam on the crests of the bigger open-water swells too
	s.foam += (1.0 - brk) * smoothstep(0.18, 0.4, ratio) * smoothstep(0.7, 0.98, sn) * 0.5 * smoothstep(0.3, 1.5, d);
	s.chop = far * chop_h;
	s.foam += (1.0 - smoothstep(0.0, 0.35, d)) * (0.3 + 0.5 * sw);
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
		float e = (kind == 3) ? 0.2 : 0.35;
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
	bool outside = (shape_mode == 2) ? false : ((shape_mode == 1) ? (dot(fq, fq) > 1.0) : (max(abs(fq.x), abs(fq.y)) > 1.0));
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
	vec2 grad;
	float river_turb = 0.0;
	if (kind == 3) {
		// the ripples are carried by the baked flow: two phases of the normal maps slide with the water and are
		// cross-faded, so the surface streams around rocks instead of passing through them
		vec2 fuv = (wpos.xz - dom_origin) / dom_size;
		vec4 fl = texture(flow_tex, clamp(fuv, vec2(0.0), vec2(1.0)));
		vec2 u = fl.rg * flow_speed_scale;
		river_turb = fl.a;
		float ph0 = fract(t * 0.5);
		float ph1 = fract(t * 0.5 + 0.5);
		float w1 = abs(ph0 * 2.0 - 1.0);
		vec2 o0 = u * ph0 * 1.1;
		vec2 o1 = u * ph1 * 1.1;
		// fake parallax: coarse ripples sit "deeper" than fine ones, so they slide against each other as you move
		vec3 vw = normalize((INV_VIEW_MATRIX * vec4(VIEW, 0.0)).xyz);
		vec2 par = vw.xz / max(vw.y, 0.25) * 0.05;
		vec2 pa = p + par;
		vec2 pb = p - par * 0.5;
		vec3 a0 = texture(normal_a, (pa - o0) * detail_scale * 0.5).xyz * 2.0 - 1.0;
		vec3 a1 = texture(normal_a, (pa - o1) * detail_scale * 0.5 + 0.37).xyz * 2.0 - 1.0;
		vec3 b0 = texture(normal_b, (pb - o0 * 1.3) * detail_scale * 1.6).xyz * 2.0 - 1.0;
		vec3 b1 = texture(normal_b, (pb - o1 * 1.3) * detail_scale * 1.6 + 0.61).xyz * 2.0 - 1.0;
		vec2 ga = mix(a0.xy, a1.xy, w1);
		vec2 gb = mix(b0.xy, b1.xy, w1);
		float speed = length(u);
		grad = (ga * 0.55 + gb * 0.45) * detail_strength * (0.5 + 0.6 * clamp(speed, 0.0, 2.0)) * (1.0 + river_turb) * mix(0.4, 1.0, fade);
	} else {
		vec3 na = texture(normal_a, p * detail_scale * 0.3 + wdn * t * 0.012).xyz * 2.0 - 1.0;
		vec3 nb = texture(normal_b, p * detail_scale + vec2(-wdn.y, wdn.x) * t * 0.02).xyz * 2.0 - 1.0;
		grad = (na.xy * 0.6 + nb.xy * 0.4) * detail_strength * mix(0.4, 1.0, fade);
	}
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
	if (kind == 3) {
		vec2 fu = texture(flow_tex, clamp((p - dom_origin) / dom_size, vec2(0.0), vec2(1.0))).rg * flow_speed_scale;
		float fp = fract(t * 0.5);
		float l0 = texture(foam_tex, (p - fu * fp * 1.1) * 0.5).r;
		float l1 = texture(foam_tex, (p - fu * fract(t * 0.5 + 0.5) * 1.1) * 0.5 + 0.41).r;
		lace = mix(l0, l1, abs(fp * 2.0 - 1.0)) * 0.75 + fn2 * 0.4;
	}
	float foam = clamp(v_foam, 0.0, 1.0);
	foam *= smoothstep(0.5, 0.95, lace + foam * 0.7);   // thick foam is solid, thin foam is lacy
	// whitecaps: streaks on the steepest wind chop
	foam = max(foam, smoothstep(2.4, 3.4, v_chop) * smoothstep(0.45, 0.7, lace) * 0.7);
	if (kind == 3) {
		foam = max(foam, smoothstep(0.45, 0.95, river_turb) * smoothstep(0.45, 0.75, lace) * 0.6);
	}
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
