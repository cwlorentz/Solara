extends "res://scripts/look_dev.gd"
## Style test: an ANCIENT stone gatehouse/castle quarter blended with smooth concrete DOME
## buildings and rooftop gardens, in the same painted look as look_dev.
## Keys 1..4 jump between views, WASD + mouse to fly, P = painterly filter on/off.

const PLAT := Vector2(-60.0, 20.0)
const PLAT_Y := 4.0

var _stone: ShaderMaterial
var _sand: ShaderMaterial
var _concrete: ShaderMaterial
var _glass: StandardMaterial3D
var _patina: ShaderMaterial
var _paving: ShaderMaterial
var _terrace_mat: ShaderMaterial

func _ready() -> void:
	_nz.seed = 5
	_nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_nz.frequency = 1.0
	_nz3.seed = 9
	_nz3.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_nz3.frequency = 1.0
	_setup_world()
	_build_vista()
	_build_district()
	_setup_district_views()
	_goto("district_a")

# flatten a plateau for the quarter
func _hfn(x: float, z: float) -> float:
	var h := super._hfn(x, z)
	var d := Vector2(x - PLAT.x, z - PLAT.y).length()
	return lerpf(h, PLAT_Y, smoothstep(78.0, 52.0, d))

func _pine(pos: Vector3, h: float, rng: RandomNumberGenerator) -> void:
	if Vector2(pos.x - PLAT.x, pos.z - PLAT.y).length() < 58.0:
		return
	super._pine(pos, h, rng)

# ------------------------------------------------------------------ materials
func _init_mats() -> void:
	_stone = _rock_mat(Color(0.8, 0.66, 0.46), Color(0.68, 0.54, 0.36), Color(0.88, 0.76, 0.56), 0.35, 1.0, 0.4)
	_sand = _rock_mat(Color(0.78, 0.64, 0.44), Color(0.66, 0.52, 0.36), Color(0.86, 0.74, 0.54), 0.5, 0.0, 0.35)
	_concrete = _rock_mat(Color(0.9, 0.86, 0.78), Color(0.8, 0.76, 0.68), Color(0.96, 0.93, 0.86), 0.45, 0.0, 0.55)
	_patina = _rock_mat(Color(0.5, 0.68, 0.52), Color(0.4, 0.58, 0.44), Color(0.64, 0.8, 0.62), 0.0, 0.0, 0.7)
	_paving = _rock_mat(Color(0.74, 0.66, 0.54), Color(0.62, 0.55, 0.45), Color(0.82, 0.76, 0.64), 0.15, 1.0, 1.0)
	_terrace_mat = _rock_mat(Color(0.84, 0.74, 0.56), Color(0.72, 0.62, 0.46), Color(0.92, 0.84, 0.66), 0.7, 1.0, 0.5)
	_glass = StandardMaterial3D.new()
	_glass.albedo_color = Color(0.16, 0.36, 0.45)
	_glass.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
	_glass.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	_glass.rim_enabled = true
	_glass.rim = 0.25
	_glass.rim_tint = 0.5
	_glass.emission_enabled = true
	_glass.emission = Color(0.2, 0.45, 0.55)
	_glass.emission_energy_multiplier = 0.05
	_glass.next_pass = Toon.outline(0.03, 2)

func _p(x: float, z: float, up: float = 0.0) -> Vector3:
	return Vector3(PLAT.x + x, PLAT_Y + up, PLAT.y + z)

# ------------------------------------------------------------------ ancient pieces
func _box(size: Vector3, pos: Vector3, mat: Material, seed_v: float, amp: float = 0.05, rot_y: float = 0.0) -> MeshInstance3D:
	return _rock(size, pos, mat, seed_v, amp, rot_y)

func _arch(pos: Vector3, width: float, height: float, depth: float, seed_v: float, yaw: float = 0.0) -> void:
	# two piers, a ring of wedge stones, wall and battlements above
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	add_child(root)
	var pier_w := 2.2
	var r := width * 0.5
	var spring := height - r
	for sgn in [-1.0, 1.0]:
		_box(Vector3(pier_w, spring + 1.0, depth), Vector3(sgn * (r + pier_w * 0.5), (spring + 1.0) * 0.5 - 0.5, 0), _stone, seed_v + sgn, 0.04, 0.0).reparent(root, false)
	var n := 11
	for k in n:
		var a := PI * (float(k) + 0.5) / n
		var c := Vector3(-cos(a) * (r + 0.6), spring + sin(a) * (r + 0.6), 0)
		var st := _box(Vector3(1.5, 1.8, depth * 0.96), c, _stone, seed_v + k * 1.3, 0.05, 0.0)
		st.reparent(root, false)
		st.rotation.z = PI * 0.5 - a
	# wall over the arch with battlements
	var top := height + 2.2
	_box(Vector3(width + pier_w * 2.0 + 1.0, 3.2, depth), Vector3(0, top - 0.4, 0), _stone, seed_v + 40.0, 0.03).reparent(root, false)
	for k in 7:
		var bx := -(width + pier_w * 2.0) * 0.5 + (width + pier_w * 2.0) * k / 6.0
		_box(Vector3(1.4, 1.6, depth * 0.9), Vector3(bx, top + 2.0, 0), _stone, seed_v + 50.0 + k, 0.04).reparent(root, false)

