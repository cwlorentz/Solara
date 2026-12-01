extends Node3D
## Water test world: a beach on an ocean, a lake, and a couple of puddles, all plain WaterBody nodes that decide
## their own look and motion from their size. WASD + mouse fly (click to capture), Shift fast, 1-6 jump to views.
## Edit a WaterBody's size in the inspector (or drag the scale gizmo) and it follows.

const HALF := 700.0
var cam: Camera3D
var _nz := FastNoiseLite.new()
var _yaw := 0.0
var _pitch := 0.0
var _views := []
var _sun: DirectionalLight3D
var _bodies := {}

func ground_height_at(p: Vector2) -> float:
	var x := p.x
	var z := p.y
	# land with a gentle roll; the beach slopes into the sea to the south (+z), reaching sea level at the shore
	var land := 1.6 + _nz.get_noise_2d(x * 0.01, z * 0.01) * 0.9
	var shore := 120.0 + _nz.get_noise_2d(x * 0.004 + 50.0, 3.0) * 40.0
	var sea := -(z - shore) * 0.06 - pow(maxf(z - shore, 0.0) / 260.0, 2.0) * 10.0
	var h := lerpf(land, sea, smoothstep(shore - 90.0, shore, z))
	h = maxf(h, -45.0)
	# the river bed
	var rc := river_carve(x, z)
	h = minf(h, rc) if rc > -1.0e8 else h
	# lake basin
	var dl := Vector2((x + 130.0) / 62.0, (z + 90.0) / 46.0).length()
	h -= 7.5 * (1.0 - smoothstep(0.0, 1.0, pow(dl, 0.8)))
	# puddle dips
	var d1 := Vector2(x - 15.0, z - 30.0).length()
	h -= 0.06 * (1.0 - smoothstep(0.3, 1.9, d1))
	var d2 := Vector2(x - 30.0, z - 10.0).length()
	h -= 0.05 * (1.0 - smoothstep(0.1, 0.8, d2))
	return h

const RIVER_PTS := [Vector3(110, 1.6, -200), Vector3(85, 1.5, -120), Vector3(100, 1.5, -75), Vector3(97, 0.3, -40), Vector3(75, 0.28, 20), Vector3(82, 0.26, 80), Vector3(95, 0.22, 112)]
const RIVER_W := 8.0

## depth of the carved river bed here (or a very low number far from the river)
func river_carve(x: float, z: float) -> float:
	var best := 1.0e9
	var lvl := 0.0
	for i in RIVER_PTS.size() - 1:
		var a: Vector3 = RIVER_PTS[i]
		var b: Vector3 = RIVER_PTS[i + 1]
		var ab := Vector2(b.x - a.x, b.z - a.z)
		var t := clampf(Vector2(x - a.x, z - a.z).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := Vector2(x - (a.x + ab.x * t), z - (a.z + ab.y * t)).length()
		if d < best:
			best = d
			lvl = lerpf(a.y, b.y, t)
	var half := RIVER_W * 0.5
	if best > half + 4.0:
		return -1.0e9
	# a smooth channel: 0.9 m below the water in the middle, rising to the bank
	return lvl - 0.9 + (0.9 + 1.6) * smoothstep(half * 0.55, half + 3.0, best)

func _ready() -> void:
	_nz.seed = 4
	_nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	add_to_group("water_ground")
	_setup_world()
	_build_terrain()
	_add_water()
	_setup_views()
	_goto(0)

func _setup_world() -> void:
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.2, 0.46, 0.85)
	sky_mat.sky_horizon_color = Color(0.7, 0.82, 0.92)
	sky_mat.ground_horizon_color = Color(0.7, 0.82, 0.92)
	sky_mat.ground_bottom_color = Color(0.35, 0.45, 0.45)
	var sky := Sky.new()
	sky.sky_material = sky_mat
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 0.55
	env.ambient_light_energy = 0.4
	env.fog_enabled = true
	env.fog_light_color = Color(0.66, 0.78, 0.9)
	env.fog_density = 0.0009
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	_sun = DirectionalLight3D.new()
	_sun.rotation_degrees = Vector3(-38, 150, 0)
	_sun.light_energy = 0.8
	_sun.light_color = Color(1.0, 0.96, 0.88)
	_sun.shadow_enabled = true
	add_child(_sun)
	cam = Camera3D.new()
	cam.far = 6000.0
	cam.fov = 70.0
	add_child(cam)

