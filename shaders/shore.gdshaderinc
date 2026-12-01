// Shared by the terrain and the water so the beach and the lake agree exactly about where the shore is.
//  - a smooth (bicubic) ground height from the baked heightmap, so shore lines are curves, not triangle edges
//  - the swash: a very light, slow sheet of water that creeps a little way up the sand and drains back
uniform sampler2D hm : filter_nearest, repeat_disable;
uniform vec2 hm_origin = vec2(0.0);
uniform float hm_step = 1.0;
uniform int hm_n = 2;

float hm_tex_at(ivec2 c) {
	c = clamp(c, ivec2(0), ivec2(hm_n - 1));
	return texelFetch(hm, c, 0).r;
}

// Catmull-Rom weights and their slopes
void cr_w(float t, out vec4 w, out vec4 dw) {
	float t2 = t * t;
	float t3 = t2 * t;
	w = 0.5 * vec4(-t3 + 2.0 * t2 - t, 3.0 * t3 - 5.0 * t2 + 2.0, -3.0 * t3 + 4.0 * t2 + t, t3 - t2);
	dw = 0.5 * vec4(-3.0 * t2 + 4.0 * t - 1.0, 9.0 * t2 - 10.0 * t, -9.0 * t2 + 8.0 * t + 1.0, 3.0 * t2 - 2.0 * t);
}

// smooth ground height (and slope) at a world xz; inside = 0 when the point is off the heightmap
float ground_smooth(vec2 p, out vec2 grad, out float inside) {
	vec2 f = (p - hm_origin) / hm_step;
	inside = step(3.0, f.x) * step(3.0, f.y) * step(f.x, float(hm_n) - 4.0) * step(f.y, float(hm_n) - 4.0);
	ivec2 i0 = ivec2(floor(f));
	vec2 t = f - vec2(i0);
	vec4 wx, dwx, wz, dwz;
	cr_w(t.x, wx, dwx);
	cr_w(t.y, wz, dwz);
	float h = 0.0;
	float gx = 0.0;
	float gz = 0.0;
	for (int j = 0; j < 4; j++) {
		float row = 0.0;
		float drow = 0.0;
		for (int i = 0; i < 4; i++) {
			float v = hm_tex_at(i0 + ivec2(i - 1, j - 1));
			row += v * wx[i];
			drow += v * dwx[i];
		}
		h += row * wz[j];
		gx += drow * wz[j];
		gz += row * dwz[j];
	}
	grad = vec2(gx, gz) / hm_step;
	return h;
}

// how far above the still water the thin sheet reaches, in metres of height; the beat drifts along the shore
// so neighbouring stretches of sand are never washed at the same moment
float swash_off(vec2 p, float t) {
	float ph = t * 0.5 + sin(p.x * 0.23 + p.y * 0.11) * 2.2 + sin(p.y * 0.37 - p.x * 0.17) * 1.4;
	float c = fract(ph / 6.2831853);
	// a gentle rush up, a short rest, a long slide back
	float up = smoothstep(0.0, 0.3, c) * (1.0 - smoothstep(0.34, 0.95, c));
	float amp = 0.11 + 0.05 * sin(p.x * 0.41 + p.y * 0.29 + floor(ph / 6.2831853) * 2.3);
	return up * amp;
}

// Smooth, tileable network of bright lines (sunlight focused by ripples). Built from sines only, so it has no
// grid or blocky cells, however close you look.
float caustic(vec2 p, float t) {
	vec2 i = p;
	float c = 1.0;
	for (int n = 0; n < 4; n++) {
		float tt = t * (1.0 - 3.5 / float(n + 1));
		i = p + vec2(cos(tt - i.x) + sin(tt + i.y), sin(tt - i.y) + cos(tt + i.x));
		c += 1.0 / length(vec2(p.x / (sin(i.x + tt) * 200.0), p.y / (cos(i.y + tt) * 200.0)));
	}
	c /= 4.0;
	c = 1.17 - pow(c, 1.4);
	return pow(abs(c), 8.0);
}
