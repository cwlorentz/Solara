@tool
class_name WaterBody
extends Node3D
## A body of water that sets itself up. Drop one in, give it a size and a height, and it works out what it is:
##   a puddle (tiny), a lake (medium) or an ocean (huge). Size and type decide the look, the motion and the
##   shore effects, so there is nothing else to configure. Resize it (the `size` property or the scale gizmo),
##   move it, or move things that touch it, and it re-measures the ground under itself and updates.
##
## What it bakes (and can lock with `locked`): the ground height under the water, and for oceans a map of how
## long a wave takes to reach the shore, which makes the waves bend around headlands and break in the shallows.
## Terrain is read from a node in the group "water_ground" that has `ground_height_at(Vector2) -> float`,
## or else from physics colliders (a ray straight down).

enum Kind { AUTO, PUDDLE, LAKE, OCEAN }

const PUDDLE_MAX_AREA := 60.0         # square metres
const LAKE_MAX_AREA := 160000.0       # 400 m x 400 m

## AUTO picks from the size. Only set this if you want to force a type.
@export var kind_override: Kind = Kind.AUTO:
	set(v):
		kind_override = v
		_queue_rebuild()
## The size of the water on the ground, in metres (x and z).
@export var size := Vector2(20.0, 20.0):
	set(v):
		size = Vector2(maxf(v.x, 0.2), maxf(v.y, 0.2))
		_queue_rebuild()
## Round pools look natural; turn off for a rectangle (an ocean is usually a rectangle).
@export var elliptical := true:
	set(v):
		elliptical = v
		_queue_rebuild()
## Direction the wind blows (x, z). It sets the way lake waves and ocean chop run.
@export var wind := Vector2(0.8, 0.6):
	set(v):
		wind = v
		_apply_params()
## Also treat physics colliders (rocks, boats, debris) in the water as ground. On by default for puddles and lakes.
@export var use_colliders := true:
	set(v):
		use_colliders = v
		_queue_rebuild()
## Ocean only: how far the tide raises and lowers the sea, in metres. The waterline moves up and down the beach with it.
@export var tide_height := 0.5:
	set(v):
		tide_height = maxf(v, 0.0)
		_apply_params()
## Ocean only: seconds for one full tide cycle (ebb and flow). Real tides take hours; this is sped up so you can see it.
@export var tide_period := 600.0:
	set(v):
		tide_period = maxf(v, 10.0)
		_apply_params()
## Keep the water in step with the world: re-measures the ground when it changes.
@export var live_update := true
## Freeze the baked ground and wave data (no more re-measuring) once the world is finished.
@export var locked := false
## Which kind it resolved to (read only).
@export var resolved_kind := "":
	set(v):
		pass
	get:
		return _kind_name()

var _kind := Kind.LAKE
var _mat: ShaderMaterial
var _quad: MeshInstance3D
var _rings: Array[MeshInstance3D] = []
var _dirty := true
var _bed_img: Image
var _bed_tex: ImageTexture
var _bed_n := Vector2i(2, 2)
var _bed: PackedFloat32Array
var _wave_tex: ImageTexture
var _level := 0.0
var _last_xform := Transform3D()
var _probe_t := 0.0
var _probes := PackedFloat32Array()
var _refl_vp: SubViewport
var _refl_cam: Camera3D

static var _noise_a: ImageTexture
static var _noise_b: ImageTexture
static var _noise_f: ImageTexture

const RING_LEVELS := 9
const RING_N := 128

func _ready() -> void:
	set_notify_transform(true)
	add_to_group("water_body")
	if not Engine.is_editor_hint() and is_inside_tree():
		# let physics bodies register before the first measurement
		await get_tree().physics_frame
		await get_tree().physics_frame
	_rebuild()

func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSFORM_CHANGED and is_inside_tree():
		# scaling the node resizes the water; the node itself stays at scale 1
		var sc := Vector3(transform.basis.x.length(), transform.basis.y.length(), transform.basis.z.length())
		if absf(sc.x - 1.0) > 0.001 or absf(sc.z - 1.0) > 0.001:
			var nb := transform.basis.orthonormalized()
			size = Vector2(size.x * sc.x, size.y * sc.z)
			transform = Transform3D(nb, transform.origin)
		_queue_rebuild()

