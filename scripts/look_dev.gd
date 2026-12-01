extends Node3D
## Look-dev scene: a small painterly storybook vignette used to get the VISUALS right.
## Two spots: a warm hazy gorge ledge with pots, and a sunny meadow/lake vista with mountains.
## Keys: 1..4 jump between views, WASD + mouse to fly (click to capture the mouse, Esc to release),
## Shift = faster, P = painterly filter on/off.

const GORGE_ORIGIN := Vector3(0, 400, 0)
const WATER_Y := -0.8
const WAVE_HEIGHT := 0.55   # swell height scale, also given to the water shader

var cam: Camera3D
var _env_kind := "vista"
var fly_mode := true   # free-fly camera; gameplay scenes turn this off
var _nz := FastNoiseLite.new()
var _nz3 := FastNoiseLite.new()
var _env: Environment
var _sun: DirectionalLight3D
var _post: PainterlyPost
var _motes: CPUParticles3D
var _yaw := 0.0
var _pitch := 0.0
var _views := {}
var _rock_shader: Shader
var _leaf_shader: Shader

# ------------------------------------------------------------------ setup
func _ready() -> void:
	_nz.seed = 5
	_nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_nz.frequency = 1.0
	_nz3.seed = 9
	_nz3.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_nz3.frequency = 1.0
	_setup_world()
	_build_gorge()
	_build_vista()
	_setup_views()
	_goto("vista_a")

func _setup_world() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	_sky_mat = sky_mat
	sky_mat.sky_top_color = Color(0.25, 0.55, 0.95)
	sky_mat.sky_horizon_color = Color(0.72, 0.88, 0.95)
	sky_mat.sky_curve = 0.18
	sky_mat.ground_horizon_color = Color(0.72, 0.88, 0.95)
	sky_mat.ground_bottom_color = Color(0.45, 0.6, 0.5)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_env.glow_enabled = true
	_env.glow_intensity = 0.35
	_env.glow_bloom = 0.0
	_env.tonemap_exposure = 0.8
	_env.fog_enabled = true
	_env.adjustment_enabled = true
	var we := WorldEnvironment.new()
	we.environment = _env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.shadow_enabled = true
	_sun.directional_shadow_max_distance = 220.0
	_sun.rotation_degrees = Vector3(-48, 35, 0)
	add_child(_sun)
	var skyc := PaintedSky.new()
	skyc.name = "PaintedSky"
	add_child(skyc)
	cam = Camera3D.new()
	cam.fov = 55
	cam.far = 6000
	add_child(cam)
	_post = PainterlyPost.new()
	add_child(_post)
	_post.tune("radius", 3)
	_post.tune("saturation", 1.0)
	_post.tune("warmth", 0.02)
	# floating white motes, as in the reference
	_motes = CPUParticles3D.new()
	_motes.amount = 160
	_motes.lifetime = 9.0
	_motes.preprocess = 9.0
	_motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_motes.emission_box_extents = Vector3(14, 7, 14)
	_motes.gravity = Vector3.ZERO
	_motes.direction = Vector3(0.2, 1, 0.1)
	_motes.spread = 180
	_motes.initial_velocity_min = 0.05
	_motes.initial_velocity_max = 0.25
	var sm := SphereMesh.new()
	sm.radius = 0.035
	sm.height = 0.07
	sm.radial_segments = 6
	sm.rings = 3
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.albedo_color = Color(1, 1, 0.92)
	sm.material = mm
	_motes.mesh = sm
	_motes.scale_amount_min = 0.5
	_motes.scale_amount_max = 1.6
	cam.add_child(_motes)

func _set_env(kind: String) -> void:
	_env_kind = kind
	if kind == "gorge":
		_env.ambient_light_color = Color(0.78, 0.66, 0.5)
		_env.ambient_light_energy = 0.55
		_env.fog_light_color = Color(0.62, 0.55, 0.38)
		_env.fog_density = 0.011
		_env.fog_sun_scatter = 0.12
		_env.adjustment_saturation = 1.05
		_sun.light_color = Color(1.0, 0.86, 0.62)
		_sun.light_energy = 0.75
		_sun.rotation_degrees = Vector3(-40, 15, 0)
		_motes.emission_box_extents = Vector3(10, 6, 10)
	elif kind == "dusk":
		_env.ambient_light_color = Color(0.55, 0.5, 0.62)
		_env.ambient_light_energy = 0.4
		_env.fog_light_color = Color(0.85, 0.62, 0.5)
		_env.fog_density = 0.0022
		_env.fog_sun_scatter = 0.4
		_env.adjustment_saturation = 1.0
		_sun.light_color = Color(1.0, 0.6, 0.32)
		_sun.light_energy = 0.9
		_sun.rotation_degrees = Vector3(-9, 200, 0)
		_motes.emission_box_extents = Vector3(30, 12, 30)
		_sky_mat.sky_top_color = Color(0.3, 0.32, 0.6)
		_sky_mat.sky_horizon_color = Color(0.98, 0.7, 0.5)
		_sky_mat.ground_horizon_color = Color(0.98, 0.7, 0.5)
	else:
		_env.ambient_light_color = Color(0.82, 0.9, 1.0)
		_env.ambient_light_energy = 0.42
		_env.fog_light_color = Color(0.6, 0.76, 0.85)
		_env.fog_density = 0.0016
		_env.fog_sun_scatter = 0.25
		_env.adjustment_saturation = 1.0
		_sun.light_color = Color(1.0, 0.95, 0.82)
		_sun.light_energy = 0.7
		_sun.rotation_degrees = Vector3(-38, 40, 0)
		_sky_mat.sky_top_color = Color(0.25, 0.55, 0.95)
		_sky_mat.sky_horizon_color = Color(0.72, 0.88, 0.95)
		_sky_mat.ground_horizon_color = Color(0.72, 0.88, 0.95)
		_motes.emission_box_extents = Vector3(30, 12, 30)

# ------------------------------------------------------------------ materials
func _rock_mat(a: Color, b: Color, c: Color, moss: float = 0.0, brick: float = 0.0, scale: float = 0.45) -> ShaderMaterial:
	if _rock_shader == null:
		_rock_shader = Shader.new()
		_rock_shader.code = """
shader_type spatial;
render_mode diffuse_toon, specular_disabled;
uniform vec3 col_a : source_color = vec3(0.78, 0.55, 0.36);
uniform vec3 col_b : source_color = vec3(0.62, 0.42, 0.28);
uniform vec3 col_c : source_color = vec3(0.86, 0.72, 0.5);
uniform vec3 moss_col : source_color = vec3(0.38, 0.55, 0.14);
uniform float moss_amt = 0.0;
uniform float brick = 0.0;
uniform float scale = 0.45;
varying vec3 wpos;
varying vec3 wn;
float hash(vec3 p) { p = fract(p * 0.3183099 + 0.1); p *= 17.0; return fract(p.x * p.y * p.z * (p.x + p.y + p.z)); }
float vnoise(vec3 x) {
	vec3 i = floor(x); vec3 f = fract(x); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(mix(hash(i), hash(i + vec3(1,0,0)), f.x), mix(hash(i + vec3(0,1,0)), hash(i + vec3(1,1,0)), f.x), f.y),
		mix(mix(hash(i + vec3(0,0,1)), hash(i + vec3(1,0,1)), f.x), mix(hash(i + vec3(0,1,1)), hash(i + vec3(1,1,1)), f.x), f.y), f.z);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 p = wpos * scale;
	// flat brush-patches: stepped low-frequency noise
	float n = vnoise(p * 1.3) * 0.6 + vnoise(p * 3.1) * 0.4;
	float s = floor(n * 4.0) / 3.0;
	vec3 col = mix(col_b, col_a, clamp(s, 0.0, 1.0));
	// layered strata, painted as soft horizontal bands
	float band = vnoise(vec3(p.x * 0.35, p.y * 2.2, p.z * 0.35));
	col = mix(col, col_c, smoothstep(0.62, 0.8, band) * 0.7);
	col = mix(col, col_b * 0.85, (1.0 - smoothstep(0.12, 0.3, band)) * 0.5);
	// tiny speckles
	float sp = vnoise(p * 9.0);
	col *= 0.93 + 0.14 * step(0.72, sp);
	if (brick > 0.5) {
		float row = floor(wpos.y / 0.8);
		float ly = abs(fract(wpos.y / 0.8) - 0.5);
		float horiz = (abs(wn.x) > abs(wn.z)) ? wpos.z : wpos.x;
		float lx = abs(fract((horiz + row * 0.7) / 1.6) - 0.5);
		float line = step(0.465, ly) + step(0.47, lx);
		col *= 1.0 - clamp(line, 0.0, 1.0) * 0.28;
	}
	// moss on top surfaces
	float up = smoothstep(0.55, 0.85, wn.y + (vnoise(p * 2.0) - 0.5) * 0.5);
	col = mix(col, moss_col * (0.85 + 0.3 * vnoise(p * 4.0)), up * moss_amt);
	ALBEDO = col;
	ROUGHNESS = 1.0;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _rock_shader
	m.set_shader_parameter("col_a", a)
	m.set_shader_parameter("col_b", b)
	m.set_shader_parameter("col_c", c)
	m.set_shader_parameter("moss_amt", moss)
	m.set_shader_parameter("brick", brick)
	m.set_shader_parameter("scale", scale)
	return m

func _leaf_mat() -> ShaderMaterial:
	if _leaf_shader == null:
		_leaf_shader = Shader.new()
		_leaf_shader.code = """
