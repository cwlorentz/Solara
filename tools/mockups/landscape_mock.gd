extends SceneTree
## Landscape concept mockups (rough, not final art): rolling terrain with gentle elevation, flowing
## channels and aqueducts, in the painterly look.
## Run: godot --path . -s tools/mockups/landscape_mock.gd -- <a|b|c> <out prefix>

var concept := "a"
const X0 := -130.0
const X1 := 110.0
const Z0 := -90.0
const Z1 := 90.0
const N := 241
var channels := []     # {pts: [Vector2], w: float, depth: float}
var aq_level := 0.0

func smooth(a: float, b: float, x: float) -> float:
	var t: float = clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func gauss(x: float, z: float, cx: float, cz: float, amp: float, sig: float) -> float:
	return amp * exp(-((x - cx) * (x - cx) + (z - cz) * (z - cz)) / (2.0 * sig * sig))

func ridge_noise(x: float, z: float) -> float:
	return 0.9 * sin(x * 0.07 + 1.3) * cos(z * 0.06) + 0.5 * sin(x * 0.15 + z * 0.11)

func base_h(x: float, z: float) -> float:
	var h := 0.0
	match concept:
		"a":
			# gentle slope with broad terraces stepping toward the sea
			var b: float = clampf((72.0 - x) * 0.115, -2.0, 30.0)
			var t: float = b / 3.2
			var fl: float = floorf(t)
			h = (fl + smooth(0.62, 1.0, t - fl)) * 3.2
			h += gauss(x, z, -100.0, 40.0, 7.0, 30.0) + ridge_noise(x, z) * 0.5
		"b":
			var b2: float = clampf((72.0 - x) * 0.06, -2.0, 24.0)
			h = b2 + gauss(x, z, -88.0, -28.0, 19.0, 26.0) + gauss(x, z, -22.0, 30.0, 16.0, 21.0)
			h += gauss(x, z, -110.0, 55.0, 12.0, 24.0) + ridge_noise(x, z)
		"c":
			# a broad plateau that eases down to the sea, hills behind it
			var plateau: float = 9.0 * (1.0 - smooth(5.0, 62.0, x))
			var back: float = smooth(-70.0, -118.0, x) * 22.0
			h = plateau + back + 0.6 * ridge_noise(x, z)
			h = lerpf(h, -1.5, smooth(70.0, 84.0, x))
	return h