func _queue_rebuild() -> void:
	_dirty = true

func _kind_name() -> String:
	return ["auto", "puddle", "lake", "ocean"][_kind]

func area() -> float:
	return size.x * size.y

func classify() -> Kind:
	if kind_override != Kind.AUTO:
		return kind_override
	var a := area()
	if a <= PUDDLE_MAX_AREA:
		return Kind.PUDDLE
	if a <= LAKE_MAX_AREA:
		return Kind.LAKE
	return Kind.OCEAN

# ------------------------------------------------------------------ ground
func _ground(x: float, z: float) -> float:
	return WaterGround.height(self, x, z, global_position.y, use_colliders and _kind != Kind.OCEAN)

## local (x, z) of the body -> ground height
func _ground_local(lx: float, lz: float) -> float:
	var w := global_transform * Vector3(lx, 0.0, lz)
	return _ground(w.x, w.z)

func _bake_bed() -> void:
	var cell: float
	var kmax: int
	match _kind:
		Kind.PUDDLE:
			cell = 0.04
			kmax = 160
		Kind.LAKE:
			cell = 1.0
			kmax = 400
		_:
			cell = maxf(size.x, size.y) / 1024.0
			kmax = 1024
	var nx := clampi(int(ceil(size.x / cell)) + 1, 8, kmax)
	var nz := clampi(int(ceil(size.y / cell)) + 1, 8, kmax)
	_bed_n = Vector2i(nx, nz)
	_bed = PackedFloat32Array()
	_bed.resize(nx * nz)
	var lo := 1.0e9
	for j in nz:
		var lz := -size.y * 0.5 + size.y * float(j) / float(nz - 1)
		for i in nx:
			var lx := -size.x * 0.5 + size.x * float(i) / float(nx - 1)
			var h := _ground_local(lx, lz)
			_bed[j * nx + i] = h
			lo = minf(lo, h)
	_level = global_position.y
	if _kind == Kind.PUDDLE:
		# a puddle fills the lowest spot under it, to a few centimetres
		_level = lo + 0.035
	_bed_img = Image.create_from_data(nx, nz, false, Image.FORMAT_RF, _bed.to_byte_array())
	_bed_tex = ImageTexture.create_from_image(_bed_img)
	if _kind == Kind.OCEAN:
		_bake_waves()
	else:
		_wave_tex = null
	_probes = _probe_now()

## Wave travel time to the shore (seconds), by fast sweeping the eikonal equation |grad T| = 1/c(depth), with
## c = sqrt(g d). Waves are slow in the shallows, so wave fronts bend toward the shore and line up with it.
func _bake_waves() -> void:
	var n := 256
	var nx := _bed_n.x
	var nz := _bed_n.y
	var cell := Vector2(size.x / float(n - 1), size.y / float(n - 1))
	var depth := PackedFloat32Array()
	depth.resize(n * n)
	for j in n:
		var bj := mini(int(round(float(j) / float(n - 1) * float(nz - 1))), nz - 1)
		for i in n:
			var bi := mini(int(round(float(i) / float(n - 1) * float(nx - 1))), nx - 1)
			depth[j * n + i] = _level - _bed[bj * nx + bi]
	var T := PackedFloat32Array()
	T.resize(n * n)
	var big := 1.0e6
	for k in n * n:
		T[k] = 0.0 if depth[k] <= 0.0 else big
	var h := (cell.x + cell.y) * 0.5
	for it in 3:
		for dir in 4:
			var j0 := 0 if (dir & 1) == 0 else n - 1
			var j1 := n if (dir & 1) == 0 else -1
			var js := 1 if (dir & 1) == 0 else -1
			var i0 := 0 if (dir & 2) == 0 else n - 1
			var i1 := n if (dir & 2) == 0 else -1
			var is_ := 1 if (dir & 2) == 0 else -1
			var j := j0
			while j != j1:
				var i := i0
				while i != i1:
					var k := j * n + i
					if depth[k] > 0.0:
						var a := minf(T[k - 1] if i > 0 else big, T[k + 1] if i < n - 1 else big)
						var b := minf(T[k - n] if j > 0 else big, T[k + n] if j < n - 1 else big)
						var c := minf(sqrt(9.81 * maxf(depth[k], 0.3)), 12.0)
						var f := h / c
						var t_new: float
						if absf(a - b) >= f:
							t_new = minf(a, b) + f
						else:
							t_new = (a + b + sqrt(2.0 * f * f - (a - b) * (a - b))) * 0.5
						if t_new < T[k]:
							T[k] = t_new
					i += is_
				j += js
	var img := Image.create(n, n, false, Image.FORMAT_RGBAF)
	for j in n:
		for i in n:
			var k := j * n + i
			var tl := T[k - 1 if i > 0 else k]
			var tr := T[k + 1 if i < n - 1 else k]
			var tu := T[k - n if j > 0 else k]
			var td := T[k + n if j < n - 1 else k]
			var g := Vector2((tr - tl) / (2.0 * cell.x), (td - tu) / (2.0 * cell.y))
			var d2 := Vector2.ZERO
			if g.length() > 1.0e-6 and T[k] < big * 0.5:
				d2 = -g.normalized()
			img.set_pixel(i, j, Color(minf(T[k], 4000.0), d2.x, d2.y, depth[k]))
	_wave_tex = ImageTexture.create_from_image(img)

