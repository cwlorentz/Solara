@tool
class_name WaterRiver
extends Path3D
## A river. Draw its course with the Path3D curve (the curve's height is the water surface, and it flows from the
## first point to the last). It builds its own banks-to-banks water surface, measures the ground under it, and bakes
## a flow field: a potential-flow solution over the channel, with every rock, bank, island and bit of debris that
## pokes above the water as a solid the water has to go around (it speeds up beside them and slows in their lee,
## with white water where it is fast). The ripples then stream along that flow.
## Edit the curve, move a rock or change the terrain and it re-bakes (a second or two). `locked` freezes the result.

## Width of the water across the channel, in metres.
@export var width := 6.0:
	set(v):
		width = maxf(v, 0.5)
		_dirty = true
## Typical speed of the current, in metres per second.
@export var flow_speed := 1.0:
	set(v):
		flow_speed = maxf(v, 0.0)
		_dirty = true
## Keep in step with the world: re-measures the ground and rocks when they change.
@export var live_update := true
## Freeze the baked flow (no more re-measuring) once the world is finished.
@export var locked := false

var _mat: ShaderMaterial
var _mi: MeshInstance3D
var _dirty := true
var _pts := PackedVector3Array()      # world-space samples along the course, 1 m apart
var _bed_tex: ImageTexture
var _flow_tex: ImageTexture
var _origin := Vector2.ZERO
var _size := Vector2.ONE
var _probe := PackedFloat32Array()
var _probe_t := 0.0
var _rebake_at := -1.0
var _curve_sig := ""

const CELL_MIN := 0.5
const GRID_MAX := 360

func _ready() -> void:
	if curve == null or curve.point_count < 2:
		curve = Curve3D.new()
		curve.add_point(Vector3(-15, 0, 0))
		curve.add_point(Vector3(15, 0, 0))
	if not Engine.is_editor_hint() and is_inside_tree():
		await get_tree().physics_frame
		await get_tree().physics_frame
	_rebuild()

func _curve_signature() -> String:
	if curve == null:
		return ""
	return str(curve.get_baked_length()) + str(global_transform) + str(curve.point_count) + str(width) + str(flow_speed)

func _ground(x: float, z: float, level: float) -> float:
	return WaterGround.height(self, x, z, level, true)

# ------------------------------------------------------------------ build
func _sample_course() -> void:
	_pts = PackedVector3Array()
	var length := curve.get_baked_length()
	var n := maxi(int(length), 2)
	for i in n + 1:
		_pts.append(global_transform * curve.sample_baked(length * float(i) / float(n)))

func _rebuild() -> void:
	_dirty = false
	_rebake_at = -1.0
	if curve == null or curve.point_count < 2:
		return
	_curve_sig = _curve_signature()
	_sample_course()
	if _mat == null:
		_mat = ShaderMaterial.new()
		_mat.shader = load("res://shaders/water/water_body.gdshader") as Shader
		_mat.set_shader_parameter("gl_compat", 1.0 if RenderingServer.get_rendering_device() == null else 0.0)
		WaterBody._make_noise()
		_mat.set_shader_parameter("normal_a", WaterBody._noise_a)
		_mat.set_shader_parameter("normal_b", WaterBody._noise_b)
		_mat.set_shader_parameter("foam_tex", WaterBody._noise_f)
	if not locked or _flow_tex == null:
		_bake()
	_apply_look()
	_build_mesh()

func _apply_look() -> void:
	_mat.set_shader_parameter("kind", 3)
	_mat.set_shader_parameter("shape_mode", 2)
	_mat.set_shader_parameter("planar_on", 0.0)
	_mat.set_shader_parameter("absorb", Vector3(0.6, 0.2, 0.22))
	_mat.set_shader_parameter("scatter_col", Color(0.04, 0.12, 0.1))
	_mat.set_shader_parameter("scatter_shallow", Color(0.16, 0.26, 0.17))
	_mat.set_shader_parameter("shallow_tint", Color(0.78, 0.84, 0.68))
	_mat.set_shader_parameter("detail_strength", 0.3)
	_mat.set_shader_parameter("detail_scale", 0.35)
	_mat.set_shader_parameter("edge_soft", 0.08)
	_mat.set_shader_parameter("wet_dark", 0.0)
	_mat.set_shader_parameter("inv_xform", Transform3D())
	_mat.set_shader_parameter("xform_basis", Basis())
	_mat.set_shader_parameter("dom_origin", _origin)
	_mat.set_shader_parameter("dom_size", _size)
	_mat.set_shader_parameter("flow_tex", _flow_tex)
	_mat.set_shader_parameter("bed_tex", _bed_tex)
	_mat.set_shader_parameter("bed_n", Vector2i(_bed_w, _bed_h))
	_sync_sky()