func _round_tower(pos: Vector3, r: float, h: float, roof: bool, seed_v: float) -> void:
	var body := CylinderMesh.new()
	body.top_radius = r * 0.94
	body.bottom_radius = r * 1.06
	body.height = h
	body.radial_segments = 14
	_add_mesh(body, _stone, pos + Vector3(0, h * 0.5 - 1.0, 0))
	var lip := CylinderMesh.new()
	lip.top_radius = r * 1.16
	lip.bottom_radius = r * 0.98
	lip.height = 1.4
	lip.radial_segments = 14
	_add_mesh(lip, _stone, pos + Vector3(0, h - 1.0 + 0.7, 0))
	if roof:
		var cone := CylinderMesh.new()
		cone.top_radius = 0.0
		cone.bottom_radius = r * 1.25
		cone.height = r * 1.7
		cone.radial_segments = 14
		_add_mesh(cone, _patina, pos + Vector3(0, h + 0.4 + r * 0.85, 0))
	else:
		for k in 10:
			var a := TAU * k / 10.0
			var bm := BoxMesh.new()
			bm.size = Vector3(1.3, 1.5, 1.3)
			_add_mesh(bm, _stone, pos + Vector3(cos(a) * r * 1.05, h + 1.35, sin(a) * r * 1.05), null, Vector3(0, -a, 0))
	# arrow slits
	for k in 3:
		var a2 := TAU * (k + 0.25) / 3.0
		var sl := BoxMesh.new()
		sl.size = Vector3(0.35, 2.0, 0.3)
		var wm := _add_mesh(sl, _glass, pos + Vector3(cos(a2) * r, h * 0.55, sin(a2) * r), null, Vector3(0, -a2 + PI * 0.5, 0))
		wm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _colonnade(pos: Vector3, count: int, spacing: float, h: float, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	add_child(root)
	for k in count:
		var cm := CylinderMesh.new()
		cm.top_radius = 0.7
		cm.bottom_radius = 0.8
		cm.height = h
		cm.radial_segments = 12
		var cx := (k - (count - 1) * 0.5) * spacing
		_add_mesh(cm, _stone, Vector3(cx, h * 0.5, 0), root)
		var cap := BoxMesh.new()
		cap.size = Vector3(2.0, 0.6, 2.0)
		_add_mesh(cap, _stone, Vector3(cx, h + 0.3, 0), root)
		var bs := BoxMesh.new()
		bs.size = Vector3(1.9, 0.5, 1.9)
		_add_mesh(bs, _stone, Vector3(cx, 0.25, 0), root)
	var lintel := _box(Vector3(count * spacing + 1.0, 1.1, 2.2), Vector3(0, h + 1.1, 0), _stone, 77.0, 0.03)
	lintel.reparent(root, false)

func _stairs(pos: Vector3, width: float, steps: int, yaw: float) -> void:
	var root := Node3D.new()
	root.position = pos
	root.rotation.y = yaw
	add_child(root)
	for k in steps:
		var bm := _box(Vector3(width, 0.34 * (k + 1), 0.8), Vector3(0, 0.17 * (k + 1), -0.8 * k), _stone, 90.0 + k, 0.02)
		bm.reparent(root, false)

# ------------------------------------------------------------------ concrete dome pieces
func _dome_house(pos: Vector3, r: float, drum_h: float, seed_v: float, garden: bool = true) -> void:
	var drum := CylinderMesh.new()
	drum.top_radius = r
	drum.bottom_radius = r * 1.03
	drum.height = drum_h
	drum.radial_segments = 28
	_add_mesh(drum, _concrete, pos + Vector3(0, drum_h * 0.5, 0))
	var dome := SphereMesh.new()
	dome.radius = r
	dome.height = r * 2.0
	dome.radial_segments = 28
	dome.rings = 14
	var dmi := _add_mesh(dome, _concrete, pos + Vector3(0, drum_h, 0))
	dmi.scale = Vector3(1.0, 0.7, 1.0)
	# soft ring bands
	var ring := TorusMesh.new()
	ring.inner_radius = r - 0.25
	ring.outer_radius = r + 0.25
	_add_mesh(ring, _concrete, pos + Vector3(0, drum_h, 0))
	_add_mesh(ring, _concrete, pos + Vector3(0, 0.3, 0)).scale = Vector3(1.04, 1.0, 1.04)
	# round windows around the drum, tall slit windows between
	var wn := maxi(6, int(r * 1.6))
	for k in wn:
		var a := TAU * (k + 0.5) / wn
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.55
		cyl.bottom_radius = 0.55
		cyl.height = 0.4
		var w := _add_mesh(cyl, _glass, pos + Vector3(cos(a) * (r + 0.02), drum_h * 0.55, sin(a) * (r + 0.02)))
		w.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		w.rotate_y(-a + PI * 0.5)
		w.look_at_from_position(w.position, w.position + Vector3(cos(a), 0, sin(a)), Vector3.UP)
		w.rotate_object_local(Vector3.RIGHT, PI * 0.5)
	# a door
	var door := BoxMesh.new()
	door.size = Vector3(1.4, 2.3, 0.5)
	var dm := _add_mesh(door, _glass, pos + Vector3(0, 1.15, r + 0.05))
	dm.rotation.y = 0.0
	if garden:
		# rooftop garden and a solar disc
		_leaves(pos + Vector3(0, drum_h + r * 0.62, 0), Vector3(r * 0.42, 0.5, r * 0.42), 40, Color(0.18, 0.42, 0.1), Color(0.5, 0.72, 0.18), 0.5, null, false, int(seed_v * 10.0))
		var sp := CylinderMesh.new()
		sp.top_radius = 1.2
		sp.bottom_radius = 1.2
		sp.height = 0.12
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.12, 0.2, 0.42)
		sm.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
		sm.next_pass = Toon.outline(0.03, 2)
		var s := _add_mesh(sp, sm, pos + Vector3(r * 0.3, drum_h + r * 0.62 + 0.9, 0))
		s.rotation = Vector3(0.0, 0.0, 0.5)
		# hanging planters around the base
		_leaves(pos + Vector3(0, 0.6, 0), Vector3(r * 1.08, 0.4, r * 1.08), int(r * 14.0), Color(0.16, 0.4, 0.1), Color(0.46, 0.68, 0.16), 0.55, null, false, int(seed_v * 7.0))