func _probe_now() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for j in 8:
		for i in 8:
			out.append(_ground_local(-size.x * 0.5 + size.x * (i + 0.5) / 8.0, -size.y * 0.5 + size.y * (j + 0.5) / 8.0))
	return out

# ------------------------------------------------------------------ look
## set a shader parameter on the body's material and on every ring's copy of it
func _sp(name: String, value) -> void:
	if _mat:
		_mat.set_shader_parameter(name, value)
	for r in _rings:
		(r.material_override as ShaderMaterial).set_shader_parameter(name, value)

func _apply_params() -> void:
	if _mat == null:
		return
	var a := area()
	var k := int(_kind) - 1   # shader kind: 0 puddle, 1 lake, 2 ocean
	_sp("kind", k)
	_sp("wind_dir", wind.normalized() if wind.length() > 0.001 else Vector2(0.8, 0.6))
	_sp("shape_mode", 1 if (elliptical and _kind != Kind.OCEAN) else 0)
	_sp("planar_on", 0.0 if _kind == Kind.PUDDLE else 1.0)
	match _kind:
		Kind.PUDDLE:
			_sp("absorb", Vector3(2.5, 2.0, 1.7))
			_sp("scatter_col", Color(0.12, 0.13, 0.11))
			_sp("scatter_shallow", Color(0.12, 0.13, 0.11))
			_sp("shallow_tint", Color(0.9, 0.9, 0.85))
			_sp("detail_strength", 0.03)
			_sp("detail_scale", 0.6)
			_sp("edge_soft", 0.006)
			_sp("wet_dark", 0.15)
		Kind.LAKE:
			_sp("absorb", Vector3(0.55, 0.16, 0.2))
			_sp("scatter_col", Color(0.05, 0.14, 0.12))
			_sp("scatter_shallow", Color(0.2, 0.32, 0.2))
			_sp("shallow_tint", Color(0.78, 0.86, 0.7))
			_sp("detail_strength", 0.22)
			_sp("detail_scale", 0.14)
			_sp("edge_soft", 0.1)
			_sp("wet_dark", 0.0)
			_sp("lake_amp", clampf(0.02 + sqrt(a) * 0.0004, 0.02, 0.12))
		_:
			_sp("absorb", Vector3(0.5, 0.075, 0.035))
			_sp("scatter_col", Color(0.0, 0.3, 0.5))
			_sp("scatter_shallow", Color(0.08, 0.72, 0.66))
			_sp("shallow_tint", Color(0.5, 0.97, 0.9))
			_sp("detail_strength", 0.35)
			_sp("detail_scale", 0.1)
			_sp("edge_soft", 0.2)
			_sp("wet_dark", 0.0)
			_sp("tide_height", tide_height)
			_sp("tide_period", tide_period)