var _bed_w := 2
var _bed_h := 2

func _sync_sky() -> void:
	var we := _find_env(get_tree().root)
	if we and we.environment and we.environment.sky and we.environment.sky.sky_material is ProceduralSkyMaterial:
		var sm: ProceduralSkyMaterial = we.environment.sky.sky_material
		_mat.set_shader_parameter("sky_col", sm.sky_horizon_color)
		_mat.set_shader_parameter("sky_top", sm.sky_top_color)

func _find_env(n: Node) -> WorldEnvironment:
	if n is WorldEnvironment:
		return n
	for c in n.get_children():
		var r := _find_env(c)
		if r:
			return r
	return null

func _build_mesh() -> void:
	if _mi:
		_mi.queue_free()
	var m := maxi(int(width / 0.4), 14)
	var fine := _fine_pts()
	var rows := fine.size()
	var half := width * 0.5 + 0.6   # a little wider than the water: the ground decides where it really ends
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	for i in rows:
		var a := fine[maxi(i - 1, 0)]
		var b := fine[mini(i + 1, rows - 1)]
		var tan := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var right := Vector3(-tan.z, 0.0, tan.x)
		for j in m + 1:
			var f := float(j) / float(m) * 2.0 - 1.0
			verts.append(fine[i] + right * f * half)
			norms.append(Vector3.UP)
	for i in rows - 1:
		for j in m:
			var a := i * (m + 1) + j
			idx.append_array([a, a + m + 1, a + 1, a + 1, a + m + 1, a + m + 2])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	_mi = MeshInstance3D.new()
	_mi.mesh = mesh
	_mi.material_override = _mat
	_mi.top_level = true
	_mi.global_transform = Transform3D()
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mi)

func _fine_pts() -> PackedVector3Array:
	var out := PackedVector3Array()
	var last := _pts.size() - 1
	for i in last * 2 + 1:
		var f := float(i) * 0.5
		var i0 := int(floor(f))
		var i1 := mini(i0 + 1, last)
		out.append(_pts[i0].lerp(_pts[i1], f - float(i0)))
	return out