func _build_terrain() -> void:
	var step := 2.0
	var n := int(HALF * 2.0 / step)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	var hs := PackedFloat32Array()
	hs.resize((n + 1) * (n + 1))
	for j in n + 1:
		for i in n + 1:
			var x := -HALF + i * step
			var z := -HALF + j * step
			var h := ground_height_at(Vector2(x, z))
			hs[j * (n + 1) + i] = h
			verts.append(Vector3(x, h, z))
			var c := Color(0.2, 0.36, 0.1)
			if h < 1.2:
				c = c.lerp(Color(0.62, 0.55, 0.38), smoothstep(1.2, 0.6, h))
			if h < -0.2:
				c = c.lerp(Color(0.6, 0.54, 0.38), 1.0)
			if h < -6.0:
				c = c.lerp(Color(0.3, 0.38, 0.36), smoothstep(-6.0, -16.0, h))
			cols.append(c)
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
			idx.append_array([a, a + 1, a + n + 1, a + 1, a + n + 2, a + n + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 1.0
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	add_child(mi)

func _add_water() -> void:
	var ocean := WaterBody.new()
	ocean.name = "Ocean"
	ocean.position = Vector3(0, 0, 450)
	ocean.size = Vector2(1400, 800)
	ocean.elliptical = false
	ocean.wind = Vector2(0.3, -1.0)
	add_child(ocean)
	var lake := WaterBody.new()
	lake.name = "Lake"
	lake.position = Vector3(-130, -0.35, -90)
	lake.size = Vector2(124, 92)
	add_child(lake)
	var p1 := WaterBody.new()
	p1.name = "Puddle1"
	p1.position = Vector3(15, 0, 30)
	p1.size = Vector2(4, 3)
	add_child(p1)
	var p2 := WaterBody.new()
	p2.name = "Puddle2"
	p2.position = Vector3(30, 0, 10)
	p2.size = Vector2(1.8, 1.8)
	add_child(p2)
	ocean.use_colliders = false
	var river := WaterRiver.new()
	river.name = "River"
	river.curve = Curve3D.new()
	for p in RIVER_PTS:
		river.curve.add_point(p)
	river.width = RIVER_W
	river.flow_speed = 1.2
	add_child(river)
	# rocks in the current
	for r in [[Vector3(91.5, 0.0, -90.0), 0.9], [Vector3(99.0, 0.0, -58.0), 1.1], [Vector3(96.0, 0.0, -50.0), 0.7], [Vector3(101.5, 0.0, -66.0), 0.8], [Vector3(78.0, 0.0, 5.0), 0.8], [Vector3(75.0, 0.0, 12.0), 0.6], [Vector3(80.5, 0.0, 60.0), 1.0]]:
		_add_rock(r[0], r[1])
	_bodies = {"ocean": ocean, "lake": lake, "p1": p1, "p2": p2, "river": river}

func shore_z(x: float) -> float:
	return 120.0 + _nz.get_noise_2d(x * 0.004 + 50.0, 3.0) * 40.0

func _add_rock(p: Vector3, rad: float) -> void:
	var body := StaticBody3D.new()
	var y := ground_height_at(Vector2(p.x, p.z))
	body.position = Vector3(p.x, y + rad * 0.55, p.z)
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = rad
	cs.shape = sh
	body.add_child(cs)
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = rad
	sm.height = rad * 2.0
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.4, 0.38, 0.35)
	mat.roughness = 0.9
	mi.material_override = mat
	body.add_child(mi)
	add_child(body)

func _setup_views() -> void:
	var sz := shore_z(40.0)
	# [x, height above ground (or absolute y if negative), z, look-at x, look-at y, look-at z]
	_views = [
		[40.0, 3.0, sz - 8.0, 40.0, -1.0, sz + 45.0],      # on the beach, looking at the surf
		[40.0, 26.0, sz - 40.0, 40.0, 0.0, sz + 160.0],    # high over the coast
		[40.0, -9.0, sz + 260.0, 60.0, 0.0, sz + 700.0],   # out at sea (absolute y)
		[-56.0, 2.4, -90.0, -110.0, -0.5, -90.0],          # lake shore
		[15.0, 0.9, 26.0, 15.0, 0.0, 30.0],                # puddle
		[40.0, 5.0, sz - 3.0, 70.0, -1.0, sz + 30.0],      # right at the waterline
		[86.0, 7.0, -112.0, 95.0, 0.5, -60.0],             # river, from above upstream
		[95.0, 3.0, -62.0, 99.0, 0.5, -42.0],              # river around a rock
	]

func _goto(i: int) -> void:
	var v = _views[i % _views.size()]
	var y: float = -v[1] if v[1] < 0.0 else ground_height_at(Vector2(v[0], v[2])) + v[1]
	cam.global_position = Vector3(v[0], y, v[2])
	cam.look_at(Vector3(v[3], v[4], v[5]), Vector3.UP)
	_yaw = cam.rotation.y
	_pitch = cam.rotation.x

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.keycode >= KEY_1 and event.keycode <= KEY_8:
			_goto(event.keycode - KEY_1)
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * 0.0025
		_pitch = clampf(_pitch - event.relative.y * 0.0025, -1.5, 1.5)
		cam.rotation = Vector3(_pitch, _yaw, 0.0)

func _process(dt: float) -> void:
	var v := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): v.z -= 1.0
	if Input.is_key_pressed(KEY_S): v.z += 1.0
	if Input.is_key_pressed(KEY_A): v.x -= 1.0
	if Input.is_key_pressed(KEY_D): v.x += 1.0
	if Input.is_key_pressed(KEY_E): v.y += 1.0
	if Input.is_key_pressed(KEY_Q): v.y -= 1.0
	var sp := 40.0 if Input.is_key_pressed(KEY_SHIFT) else 8.0
	cam.global_position += cam.global_transform.basis * v * sp * dt
