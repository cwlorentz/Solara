// Shared pieces of the water-body shader: reading the baked ground under the water, and the wave physics.
//
// The ground under each body is baked into `bed_tex` (one float: ground height, in the body's local space).
// For oceans a second bake `wave_tex` stores the wave travel time to the shore (T, seconds), the direction the
// waves come in from, and the water depth. All of it is in a rectangle `dom_origin .. dom_origin + dom_size`
// in the body's local space; `inv_xform` takes a world position to that space.

uniform sampler2D bed_tex : filter_nearest, repeat_disable;
uniform sampler2D wave_tex : filter_linear, repeat_disable;
uniform mat4 inv_xform;
uniform vec2 dom_origin = vec2(-10.0);
uniform vec2 dom_size = vec2(20.0);
uniform ivec2 bed_n = ivec2(2);
uniform float water_level = 0.0;   // world y of the still water

float bed_at(ivec2 c) {
	c = clamp(c, ivec2(0), bed_n - 1);
	return texelFetch(bed_tex, c, 0).r;
}

void cr_weights(float t, out vec4 w) {
	float t2 = t * t;
	float t3 = t2 * t;
	w = 0.5 * vec4(-t3 + 2.0 * t2 - t, 3.0 * t3 - 5.0 * t2 + 2.0, -3.0 * t3 + 4.0 * t2 + t, t3 - t2);
}

// smooth (bicubic) ground height under a world position; `inside` is 0 outside the baked rectangle
float ground_h(vec3 wp, out float inside) {
	vec2 lp = (inv_xform * vec4(wp, 1.0)).xz;
	vec2 f = (lp - dom_origin) / dom_size * vec2(bed_n - 1);
	inside = step(0.0, f.x) * step(0.0, f.y) * step(f.x, float(bed_n.x - 1)) * step(f.y, float(bed_n.y - 1));
	ivec2 i0 = ivec2(floor(f));
	vec2 t = f - vec2(i0);
	vec4 wx, wz;
	cr_weights(t.x, wx);
	cr_weights(t.y, wz);
	float h = 0.0;
	for (int j = 0; j < 4; j++) {
		float row = 0.0;
		for (int i = 0; i < 4; i++) {
			row += bed_at(i0 + ivec2(i - 1, j - 1)) * wx[i];
		}
		h += row * wz[j];
	}
	return h;
}

float water_depth(vec3 wp) {
	float ins;
	float h = ground_h(wp, ins);
	return mix(40.0, water_level - h, ins);   // off the baked rectangle: treat as deep
}

// ---- gravity waves -------------------------------------------------------------------------------------------
const float G = 9.81;

// a travelling wave profile: round troughs and peaky crests, the more so the steeper `steep` (0..1)
float wave_profile(float th, float steep) {
	float s = 0.5 + 0.5 * sin(th);
	return 2.0 * pow(s, mix(1.0, 3.2, steep)) - 1.0 + 0.0 * steep;
}

// 0 -> 1 -> 0 once per cycle: the water rushes up the beach quickly and drains back slowly
float swash_saw(float ph) {
	float c = fract(ph / 6.2831853);
	return smoothstep(0.0, 0.22, c) * (1.0 - smoothstep(0.22, 1.0, c));
}