# ------------------------------------------------------------------ the bake
func _bake() -> void:
	var t0 := Time.get_ticks_msec()
	var lo := Vector2(1e9, 1e9)
	var hi := Vector2(-1e9, -1e9)
	for p in _pts:
		lo = Vector2(minf(lo.x, p.x), minf(lo.y, p.z))
		hi = Vector2(maxf(hi.x, p.x), maxf(hi.y, p.z))
	var pad := width * 0.5 + 3.0
	lo -= Vector2(pad, pad)
	hi += Vector2(pad, pad)
	var span := hi - lo
	var cell := maxf(CELL_MIN, maxf(span.x, span.y) / float(GRID_MAX))
	var nx := int(ceil(span.x / cell)) + 1
	var nz := int(ceil(span.y / cell)) + 1
	_origin = lo
	_size = Vector2(float(nx - 1) * cell, float(nz - 1) * cell)
	_bed_w = nx
	_bed_h = nz
	var n := nx * nz
	# which cells are channel (and how far along it), and the water level there
	var level := PackedFloat32Array()
	level.resize(n)
	var along := PackedFloat32Array()
	along.resize(n)
	var chan := PackedByteArray()
	chan.resize(n)
	var rows := _pts.size()
	var half := width * 0.5
	for i in rows:
		var a := _pts[maxi(i - 1, 0)]
		var b := _pts[mini(i + 1, rows - 1)]
		var tan := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var right := Vector3(-tan.z, 0.0, tan.x)
		var steps := int(ceil(half / (cell * 0.5)))
		for k in range(-steps, steps + 1):
			var off := float(k) / float(steps) * half
			var wx := _pts[i].x + right.x * off
			var wz := _pts[i].z + right.z * off
			var ci := int(round((wx - lo.x) / cell))
			var cj := int(round((wz - lo.y) / cell))
			if ci < 0 or cj < 0 or ci >= nx or cj >= nz:
				continue
			var idx := cj * nx + ci
			chan[idx] = 1
			level[idx] = _pts[i].y
			along[idx] = float(i)
	# ground heights (terrain plus any rock or debris with a collider)
	var bed := PackedFloat32Array()
	bed.resize(n)
	for j in nz:
		for i in nx:
			var idx := j * nx + i
			var lv := level[idx]
			if chan[idx] == 0:
				lv = _pts[0].y
			bed[idx] = _ground(lo.x + i * cell, lo.y + j * cell, lv + 0.0)
	_bed_tex = ImageTexture.create_from_image(Image.create_from_data(nx, nz, false, Image.FORMAT_RF, bed.to_byte_array()))
	# solids: bank or anything that stands above the water
	var fluid := PackedByteArray()
	fluid.resize(n)
	for k in n:
		fluid[k] = 1 if (chan[k] == 1 and bed[k] < level[k] - 0.03) else 0
	# potential flow: laplace(phi) = 0, no flow through solids, phi falling steadily along the river
	var phi := PackedFloat32Array()
	phi.resize(n)
	var total := float(rows - 1)
	for k in n:
		phi[k] = -along[k] * flow_speed
	var open_cell := PackedByteArray()
	open_cell.resize(n)
	for k in n:
		if fluid[k] == 1 and (along[k] < 2.0 or along[k] > total - 2.0):
			open_cell[k] = 1
	var omega := 1.8
	for sweep in 90:
		for color in 2:
			for j in range(1, nz - 1):
				for i in range(1 + ((j + color) & 1), nx - 1, 2):
					var k := j * nx + i
					if fluid[k] == 0 or open_cell[k] == 1:
						continue
					var sum := 0.0
					var cnt := 0
					if fluid[k - 1] == 1:
						sum += phi[k - 1]
						cnt += 1
					if fluid[k + 1] == 1:
						sum += phi[k + 1]
						cnt += 1
					if fluid[k - nx] == 1:
						sum += phi[k - nx]
						cnt += 1
					if fluid[k + nx] == 1:
						sum += phi[k + nx]
						cnt += 1
					if cnt > 0:
						phi[k] += omega * (sum / float(cnt) - phi[k])
	# slope of the river along its course: steeper stretches run faster and break into rapids
	var slope_row := PackedFloat32Array()
	slope_row.resize(rows)
	for i in rows:
		var a0 := _pts[maxi(i - 3, 0)]
		var b0 := _pts[mini(i + 3, rows - 1)]
		var dd := Vector2(a0.x - b0.x, a0.z - b0.z).length()
		slope_row[i] = maxf((a0.y - b0.y) / maxf(dd, 0.1), 0.0)
	# velocity = -grad(phi); turbulence where the water is much faster or slower than the river's normal pace
	var ux := PackedFloat32Array()
	var uz := PackedFloat32Array()
	var tb := PackedFloat32Array()
	ux.resize(n)
	uz.resize(n)
	tb.resize(n)
	var ref := maxf(flow_speed, 0.05)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			if fluid[k] == 0:
				continue
			var pl := phi[k - 1] if (i > 0 and fluid[k - 1] == 1) else phi[k]
			var pr := phi[k + 1] if (i < nx - 1 and fluid[k + 1] == 1) else phi[k]
			var pu := phi[k - nx] if (j > 0 and fluid[k - nx] == 1) else phi[k]
			var pd := phi[k + nx] if (j < nz - 1 and fluid[k + nx] == 1) else phi[k]
			var u := Vector2(-(pr - pl), -(pd - pu)) / (2.0 * cell)
			var depth := level[k] - bed[k]
			u *= smoothstep(0.03, 0.4, depth)
			var sl := slope_row[clampi(int(along[k]), 0, rows - 1)]
			u *= clampf(1.0 + 22.0 * sl, 1.0, 2.6)
			ux[k] = u.x
			uz[k] = u.y
			var sp := u.length()
			var turb := clampf((sp / ref - 1.6) * 1.0, 0.0, 1.0)
			var near_solid := 0.0
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var ni: int = i + d.x
				var nj: int = j + d.y
				if ni >= 0 and nj >= 0 and ni < nx and nj < nz and fluid[nj * nx + ni] == 0 and chan[nj * nx + ni] == 1:
					near_solid = 1.0
			turb = maxf(turb, near_solid * smoothstep(0.7, 1.3, sp / ref) * 0.9)
			var rapid := smoothstep(0.01, 0.04, sl)
			tb[k] = maxf(turb, rapid * 0.55)
	# smooth the flow so the ripples don't kink from cell to cell
	for pass_i in 2:
		var bx := ux.duplicate()
		var bz := uz.duplicate()
		for j in range(1, nz - 1):
			for i in range(1, nx - 1):
				var k := j * nx + i
				if fluid[k] == 0:
					continue
				var sx := 0.0
				var sz := 0.0
				var w := 0.0
				for dj in range(-1, 2):
					for di in range(-1, 2):
						var k2 := k + dj * nx + di
						if fluid[k2] == 1:
							var wt := 2.0 if (di == 0 and dj == 0) else 1.0
							sx += ux[k2] * wt
							sz += uz[k2] * wt
							w += wt
				bx[k] = sx / w
				bz[k] = sz / w
		ux = bx
		uz = bz
	# distance (m) to the nearest rock or island standing in the water
	var dist := PackedFloat32Array()
	dist.resize(n)
	for k in n:
		dist[k] = 0.0 if (chan[k] == 1 and fluid[k] == 0) else 8.0
	for j in range(1, nz):
		for i in range(1, nx - 1):
			var k := j * nx + i
			dist[k] = minf(dist[k], minf(dist[k - 1] + cell, minf(dist[k - nx] + cell, minf(dist[k - nx - 1], dist[k - nx + 1]) + cell * 1.414)))
	for j in range(nz - 2, -1, -1):
		for i in range(nx - 2, 0, -1):
			var k := j * nx + i
			dist[k] = minf(dist[k], minf(dist[k + 1] + cell, minf(dist[k + nx] + cell, minf(dist[k + nx - 1], dist[k + nx + 1]) + cell * 1.414)))
	var img := Image.create(nx, nz, false, Image.FORMAT_RGBAF)
	for j in nz:
		for i in nx:
			var k := j * nx + i
			if fluid[k] == 0:
				img.set_pixel(i, j, Color(0, 0, minf(dist[k], 8.0), 0))
			else:
				img.set_pixel(i, j, Color(ux[k], uz[k], minf(dist[k], 8.0), tb[k]))
	_flow_tex = ImageTexture.create_from_image(img)
	_probe = _probe_now()
	print("WaterRiver '", name, "' baked ", nx, "x", nz, " cells in ", Time.get_ticks_msec() - t0, " ms")