func carve(x: float, z: float) -> float:
	var c := 0.0
	for ch in channels:
		var pts: Array = ch.pts
		var dmin := 1e9
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var ab := b - a
			var t: float = clampf((Vector2(x, z) - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			dmin = minf(dmin, (Vector2(x, z) - (a + ab * t)).length())
		var w: float = ch.w
		c = maxf(c, ch.depth * (1.0 - smooth(w * 0.5, w * 0.5 + 3.0, dmin)))
	return c

func height(x: float, z: float) -> float:
	var h := base_h(x, z) - carve(x, z)
	# fade the map edges down to the surrounding meadow so there is no visible border
	var e: float = maxf(smooth(Z1 - 30.0, Z1, absf(z)), smooth(X0 + 30.0, X0, x))
	return lerpf(h, -0.8, e)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	concept = args[0]
	var out: String = args[1]
	_setup_channels()
	_world()
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	cam.fov = 60.0
	cam.far = 3000.0
	await process_frame
	var views: Array = _views()
	var i := 0
	for v in views:
		cam.global_position = v[0]
		cam.look_at(v[1], Vector3.UP)
		for f in 8:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s_%d.png" % [out, i])
		i += 1
	quit()

func _views() -> Array:
	match concept:
		"a":
			return [[Vector3(95, 46, 70), Vector3(-55, 6, -5)], [Vector3(70, 14, 55), Vector3(-30, 6, -10)], [Vector3(-10, 190, 1), Vector3(-10, 0, 0)]]
		"b":
			return [[Vector3(105, 50, 75), Vector3(-45, 8, 0)], [Vector3(-20, 20, -30), Vector3(-58, 12, 2)], [Vector3(-10, 190, 1), Vector3(-10, 0, 0)]]
		_:
			return [[Vector3(110, 50, 70), Vector3(-25, 6, 0)], [Vector3(30, 14, 50), Vector3(-30, 9, 0)], [Vector3(-10, 190, 1), Vector3(-10, 0, 0)]]

func _setup_channels() -> void:
	match concept:
		"a":
			channels = [{"pts": _line([Vector2(-105, -10), Vector2(-70, -6), Vector2(-40, 6), Vector2(-5, 8), Vector2(30, -2), Vector2(66, 4), Vector2(86, 6)]), "w": 4.0, "depth": 1.2},
				{"pts": _line([Vector2(-60, 40), Vector2(-35, 30), Vector2(-20, 18), Vector2(-12, 8)]), "w": 2.4, "depth": 1.0}]
		"b":
			channels = [{"pts": _line([Vector2(-84, -22), Vector2(-62, -2), Vector2(-48, 8), Vector2(-30, 6), Vector2(0, 0), Vector2(40, -6), Vector2(70, 2), Vector2(90, 4)]), "w": 4.5, "depth": 1.4}]
			aq_level = 17.0
		_:
			channels = [{"pts": _line([Vector2(-60, 0), Vector2(-10, 0), Vector2(20, 0), Vector2(46, 0), Vector2(76, 0)]), "w": 4.0, "depth": 1.1},
				{"pts": _line([Vector2(-40, -24), Vector2(-10, -24), Vector2(20, -24), Vector2(52, -24), Vector2(76, -24)]), "w": 3.0, "depth": 1.0},
				{"pts": _line([Vector2(-40, 24), Vector2(-10, 24), Vector2(20, 24), Vector2(52, 24), Vector2(76, 24)]), "w": 3.0, "depth": 1.0},
				{"pts": _line([Vector2(-10, -24), Vector2(-10, 0), Vector2(-10, 24)]), "w": 3.0, "depth": 1.0},
				{"pts": _line([Vector2(20, -24), Vector2(20, 0), Vector2(20, 24)]), "w": 3.0, "depth": 1.0}]
			aq_level = 19.0

func _line(p: Array) -> Array:
	# densify a polyline with a smooth curve (Catmull-Rom)
	var out := []
	for i in range(p.size() - 1):
		var p0: Vector2 = p[maxi(i - 1, 0)]
		var p1: Vector2 = p[i]
		var p2: Vector2 = p[i + 1]
		var p3: Vector2 = p[mini(i + 2, p.size() - 1)]
		for s in 8:
			var t := s / 8.0
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	out.append(p[p.size() - 1])
	return out

func _world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.22, 0.55, 0.98)
	sm.sky_horizon_color = Color(0.82, 0.93, 1.0)
	sm.ground_horizon_color = Color(0.82, 0.93, 1.0)
	sm.ground_bottom_color = Color(0.5, 0.65, 0.5)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.95, 0.86)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.88, 1.0)
	env.fog_density = 0.0004
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -60, 0)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400.0
	root.add_child(sun)
	root.add_child(PaintedSky.new())
	root.add_child(PainterlyPost.new())
	_terrain()
	_sea()
	_water_channels()
	_aqueduct()
	_village()
	_trees()

func _terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dx := (X1 - X0) / (N - 1)
	var dz := (Z1 - Z0) / (N - 1)
	var hs := PackedFloat32Array()
	hs.resize(N * N)
	for j in N:
		for i in N:
			hs[j * N + i] = height(X0 + i * dx, Z0 + j * dz)
	var cols := PackedColorArray()
	cols.resize(N * N)
	for j in N:
		for i in N:
			var x := X0 + i * dx
			var z := Z0 + j * dz
			var h := hs[j * N + i]
			var hx := hs[j * N + mini(i + 1, N - 1)] - hs[j * N + maxi(i - 1, 0)]
			var hz := hs[mini(j + 1, N - 1) * N + i] - hs[maxi(j - 1, 0) * N + i]
			var slope := Vector2(hx, hz).length() / (2.0 * dx)
			var n := 0.5 + 0.5 * sin(x * 0.11 + sin(z * 0.07) * 2.0) * cos(z * 0.09 + 1.0)
			var c := Color(0.13, 0.32, 0.06).lerp(Color(0.26, 0.42, 0.08), n)
			if h < 1.4 and x > 35.0:
				c = c.lerp(Color(0.5, 0.45, 0.3), smooth(1.4, -0.2, h))
			c = c.lerp(Color(0.34, 0.29, 0.22), smooth(0.45, 0.8, slope))
			cols[j * N + i] = c
	for j in N - 1:
		for i in N - 1:
			for tri in [[0, 0, 1, 0, 0, 1], [1, 0, 1, 1, 0, 1]]:
				for k in 3:
					var ii: int = i + tri[k * 2]
					var jj: int = j + tri[k * 2 + 1]
					st.set_color(cols[jj * N + ii])
					st.add_vertex(Vector3(X0 + ii * dx, hs[jj * N + ii], Z0 + jj * dz))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	mi.material_override = m
	root.add_child(mi)