shader_type spatial;
render_mode cull_disabled, diffuse_toon, specular_disabled;
uniform float alpha_cut = 0.5;
varying vec3 wp;
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// a painted leaf: a pointed oval
	vec2 q = (UV - vec2(0.5)) * vec2(2.2, 2.0);
	float shape = 1.0 - (q.x * q.x * (1.0 + q.y * 0.9) + q.y * q.y * 0.9);
	if (shape < 0.0) discard;
	vec3 base = COLOR.rgb;
	float edge = smoothstep(0.0, 0.25, shape);
	ALBEDO = base * (0.7 + 0.22 * edge);
	// lit from above whatever way the leaf faces: gives the dappled painted look
	NORMAL = normalize(mix(NORMAL, (VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz, 0.65));
	ROUGHNESS = 1.0;
}
"""
	var m := ShaderMaterial.new()
	m.shader = _leaf_shader
	return m

func _toon(c: Color, outline: float = 0.0, mode: int = 2) -> StandardMaterial3D:
	return Toon.material(c, outline, mode)

# ------------------------------------------------------------------ mesh helpers
func _add_mesh(mesh: Mesh, mat: Material, pos: Vector3, parent: Node = null, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	(parent if parent else self).add_child(mi)
	return mi

## a soft, lumpy box: rounded corners and noise-displaced, with smooth shared normals
func _rock_mesh(size: Vector3, seed_v: float, amp: float = 0.12, subs: int = 7) -> ArrayMesh:
	var box := BoxMesh.new()
	box.size = size
	box.subdivide_width = subs
	box.subdivide_height = subs
	box.subdivide_depth = subs
	var src := ArrayMesh.new()
	src.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, box.get_mesh_arrays())
	var mdt := MeshDataTool.new()
	mdt.create_from_surface(src, 0)
	var half := size * 0.5
	var minside := minf(size.x, minf(size.y, size.z))
	for i in mdt.get_vertex_count():
		var v := mdt.get_vertex(i)
		var q := Vector3(v.x / half.x, v.y / half.y, v.z / half.z)
		var maxn := maxf(absf(q.x), maxf(absf(q.y), absf(q.z)))
		var l2 := maxf(q.length(), 0.0001)
		v *= lerpf(1.0, maxn / l2, 0.42)
		var nv := mdt.get_vertex_normal(i)
		var d := _nz3.get_noise_3dv(v * (1.5 / maxf(minside, 1.0)) * 3.0 + Vector3(seed_v, seed_v * 0.7, 0.0))
		v += nv * d * amp * minside
		mdt.set_vertex(i, v)
	# smooth normals across the duplicated box seams
	var acc := {}
	for f in mdt.get_face_count():
		var a := mdt.get_vertex(mdt.get_face_vertex(f, 0))
		var b := mdt.get_vertex(mdt.get_face_vertex(f, 1))
		var c := mdt.get_vertex(mdt.get_face_vertex(f, 2))
		var fn := (b - a).cross(c - a)
		for k in 3:
			var key := Vector3i((mdt.get_vertex(mdt.get_face_vertex(f, k)) * 200.0).round())
			acc[key] = (acc[key] if acc.has(key) else Vector3.ZERO) + fn
	for i in mdt.get_vertex_count():
		var key2 := Vector3i((mdt.get_vertex(i) * 200.0).round())
		mdt.set_vertex_normal(i, (acc[key2] as Vector3).normalized())
	var out := ArrayMesh.new()
	mdt.commit_to_surface(out)
	return out

func _rock(size: Vector3, pos: Vector3, mat: Material, seed_v: float, amp: float = 0.12, rot_y: float = 0.0, parent: Node = null) -> MeshInstance3D:
	var mi := _add_mesh(_rock_mesh(size, seed_v, amp), mat, pos, parent)
	mi.rotation.y = rot_y
	return mi

## surface of revolution (pots, vases)
func _lathe(profile: Array, segs: int = 28) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(0)
	for k in profile.size() - 1:
		var p0: Vector2 = profile[k]
		var p1: Vector2 = profile[k + 1]
		for s in segs:
			var a0 := TAU * float(s) / segs
			var a1 := TAU * float(s + 1) / segs
			var v00 := Vector3(cos(a0) * p0.x, p0.y, sin(a0) * p0.x)
			var v10 := Vector3(cos(a1) * p0.x, p0.y, sin(a1) * p0.x)
			var v01 := Vector3(cos(a0) * p1.x, p1.y, sin(a0) * p1.x)
			var v11 := Vector3(cos(a1) * p1.x, p1.y, sin(a1) * p1.x)
			for v in [v00, v10, v01, v10, v11, v01]:
				st.add_vertex(v)
	st.generate_normals()
	return st.commit()

func _pot(pos: Vector3, h: float, w: float, yaw: float, parent: Node = null) -> void:
	# profile: foot, belly, shoulder, neck, flared lip, then back inside
	var prof := [Vector2(0.0, 0.0), Vector2(0.22, 0.01), Vector2(0.42, 0.18), Vector2(0.62, 0.42), Vector2(0.58, 0.62),
		Vector2(0.34, 0.8), Vector2(0.2, 0.9), Vector2(0.22, 0.97), Vector2(0.3, 1.0), Vector2(0.27, 1.01), Vector2(0.17, 0.95), Vector2(0.0, 0.8)]
	var scaled := []
	for p in prof:
		scaled.append(Vector2((p as Vector2).x * w, (p as Vector2).y * h))
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.5, 0.64, 0.45)
	m.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.roughness = 0.6
	m.rim_enabled = true
	m.rim = 0.2
	m.rim_tint = 0.6
	m.next_pass = Toon.outline(0.014, 2)
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	(parent if parent else self).add_child(root)
	_add_mesh(_lathe(scaled), m, Vector3.ZERO, root)
	# two handles from lip to shoulder
	var tm := TorusMesh.new()
	tm.inner_radius = 0.035 * h
	tm.outer_radius = 0.1 * h
	for sgn in [-1.0, 1.0]:
		var hm := _add_mesh(tm, m, Vector3(sgn * 0.3 * w, 0.78 * h, 0), root)
		hm.rotation = Vector3(PI * 0.5, 0, 0)
		hm.scale = Vector3(1.0, 1.0, 2.3)

func _leaves(center: Vector3, radius: Vector3, count: int, c_low: Color, c_high: Color, leaf_size: float, parent: Node = null, flat_z: bool = false, rng_seed: int = 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = rng_seed
	var qm := QuadMesh.new()
	qm.size = Vector2(leaf_size, leaf_size)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = qm
	mm.instance_count = count
	for i in count:
		var d := Vector3(rng.randfn(0, 0.5), rng.randfn(0, 0.5), rng.randfn(0, 0.5))
		if d.length() > 1.0:
			d = d.normalized() * rng.randf_range(0.6, 1.0)
		if flat_z:
			d.z *= 0.12
		var p := center + d * radius
		var t := Transform3D(Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU)).scaled(Vector3.ONE * rng.randf_range(0.7, 1.4)), p)
		if flat_z:
			t.basis = Basis.from_euler(Vector3(rng.randf_range(-0.9, 0.9), rng.randf_range(-0.9, 0.9), rng.randf() * TAU)) * Basis.from_scale(Vector3.ONE * rng.randf_range(0.7, 1.4))
		mm.set_instance_transform(i, t)
		var hgt := clampf(0.5 + d.y * 0.6 + rng.randf_range(-0.25, 0.25), 0.0, 1.0)
		mm.set_instance_color(i, c_low.lerp(c_high, hgt))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _leaf_mat()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	(parent if parent else self).add_child(mi)

# ------------------------------------------------------------------ the hero stand-in
func _hero(pos: Vector3, yaw: float, parent: Node = null) -> Node3D:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	(parent if parent else self).add_child(root)
	var ow := 0.012
	var skin := _toon(Color(0.86, 0.64, 0.5), ow)
	var tunic := _toon(Color(0.32, 0.38, 0.2), ow)
	var pants := _toon(Color(0.4, 0.34, 0.3), ow)
	var boots := _toon(Color(0.4, 0.26, 0.17), ow)
	var hair := _toon(Color(0.22, 0.13, 0.09), ow)
	var cape := _toon(Color(0.74, 0.16, 0.16), ow)
	var pack := _toon(Color(0.95, 0.58, 0.14), ow)
	var sph := SphereMesh.new()
	sph.radius = 0.27; sph.height = 0.54
	_add_mesh(sph, skin, Vector3(0, 1.0, 0), root)
	var hs := SphereMesh.new()
	hs.radius = 0.3; hs.height = 0.58
	_add_mesh(hs, hair, Vector3(0, 1.06, 0.06), root)
	var eye := SphereMesh.new()
	eye.radius = 0.028; eye.height = 0.056
	var eye_m := StandardMaterial3D.new()
	eye_m.albedo_color = Color(0.1, 0.12, 0.25)
	eye_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	for sgn in [-1.0, 1.0]:
		_add_mesh(eye, eye_m, Vector3(sgn * 0.1, 0.98, -0.245), root)
	var body := CapsuleMesh.new()
	body.radius = 0.19; body.height = 0.5
	_add_mesh(body, tunic, Vector3(0, 0.55, 0), root)
	var leg := CapsuleMesh.new()
	leg.radius = 0.08; leg.height = 0.36
	var bt := CapsuleMesh.new()
	bt.radius = 0.095; bt.height = 0.2
	for sgn in [-1.0, 1.0]:
		_add_mesh(leg, pants, Vector3(sgn * 0.09, 0.22, 0), root)
		_add_mesh(bt, boots, Vector3(sgn * 0.09, 0.08, -0.02), root)
	var cm := BoxMesh.new()
	cm.size = Vector3(0.46, 0.5, 0.05)
	var cp := _add_mesh(cm, cape, Vector3(0, 0.62, 0.17), root)
	cp.rotation.x = 0.12
	var pk := CapsuleMesh.new()
	pk.radius = 0.15; pk.height = 0.52
	var pkm := _add_mesh(pk, pack, Vector3(0, 0.62, 0.3), root)
	pkm.rotation.x = 0.1
	var gl := BoxMesh.new()
	gl.size = Vector3(0.07, 0.09, 0.03)
	_add_mesh(gl, Toon.glow(Color(0.3, 0.8, 1.0), 3.0), Vector3(0, 0.45, 0.45), root)
	return root

# ------------------------------------------------------------------ terrain
func _hfn(x: float, z: float) -> float:
	var base := _nz.get_noise_2d(x * 0.011, z * 0.011) * 7.0 + _nz.get_noise_2d(x * 0.04 + 40.0, z * 0.04) * 1.2 + 3.0
	# the lake basin
	var d := Vector2(x - 55.0, z + 60.0).length()
	var sd := smoothstep(1.0, 0.0, d / 62.0)
	# a gentle shelf of shallows around the shore, then the lake drops away
	var dep := 11.0 * sd if sd < 0.35 else 3.85 + 7.15 * pow((sd - 0.35) / 0.65, 1.8)
	base -= dep
	# mountains: ridged, rising with distance
	var r := Vector2(x, z).length()
	var m := smoothstep(230.0, 700.0, r)
	var ridge := 1.0 - absf(_nz.get_noise_2d(x * 0.0035 + 90.0, z * 0.0035))
	ridge = ridge * ridge
	base += m * (ridge * 520.0 + 90.0) * (0.55 + 0.45 * _nz.get_noise_2d(x * 0.0012, z * 0.0012 + 10.0))
	return base

func _gh(x: float, z: float) -> float:
	return _hfn(x, z)

## The ONE place that decides what colour the ground is. The terrain paints itself with it and every
## grass blade reads it again at its own base, so grass always starts in the exact ground colour,
## whatever the ground looks like (new grass colours, sand, anything added here later).
const GROUND_COMMON := """
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1,0)), f.x), mix(hash(i + vec2(0,1)), hash(i + vec2(1,1)), f.x), f.y);
}
// big soft patches: thick lush areas next to thin, short, sparse ones
float patchv(vec2 p) { return vnoise(p * 0.07 + 3.0) * 0.55 + vnoise(p * 0.23) * 0.3 + vnoise(p * 0.9) * 0.15; }
// the painted lawn colour (before sun and shade)
vec3 lawn(vec2 p) {
	float n1 = vnoise(p * 0.18) * 0.55 + vnoise(p * 0.55) * 0.3 + vnoise(p * 1.7) * 0.15;
	float s = floor(n1 * 5.0) / 4.0;
	vec3 g_dark = vec3(0.27, 0.5, 0.12);
	vec3 g_mid = vec3(0.45, 0.65, 0.17);
	vec3 g_lite = vec3(0.52, 0.68, 0.2);
	vec3 grass = mix(mix(g_dark, g_mid, clamp(s * 2.0, 0.0, 1.0)), g_lite, clamp(s * 2.0 - 1.0, 0.0, 1.0));
	// the same soft patches as the grass, plus faint blade streaks so bare ground still reads as lawn
	grass *= mix(0.88, 1.1, patchv(p));
	vec2 q = vec2(p.x * 0.9 + p.y * 0.35, p.y * 0.7 - p.x * 0.2);
	grass *= 0.93 + 0.14 * vnoise(vec2(q.x * 9.0, q.y * 1.2));
	// warm flower/dry patches
	float fl = step(0.78, vnoise(p * 0.35 + 7.0));
	return mix(grass, vec3(0.7, 0.66, 0.28), fl * 0.35);
}
vec3 ground_color(vec3 gpos, vec3 gnor) {
	vec2 p = gpos.xz;
	vec3 grass = lawn(p);
	float slope = 1.0 - gnor.y;
	float n2 = vnoise(vec2(gpos.x + gpos.z, gpos.y) * 0.4);
	vec3 rock_lo = mix(vec3(0.62, 0.5, 0.38), vec3(0.8, 0.68, 0.5), floor(n2 * 3.0) / 2.0);
	vec3 rock_hi = mix(vec3(0.42, 0.5, 0.55), vec3(0.64, 0.72, 0.76), floor(n2 * 3.0) / 2.0);
	vec3 rock = mix(rock_lo, rock_hi, smoothstep(60.0, 220.0, gpos.y));
	vec3 col = mix(grass, rock, smoothstep(0.32, 0.5, slope + n2 * 0.08));
	// pale snow-ish caps on the far peaks
	col = mix(col, vec3(0.9, 0.94, 0.97), smoothstep(380.0, 470.0, gpos.y + n2 * 50.0) * smoothstep(0.2, 0.6, gnor.y + 0.3));
	// shoreline sand and the lake bed
	col = mix(col, vec3(0.85, 0.76, 0.52), (1.0 - smoothstep(0.2, 0.9, gpos.y + 0.8)) * step(gpos.y, 0.6));
	col = mix(col, vec3(0.3, 0.5, 0.55), (1.0 - smoothstep(-4.0, -1.2, gpos.y)) * 0.55);
	return col;
}
"""

const TERRAIN_SHADER := "shader_type spatial;\nrender_mode diffuse_toon, specular_disabled;\n#include \"res://shaders/shore.gdshaderinc\"\nvarying vec3 wpos;\nvarying vec3 wn;\n" + GROUND_COMMON + """
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
uniform float water_y = -0.8;
uniform vec3 cam_pos;
void fragment() {
	vec3 nrm = wn;
	vec3 gp = wpos;
	float near_w = 0.0;
	float gh = wpos.y;
	// close to the camera the ground is read from the smooth heightmap: smooth normals (no zig-zag toon edges where
	// triangles meet) and an exact, curved shoreline
	float cd = length(wpos.xz - cam_pos.xz);
	if (cd < 90.0 && abs(wpos.y - water_y) < 2.5) {
		vec2 g;
		float ins;
		float h = ground_smooth(wpos.xz, g, ins);
		if (ins > 0.5) {
			gh = h;
			gp.y = h;
			vec3 sn = normalize(vec3(-g.x, 1.0, -g.y));
			nrm = normalize(mix(wn, sn, 1.0 - smoothstep(50.0, 90.0, cd)));
			near_w = 1.0;
		}
	}
	vec3 col = ground_color(gp, nrm);
	// sun nets of light that wobble across the bed under the water
	float dw = water_y - gh;
	if (dw > 0.0) {
		float net = clamp(caustic(wpos.xz * 0.85, TIME * 0.5) * 0.9 + caustic(wpos.xz * 1.35 + 4.0, TIME * 0.4) * 0.5, 0.0, 1.5);
		col += vec3(0.55, 0.6, 0.4) * net * 0.9 * (1.0 - smoothstep(0.3, 3.5, dw));
	}
	// the shore: damp sand, then a thin sheet of water that creeps up and drains back, with a fine lace of foam
	// at its leading edge
	if (near_w > 0.5 && gh > water_y - 0.15 && gh < water_y + 0.9) {
		float up = gh - water_y;
		float s = swash_off(wpos.xz, TIME) - up;   // > 0: the sheet covers this spot right now
		float damp = 1.0 - smoothstep(0.0, 0.55, up);
		col = mix(col, col * vec3(0.8, 0.76, 0.72), damp * 0.8);
		float sheet = smoothstep(0.0, 0.025, s) * (1.0 - smoothstep(0.0, 0.9, up));
		vec3 film = mix(col * vec3(0.8, 0.9, 0.92), vec3(0.62, 0.82, 0.84), 0.35);
		col = mix(col, film, sheet * 0.4);
		float lace = clamp(caustic(wpos.xz * 3.2, TIME * 0.35) * 0.8 + caustic(wpos.xz * 6.1 + 2.0, TIME * 0.25) * 0.5, 0.0, 1.0);
		float lead = smoothstep(0.0, 0.02, s) * (1.0 - smoothstep(0.03, 0.09, s));
		float trail = smoothstep(0.0, 0.03, s) * (1.0 - smoothstep(0.09, 0.2, s)) ;
		float foam = clamp(lead * (0.35 + 0.65 * smoothstep(0.05, 0.5, lace)) * 0.9 + trail * smoothstep(0.1, 0.5, lace) * 0.55, 0.0, 0.7) * (1.0 - smoothstep(0.0, 0.9, up));
		col = mix(col, vec3(0.96, 0.98, 0.96), foam);
	}
	ALBEDO = col;
	NORMAL = normalize((VIEW_MATRIX * vec4(nrm, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
"""

func _terrain_mat() -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = TERRAIN_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("hm", _hm_tex)
	m.set_shader_parameter("hm_origin", _hm_origin)
	m.set_shader_parameter("hm_step", _hm_step)
	m.set_shader_parameter("hm_n", _hm_n)
	_terrain_mats.append(m)
	return m

var _terrain_mats: Array[ShaderMaterial] = []

func _grid(cx: float, cz: float, size: float, n: int, drop_inside: float) -> void:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var step := size / n
	var hs := PackedFloat32Array()
	hs.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n + 1:
			var x := cx - size * 0.5 + i * step
			var z := cz - size * 0.5 + j * step
			var h := _hfn(x, z)
			if drop_inside > 0.0:
				h -= 6.0 * (1.0 - smoothstep(drop_inside - 30.0, drop_inside, maxf(absf(x), absf(z))))
			hs[j * (n + 1) + i] = h
			verts.append(Vector3(x, h, z))
	if drop_inside <= 0.0:
		var img := Image.create_from_data(n + 1, n + 1, false, Image.FORMAT_RF, hs.to_byte_array())
		_hm_tex = ImageTexture.create_from_image(img)
		_hm_origin = Vector2(cx - size * 0.5, cz - size * 0.5)
		_hm_step = step
		_hm_n = n + 1
	for j in n + 1:
		for i in n + 1:
			var hl := hs[j * (n + 1) + maxi(i - 1, 0)]
			var hr := hs[j * (n + 1) + mini(i + 1, n)]
			var hd := hs[maxi(j - 1, 0) * (n + 1) + i]
			var hu := hs[mini(j + 1, n) * (n + 1) + i]
			norms.append(Vector3(hl - hr, 2.0 * step, hd - hu).normalized())
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			var b := a + 1
			var c := a + (n + 1)
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_add_mesh(mesh, _terrain_mat(), Vector3.ZERO)

var _water_mat: ShaderMaterial
var _water_mi: MeshInstance3D
var _sky_mat: ProceduralSkyMaterial
var _refl_vp: SubViewport
var _refl_cam: Camera3D

## a seamless noise picture, turned into a smooth normal map (or kept as a height picture)
func _noise_tex(freq: float, seed_v: int, as_normal: bool, bump: float = 6.0) -> ImageTexture:
	# Built from smooth floating-point noise, then stored in a half-float picture. The old version went through an
	# 8-bit picture, which only has 256 height steps, so the water normals came out stepped and blocky.
	var size := 256
	var cells := freq * 512.0
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = 4
	n.frequency = 1.0
	var hs := PackedFloat32Array()
	hs.resize(size * size)
	for y in size:
		var fy := float(y) / size
		var wy := fy * cells
		for x in size:
			var fx := float(x) / size
			var wx := fx * cells
			# four shifted copies blended so the picture tiles with no seam
			hs[y * size + x] = (n.get_noise_2d(wx, wy) * (1.0 - fx) * (1.0 - fy)
				+ n.get_noise_2d(wx - cells, wy) * fx * (1.0 - fy)
				+ n.get_noise_2d(wx, wy - cells) * (1.0 - fx) * fy
				+ n.get_noise_2d(wx - cells, wy - cells) * fx * fy) * 1.6
	var img := Image.create(size, size, false, Image.FORMAT_RGBAH)
	var k := bump * 0.01 * size / cells * 0.5
	for y in size:
		for x in size:
			if as_normal:
				var hl := hs[y * size + (x - 1 + size) % size]
				var hr := hs[y * size + (x + 1) % size]
				var hu := hs[((y - 1 + size) % size) * size + x]
				var hd := hs[((y + 1) % size) * size + x]
				var nv := Vector3((hl - hr) * k, (hu - hd) * k, 1.0).normalized()
				img.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5, 1.0))
			else:
				var h := hs[y * size + x] * 0.5 + 0.5
				img.set_pixel(x, y, Color(h, h, h, 1.0))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _water() -> void:
	_water_mat = ShaderMaterial.new()
	_water_mat.shader = load("res://shaders/painterly_water.gdshader") as Shader
	_water_mat.set_shader_parameter("gl_compat", 1.0 if RenderingServer.get_rendering_device() == null else 0.0)
	_water_mat.set_shader_parameter("normal_a", _noise_tex(0.012, 21, true, 7.0))
	_water_mat.set_shader_parameter("normal_b", _noise_tex(0.03, 22, true, 5.0))
	_water_mat.set_shader_parameter("foam_tex", _noise_tex(0.02, 23, false))
	_water_mat.set_shader_parameter("height_b", _noise_tex(0.03, 22, false))
	_water_mat.set_shader_parameter("wave_height_scale", WAVE_HEIGHT)
	_water_mat.set_shader_parameter("hm", _hm_tex)
	_water_mat.set_shader_parameter("hm_origin", _hm_origin)
	_water_mat.set_shader_parameter("hm_step", _hm_step)
	_water_mat.set_shader_parameter("hm_n", _hm_n)
	# a mirror camera renders the scenery upside down for the reflection
	_refl_vp = SubViewport.new()
	_refl_vp.size = Vector2i(1280, 720)
	_refl_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_refl_vp.world_3d = get_viewport().world_3d
	_refl_vp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(_refl_vp)
	_refl_cam = Camera3D.new()
	_refl_cam.cull_mask = 1048575 & ~2 & ~4   # not the water itself, and not the held wand (layer 3)
	_refl_vp.add_child(_refl_cam)
	_water_mat.set_shader_parameter("reflect_tex", _refl_vp.get_texture())
	_water_mat.set_shader_parameter("height_tex", _noise_tex(0.012, 21, false))
	# nested square rings of water, each twice as coarse as the one inside it. Every ring is snapped to its own
	# vertex spacing, so the vertices stay put in the world while you walk (they never slide through the ripples,
	# which is what made the surface shimmer)
	var grid := _clip_mesh()
	for lv in WATER_LEVELS:
		var lm := _water_mat.duplicate() as ShaderMaterial
		var mi := _add_mesh(grid, lm, Vector3(0, WATER_Y, 0))
		mi.scale = Vector3(0.25 * pow(2.0, lv), 1.0, 0.25 * pow(2.0, lv))
		mi.layers = 2
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_water_levels.append(mi)
	_water_mi = _water_levels[0]

const WATER_LEVELS := 9
const WATER_N := 128
var _water_levels: Array[MeshInstance3D] = []

## where each ring sits: snapped to its own vertex spacing, and the next ring out cuts a hole where the finer one is
func _snap_water(cp: Vector3) -> void:
	for lv in _water_levels.size():
		var mi := _water_levels[lv]
		var c := 0.25 * pow(2.0, lv)
		var o := Vector2(floorf(cp.x / (2.0 * c)) * 2.0 * c, floorf(cp.z / (2.0 * c)) * 2.0 * c)
		mi.global_position = Vector3(o.x, WATER_Y, o.y)
		if lv > 0:
			var f := _water_levels[lv - 1]
			var fh := 0.25 * pow(2.0, lv - 1) * WATER_N * 0.5 - 0.5 * 0.25 * pow(2.0, lv - 1)
			(mi.material_override as ShaderMaterial).set_shader_parameter("hole", Vector4(f.global_position.x, f.global_position.z, fh, 0.0))
		else:
			(mi.material_override as ShaderMaterial).set_shader_parameter("hole", Vector4(0, 0, -1.0, 0))

## one flat square grid of WATER_N cells, one unit per cell; scaled and snapped per ring
func _clip_mesh() -> ArrayMesh:
	var n := WATER_N
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for j in n + 1:
		for i in n + 1:
			verts.append(Vector3(i - n * 0.5, 0.0, j - n * 0.5))
			norms.append(Vector3.UP)
	for j in n:
		for i in n:
			var a := j * (n + 1) + i
			idx.append_array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-n, -20, -n), Vector3(2 * n, 40, 2 * n))
	return mesh

## a disc of water that is dense near the middle (where the camera is) and coarse far away
func _polar_mesh() -> ArrayMesh:
	var rings := 70
	var segs := 192
	var radii := PackedFloat32Array()
	var r := 0.0
	radii.append(0.0)
	var step := 0.22
	for i in rings:
		r += step
		step *= 1.11
		radii.append(r)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in radii.size():
		for j in segs:
			var a := TAU * float(j) / segs
			verts.append(Vector3(cos(a) * radii[i], 0.0, sin(a) * radii[i]))
			norms.append(Vector3.UP)
	for i in radii.size() - 1:
		for j in segs:
			var j2 := (j + 1) % segs
			var a0 := i * segs + j
			var b0 := i * segs + j2
			var c0 := (i + 1) * segs + j
			var d0 := (i + 1) * segs + j2
			idx.append_array([a0, c0, b0, c0, d0, b0])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3(-4000, -20, -4000), Vector3(8000, 40, 8000))
	return mesh

# ------------------------------------------------------------------ underwater
var _uw := false
var _uw_rect: ColorRect
var _uw_layer: CanvasLayer
var _uw_bubbles: CPUParticles3D

func _swell_h(x: float, z: float, t: float) -> float:
	return 0.16 * sin((x * 0.9439 + z * 0.3303) * 0.52 - t * 0.75) \
		+ 0.10 * sin((x * -0.3714 + z * 0.9285) * 0.88 - t * 0.95 + 1.3) \
		+ 0.055 * sin((x * 0.6644 - z * 0.7474) * 1.45 - t * 1.25 + 2.1)

## height of the water surface at a spot (the big swells; matches what the water shader draws)
func water_y_at(x: float, z: float) -> float:
	return WATER_Y + _swell_h(x, z, Time.get_ticks_msec() * 0.001) * WAVE_HEIGHT

func _setup_underwater() -> void:
	_uw_layer = CanvasLayer.new()
	_uw_layer.layer = 3
	add_child(_uw_layer)
	_uw_rect = ColorRect.new()
	_uw_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_uw_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform float depth = 0.0;
void fragment() {
	vec2 uv = SCREEN_UV;
	vec2 w = vec2(sin(uv.y * 26.0 + TIME * 1.7), cos(uv.x * 22.0 + TIME * 1.3)) * 0.003;
	vec3 c = texture(screen_tex, uv + w).rgb;
	c = mix(c, c * vec3(0.35, 1.0, 1.1), 0.4);
	c = mix(c, vec3(0.06, 0.32, 0.4) * (0.6 + 0.4 * dot(c, vec3(0.33))), 0.28);
	float d = clamp(depth / 9.0, 0.0, 1.0);
	c *= mix(1.0, 0.4, d);
	float vig = 1.0 - smoothstep(0.35, 1.15, length((uv - 0.5) * vec2(1.4, 1.0)));
	c *= 0.62 + 0.38 * vig;
	COLOR = vec4(c, 1.0);
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	_uw_rect.material = m
	_uw_rect.visible = false
	_uw_layer.add_child(_uw_rect)
	_uw_bubbles = CPUParticles3D.new()
	_uw_bubbles.amount = 40
	_uw_bubbles.lifetime = 5.0
	_uw_bubbles.preprocess = 5.0
	_uw_bubbles.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_uw_bubbles.emission_box_extents = Vector3(7, 3, 7)
	_uw_bubbles.direction = Vector3.UP
	_uw_bubbles.spread = 20.0
	_uw_bubbles.gravity = Vector3.ZERO
	_uw_bubbles.initial_velocity_min = 0.3
	_uw_bubbles.initial_velocity_max = 0.8
	var bm := SphereMesh.new()
	bm.radius = 0.03
	bm.height = 0.06
	bm.radial_segments = 6
	bm.rings = 3
	var bmat := StandardMaterial3D.new()
	bmat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bmat.albedo_color = Color(0.85, 1.0, 1.0)
	bm.material = bmat
	_uw_bubbles.mesh = bm
	_uw_bubbles.emitting = false
	cam.add_child(_uw_bubbles)

func is_underwater() -> bool:
	return _uw

func _update_underwater() -> void:
	if cam == null or _water_mat == null:
		return
	if _uw_rect == null:
		_setup_underwater()
	var cp := cam.global_position
	var surf := water_y_at(cp.x, cp.z)
	var uw := cp.y < surf - 0.02
	if uw:
		_env.fog_light_color = Color(0.1, 0.42, 0.5)
		_env.fog_density = 0.06
		_env.fog_sun_scatter = 0.0
		(_uw_rect.material as ShaderMaterial).set_shader_parameter("depth", surf - cp.y)
	elif _uw:
		_set_env(_env_kind)
	if uw != _uw:
		_uw = uw
		_uw_rect.visible = uw
		_uw_bubbles.emitting = uw

func _update_reflection() -> void:
	if _refl_cam == null or cam == null:
		return
	var vs := Vector2i((get_viewport().get_visible_rect().size).round())
	if vs.x > 16 and vs != _refl_vp.size:
		_refl_vp.size = vs
	var cp := cam.global_position
	var fwd := -cam.global_transform.basis.z
	_refl_cam.fov = cam.fov
	_refl_cam.near = cam.near
	_refl_cam.far = cam.far
	_refl_cam.global_position = Vector3(cp.x, 2.0 * WATER_Y - cp.y, cp.z)
	var f2 := Vector3(fwd.x, -fwd.y, fwd.z)
	_refl_cam.look_at(_refl_cam.global_position + f2, Vector3.UP)

# ------------------------------------------------------------------ vista
func _pine(pos: Vector3, h: float, rng: RandomNumberGenerator) -> void:
	var tr := CylinderMesh.new()
	tr.top_radius = 0.12 * h * 0.1
	tr.bottom_radius = 0.22 * h * 0.1
	tr.height = h * 0.3
	_add_mesh(tr, _toon(Color(0.42, 0.28, 0.16)), pos + Vector3(0, h * 0.15, 0))
	var col_a := Color(0.3, 0.55, 0.14).lerp(Color(0.42, 0.62, 0.16), rng.randf())
	var layers := 6
	for k in layers:
		var f := float(k) / layers
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = lerpf(h * 0.26, h * 0.07, f)
		cone.height = h * 0.26
		cone.radial_segments = 9
		cone.rings = 1
		var mat := _toon(col_a.lerp(Color(0.62, 0.78, 0.22), f * 0.55), 0.0)
		var mi := _add_mesh(cone, mat, pos + Vector3(0, h * (0.2 + f * 0.62), 0))
		mi.rotation.y = rng.randf() * TAU

func _orb(pos: Vector3, r: float) -> void:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.4, 0.8, 1.0, 0.55)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.emission_enabled = true
	m.emission = Color(0.3, 0.7, 1.0)
	m.emission_energy_multiplier = 1.6
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_add_mesh(s, m, pos)

func _tower(pos: Vector3, r: float, h: float) -> void:
	var mat := _rock_mat(Color(0.74, 0.62, 0.44), Color(0.62, 0.48, 0.32), Color(0.82, 0.7, 0.52), 0.0, 1.0, 0.35)
	var body := CylinderMesh.new()
	body.top_radius = r
	body.bottom_radius = r * 1.05
	body.height = h
	body.radial_segments = 8
	_add_mesh(body, mat, pos + Vector3(0, h * 0.5 - 2.0, 0))
	# battlement lip and merlons
	var lip := CylinderMesh.new()
	lip.top_radius = r * 1.12
	lip.bottom_radius = r * 1.0
	lip.height = 1.6
	lip.radial_segments = 8
	_add_mesh(lip, mat, pos + Vector3(0, h - 2.0 + 0.8, 0))
	for k in 8:
		var a := TAU * k / 8.0 + PI / 8.0
		var bm := BoxMesh.new()
		bm.size = Vector3(1.8, 2.2, 1.8)
		_add_mesh(bm, mat, pos + Vector3(cos(a) * r * 1.02, h - 2.0 + 2.5, sin(a) * r * 1.02), null, Vector3(0, -a, 0))
		# corner buttress
		var bt := BoxMesh.new()
		bt.size = Vector3(1.4, h * 0.9, 1.4)
		_add_mesh(bt, mat, pos + Vector3(cos(a) * r * 1.0, h * 0.45 - 2.0, sin(a) * r * 1.0), null, Vector3(0, -a, 0))

func _pavilion(pos: Vector3, r: float) -> void:
	var stone := _rock_mat(Color(0.88, 0.74, 0.52), Color(0.76, 0.6, 0.4), Color(0.95, 0.84, 0.62), 0.0, 1.0, 0.4)
	var base := CylinderMesh.new()
	base.top_radius = r
	base.bottom_radius = r * 1.1
	base.height = 3.0
	base.radial_segments = 20
	_add_mesh(base, stone, pos + Vector3(0, 1.5, 0))
	var dome := SphereMesh.new()
	dome.radius = r * 1.05
	dome.height = r * 2.1
	var dm := _rock_mat(Color(0.52, 0.66, 0.34), Color(0.42, 0.56, 0.3), Color(0.66, 0.78, 0.44), 0.0, 0.0, 0.5)
	var dmi := _add_mesh(dome, dm, pos + Vector3(0, 3.0, 0))
	dmi.scale = Vector3(1, 0.62, 1)
	var rim := CylinderMesh.new()
	rim.top_radius = r * 1.12
	rim.bottom_radius = r * 1.12
	rim.height = 0.7
	rim.radial_segments = 20
	_add_mesh(rim, stone, pos + Vector3(0, 3.1, 0))

func _build_vista() -> void:
	_grid(0.0, 0.0, 320.0, 320, 0.0)
	_grid(0.0, 0.0, 3200.0, 160, 160.0)
	_water()
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# pines
	for i in 170:
		var x := rng.randf_range(-190.0, 190.0)
		var z := rng.randf_range(-190.0, 190.0)
		var h := _gh(x, z)
		if h < 0.2 or Vector2(x - 28.0, z + 30.0).length() < 16.0 or Vector2(x, z - 56.0).length() < 14.0:
			continue
		var sl := absf(_gh(x + 2.0, z) - _gh(x - 2.0, z)) / 4.0
		if sl > 0.5:
			continue
		_pine(Vector3(x, h - 0.2, z), rng.randf_range(7.0, 15.0), rng)
	# broadleaf trees
	for i in 10:
		var x := rng.randf_range(-90.0, 90.0)
		var z := rng.randf_range(-90.0, 60.0)
		var h := _gh(x, z)
		if h < 0.5 or Vector2(x - 28.0, z + 30.0).length() < 14.0:
			continue
		var tr := CylinderMesh.new()
		tr.top_radius = 0.25
		tr.bottom_radius = 0.45
		tr.height = 4.0
		_add_mesh(tr, _toon(Color(0.4, 0.27, 0.16)), Vector3(x, h + 1.8, z))
		_leaves(Vector3(x, h + 5.4, z), Vector3(3.6, 2.8, 3.6), 220, Color(0.28, 0.52, 0.12), Color(0.7, 0.82, 0.2), 1.1, null, false, 100 + i)
	# the sandstone tower and its pavilions
	var tp := Vector3(28.0, _gh(28.0, -30.0), -30.0)
	_tower(tp, 7.0, 26.0)
	_pavilion(Vector3(-10.0, _gh(-10.0, 38.0) - 1.0, 38.0), 4.5)
	_pavilion(Vector3(16.0, _gh(16.0, 34.0) - 1.0, 34.0), 4.5)
	# big foreground pillars that frame the view
	var pm := _rock_mat(Color(0.76, 0.58, 0.36), Color(0.64, 0.46, 0.28), Color(0.82, 0.68, 0.46), 0.0, 1.0, 0.3)
	for sgn in [-1.0, 1.0]:
		var pc := CylinderMesh.new()
		pc.top_radius = 4.5
		pc.bottom_radius = 4.8
		pc.height = 40.0
		pc.radial_segments = 14
		var px: float = sgn * 15.0
		_add_mesh(pc, pm, Vector3(px, _gh(px, 52.0) + 14.0, 52.0))
		var cap := CylinderMesh.new()
		cap.top_radius = 5.6
		cap.bottom_radius = 5.0
		cap.height = 2.2
		cap.radial_segments = 14
		_add_mesh(cap, pm, Vector3(px, _gh(px, 52.0) + 34.5, 52.0))
	# bushes, orbs
	for i in 14:
		var x := rng.randf_range(-70.0, 70.0)
		var z := rng.randf_range(-40.0, 70.0)
		var h := _gh(x, z)
		if h > 0.3:
			_leaves(Vector3(x, h + 0.8, z), Vector3(1.6, 1.0, 1.6), 70, Color(0.2, 0.45, 0.1), Color(0.5, 0.72, 0.18), 0.55, null, false, 300 + i)
	_orb(tp + Vector3(-9, 14, 6), 1.3)
	_orb(tp + Vector3(-22, 6, 14), 1.0)
	_orb(tp + Vector3(-40, 9, 26), 1.6)
	_orb(tp + Vector3(5, 9, 30), 0.9)
	_grass_blades(rng)

var _grass_mats: Array[ShaderMaterial] = []
var _hm_tex: ImageTexture
var _hm_origin := Vector2.ZERO
var _hm_step := 1.0
var _hm_n := 0

## where the grass should stand: the camera, or the walking player in gameplay scenes
func _grass_focus() -> Vector3:
	return cam.global_position

const GRASS_COMMON := """
uniform sampler2D hm : filter_nearest, repeat_disable;
uniform vec2 hm_origin;
uniform float hm_step = 1.0;
uniform int hm_n = 2;
uniform vec3 cam_pos;
uniform vec3 focus;
uniform float wrap_size = 40.0;
uniform float cull_start = 10.0;
uniform float cull_end = 18.0;
uniform float blade_w = 0.04;
uniform float blade_h0 = 0.3;
uniform float blade_h1 = 0.55;
uniform int grid_n = 100;

uint ihash(uint x) {
	x ^= x >> 16u; x *= 0x7feb352du; x ^= x >> 15u; x *= 0x846ca68bu; x ^= x >> 16u;
	return x;
}
float rnd(uint x) { return float(ihash(x) & 0xffffffu) / 16777216.0; }
float H(ivec2 c) {
	c = clamp(c, ivec2(0), ivec2(hm_n - 1));
	return texelFetch(hm, c, 0).r;
}
// the same triangles the terrain mesh uses, so everything sits exactly on the ground
float ground(vec2 p, out float inside, out float grad, out vec3 nrm) {
	vec2 f = (p - hm_origin) / hm_step;
	float lim = float(hm_n) - 3.0;
	inside = step(2.0, f.x) * step(2.0, f.y) * step(f.x, lim) * step(f.y, lim);
	ivec2 i0 = ivec2(floor(f));
	vec2 t = f - vec2(i0);
	float ha = H(i0);
	float hb = H(i0 + ivec2(1, 0));
	float hc = H(i0 + ivec2(0, 1));
	float hd = H(i0 + ivec2(1, 1));
	float h;
	if (t.x + t.y <= 1.0) h = ha + (hb - ha) * t.x + (hc - ha) * t.y;
	else h = hd + (hc - hd) * (1.0 - t.x) + (hb - hd) * (1.0 - t.y);
	float gx = (hb - H(i0 + ivec2(-1, 0))) / (2.0 * hm_step);
	float gz = (hc - H(i0 + ivec2(0, -1))) / (2.0 * hm_step);
	grad = length(vec2(gx, gz));
	nrm = normalize(vec3(-gx, 1.0, -gz));
	return h;
}
float grass_mask(float inside, float h, float grad) {
	float slope = 1.0 - 1.0 / sqrt(1.0 + grad * grad);
	return inside * smoothstep(0.1, 0.6, h) * (1.0 - smoothstep(0.2, 0.34, slope));
}
"""

const GRASS_SHADER := "shader_type spatial;\nrender_mode cull_disabled, specular_disabled, diffuse_toon;\n" + GROUND_COMMON + GRASS_COMMON + """
varying vec3 vown;
varying vec3 vbase;
varying vec3 vN;
varying float vu;
void vertex() {
	uint id = uint(INSTANCE_ID);
	uint gn = uint(grid_n);
	vec2 cell = vec2(float(id % gn), float(id / gn));
	vec2 jit = vec2(rnd(id * 6u), rnd(id * 6u + 1u));
	vec2 tile = (cell + jit) / float(grid_n) * wrap_size;
	// each blade lives on a tile that wraps around the camera, so the field follows you
	vec2 rel = fract((tile - cam_pos.xz) / wrap_size) * wrap_size - wrap_size * 0.5;
	vec2 wxz = cam_pos.xz + rel;
	float d = length(rel);
	float pt = patchv(wxz);
	float dens = mix(0.15, 1.0, smoothstep(0.3, 0.52, pt));
	// every blade has its own random rank: further out and in thin patches, blades drop out one by one
	float r = rnd(id * 6u + 2u);
	float keep = (1.0 - smoothstep(cull_start, cull_end, d)) * dens;
	float vis = clamp((keep - r) * 6.0, 0.0, 1.0);
	float inside; float grad; vec3 gnrm;
	float h = ground(wxz, inside, grad, gnrm);
	float size = vis * grass_mask(inside, h, grad);
	// short lawn in some places, long grass in others, and a few tall tufts everywhere
	float hmul = mix(0.55, 1.4, smoothstep(0.3, 0.75, vnoise(wxz * 0.11 + 9.0)));
	float tall = step(0.88, rnd(id * 6u + 5u));
	float hh = mix(blade_h0, blade_h1, rnd(id * 6u + 3u)) * hmul * (1.0 + tall * 1.3) * size;
	float ang = rnd(id * 6u + 4u) * 6.2831853;
	vec2 dir = vec2(cos(ang), sin(ang));
	float u = UV.y;
	float lat = VERTEX.x * blade_w * (1.0 + tall * 0.5) * min(size * 4.0, 1.0);
	vec2 off = vec2(rnd(id * 6u + 4u) - 0.5, rnd(id * 6u + 3u) - 0.5) * 0.5;
	// wind rolls across the field in long waves with finer flutter on top
	float wv = sin(wxz.x * 0.21 + wxz.y * 0.12 + TIME * 1.3) + 0.5 * sin(wxz.x * 0.55 - wxz.y * 0.31 + TIME * 2.1);
	wv += 0.35 * sin(wxz.x * 1.9 + wxz.y * 1.3 + TIME * 3.4 + r * 6.0);
	off += vec2(0.8, 0.45) * wv * 0.22;
	// bend away from the player's feet
	vec2 away = wxz - focus.xz;
	float pd = length(away);
	float push = (1.0 - smoothstep(0.0, 1.6, pd)) * step(abs(focus.y - h), 2.5);
	off += away / max(pd, 0.05) * push * 0.8;
	float bend = u * u * hh;
	vec3 lp = vec3(dir.x * lat + off.x * bend, u * hh * (1.0 - push * 0.5), dir.y * lat + off.y * bend);
	VERTEX = vec3(wxz.x, h - 0.02, wxz.y) + lp;
	NORMAL = vec3(0.0, 1.0, 0.0);
	// This blade's own colour (any grass type: change lawn() or give it another colour source) ...
	vec3 g = lawn(wxz) * mix(0.88, 1.1, pt);
	vec3 tip = g * 1.1 + vec3(0.03, 0.04, 0.0) + vec3(0.08, 0.05, 0.0) * tall;
	vown = mix(g * 0.92, tip, smoothstep(0.0, 1.0, u)) * 0.86 * (0.94 + 0.12 * rnd(id * 6u + 2u));
	// ... and the colour of the ground it stands on, read from the very same function the terrain uses
	vbase = ground_color(vec3(wxz.x, h, wxz.y), gnrm);
	vN = gnrm;
	vu = u;
}
void fragment() {
	// each blade grows out of the exact ground colour and shifts gradually into its own colour
	ALBEDO = mix(vbase, vown, smoothstep(0.0, 0.55, vu));
	// light every blade (front and back faces) exactly like the ground under it, so no seam shows
	NORMAL = normalize((VIEW_MATRIX * vec4(vN, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
"""

## clover leaves, tiny white puffs and little yellow flowers scattered in clusters
const FLORA_SHADER := "shader_type spatial;\nrender_mode cull_disabled, specular_disabled, diffuse_toon;\n" + GROUND_COMMON + GRASS_COMMON + """
uniform float flora_scale = 1.0;
varying vec3 vcol;
void vertex() {
	uint id = uint(INSTANCE_ID);
	uint gn = uint(grid_n);
	vec2 cell = vec2(float(id % gn), float(id / gn));
	vec2 jit = vec2(rnd(id * 6u), rnd(id * 6u + 1u));
	vec2 tile = (cell + jit) / float(grid_n) * wrap_size;
	vec2 rel = fract((tile - cam_pos.xz) / wrap_size) * wrap_size - wrap_size * 0.5;
	vec2 wxz = cam_pos.xz + rel;
	float d = length(rel);
	float cluster = smoothstep(0.42, 0.72, vnoise(wxz * 0.16 + 21.0) * 0.7 + vnoise(wxz * 0.7) * 0.3);
	float r = rnd(id * 6u + 2u);
	float keep = (1.0 - smoothstep(cull_start, cull_end, d)) * cluster;
	float vis = clamp((keep - r) * 8.0, 0.0, 1.0);
	float inside; float grad; vec3 gnrm;
	float h = ground(wxz, inside, grad, gnrm);
	float size = vis * grass_mask(inside, h, grad);
	float kind = rnd(id * 6u + 3u);
	bool is_clover = kind < 0.45;
	// COLOR.r: 0 = flower head, 1 = clover leaves
	bool wrong = is_clover != (COLOR.r > 0.5);
	size *= wrong ? 0.0 : 1.0;
	float ang = rnd(id * 6u + 4u) * 6.2831853;
	float ca = cos(ang); float sa = sin(ang);
	float sc = flora_scale * mix(0.8, 1.25, rnd(id * 6u + 5u)) * size;
	vec3 local = VERTEX * sc;
	vec2 rot = vec2(local.x * ca - local.z * sa, local.x * sa + local.z * ca);
	float stem = is_clover ? 0.05 : mix(0.14, 0.3, rnd(id * 6u + 5u)) * flora_scale;
	float wv = sin(wxz.x * 0.4 + wxz.y * 0.25 + TIME * 1.6 + r * 6.0);
	vec2 sway = vec2(0.8, 0.45) * wv * 0.03 * (is_clover ? 0.0 : stem * 3.0);
	// flower heads tilt a little so they face the sky and the camera
	float tilt = is_clover ? 0.0 : 0.35 * (rnd(id * 6u + 1u) - 0.3);
	float lift = local.x * tilt * 0.5;
	VERTEX = vec3(wxz.x + sway.x + rot.x, h + stem * (size > 0.0 ? 1.0 : 0.0) + lift - 0.01, wxz.y + sway.y + rot.y);
	NORMAL = vec3(0.0, 1.0, 0.0);
	vec3 g = lawn(wxz);
	if (is_clover) {
		vcol = g * (1.3 + 0.2 * COLOR.g) + vec3(0.04, 0.07, 0.0);
	} else {
		vec3 petal; vec3 mid;
		if (kind < 0.7) { petal = vec3(0.97, 0.96, 0.9); mid = vec3(0.95, 0.85, 0.5); }
		else if (kind < 0.93) { petal = vec3(1.0, 0.82, 0.16); mid = vec3(0.95, 0.55, 0.1); }
		else { petal = vec3(0.98, 0.7, 0.78); mid = vec3(0.95, 0.85, 0.5); }
		vcol = mix(mid, petal, smoothstep(0.15, 0.5, COLOR.g));
	}
}
void fragment() {
	ALBEDO = vcol;
	EMISSION = vcol * 0.18;
	ROUGHNESS = 1.0;
}
"""

func _grass_layer(rng: RandomNumberGenerator, wrap: float, grid_n: int, c0: float, c1: float, w: float, h0: float, h1: float) -> void:
	var tri := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	# a tapered, slightly bent blade: base, middle, tip
	arr[Mesh.ARRAY_VERTEX] = PackedVector3Array([Vector3(-1, 0, 0), Vector3(1, 0, 0), Vector3(-0.7, 0.5, 0), Vector3(0.7, 0.5, 0), Vector3(0, 1, 0)])
	arr[Mesh.ARRAY_TEX_UV] = PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(0, 0.5), Vector2(1, 0.5), Vector2(0.5, 1)])
	arr[Mesh.ARRAY_NORMAL] = PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	arr[Mesh.ARRAY_INDEX] = PackedInt32Array([0, 1, 2, 1, 3, 2, 2, 3, 4])
	tri.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var count := grid_n * grid_n
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tri
	mm.instance_count = count
	# identity transforms: the shader places every blade itself
	var buf := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0])
	while buf.size() < count * 12:
		buf.append_array(buf)
	buf.resize(count * 12)
	mm.buffer = buf
	mm.custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 3000, 8000))
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = GRASS_SHADER
	mat.shader = sh
	mat.set_shader_parameter("hm", _hm_tex)
	mat.set_shader_parameter("hm_origin", _hm_origin)
	mat.set_shader_parameter("hm_step", _hm_step)
	mat.set_shader_parameter("hm_n", _hm_n)
	mat.set_shader_parameter("wrap_size", wrap)
	mat.set_shader_parameter("grid_n", grid_n)
	mat.set_shader_parameter("cull_start", c0)
	mat.set_shader_parameter("cull_end", c1)
	mat.set_shader_parameter("blade_w", w)
	mat.set_shader_parameter("blade_h0", h0)
	mat.set_shader_parameter("blade_h1", h1)
	_grass_mats.append(mat)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _flora_layer(wrap: float, grid_n: int, c0: float, c1: float, scale: float) -> void:
	# one mesh holding both looks: a small flower disc (COLOR.r = 0) and three clover leaves (COLOR.r = 1)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var segs := 8
	var c := verts.size()
	verts.append(Vector3.ZERO)
	cols.append(Color(0, 0, 0, 1))
	for k in segs:
		var a := k * TAU / segs
		verts.append(Vector3(cos(a), 0, sin(a)) * 0.045)
		cols.append(Color(0, 1, 0, 1))
	for k in segs:
		idx.append_array([c, c + 1 + k, c + 1 + (k + 1) % segs])
	for lobe in 3:
		var la := lobe * TAU / 3.0 + 0.4
		var centre := Vector3(cos(la), 0, sin(la)) * 0.05
		var c2 := verts.size()
		verts.append(centre)
		cols.append(Color(1, 0, 0, 1))
		for k in 6:
			var a := k * TAU / 6.0
			verts.append(centre + Vector3(cos(a), 0, sin(a)) * 0.045)
			cols.append(Color(1, 1, 0, 1))
		for k in 6:
			idx.append_array([c2, c2 + 1 + k, c2 + 1 + (k + 1) % 6])
	var normals := PackedVector3Array()
	for v in verts:
		normals.append(Vector3.UP)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_NORMAL] = normals
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var count := grid_n * grid_n
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = count
	var buf := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 1, 0])
	while buf.size() < count * 12:
		buf.append_array(buf)
	buf.resize(count * 12)
	mm.buffer = buf
	mm.custom_aabb = AABB(Vector3(-4000, -500, -4000), Vector3(8000, 3000, 8000))
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FLORA_SHADER
	mat.shader = sh
	mat.set_shader_parameter("hm", _hm_tex)
	mat.set_shader_parameter("hm_origin", _hm_origin)
	mat.set_shader_parameter("hm_step", _hm_step)
	mat.set_shader_parameter("hm_n", _hm_n)
	mat.set_shader_parameter("wrap_size", wrap)
	mat.set_shader_parameter("grid_n", grid_n)
	mat.set_shader_parameter("cull_start", c0)
	mat.set_shader_parameter("cull_end", c1)
	mat.set_shader_parameter("flora_scale", scale)
	_grass_mats.append(mat)
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

## Breath-of-the-Wild style field: very dense around you, thinning with distance as individual
## blades drop out one by one. Three nested rings so the far lawn is sparse tufts.
func _grass_blades(rng: RandomNumberGenerator) -> void:
	_grass_layer(rng, 40.0, 340, 9.0, 18.0, 0.03, 0.2, 0.4)
	_grass_layer(rng, 110.0, 280, 24.0, 50.0, 0.055, 0.35, 0.6)
	_grass_layer(rng, 300.0, 200, 60.0, 130.0, 0.11, 0.7, 1.1)
	_flora_layer(36.0, 190, 7.0, 20.0, 0.6)
	_flora_layer(100.0, 130, 18.0, 55.0, 1.4)

func _update_grass() -> void:
	if cam == null:
		return
	for tm in _terrain_mats:
		tm.set_shader_parameter("cam_pos", cam.global_position)
	if _grass_mats.is_empty():
		return
	var f := _grass_focus()
	for m in _grass_mats:
		m.set_shader_parameter("cam_pos", cam.global_position)
		m.set_shader_parameter("focus", f)

# ------------------------------------------------------------------ gorge ledge
func _build_gorge() -> void:
	var O := GORGE_ORIGIN
	var wall := _rock_mat(Color(0.68, 0.5, 0.34), Color(0.52, 0.37, 0.26), Color(0.78, 0.64, 0.46), 0.0, 0.0, 0.32)
	var ledge := _rock_mat(Color(0.72, 0.68, 0.6), Color(0.56, 0.52, 0.46), Color(0.82, 0.8, 0.7), 0.9, 0.0, 0.5)
	var sand := _rock_mat(Color(0.88, 0.7, 0.45), Color(0.78, 0.6, 0.38), Color(0.95, 0.82, 0.58), 0.2, 1.0, 0.8)
	var floor_m := _rock_mat(Color(0.3, 0.5, 0.13), Color(0.22, 0.4, 0.1), Color(0.5, 0.66, 0.18), 1.0, 0.0, 0.4)
	# the ledge itself and the cliffs around it
	_rock(Vector3(16, 2.4, 12), O + Vector3(0, -1.2, 0), ledge, 1.0, 0.07)
	_rock(Vector3(34, 30, 9), O + Vector3(1, 13, -12), wall, 2.0, 0.06)
	_rock(Vector3(10, 30, 26), O + Vector3(-19, 11, -4), wall, 3.0, 0.08)
	_rock(Vector3(10, 34, 28), O + Vector3(19, 13, -6), wall, 4.0, 0.08)
	_rock(Vector3(30, 8, 10), O + Vector3(-2, 24, -4), wall, 5.0, 0.08)
	_rock(Vector3(6, 3.5, 5), O + Vector3(-7.5, -2.2, 3), ledge, 6.0, 0.1)
	_rock(Vector3(5, 2.2, 4), O + Vector3(8.5, -2.4, 2.5), ledge, 7.0, 0.1)
	# lower floor, mossy and green
	_rock(Vector3(120, 4, 120), O + Vector3(0, -17, 20), floor_m, 8.0, 0.02)
	# the ruined pillar and the pots
	_rock(Vector3(1.6, 3.4, 1.3), O + Vector3(5.2, 1.7, -6.2), sand, 9.0, 0.09, 0.1)
	_rock(Vector3(2.2, 0.6, 1.8), O + Vector3(5.2, 0.3, -6.1), sand, 10.0, 0.06, 0.1)
	_pot(O + Vector3(3.0, 0.0, -5.0), 1.5, 0.9, 0.4)
	_pot(O + Vector3(1.45, 0.0, -4.7), 1.2, 0.85, 1.2)
	_pot(O + Vector3(4.3, 0.0, -3.7), 1.15, 0.8, 2.4)
	# bush and hanging greenery
	_leaves(O + Vector3(-1.2, 1.2, -5.6), Vector3(2.6, 1.7, 1.6), 150, Color(0.15, 0.4, 0.08), Color(0.45, 0.68, 0.14), 0.7, null, false, 41)
	_leaves(O + Vector3(-9.5, 8.0, -7.3), Vector3(4.5, 5.0, 1.0), 260, Color(0.3, 0.5, 0.1), Color(0.68, 0.78, 0.18), 0.65, null, true, 42)
	_leaves(O + Vector3(10.0, 16.0, -7.0), Vector3(4.0, 3.0, 1.0), 120, Color(0.3, 0.5, 0.1), Color(0.68, 0.78, 0.18), 0.65, null, true, 43)
	_leaves(O + Vector3(-8.5, 0.2, 3.5), Vector3(2.8, 0.5, 2.0), 60, Color(0.3, 0.52, 0.1), Color(0.6, 0.74, 0.16), 0.5, null, false, 44)
	# the hero
	_hero(O + Vector3(2.4, 0.0, 0.4), PI)
	_light_shafts(O)

func _light_shafts(O: Vector3) -> void:
	var sh := Shader.new()
	sh.code = """
shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled;
void fragment() {
	float edge = smoothstep(0.0, 0.5, UV.x) * (1.0 - smoothstep(0.5, 1.0, UV.x));
	float fall = smoothstep(0.0, 0.2, UV.y) * (1.0 - smoothstep(0.4, 1.0, UV.y));
	ALBEDO = vec3(1.0, 0.85, 0.5) * edge * fall * 0.16;
}
"""
	var m := ShaderMaterial.new()
	m.shader = sh
	for k in 3:
		var q := QuadMesh.new()
		q.size = Vector2(2.4 + k * 1.2, 24.0)
		var mi := _add_mesh(q, m, O + Vector3(-6.0 + k * 5.0, 9.0, -3.0 - k * 2.0))
		mi.rotation = Vector3(0.0, 0.5 * k, 0.45)

# ------------------------------------------------------------------ views and fly cam
func _setup_views() -> void:
	var O := GORGE_ORIGIN
	var vgh := _gh(0.0, 78.0)
	_views = {
		"ledge_a": [O + Vector3(2.2, 7.5, 3.6), O + Vector3(2.4, 0.4, -1.2), "gorge"],
		"ledge_b": [O + Vector3(0.6, 2.6, 5.0), O + Vector3(2.6, 1.0, -3.0), "gorge"],
		"vista_a": [Vector3(0, vgh + 21.0, 82.0), Vector3(20, vgh + 11.0, -40.0), "vista"],
		"vista_b": [Vector3(-12, _gh(-12.0, 20.0) + 2.4, 20.0), Vector3(40, 5.0, -50.0), "vista"],
		"lake_shore": [Vector3(88, _gh(88.0, -22.0) + 1.5, -22.0), Vector3(48, WATER_Y + 1.0, -72), "vista"],
		"lake_dusk": [Vector3(88, _gh(88.0, -22.0) + 1.5, -22.0), Vector3(40, WATER_Y + 4.0, -80), "dusk"],
		"lake_low": [Vector3(30, _gh(30.0, -38.0) + 1.0, -38.0), Vector3(70, WATER_Y + 0.5, -78), "vista"],
		"lake_high": [Vector3(30, _gh(30.0, -20.0) + 24.0, -10.0), Vector3(60, WATER_Y, -70), "vista"],
		"meadow": [Vector3(10, _gh(10.0, 70.0) + 1.6, 70.0), Vector3(30, _gh(10.0, 70.0) + 2.5, -10.0), "vista"],
	}

func _goto(name: String) -> void:
	var v: Array = _views[name]
	_set_env(v[2])
	cam.global_position = v[0]
	cam.look_at(v[1], Vector3.UP)
	_yaw = cam.rotation.y
	_pitch = cam.rotation.x

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var names := ["vista_a", "vista_b", "meadow", "ledge_a", "ledge_b"]
		var i: int = event.keycode - KEY_1
		if i >= 0 and i < names.size():
			_goto(names[i])
		elif event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * 0.0025
		_pitch = clampf(_pitch - event.relative.y * 0.0025, -1.5, 1.5)
		cam.rotation = Vector3(_pitch, _yaw, 0.0)

func _process(dt: float) -> void:
	_update_grass()
	_update_underwater()
	if _water_mat and _sun:
		_update_reflection()
		if not _water_levels.is_empty() and cam:
			_snap_water(cam.global_position)
	if not fly_mode:
		return
	var v := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): v.z -= 1.0
	if Input.is_key_pressed(KEY_S): v.z += 1.0
	if Input.is_key_pressed(KEY_A): v.x -= 1.0
	if Input.is_key_pressed(KEY_D): v.x += 1.0
	if Input.is_key_pressed(KEY_E): v.y += 1.0
	if Input.is_key_pressed(KEY_Q): v.y -= 1.0
	if v != Vector3.ZERO:
		var sp := 30.0 if Input.is_key_pressed(KEY_SHIFT) else 8.0
		cam.global_position += cam.global_transform.basis * v.normalized() * sp * dt