func _terrace(pos: Vector3, size: Vector3, seed_v: float, mat: Material = null) -> void:
	_box(size, pos + Vector3(0, size.y * 0.5 - 0.4, 0), mat if mat else _terrace_mat, seed_v, 0.035)
	_leaves(pos + Vector3(0, size.y - 0.2, size.z * 0.5 - 0.5), Vector3(size.x * 0.48, 0.5, 0.8), int(size.x * 3.0), Color(0.18, 0.42, 0.1), Color(0.5, 0.72, 0.18), 0.6, null, false, int(seed_v * 13.0))

func _fort_wall(pos: Vector3, yaw: float, scale_v: float) -> void:
	var packed := load("res://assets/models/polyhaven/modular_fort_01/modular_fort_01.gltf") as PackedScene
	var inst := packed.instantiate() as Node3D
	inst.position = pos
	inst.rotation.y = yaw
	inst.scale = Vector3.ONE * scale_v
	add_child(inst)
	# warm up the stone so it matches the storybook palette
	var stack: Array = [inst]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		for c in n.get_children():
			stack.append(c)
		if n is MeshInstance3D:
			var mi := n as MeshInstance3D
			for s in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(s)
				if m is StandardMaterial3D:
					var d := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
					d.albedo_color = Color(1.25, 1.0, 0.72)
					d.diffuse_mode = BaseMaterial3D.DIFFUSE_TOON
					mi.set_surface_override_material(s, d)