## take the sky colours from the scene's own sky so reflections always match it
func _sync_sky() -> void:
	for n in get_tree().get_nodes_in_group("water_sky"):
		pass
	var we := _find_world_env(get_tree().root)
	if we and we.environment and we.environment.sky:
		var sm = we.environment.sky.sky_material
		if sm is ProceduralSkyMaterial:
			_sp("sky_col", sm.sky_horizon_color)
			_sp("sky_top", sm.sky_top_color)

func _find_world_env(n: Node) -> WorldEnvironment:
	if n is WorldEnvironment:
		return n
	for c in n.get_children():
		var r := _find_world_env(c)
		if r:
			return r
	return null

func _push_geometry() -> void:
	if _mat == null:
		return
	var gt := global_transform
	_sp("inv_xform", gt.affine_inverse())
	_sp("xform_basis", gt.basis)
	_sp("dom_origin", -size * 0.5)
	_sp("dom_size", size)
	_sp("water_level", _level)
	_sp("bed_n", _bed_n)
	_sp("bed_tex", _bed_tex)
	if _wave_tex:
		_sp("wave_tex", _wave_tex)
	_last_xform = gt

# ------------------------------------------------------------------ build
func _rebuild() -> void:
	_dirty = false
	_kind = classify()
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/water/water_body.gdshader") as Shader
		_mat.set_shader_parameter("gl_compat", 1.0 if RenderingServer.get_rendering_device() == null else 0.0)
		_make_noise()
		_mat.set_shader_parameter("normal_a", _noise_a)
		_mat.set_shader_parameter("normal_b", _noise_b)
		_mat.set_shader_parameter("foam_tex", _noise_f)
	if not locked or _bed_tex == null:
		_bake_bed()
	_build_mesh()
	_apply_params()
	_setup_reflection()
	_push_geometry()
	_sync_sky()

func _clear_meshes() -> void:
	if _quad:
		_quad.queue_free()
		_quad = null
	for r in _rings:
		r.queue_free()
	_rings.clear()

func _build_mesh() -> void:
	_clear_meshes()
	if _kind == Kind.PUDDLE:
		var pm := PlaneMesh.new()
		pm.size = size
		pm.subdivide_width = 0
		pm.subdivide_depth = 0
		_quad = MeshInstance3D.new()
		_quad.mesh = pm
		_quad.material_override = _mat
		_quad.position = Vector3(0, _level - global_position.y, 0)
		_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_quad.extra_cull_margin = 2.0
		add_child(_quad)
		return
	var grid := _clip_mesh()
	for lv in RING_LEVELS:
		var lm := _mat.duplicate() as ShaderMaterial
		var mi := MeshInstance3D.new()
		mi.mesh = grid
		mi.material_override = lm
		mi.top_level = true
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.layers = 2
		add_child(mi)
		mi.global_transform = Transform3D(Basis.from_scale(Vector3(_cell(lv), 1.0, _cell(lv))), Vector3(global_position.x, _level, global_position.z))
		_rings.append(mi)
	_snap_rings()

func _cell(lv: int) -> float:
	return 0.25 * pow(2.0, lv)

static var _grid_mesh: ArrayMesh

func _clip_mesh() -> ArrayMesh:
	if _grid_mesh:
		return _grid_mesh
	var n := RING_N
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
	mesh.custom_aabb = AABB(Vector3(-n, -40, -n), Vector3(2 * n, 80, 2 * n))
	_grid_mesh = mesh
	return mesh

func _camera() -> Camera3D:
	if Engine.is_editor_hint():
		var ei = Engine.get_singleton("EditorInterface")
		if ei:
			var vp = ei.get_editor_viewport_3d(0)
			if vp:
				return vp.get_camera_3d()
		return null
	return get_viewport().get_camera_3d()

## the rings follow the camera, each snapped to its own vertex spacing so vertices never slide
func _snap_rings() -> void:
	if _rings.is_empty():
		return
	var cam := _camera()
	var cp := global_position
	if cam:
		cp = cam.global_position
	var ring_params: Array[ShaderMaterial] = []
	for lv in _rings.size():
		var mi := _rings[lv]
		var c := _cell(lv)
		var o := Vector2(floorf(cp.x / (2.0 * c)) * 2.0 * c, floorf(cp.z / (2.0 * c)) * 2.0 * c)
		mi.global_transform = Transform3D(Basis.from_scale(Vector3(c, 1.0, c)), Vector3(o.x, _level, o.y))
		var m := mi.material_override as ShaderMaterial
		if lv > 0:
			var f := _rings[lv - 1]
			var fc := _cell(lv - 1)
			var fh := fc * RING_N * 0.5 - 0.5 * fc
			m.set_shader_parameter("hole", Vector4(f.global_position.x, f.global_position.z, fh, 0.0))
		else:
			m.set_shader_parameter("hole", Vector4(0, 0, -1.0, 0))