func _sea() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400, 2400)
	mi.mesh = pm
	mi.material_override = _water_mat()
	mi.position = Vector3(1200.0 + 66.0, -0.5, 0)
	root.add_child(mi)
	# far meadow behind
	var far := MeshInstance3D.new()
	var pf := PlaneMesh.new()
	pf.size = Vector2(3000, 3000)
	far.mesh = pf
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.14, 0.3, 0.07)
	far.material_override = fm
	far.position = Vector3(-1600, -1.0, 0)
	root.add_child(far)

func _water_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.06, 0.38, 0.5, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.12
	m.emission_enabled = true
	m.emission = Color(0.02, 0.14, 0.18)
	return m

func _water_channels() -> void:
	for ch in channels:
		var pts: Array = ch.pts
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		for i in pts.size():
			var p: Vector2 = pts[i]
			var dir: Vector2 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var nrm := Vector2(-dir.y, dir.x)
			var wl: float = ch.w * 0.5
			var y: float = height(p.x, p.y) + 0.45
			var l := Vector3(p.x + nrm.x * wl, y, p.y + nrm.y * wl)
			var r := Vector3(p.x - nrm.x * wl, y, p.y - nrm.y * wl)
			if i > 0:
				st.add_vertex(prev_l); st.add_vertex(prev_r); st.add_vertex(l)
				st.add_vertex(l); st.add_vertex(prev_r); st.add_vertex(r)
			prev_l = l
			prev_r = r
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _water_mat()
		root.add_child(mi)
	if concept == "b":
		# reservoir pond on the western hilltop that feeds the aqueduct
		_pond(Vector3(-84.0, base_h(-84.0, -22.0) - 0.9, -22.0), 7.0)
	if concept == "a":
		_pond(Vector3(-100.0, height(-100.0, 5.0) + 0.1, 5.0), 9.0)
	if concept == "c":
		_pond(Vector3(-82.0, base_h(-82.0, 0.0) - 0.6, 0.0), 11.0)