# ------------------------------------------------------------------ the quarter
func _build_district() -> void:
	_init_mats()
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	# the old citadel wall at the back
	_fort_wall(_p(-4, -52), 0.0, 0.8)
	# paved plaza
	_box(Vector3(70, 1.2, 46), _p(0, 8, -0.4), _paving, 1.0, 0.012)
	# the gatehouse: arch between two round towers
	_arch(_p(0, 20, 0.0), 7.0, 9.0, 5.0, 3.0)
	_round_tower(_p(-12.5, 20, 0.0), 4.4, 17.0, true, 4.0)
	_round_tower(_p(12.5, 20, 0.0), 4.4, 17.0, false, 5.0)
	# curtain wall pieces linking the towers outwards
	_box(Vector3(14, 8, 3.2), _p(-25.5, 20, 3.6), _stone, 6.0, 0.03)
	_box(Vector3(14, 8, 3.2), _p(25.5, 20, 3.6), _stone, 7.0, 0.03)
	# rising terraces behind the gate
	_terrace(_p(0, 0, 0), Vector3(60, 3.0, 14), 11.0)
	_terrace(_p(0, -11, 0), Vector3(54, 6.2, 12), 12.0)
	_terrace(_p(0, -22, 0), Vector3(46, 9.4, 12), 13.0)
	_stairs(_p(0, 7, 0), 6.0, 9, PI)
	# concrete dome houses stepping up the hill
	_dome_house(_p(-17, 0, 2.6), 5.4, 3.6, 1.0)
	_dome_house(_p(15, -1, 2.6), 4.6, 3.2, 2.0)
	_dome_house(_p(-6, -11, 5.8), 4.2, 3.0, 3.0)
	_dome_house(_p(8, -11, 5.8), 5.6, 3.8, 4.0)
	_dome_house(_p(-14, -22, 9.0), 5.0, 3.4, 5.0)
	_dome_house(_p(1, -22, 9.0), 6.4, 4.2, 6.0)
	_dome_house(_p(16, -22, 9.0), 4.2, 3.0, 7.0)
	# an old stone hall with a patina roof beside the domes, and a colonnade out front
	_box(Vector3(12, 8, 10), _p(-30, -5, 4.0), _stone, 20.0, 0.03)
	var roof := CylinderMesh.new()
	roof.top_radius = 0.0
	roof.bottom_radius = 9.0
	roof.height = 5.0
	roof.radial_segments = 4
	var rm := _add_mesh(roof, _patina, _p(-30, -5, 10.5))
	rm.rotation.y = PI * 0.25
	_colonnade(_p(26, -2, 0), 5, 4.6, 6.0, PI * 0.5)
	# a stone arch bridge-like viaduct on the right
	_arch(_p(32, 2, 0.0), 6.0, 7.0, 4.0, 30.0, PI * 0.5)
	# greenery: trees in the plaza, vines on the tower walls, planters
	for sx in [-24.0, 24.0, -33.0]:
		var tr := CylinderMesh.new()
		tr.top_radius = 0.25
		tr.bottom_radius = 0.4
		tr.height = 3.6
		_add_mesh(tr, _toon(Color(0.42, 0.28, 0.16)), _p(sx, 14, 1.8))
		_leaves(_p(sx, 14, 5.0), Vector3(3.4, 2.6, 3.4), 200, Color(0.28, 0.52, 0.12), Color(0.66, 0.8, 0.2), 1.0, null, false, 500 + int(sx))
	_leaves(_p(-12.5, 23.6, 7.0), Vector3(3.0, 6.0, 1.0), 160, Color(0.24, 0.46, 0.1), Color(0.6, 0.76, 0.18), 0.6, null, true, 601)
	_leaves(_p(12.5, 23.6, 6.0), Vector3(3.0, 5.0, 1.0), 130, Color(0.24, 0.46, 0.1), Color(0.6, 0.76, 0.18), 0.6, null, true, 602)
	_leaves(_p(-25, 22.2, 4.0), Vector3(6.0, 3.0, 0.8), 150, Color(0.24, 0.46, 0.1), Color(0.6, 0.76, 0.18), 0.6, null, true, 603)
	for k in 8:
		_leaves(_p(rng.randf_range(-30, 30), rng.randf_range(2, 14), 0.6), Vector3(1.4, 0.8, 1.4), 50, Color(0.18, 0.42, 0.1), Color(0.5, 0.72, 0.18), 0.5, null, false, 700 + k)
	# a few villagers' scale reference
	_hero(_p(2.5, 11, 0.0), PI)
	_orb(_p(-4, 12, 7.0), 0.9)
	_orb(_p(7, 8, 9.0), 1.2)
	_orb(_p(-16, 14, 13.0), 1.5)

func _setup_district_views() -> void:
	_views = {
		"district_a": [_p(10, 78, 22.0), _p(0, 8, 6.0), "vista"],
		"district_b": [_p(-6, 40, 4.0), _p(2, 8, 7.0), "vista"],
		"district_c": [_p(-30, 22, 12.0), _p(6, -12, 8.0), "vista"],
		"district_d": [_p(30, 14, 2.5), _p(-10, -8, 6.0), "vista"],
	}

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var names := ["district_a", "district_b", "district_c", "district_d"]
		var i: int = event.keycode - KEY_1
		if i >= 0 and i < names.size():
			_goto(names[i])
			return
	super._unhandled_input(event)