# ------------------------------------------------------------------ planar reflection (lakes and oceans)
func _setup_reflection() -> void:
	if _refl_vp:
		_refl_vp.queue_free()
		_refl_vp = null
		_refl_cam = null
	if _kind == Kind.PUDDLE or Engine.is_editor_hint():
		return
	_refl_vp = SubViewport.new()
	_refl_vp.size = Vector2i(960, 540)
	_refl_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_refl_vp.world_3d = get_viewport().world_3d
	_refl_vp.msaa_3d = Viewport.MSAA_DISABLED
	add_child(_refl_vp)
	_refl_cam = Camera3D.new()
	_refl_cam.cull_mask = 1048575 & ~2 & ~4
	_refl_vp.add_child(_refl_cam)
	_sp("reflect_tex", _refl_vp.get_texture())

func _update_reflection(cam: Camera3D) -> void:
	if _refl_cam == null or cam == null:
		return
	var vs := Vector2i((get_viewport().get_visible_rect().size * 0.75).round())
	if vs.x > 16 and vs != _refl_vp.size:
		_refl_vp.size = vs
	var cp := cam.global_position
	var fwd := -cam.global_transform.basis.z
	_refl_cam.fov = cam.fov
	_refl_cam.near = cam.near
	_refl_cam.far = cam.far
	_refl_cam.global_position = Vector3(cp.x, 2.0 * _level - cp.y, cp.z)
	_refl_cam.look_at(_refl_cam.global_position + Vector3(fwd.x, -fwd.y, fwd.z), Vector3.UP)

# ------------------------------------------------------------------ per frame
func _process(dt: float) -> void:
	if _dirty:
		_rebuild()
	elif global_transform != _last_xform:
		_push_geometry()
		_snap_rings()
	var cam := _camera()
	if not _rings.is_empty():
		_snap_rings()
	if not Engine.is_editor_hint():
		_update_reflection(cam)
	# live updates: look for changes in the ground under the water
	if live_update and not locked:
		_probe_t += dt
		if _probe_t > 0.5:
			_probe_t = 0.0
			var now := _probe_now()
			var changed := false
			for i in now.size():
				if absf(now[i] - _probes[i]) > 0.01:
					changed = true
					break
			if changed:
				_rebuild()

# ------------------------------------------------------------------ noise
static func _make_noise() -> void:
	if _noise_a:
		return
	_noise_a = _noise_tex(7, 0.02, true)
	_noise_b = _noise_tex(8, 0.045, true)
	_noise_f = _noise_tex(9, 0.03, false)

static func _noise_tex(seed_v: int, freq: float, as_normal: bool) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.frequency = freq
	n.fractal_octaves = 4
	var size := 256
	var img := n.get_seamless_image(size, size, false, false, 0.1, true)
	img.convert(Image.FORMAT_RF)
	var out := Image.create(size, size, true, Image.FORMAT_RGBAH)
	for y in size:
		for x in size:
			if as_normal:
				var hl := img.get_pixel((x - 1 + size) % size, y).r
				var hr := img.get_pixel((x + 1) % size, y).r
				var hu := img.get_pixel(x, (y - 1 + size) % size).r
				var hd := img.get_pixel(x, (y + 1) % size).r
				var nv := Vector3((hl - hr) * 6.0, (hu - hd) * 6.0, 1.0).normalized()
				out.set_pixel(x, y, Color(nv.x * 0.5 + 0.5, nv.y * 0.5 + 0.5, nv.z * 0.5 + 0.5, 1.0))
			else:
				var v := img.get_pixel(x, y).r
				out.set_pixel(x, y, Color(v, v, v, 1.0))
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)