func _pond(pos: Vector3, r: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 0.15
	mi.mesh = cm
	mi.material_override = _water_mat()
	mi.position = pos + Vector3(0, 0.1, 0)
	root.add_child(mi)

func _aqueduct() -> void:
	if concept == "a":
		return
	var a: Vector3
	var b: Vector3
	if concept == "b":
		a = Vector3(-84.0, aq_level, -18.0)
		b = Vector3(-30.0, aq_level, 22.0)
	else:
		a = Vector3(-110.0, aq_level, 0.0)
		b = Vector3(-60.0, aq_level, 0.0)
	var len := (b - a).length()
	var dirv := (b - a).normalized()
	var bay := 7.0
	var count := int(len / bay)
	var yaw := atan2(dirv.x, dirv.z)
	var cream := StandardMaterial3D.new()
	cream.albedo_color = Color(0.6, 0.54, 0.42)
	cream.roughness = 1.0
	for k in count:
		var c := a + dirv * (bay * (k + 0.5))
		var g := height(c.x, c.z)
		var wall_h := aq_level - g
		if wall_h < 1.0:
			continue
		var cs := CSGCombiner3D.new()
		cs.use_collision = false
		var wall := CSGBox3D.new()
		wall.size = Vector3(1.8, wall_h, bay)
		wall.position = Vector3(0, g + wall_h * 0.5 - c.y, 0)
		wall.material = cream
		cs.add_child(wall)
		var rad := minf(bay * 0.36, wall_h * 0.45)
		var hole := CSGCylinder3D.new()
		hole.radius = rad
		hole.height = 3.0
		hole.sides = 24
		hole.operation = CSGShape3D.OPERATION_SUBTRACTION
		hole.rotation = Vector3(0, 0, PI / 2)
		hole.position = Vector3(0, g + rad + 0.2 - c.y + 0.0, 0)
		cs.add_child(hole)
		var below := CSGBox3D.new()
		below.size = Vector3(3.0, rad + 0.2, rad * 2)
		below.operation = CSGShape3D.OPERATION_SUBTRACTION
		below.position = Vector3(0, g + (rad + 0.2) * 0.5 - c.y - 0.0, 0)
		cs.add_child(below)
		cs.position = c
		cs.rotation.y = yaw
		root.add_child(cs)
	# canal trough on top, with water
	var trough := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.0, 0.7, len)
	trough.mesh = bm
	trough.material_override = cream
	trough.position = (a + b) * 0.5 + Vector3(0, 0.0, 0)
	trough.rotation.y = yaw
	root.add_child(trough)
	var wat := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(2.1, 0.2, len)
	wat.mesh = wm
	wat.material_override = _water_mat()
	wat.position = (a + b) * 0.5 + Vector3(0, 0.4, 0)
	wat.rotation.y = yaw
	root.add_child(wat)

func _house(pos: Vector3, yaw: float, s: float) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = [Color(0.62, 0.57, 0.46), Color(0.6, 0.5, 0.4), Color(0.55, 0.58, 0.53)][randi() % 3]
	m.roughness = 1.0
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	var bx := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(5, 3.4, 5) * s
	bx.mesh = bm
	bx.material_override = m
	bx.position.y = 1.7 * s
	n.add_child(bx)
	var dm := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 2.5 * s
	sp.height = 2.6 * s
	dm.mesh = sp
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.55, 0.36, 0.1)
	dm.material_override = gold
	dm.position.y = 3.4 * s
	n.add_child(dm)
	root.add_child(n)

func _village() -> void:
	seed(7)
	var spots: Array = []
	match concept:
		"a":
			for r in 5:
				for c in 3:
					spots.append(Vector2(-60 + r * 18, -26 + c * 22 + (r % 2) * 6))
		"b":
			for r in 4:
				for c in 3:
					spots.append(Vector2(-18 + r * 12 + c * 3, 26 + c * 13 - r * 4))
		_:
			for r in 5:
				for c in 2:
					spots.append(Vector2(-6 + r * 16, -12 + c * 24))
	for p in spots:
		if carve(p.x, p.y) > 0.1:
			continue
		var h := height(p.x, p.y)
		if h < 0.8:
			continue
		_house(Vector3(p.x, h, p.y), randf() * 0.4, 0.9 + randf() * 0.4)

func _trees() -> void:
	seed(11)
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.1, 0.27, 0.05)
	leaf.roughness = 1.0
	var trunk := StandardMaterial3D.new()
	trunk.albedo_color = Color(0.22, 0.14, 0.08)
	var placed := 0
	var tries := 0
	while placed < 160 and tries < 4000:
		tries += 1
		var x := randf_range(X0 + 5, 66)
		var z := randf_range(Z0 + 5, Z1 - 5)
		if carve(x, z) > 0.05 or height(x, z) < 1.5:
			continue
		var skip := false
		for ch in channels:
			for q in ch.pts:
				if Vector2(x, z).distance_to(q) < 5.0:
					skip = true
					break
			if skip:
				break
		if skip:
			continue
		var s := randf_range(0.8, 1.5)
		var h := height(x, z)
		var t := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.2 * s
		cm.bottom_radius = 0.3 * s
		cm.height = 2.2 * s
		t.mesh = cm
		t.material_override = trunk
		t.position = Vector3(x, h + 1.1 * s, z)
		root.add_child(t)
		var l := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.8 * s
		sm.height = 3.2 * s
		l.mesh = sm
		l.material_override = leaf
		l.position = Vector3(x, h + 3.3 * s, z)
		root.add_child(l)
		placed += 1