func _probe_now() -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var rows := _pts.size()
	var half := width * 0.5
	for i in range(0, rows, 2):
		var a := _pts[maxi(i - 1, 0)]
		var b := _pts[mini(i + 1, rows - 1)]
		var tan := Vector3(b.x - a.x, 0.0, b.z - a.z).normalized()
		var right := Vector3(-tan.z, 0.0, tan.x)
		for f in [-0.8, -0.4, 0.0, 0.4, 0.8]:
			out.append(_ground(_pts[i].x + right.x * half * f, _pts[i].z + right.z * half * f, _pts[i].y))
	return out

func _process(dt: float) -> void:
	if curve == null:
		return
	if _dirty or _curve_signature() != _curve_sig:
		_rebuild()
		return
	if live_update and not locked:
		_probe_t += dt
		if _probe_t > 0.5:
			_probe_t = 0.0
			var now := _probe_now()
			var changed := now.size() != _probe.size()
			if not changed:
				for i in now.size():
					if absf(now[i] - _probe[i]) > 0.02:
						changed = true
						break
			if changed:
				if _rebake_at < 0.0:
					_rebake_at = Time.get_ticks_msec() * 0.001 + 0.6   # wait for the edit to settle
		if _rebake_at > 0.0 and Time.get_ticks_msec() * 0.001 >= _rebake_at:
			_rebuild()
