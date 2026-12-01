extends "res://scripts/look_dev.gd"
## First-person magic gameplay on top of the look-dev world.
## Six spells that work as both weapons and tools, mana, a Magic level that grows as you cast,
## mossling enemies, and three beacons by the lake to light.
##
## Every spell burns one Whorl of its own kind (gathered from glowing nodes with E, dropped by foes).
## Keys: WASD move, Shift run, Space jump, mouse look (click to capture, Esc to release),
## 1-6 or mouse wheel pick a spell, left mouse casts, E gathers Whorls, T flips day / dusk.

const EYE := 1.65
const START := Vector2(10.0, 70.0)
const SPELLS := [
	{"name": "Firebolt", "cost": 8.0, "cd": 0.5, "col": Color(1.0, 0.5, 0.15),
		"desc": "Hurls fire. Burns foes and lights beacons."},
	{"name": "Frost", "cost": 12.0, "cd": 1.2, "col": Color(0.5, 0.85, 1.0),
		"desc": "Freezes foes. Aim at water to freeze a walkable bridge."},
	{"name": "Spark", "cost": 14.0, "cd": 0.8, "col": Color(0.85, 0.7, 1.0),
		"desc": "Instant lightning that jumps between foes."},
	{"name": "Stone", "cost": 14.0, "cd": 0.8, "col": Color(0.8, 0.68, 0.45),
		"desc": "Raises a pillar. Cast at your feet to climb; stack them."},
	{"name": "Gale Step", "cost": 10.0, "cd": 1.0, "col": Color(0.6, 1.0, 0.8),
		"desc": "Blink forward. Leaps over water and gaps."},
	{"name": "Mend", "cost": 22.0, "cd": 3.0, "col": Color(1.0, 0.9, 0.5),
		"desc": "Heals you and leaves a glowing lantern orb."},
]

## Whorls are the spell fuel (not runes): each spell burns whorls of its own kind.
## The index matches the spell index. Each has its own colour, 3D shape and HUD icon.
const WHORLS := [
	{"name": "Ember Whorl", "plural": "Ember Whorls", "col": Color(1.0, 0.5, 0.15), "where": "warm meadow hollows"},
	{"name": "Rime Whorl", "plural": "Rime Whorls", "col": Color(0.55, 0.88, 1.0), "where": "the lake shore"},
	{"name": "Storm Whorl", "plural": "Storm Whorls", "col": Color(0.82, 0.62, 1.0), "where": "high hilltops"},
	{"name": "Loam Whorl", "plural": "Loam Whorls", "col": Color(0.78, 0.6, 0.35), "where": "meadow boulders"},
	{"name": "Gale Whorl", "plural": "Gale Whorls", "col": Color(0.55, 1.0, 0.78), "where": "windy ridges"},
	{"name": "Bloom Whorl", "plural": "Bloom Whorls", "col": Color(1.0, 0.82, 0.4), "where": "the groves"},
]
const WHORL_COST := [1, 1, 1, 1, 1, 2]
const NODE_REGROW := 75.0

class Foe:
	var node: Node3D
	var mat: StandardMaterial3D
	var bar: MeshInstance3D
	var hp := 40.0
	var max_hp := 40.0
	var alive := true
	var burn := 0.0
	var burn_tick := 0.0
	var frozen := 0.0
	var kb := Vector3.ZERO
	var atk := 0.0
	var phase := 0.0
	var respawn := 0.0

class Plat:
	var pos := Vector3.ZERO     # centre; y = ground it stands on
	var r := 1.3
	var top := 0.0
	var node: Node3D
	var ttl := 30.0
	var kind := "stone"
	var s := 0.0                # rise progress 0..1

var ppos := Vector3.ZERO        # feet
var pvy := 0.0
var pvel := Vector3.ZERO
var pkb := Vector3.ZERO
var grounded := false
var swimming := false
var breath := 20.0
var max_breath := 20.0
var _breath_warned := false
var hp := 100.0
var max_hp := 100.0
var mana := 100.0
var max_mana := 100.0
var level := 1
var xp := 0.0
var spell := 0
var cds: Array[float] = [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _t := 0.0
var _rng := RandomNumberGenerator.new()
var _dusk := false
var _foes: Array[Foe] = []
var _plats: Array[Plat] = []
var _proj: Array = []
var _beacons: Array = []
var _lit_count := 0
var _quest_done := false
var whorls: Array[int] = [5, 5, 5, 5, 5, 5]
var _nodes: Array = []
var _prompt_txt: Label
var _slot_cost: Array[Label] = []
var _inv_count: Array[Label] = []
var _kick := 0.0
var _hurt_flash := 0.0
var _msg_t := 0.0

var _staff: Node3D
var _staff_orb: MeshInstance3D
var _staff_light: OmniLight3D
var _hud: CanvasLayer
var _hp_fill: ColorRect
var _hp_txt: Label
var _breath_root: Control
var _breath_fill: ColorRect
var _mp_fill: ColorRect
var _mp_txt: Label
var _xp_fill: ColorRect
var _lvl_txt: Label
var _slot_bg: Array[ColorRect] = []
var _slot_cd: Array[ColorRect] = []
var _desc_txt: Label
var _msg_txt: Label
var _goal_txt: Label
var _flash: ColorRect

# ------------------------------------------------------------------ setup
func _ready() -> void:
	super._ready()
	fly_mode = false
	_rng.seed = 11
	_goto("meadow")
	ppos = Vector3(START.x, _gh(START.x, START.y), START.y)
	_yaw = 0.0
	_pitch = -0.05
	_build_staff()
	_build_hud()
	_build_beacons()
	_build_nodes()
	for i in 10:
		_spawn_foe(_random_meadow_spot())
	_select(0)
	_msg("Click to look around. Cast with the left mouse button. Light the three beacons by the lake.", 7.0)

func _random_meadow_spot() -> Vector3:
	for i in 40:
		var x := _rng.randf_range(-20.0, 90.0)
		var z := _rng.randf_range(0.0, 62.0)
		var h := _gh(x, z)
		if h > WATER_Y + 1.0 and Vector2(x - ppos.x, z - ppos.z).length() > 14.0:
			return Vector3(x, h, z)
	return Vector3(30, _gh(30.0, 30.0), 30)

func _fx_mat(col: Color, ramp: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = col
	if ramp:
		m.vertex_color_use_as_albedo = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m

func _build_staff() -> void:
	_staff = Node3D.new()
	cam.add_child(_staff)
	_staff.position = Vector3(0.42, -0.5, -0.85)
	var wood := _toon(Color(0.36, 0.23, 0.14), 0.008, 2)
	var shaft := CylinderMesh.new()
	shaft.top_radius = 0.016
	shaft.bottom_radius = 0.024
	shaft.height = 1.05
	shaft.radial_segments = 10
	_add_mesh(shaft, wood, Vector3(0, 0.0, 0), _staff)
	# a cloth-wrapped grip
	var grip := CylinderMesh.new()
	grip.top_radius = 0.028
	grip.bottom_radius = 0.028
	grip.height = 0.16
	grip.radial_segments = 10
	_add_mesh(grip, _toon(Color(0.62, 0.3, 0.25), 0.006, 2), Vector3(0, -0.12, 0), _staff)
	# a ring of wood cradling the crystal
	var ring := TorusMesh.new()
	ring.inner_radius = 0.034
	ring.outer_radius = 0.056
	ring.rings = 16
	ring.ring_segments = 8
	var rm := _add_mesh(ring, wood, Vector3(0, 0.56, 0), _staff)
	rm.rotation_degrees = Vector3(90, 0, 0)
	var sm := SphereMesh.new()
	sm.radius = 0.036
	sm.height = 0.072
	sm.radial_segments = 14
	sm.rings = 8
	_staff_orb = _add_mesh(sm, _fx_mat(Color.WHITE), Vector3(0, 0.56, 0), _staff)
	_staff_light = OmniLight3D.new()
	_staff_light.position = Vector3(0, 0.6, 0)
	_staff_light.omni_range = 3.5
	_staff_light.light_energy = 0.5
	_staff.add_child(_staff_light)
	_staff.scale = Vector3(0.75, 0.75, 0.75)
	# the wand lives on its own visual layer so the water's mirror camera never draws it
	for c in _staff.get_children():
		if c is MeshInstance3D:
			(c as MeshInstance3D).layers = 4

func _build_beacons() -> void:
	var angles := [62.0, 90.0, 118.0]
	for a in angles:
		var rad := deg_to_rad(a)
		var rr := 62.0
		var x := 55.0 + cos(rad) * rr
		var z := -60.0 + sin(rad) * rr
		while _gh(x, z) < WATER_Y + 0.9:
			rr += 1.5
			x = 55.0 + cos(rad) * rr
			z = -60.0 + sin(rad) * rr
		_make_beacon(Vector3(x, _gh(x, z), z))

func _make_beacon(pos: Vector3) -> void:
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var stone := _rock_mat(Color(0.55, 0.52, 0.48), Color(0.72, 0.68, 0.62), Color(0.42, 0.4, 0.38), 0.15, 0.0, 0.8)
	var ped := CylinderMesh.new()
	ped.top_radius = 0.45
	ped.bottom_radius = 0.6
	ped.height = 1.5
	_add_mesh(ped, stone, Vector3(0, 0.6, 0), root)
	var bowl := CylinderMesh.new()
	bowl.top_radius = 0.85
	bowl.bottom_radius = 0.4
	bowl.height = 0.5
	_add_mesh(bowl, stone, Vector3(0, 1.6, 0), root)
	var flame := CPUParticles3D.new()
	flame.position = Vector3(0, 1.9, 0)
	flame.emitting = false
	flame.amount = 36
	flame.lifetime = 1.0
	flame.direction = Vector3.UP
	flame.spread = 14.0
	flame.initial_velocity_min = 1.0
	flame.initial_velocity_max = 2.2
	flame.gravity = Vector3(0, 1.0, 0)
	var sph := SphereMesh.new()
	sph.radius = 0.2
	sph.height = 0.4
	sph.radial_segments = 8
	sph.rings = 4
	sph.material = _fx_mat(Color.WHITE, true)
	flame.mesh = sph
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1.0, 0.85, 0.35, 1.0), Color(1.0, 0.3, 0.05, 0.0)])
	flame.color_ramp = g
	flame.scale_amount_min = 0.6
	flame.scale_amount_max = 1.3
	root.add_child(flame)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 2.2, 0)
	light.omni_range = 14.0
	light.light_color = Color(1.0, 0.65, 0.3)
	light.light_energy = 0.0
	root.add_child(light)
	_beacons.append({"pos": pos + Vector3(0, 1.8, 0), "lit": false, "flame": flame, "light": light})

# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var i: int = event.keycode - KEY_1
		if i >= 0 and i < SPELLS.size():
			_select(i)
		elif event.keycode == KEY_E:
			_gather()
		elif event.keycode == KEY_T:
			_dusk = not _dusk
			_set_env("dusk" if _dusk else "vista")
		elif event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseButton and event.pressed:
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_select((spell + SPELLS.size() - 1) % SPELLS.size())
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_select((spell + 1) % SPELLS.size())
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * 0.0025
		_pitch = clampf(_pitch - event.relative.y * 0.0025, -1.5, 1.5)

func _select(i: int) -> void:
	spell = i
	var col: Color = SPELLS[i]["col"]
	_staff_orb.material_override = _fx_mat(col)
	_staff_light.light_color = col
	_desc_txt.text = "%s: %s" % [SPELLS[i]["name"], SPELLS[i]["desc"]]

func _grass_focus() -> Vector3:
	return ppos

# ------------------------------------------------------------------ frame
func _process(dt: float) -> void:
	dt = minf(dt, 0.05)
	_t += dt
	_move_player(dt)
	cam.global_position = ppos + Vector3(0, EYE, 0)
	cam.rotation = Vector3(_pitch, _yaw, 0.0)
	# only now, with the camera where it will be drawn: the reflection, water rings, grass and shore all follow the
	# camera, and doing this first left them a frame behind (the jitter when moving)
	super._process(dt)
	for i in cds.size():
		cds[i] = maxf(cds[i] - dt, 0.0)
	mana = minf(mana + (5.0 + 0.25 * level) * dt, max_mana)
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_cast(spell)
	_update_proj(dt)
	_update_foes(dt)
	_update_plats(dt)
	_update_beacons(dt)
	_update_nodes(dt)
	_update_staff(dt)
	_update_breath(dt)
	_update_hud(dt)

func _dmg_mult() -> float:
	return 1.0 + 0.08 * (level - 1)

func _xp_need() -> float:
	return 40.0 + 35.0 * level

func _gain_xp(a: float) -> void:
	xp += a
	while xp >= _xp_need() and level < 30:
		xp -= _xp_need()
		level += 1
		max_mana += 8.0
		mana = max_mana
		_msg("Magic level %d! More mana and stronger spells." % level, 4.0)

# ------------------------------------------------------------------ player movement
func _surface(p: Vector3) -> float:
	var s: float = maxf(_gh(p.x, p.z), WATER_Y)
	for pl in _plats:
		if Vector2(p.x - pl.pos.x, p.z - pl.pos.z).length() < pl.r and pl.top <= p.y + 0.8:
			s = maxf(s, pl.top)
	return s

func _ground(x: float, z: float, feet: float) -> float:
	var g: float = _gh(x, z)
	for pl in _plats:
		if pl.top > g and pl.top <= feet + 0.7 and Vector2(x - pl.pos.x, z - pl.pos.z).length() < pl.r:
			g = pl.top
	return g

func _can_stand(x: float, z: float, feet: float) -> bool:
	return _ground(x, z, feet) > WATER_Y - 1.1

func _check_faint() -> void:
	if hp <= 0.0:
		hp = max_hp
		mana = max_mana
		ppos = Vector3(START.x, _gh(START.x, START.y), START.y)
		pvy = 0.0
		pkb = Vector3.ZERO
		swimming = false
		breath = max_breath
		_msg("You fainted and woke up back at camp.", 4.0)

func _move_player(dt: float) -> void:
	var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
	var inp := Vector2.ZERO
	if captured:
		if Input.is_key_pressed(KEY_W): inp.y -= 1.0
		if Input.is_key_pressed(KEY_S): inp.y += 1.0
		if Input.is_key_pressed(KEY_A): inp.x -= 1.0
		if Input.is_key_pressed(KEY_D): inp.x += 1.0
	inp = inp.normalized()
	var fwd := Vector3(-sin(_yaw), 0.0, -cos(_yaw))
	var right := Vector3(cos(_yaw), 0.0, -sin(_yaw))
	var surf := water_y_at(ppos.x, ppos.z)
	var g_here := _ground(ppos.x, ppos.z, ppos.y)
	# deep water: swim instead of walking
	if not swimming and g_here < surf - 1.3 and ppos.y < surf - 0.3:
		swimming = true
		pvy *= 0.2
		_burst(Vector3(ppos.x, surf, ppos.z), Color(0.9, 1.0, 1.0), 30, 3.5, 0.6, 0.07, Vector3(0, -6, 0))
	elif swimming and g_here >= surf - 1.1:
		swimming = false
		pvy = 0.0
	if swimming:
		# swim where you look: aim down to dive, up to surface. Space rises, Ctrl or C dives, you float up when idle.
		var cf := -cam.global_transform.basis.z
		var sw := right * inp.x + cf * (-inp.y)
		var sp := 6.0 if Input.is_key_pressed(KEY_SHIFT) else 3.8
		var v3 := Vector3(pvel.x, pvy, pvel.z).move_toward(sw * sp, 14.0 * dt)
		if captured and Input.is_key_pressed(KEY_SPACE):
			v3.y = move_toward(v3.y, 2.8, 12.0 * dt)
		elif captured and (Input.is_key_pressed(KEY_CTRL) or Input.is_key_pressed(KEY_C)):
			v3.y = move_toward(v3.y, -2.8, 12.0 * dt)
		elif inp == Vector2.ZERO:
			v3.y = move_toward(v3.y, 0.8 if ppos.y < surf - 1.25 else 0.0, 4.0 * dt)
		pvel = Vector3(v3.x, 0.0, v3.z)
		pvy = v3.y
		pkb = pkb.move_toward(Vector3.ZERO, 22.0 * dt)
		var hstep := (pvel + pkb) * dt
		for ax in [Vector3(hstep.x, 0, 0), Vector3(0, 0, hstep.z)]:
			var np: Vector3 = ppos + ax
			if _ground(np.x, np.z, ppos.y) > ppos.y + 0.7:
				continue
			ppos += ax
		ppos.y += pvy * dt
		var bed := _ground(ppos.x, ppos.z, ppos.y) + 0.1
		var top := surf - 1.2
		if ppos.y >= top:
			pvy = minf(pvy, 0.0)
		ppos.y = clampf(ppos.y, bed, maxf(top, bed))
		grounded = false
		_check_faint()
		return
	var speed := 11.0 if Input.is_key_pressed(KEY_SHIFT) else 7.0
	if ppos.y < WATER_Y + 0.1 and _gh(ppos.x, ppos.z) < WATER_Y:
		speed *= 0.6
	var wish := right * inp.x + fwd * (-inp.y)
	pvel = pvel.move_toward(wish * speed, (55.0 if grounded else 18.0) * dt)
	pkb = pkb.move_toward(Vector3.ZERO, 22.0 * dt)
	var step := (pvel + pkb) * dt
	for ax in [Vector3(step.x, 0, 0), Vector3(0, 0, step.z)]:
		var np: Vector3 = ppos + ax
		var g := _ground(np.x, np.z, ppos.y)
		if g > ppos.y + 0.75:
			continue
		ppos += ax
	if grounded and captured and Input.is_key_pressed(KEY_SPACE):
		pvy = 7.2
		grounded = false
	pvy -= 22.0 * dt
	ppos.y += pvy * dt
	var gnd := _ground(ppos.x, ppos.z, ppos.y)
	if ppos.y <= gnd + 0.02:
		ppos.y = gnd
		pvy = 0.0
		grounded = true
	else:
		grounded = false
	_check_faint()

# ------------------------------------------------------------------ aiming
## Walks a ray from the camera. kind: enemy / ground / water / platform / none
func _aim(maxd: float = 60.0) -> Dictionary:
	var o := cam.global_position
	var dir := -cam.global_transform.basis.z
	var prev := o
	var t := 0.0
	while t < maxd:
		t += 0.5
		var p := o + dir * t
		for f in _foes:
			if f.alive and (p - (f.node.global_position + Vector3(0, 0.7, 0))).length() < 0.85:
				return {"kind": "enemy", "pos": p, "foe": f}
		if p.y <= _surface(p):
			var a := prev
			var b := p
			for k in 5:
				var m := (a + b) * 0.5
				if m.y <= _surface(m):
					b = m
				else:
					a = m
			var hit := b
			var ht := _gh(hit.x, hit.z)
			var top := _surface(hit)
			hit.y = top
			var kind := "ground"
			if top > ht + 0.001 and top > WATER_Y + 0.001 and _on_plat(hit):
				kind = "platform"
			elif ht < WATER_Y:
				kind = "water"
			return {"kind": kind, "pos": hit}
		prev = p
	return {"kind": "none", "pos": o + dir * maxd}

func _on_plat(p: Vector3) -> bool:
	for pl in _plats:
		if Vector2(p.x - pl.pos.x, p.z - pl.pos.z).length() < pl.r and absf(pl.top - p.y) < 0.9:
			return true
	return false

func _tip() -> Vector3:
	return cam.global_position + cam.global_transform.basis * Vector3(0.3, -0.22, -0.8)

# ------------------------------------------------------------------ casting
func _cast(i: int) -> void:
	if cds[i] > 0.0:
		return
	var sp: Dictionary = SPELLS[i]
	var cost: float = sp["cost"]
	if mana < cost:
		cds[i] = 0.3
		_msg("Not enough mana.", 1.2)
		return
	var need: int = WHORL_COST[i]
	if whorls[i] < need:
		cds[i] = 0.3
		_msg("You need %d %s for %s. Gather some from glowing nodes near %s." % [need, WHORLS[i]["name"], sp["name"], WHORLS[i]["where"]], 3.0)
		return
	var ok := false
	match i:
		0: ok = _firebolt()
		1: ok = _frost()
		2: ok = _spark()
		3: ok = _stone()
		4: ok = _gale()
		5: ok = _mend()
	if ok:
		mana -= cost
		whorls[i] -= need
		cds[i] = sp["cd"]
		_kick = 1.0
		_gain_xp(cost * 0.6)
	else:
		cds[i] = 0.25

func debug_cast(i: int) -> void:
	cds[i] = 0.0
	whorls[i] = maxi(whorls[i], 5)
	mana = max_mana
	_cast(i)

func _firebolt() -> bool:
	if is_underwater():
		_msg("The flame fizzles out underwater.", 1.5)
		return false
	var tgt: Dictionary = _aim(80.0)
	var o := _tip()
	var dir: Vector3 = ((tgt["pos"] as Vector3) - o).normalized()
	var n := Node3D.new()
	n.position = o
	add_child(n)
	var sph := SphereMesh.new()
	sph.radius = 0.22
	sph.height = 0.44
	var mi := _add_mesh(sph, _fx_mat(Color(1.0, 0.65, 0.2)), Vector3.ZERO, n)
	mi.scale = Vector3(1, 1, 1)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.6, 0.25)
	l.light_energy = 2.0
	l.omni_range = 9.0
	n.add_child(l)
	var tr := CPUParticles3D.new()
	tr.amount = 24
	tr.lifetime = 0.45
	tr.gravity = Vector3(0, 0.5, 0)
	tr.direction = Vector3.UP
	tr.spread = 40.0
	tr.initial_velocity_min = 0.2
	tr.initial_velocity_max = 0.8
	var ts := SphereMesh.new()
	ts.radius = 0.12
	ts.height = 0.24
	ts.radial_segments = 6
	ts.rings = 3
	ts.material = _fx_mat(Color.WHITE, true)
	tr.mesh = ts
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(1.0, 0.8, 0.3, 1.0), Color(1.0, 0.25, 0.05, 0.0)])
	tr.color_ramp = g
	tr.local_coords = false
	n.add_child(tr)
	_proj.append({"node": n, "vel": dir * 30.0, "ttl": 3.0})
	return true

func _update_proj(dt: float) -> void:
	for pr in _proj.duplicate():
		var n: Node3D = pr["node"]
		var vel: Vector3 = pr["vel"]
		pr["ttl"] = float(pr["ttl"]) - dt
		var hit := false
		var steps := 2
		for s in steps:
			n.position += vel * dt / steps
			for f in _foes:
				if f.alive and (n.position - (f.node.global_position + Vector3(0, 0.7, 0))).length() < 1.0:
					hit = true
			if n.position.y <= _surface(n.position):
				hit = true
		if hit or float(pr["ttl"]) <= 0.0:
			_explode(n.position)
			n.queue_free()
			_proj.erase(pr)

func _explode(pos: Vector3) -> void:
	_burst(pos, Color(1.0, 0.6, 0.2), 46, 7.0, 0.7, 0.18, Vector3(0, -6, 0))
	_flash_light(pos, Color(1.0, 0.6, 0.25), 4.0, 12.0)
	for f in _foes:
		if not f.alive:
			continue
		var d := (f.node.global_position + Vector3(0, 0.7, 0) - pos).length()
		if d < 3.4:
			_hurt_foe(f, 22.0 * _dmg_mult() * (1.0 - d / 4.5))
			f.burn = 4.0
			var away := (f.node.global_position - pos)
			away.y = 0.0
			f.kb = away.normalized() * 6.0
	_ignite_at(pos, 3.0)

func _frost() -> bool:
	var tgt: Dictionary = _aim(45.0)
	if tgt["kind"] == "none":
		return false
	var pos: Vector3 = tgt["pos"]
	_burst(pos + Vector3(0, 0.3, 0), Color(0.7, 0.95, 1.0), 50, 5.0, 0.8, 0.14, Vector3(0, -2, 0))
	_flash_light(pos + Vector3(0, 1.0, 0), Color(0.5, 0.85, 1.0), 3.0, 10.0)
	for f in _foes:
		if f.alive and (f.node.global_position - pos).length() < 4.0:
			f.frozen = 3.5
			f.burn = 0.0
			_hurt_foe(f, 10.0 * _dmg_mult())
	if tgt["kind"] == "water":
		_make_ice(Vector3(pos.x, WATER_Y, pos.z))
	return true

func _make_ice(pos: Vector3) -> void:
	var pl := Plat.new()
	pl.pos = pos
	pl.r = 2.7
	pl.top = WATER_Y + 0.22
	pl.ttl = 50.0
	pl.kind = "ice"
	pl.s = 1.0
	var root := Node3D.new()
	root.position = Vector3(pos.x, WATER_Y, pos.z)
	add_child(root)
	var cyl := CylinderMesh.new()
	cyl.top_radius = pl.r
	cyl.bottom_radius = pl.r * 0.85
	cyl.height = 0.6
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.55, 0.82, 0.98)
	m.roughness = 0.12
	m.emission_enabled = true
	m.emission = Color(0.45, 0.75, 0.95)
	m.emission_energy_multiplier = 0.15
	var mi := _add_mesh(cyl, m, Vector3(0, -0.08, 0), root)
	mi.rotation.y = _rng.randf() * TAU
	root.scale = Vector3(0.2, 1.0, 0.2)
	var tw := create_tween()
	tw.tween_property(root, "scale", Vector3.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	pl.node = root
	_plats.append(pl)

func _spark() -> bool:
	var tgt: Dictionary = _aim(70.0)
	var o := _tip()
	var end: Vector3 = tgt["pos"]
	_bolt(o, end, Color(0.9, 0.85, 1.0))
	_burst(end, Color(0.9, 0.85, 1.0), 18, 4.0, 0.4, 0.1, Vector3.ZERO)
	_flash_light(end, Color(0.8, 0.75, 1.0), 3.0, 10.0)
	_ignite_at(end, 1.6)
	var first: Foe = null
	if tgt["kind"] == "enemy":
		first = tgt["foe"]
		_hurt_foe(first, 24.0 * _dmg_mult())
	var from_pos: Vector3 = end
	var chained := {}
	if first:
		chained[first] = true
	for c in 2:
		var best: Foe = null
		var bd := 9.0
		for f in _foes:
			if f.alive and not chained.has(f):
				var d := (f.node.global_position + Vector3(0, 0.7, 0) - from_pos).length()
				if d < bd:
					bd = d
					best = f
		if best == null or first == null:
			break
		var np := best.node.global_position + Vector3(0, 0.7, 0)
		_bolt(from_pos, np, Color(0.9, 0.85, 1.0))
		_hurt_foe(best, 14.0 * _dmg_mult())
		chained[best] = true
		from_pos = np
	return true

func _bolt(a: Vector3, b: Vector3, col: Color) -> void:
	var pts: Array[Vector3] = [a]
	var segs := 9
	var d := b - a
	for k in range(1, segs):
		var p := a + d * (float(k) / segs)
		p += Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 0.28
		pts.append(p)
	pts.append(b)
	var root := Node3D.new()
	add_child(root)
	var m := _fx_mat(col)
	for k in pts.size() - 1:
		_beam(root, pts[k], pts[k + 1], 0.045, m)
	var l := OmniLight3D.new()
	l.global_position = (a + b) * 0.5
	l.light_color = col
	l.light_energy = 3.0
	l.omni_range = 12.0
	root.add_child(l)
	get_tree().create_timer(0.16).timeout.connect(root.queue_free)

func _beam(parent: Node3D, a: Vector3, b: Vector3, w: float, m: Material) -> void:
	var d := b - a
	var len := d.length()
	if len < 0.001:
		return
	var y := d / len
	var ref := Vector3.RIGHT if absf(y.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var x := ref.cross(y).normalized()
	var z := x.cross(y)
	var cyl := CylinderMesh.new()
	cyl.top_radius = w
	cyl.bottom_radius = w
	cyl.height = len
	cyl.radial_segments = 5
	cyl.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cyl
	mi.material_override = m
	mi.transform = Transform3D(Basis(x, y, z), (a + b) * 0.5)
	parent.add_child(mi)

func _stone() -> bool:
	var tgt: Dictionary = _aim(30.0)
	var k: String = tgt["kind"]
	if k == "none":
		return false
	if k == "water":
		_msg("Stone cannot rise out of deep water. Try Frost first.", 2.0)
		return false
	var pos: Vector3 = tgt["pos"]
	if k == "enemy":
		var f: Foe = tgt["foe"]
		pos = f.node.global_position
	var pl := Plat.new()
	pl.pos = pos
	pl.r = 1.3
	pl.ttl = 40.0
	pl.kind = "stone"
	pl.s = 0.0
	pl.top = pos.y - 0.85
	var root := Node3D.new()
	root.position = Vector3(pos.x, pos.y - 2.35, pos.z)
	add_child(root)
	var mat := _rock_mat(Color(0.55, 0.52, 0.48), Color(0.74, 0.7, 0.62), Color(0.42, 0.4, 0.38), 0.25, 0.0, 0.9)
	_rock(Vector3(2.6, 2.35, 2.6), Vector3(0, 0.325, 0), mat, _rng.randf() * 50.0, 0.07, _rng.randf() * TAU, root)
	pl.node = root
	_plats.append(pl)
	_burst(pos + Vector3(0, 0.2, 0), Color(0.75, 0.68, 0.5), 30, 4.0, 0.7, 0.14, Vector3(0, -8, 0))
	for f in _foes:
		if f.alive and (f.node.global_position - pos).length() < 2.2:
			_hurt_foe(f, 18.0 * _dmg_mult())
			f.kb = Vector3(0, 0, 0)
			var away := f.node.global_position - pos
			away.y = 0.0
			f.kb = away.normalized() * 7.0
	return true

func _gale() -> bool:
	var fwd := -cam.global_transform.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.05:
		return false
	fwd = fwd.normalized()
	var best := -1.0
	var d := 12.0
	while d >= 2.0:
		var np := ppos + fwd * d
		var g := _ground(np.x, np.z, ppos.y + 3.0)
		if g > WATER_Y - 1.1 and g < ppos.y + 3.0:
			best = d
			break
		d -= 1.0
	if best < 0.0:
		_msg("Nowhere to land.", 1.5)
		return false
	var from := ppos
	var np := ppos + fwd * best
	for f in _foes:
		if f.alive:
			var rel := f.node.global_position - from
			var along := rel.dot(fwd)
			if along > 0.0 and along < best and (rel - fwd * along).length() < 2.2:
				_hurt_foe(f, 8.0 * _dmg_mult())
				f.kb = fwd * 9.0
	_burst(from + Vector3(0, 1.0, 0), Color(0.8, 1.0, 0.9), 26, 3.0, 0.5, 0.1, Vector3.ZERO)
	ppos.x = np.x
	ppos.z = np.z
	ppos.y = maxf(_ground(np.x, np.z, ppos.y + 3.0), ppos.y - 0.0)
	pvy = 0.0
	_burst(ppos + Vector3(0, 1.0, 0), Color(0.8, 1.0, 0.9), 26, 3.0, 0.5, 0.1, Vector3.ZERO)
	return true

func _mend() -> bool:
	hp = minf(hp + 35.0, max_hp)
	var pos := ppos + Vector3(0, 0.9, 0) + (-cam.global_transform.basis.z * Vector3(1, 0, 1)).normalized() * 1.4
	pos.y = _gh(pos.x, pos.z) + 1.1
	if pos.y < WATER_Y + 1.1:
		pos.y = ppos.y + 1.2
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	var sph := SphereMesh.new()
	sph.radius = 0.2
	sph.height = 0.4
	_add_mesh(sph, _fx_mat(Color(1.0, 0.95, 0.65)), Vector3.ZERO, n)
	var l := OmniLight3D.new()
	l.light_color = Color(1.0, 0.9, 0.6)
	l.light_energy = 1.6
	l.omni_range = 11.0
	n.add_child(l)
	_burst(pos, Color(1.0, 0.95, 0.6), 30, 2.5, 1.0, 0.1, Vector3(0, 1.0, 0))
	var tw := create_tween()
	tw.tween_interval(40.0)
	tw.tween_property(l, "light_energy", 0.0, 3.0)
	tw.tween_callback(n.queue_free)
	_msg("A warm light settles around you. (+35 health)", 2.0)
	return true

# ------------------------------------------------------------------ effects
func _burst(pos: Vector3, col: Color, amount: int, speed: float, life: float, size: float, grav: Vector3) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = amount
	p.lifetime = life
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.35
	p.initial_velocity_max = speed
	p.gravity = grav
	var sm := SphereMesh.new()
	sm.radius = size
	sm.height = size * 2.0
	sm.radial_segments = 6
	sm.rings = 3
	sm.material = _fx_mat(col)
	p.mesh = sm
	p.position = pos
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.4).timeout.connect(p.queue_free)

func _flash_light(pos: Vector3, col: Color, energy: float, rng: float) -> void:
	var l := OmniLight3D.new()
	l.position = pos
	l.light_color = col
	l.light_energy = energy
	l.omni_range = rng
	add_child(l)
	var tw := create_tween()
	tw.tween_property(l, "light_energy", 0.0, 0.4)
	tw.tween_callback(l.queue_free)

func _splat(pos: Vector3, amount: float, col: Color) -> void:
	var lb := Label3D.new()
	lb.text = str(int(round(amount)))
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.pixel_size = 0.012
	lb.font_size = 56
	lb.outline_size = 14
	lb.outline_modulate = Color(0.1, 0.03, 0.03)
	lb.modulate = col
	lb.position = pos + Vector3(_rng.randf_range(-0.3, 0.3), 1.6, 0)
	add_child(lb)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lb, "position:y", lb.position.y + 1.0, 0.8)
	tw.tween_property(lb, "modulate:a", 0.0, 0.8).set_delay(0.3)
	tw.chain().tween_callback(lb.queue_free)

# ------------------------------------------------------------------ enemies
func _spawn_foe(pos: Vector3) -> void:
	var f := Foe.new()
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	f.node = root
	f.mat = _toon(Color(0.45, 0.72, 0.34), 0.03, 2)
	var body := SphereMesh.new()
	body.radius = 0.55
	body.height = 1.1
	var bm := _add_mesh(body, f.mat, Vector3(0, 0.62, 0), root)
	bm.name = "Body"
	bm.scale = Vector3(1.0, 1.1, 1.0)
	var ear := CylinderMesh.new()
	ear.top_radius = 0.0
	ear.bottom_radius = 0.13
	ear.height = 0.45
	for sgn in [-1.0, 1.0]:
		var em := _add_mesh(ear, f.mat, Vector3(sgn * 0.32, 1.25, 0.0), root)
		em.rotation_degrees = Vector3(0, 0, -sgn * 28.0)
	var eye := SphereMesh.new()
	eye.radius = 0.12
	eye.height = 0.24
	var eye_mat := _fx_mat(Color(1.0, 0.98, 0.9))
	var pup := SphereMesh.new()
	pup.radius = 0.06
	pup.height = 0.12
	var pup_mat := _fx_mat(Color(0.08, 0.05, 0.12))
	for sgn in [-1.0, 1.0]:
		_add_mesh(eye, eye_mat, Vector3(sgn * 0.2, 0.82, -0.44), root)
		_add_mesh(pup, pup_mat, Vector3(sgn * 0.2, 0.82, -0.55), root)
	var bg := QuadMesh.new()
	bg.size = Vector2(0.9, 0.1)
	var bgm := _fx_mat(Color(0.12, 0.06, 0.06))
	bgm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_add_mesh(bg, bgm, Vector3(0, 1.85, 0), root)
	var fg := QuadMesh.new()
	fg.size = Vector2(0.86, 0.07)
	var fgm := _fx_mat(Color(0.9, 0.2, 0.2))
	fgm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	fgm.no_depth_test = true
	f.bar = _add_mesh(fg, fgm, Vector3(0, 1.85, 0.001), root)
	f.phase = _rng.randf() * TAU
	_foes.append(f)

func _hurt_foe(f: Foe, amount: float) -> void:
	if not f.alive or amount <= 0.0:
		return
	f.hp -= amount
	_splat(f.node.global_position, amount, Color(1.0, 0.45, 0.35))
	if f.hp <= 0.0:
		f.alive = false
		f.respawn = 14.0
		_burst(f.node.global_position + Vector3(0, 0.6, 0), Color(0.55, 0.85, 0.4), 28, 4.0, 0.7, 0.14, Vector3(0, -6, 0))
		var tw := create_tween()
		tw.tween_property(f.node, "scale", Vector3(0.01, 0.01, 0.01), 0.25)
		_gain_xp(24.0)
		if _rng.randf() < 0.6:
			_give_whorl(_rng.randi() % WHORLS.size(), 1, f.node.global_position)

func _update_foes(dt: float) -> void:
	var pc := ppos + Vector3(0, 0.9, 0)
	for f in _foes:
		if not f.alive:
			f.respawn -= dt
			if f.respawn <= 0.0:
				var spot := _random_meadow_spot()
				f.node.position = spot
				f.node.scale = Vector3.ONE
				f.hp = f.max_hp
				f.alive = true
				f.burn = 0.0
				f.frozen = 0.0
			continue
		f.phase += dt
		var pos := f.node.position
		var to_p := ppos - pos
		to_p.y = 0.0
		var dist := to_p.length()
		var col := Color(0.45, 0.72, 0.34)
		if f.frozen > 0.0:
			f.frozen -= dt
			col = Color(0.65, 0.88, 1.0)
		elif f.burn > 0.0:
			f.burn -= dt
			f.burn_tick += dt
			col = Color(0.95, 0.5, 0.2).lerp(col, 0.4 + 0.3 * sin(_t * 18.0))
			if f.burn_tick >= 0.5:
				f.burn_tick = 0.0
				_hurt_foe(f, 3.0 * _dmg_mult())
				if not f.alive:
					continue
		f.mat.albedo_color = col
		var move := Vector3.ZERO
		if f.frozen <= 0.0 and dist < 24.0 and dist > 1.5:
			move = to_p.normalized() * 4.4
		if f.frozen <= 0.0:
			f.atk -= dt
			if dist < 1.9 and absf(ppos.y - pos.y) < 2.0 and f.atk <= 0.0:
				f.atk = 1.3
				hp -= 8.0
				_hurt_flash = 1.0
				pkb = to_p.normalized() * 7.0
		f.kb = f.kb.move_toward(Vector3.ZERO, 18.0 * dt)
		var step := (move + f.kb) * dt
		var np := pos + step
		if _gh(np.x, np.z) > WATER_Y - 0.9 and _ground(np.x, np.z, pos.y) - pos.y < 1.2:
			pos = np
		pos.y = _ground(pos.x, pos.z, pos.y + 1.0)
		f.node.position = pos
		if dist > 0.1:
			f.node.rotation.y = lerp_angle(f.node.rotation.y, atan2(-to_p.x, -to_p.z), 1.0 - exp(-8.0 * dt))
		var body := f.node.get_node("Body") as Node3D
		var bob := 1.0 + 0.06 * sin(f.phase * (10.0 if move.length() > 0 else 3.0))
		body.scale = Vector3(1.0 / sqrt(bob), 1.1 * bob, 1.0 / sqrt(bob))
		f.bar.scale.x = maxf(f.hp / f.max_hp, 0.001)
		f.bar.visible = f.hp < f.max_hp

# ------------------------------------------------------------------ platforms and beacons
func _update_plats(dt: float) -> void:
	for pl in _plats.duplicate():
		pl.ttl -= dt
		if pl.kind == "stone":
			var target := 1.0 if pl.ttl > 1.5 else 0.0
			pl.s = move_toward(pl.s, target, dt * (3.5 / 2.35))
			pl.top = pl.pos.y + 1.5 - 2.35 * (1.0 - pl.s)
			pl.node.position.y = pl.pos.y - 2.35 * (1.0 - pl.s)
			if pl.ttl <= 0.0 and pl.s <= 0.0:
				pl.node.queue_free()
				_plats.erase(pl)
		else:
			if pl.ttl < 3.0:
				pl.node.scale.y = maxf(pl.ttl / 3.0, 0.05)
				pl.node.position.y = WATER_Y - (1.0 - pl.node.scale.y) * 0.2
			if pl.ttl <= 0.0:
				pl.node.queue_free()
				_plats.erase(pl)

func _ignite_at(pos: Vector3, r: float) -> void:
	for b in _beacons:
		if not b["lit"] and (b["pos"] as Vector3).distance_to(pos) < r + 0.9:
			b["lit"] = true
			(b["flame"] as CPUParticles3D).emitting = true
			_lit_count += 1
			_burst(b["pos"], Color(1.0, 0.7, 0.3), 26, 4.0, 0.8, 0.12, Vector3(0, 1.0, 0))
			if _lit_count >= _beacons.size() and not _quest_done:
				_quest_done = true
				mana = max_mana
				hp = max_hp
				_gain_xp(150.0)
				_msg("All three beacons burn! The lake answers with a rush of power. (+150 xp)", 6.0)
			else:
				_msg("Beacon lit (%d of %d)." % [_lit_count, _beacons.size()], 2.5)

func _update_beacons(_dt: float) -> void:
	for b in _beacons:
		if b["lit"]:
			(b["light"] as OmniLight3D).light_energy = 2.4 + 0.5 * sin(_t * 13.0 + (b["pos"] as Vector3).x)

# ------------------------------------------------------------------ staff
func _update_staff(dt: float) -> void:
	_kick = move_toward(_kick, 0.0, dt * 5.0)
	var sway := sin(_t * 1.6) * 0.01
	var moving := pvel.length() > 1.0 and grounded
	var bob := sin(_t * 9.0) * 0.012 if moving else 0.0
	_staff.position = Vector3(0.42 + sway, -0.5 + bob + _kick * 0.03, -0.85 + _kick * 0.12)
	_staff.rotation_degrees = Vector3(-20 + _kick * 28.0, 0, -10)
	_staff_light.light_energy = 0.4 + 0.15 * sin(_t * 5.0) + _kick * 1.2

# ------------------------------------------------------------------ HUD
func _label(text: String, size: int, parent: Node, pos: Vector2, col: Color = Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.position = pos
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.05, 0.12))
	l.add_theme_constant_override("outline_size", 5)
	parent.add_child(l)
	return l

func _rect(parent: Node, pos: Vector2, size: Vector2, col: Color) -> ColorRect:
	var r := ColorRect.new()
	r.position = pos
	r.size = size
	r.color = col
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(r)
	return r

func _build_hud() -> void:
	_hud = CanvasLayer.new()
	_hud.layer = 10
	add_child(_hud)
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.add_child(root)
	# red flash when hurt
	_flash = _rect(root, Vector2.ZERO, Vector2(4000, 4000), Color(0.9, 0.1, 0.1, 0.0))
	# crosshair
	var cross := Control.new()
	cross.set_anchors_preset(Control.PRESET_CENTER)
	cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(cross)
	_rect(cross, Vector2(-3, -3), Vector2(6, 6), Color(0.05, 0.05, 0.1, 0.7))
	_rect(cross, Vector2(-2, -2), Vector2(4, 4), Color(1, 1, 1, 0.95))
	# bottom panel
	var bp := Control.new()
	bp.anchor_left = 0.5
	bp.anchor_right = 0.5
	bp.anchor_top = 1.0
	bp.anchor_bottom = 1.0
	bp.offset_left = -300
	bp.offset_right = 300
	bp.offset_top = -150
	bp.offset_bottom = -10
	bp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(bp)
	_desc_txt = _label("", 16, bp, Vector2(0, 0), Color(1, 0.96, 0.85))
	_rect(bp, Vector2(0, 28), Vector2(290, 18), Color(0.1, 0.04, 0.04, 0.75))
	_hp_fill = _rect(bp, Vector2(0, 28), Vector2(290, 18), Color(0.85, 0.2, 0.22))
	_hp_txt = _label("", 13, bp, Vector2(6, 26))
	# breath meter, shown above the bars only while you are short of air
	_breath_root = Control.new()
	_breath_root.position = Vector2(150, -24)
	_breath_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bp.add_child(_breath_root)
	_rect(_breath_root, Vector2(0, 0), Vector2(300, 14), Color(0.04, 0.1, 0.14, 0.78))
	_breath_fill = _rect(_breath_root, Vector2(0, 0), Vector2(300, 14), Color(0.45, 0.85, 0.95))
	_label("Breath", 12, _breath_root, Vector2(6, -3))
	_breath_root.visible = false
	_rect(bp, Vector2(310, 28), Vector2(290, 18), Color(0.04, 0.06, 0.12, 0.75))
	_mp_fill = _rect(bp, Vector2(310, 28), Vector2(290, 18), Color(0.25, 0.5, 0.95))
	_mp_txt = _label("", 13, bp, Vector2(316, 26))
	for i in SPELLS.size():
		var x := i * 102.0
		var sp: Dictionary = SPELLS[i]
		var col: Color = sp["col"]
		var border := _rect(bp, Vector2(x - 3, 52 - 3), Vector2(96, 66), Color(1, 1, 1, 0.95))
		_slot_bg.append(border)
		_rect(bp, Vector2(x, 52), Vector2(90, 60), Color(0.1, 0.09, 0.16, 0.9))
		_rect(bp, Vector2(x, 106), Vector2(90, 6), col)
		_label(str(i + 1), 14, bp, Vector2(x + 4, 50), Color(1, 0.9, 0.6))
		_label(sp["name"], 15, bp, Vector2(x + 6, 68))
		_slot_cost.append(_label("", 12, bp, Vector2(x + 6, 87), Color(0.7, 0.85, 1.0)))
		var cd := _rect(bp, Vector2(x, 52), Vector2(90, 0), Color(0, 0, 0, 0.62))
		_slot_cd.append(cd)
	_rect(bp, Vector2(0, 122), Vector2(600, 6), Color(0.05, 0.05, 0.1, 0.7))
	_xp_fill = _rect(bp, Vector2(0, 122), Vector2(0, 6), Color(0.9, 0.78, 0.3))
	_lvl_txt = _label("", 13, bp, Vector2(0, 124), Color(1, 0.92, 0.6))
	_msg_txt = _label("", 22, root, Vector2(0, 0), Color(1, 0.97, 0.88))
	_msg_txt.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_msg_txt.position = Vector2(0, 30)
	_msg_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_msg_txt.anchor_left = 0.0
	_msg_txt.anchor_right = 1.0
	_msg_txt.offset_left = 0
	_msg_txt.offset_right = 0
	_msg_txt.offset_top = 90
	# whorl purse, top right
	var pw := Control.new()
	pw.anchor_left = 1.0
	pw.anchor_right = 1.0
	pw.offset_left = -190
	pw.offset_right = -14
	pw.offset_top = 14
	pw.offset_bottom = 250
	pw.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(pw)
	_rect(pw, Vector2(0, 0), Vector2(176, 28 + 34 * WHORLS.size()), Color(0.08, 0.07, 0.14, 0.72))
	_label("Whorls", 15, pw, Vector2(10, 2), Color(1, 0.92, 0.7))
	for i in WHORLS.size():
		var y := 34.0 + 34.0 * i
		_whorl_icon(pw, i, Vector2(24, y), 12.0)
		_label(WHORLS[i]["name"], 14, pw, Vector2(44, y - 12))
		_inv_count.append(_label("", 16, pw, Vector2(146, y - 13), Color(1, 0.95, 0.7)))
	_prompt_txt = _label("", 20, root, Vector2(0, 0), Color(1, 0.95, 0.75))
	_prompt_txt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt_txt.anchor_left = 0.0
	_prompt_txt.anchor_right = 1.0
	_prompt_txt.anchor_top = 0.62
	_prompt_txt.anchor_bottom = 0.62
	_goal_txt = _label("", 17, root, Vector2(18, 16), Color(1, 0.88, 0.6))
	_label("WASD move   Shift run   Space jump (rises when swimming)   Ctrl dive   1-6 / wheel spell   Left click cast   E gather whorls   T day or dusk   Esc free mouse", 13, root, Vector2(18, 44), Color(1, 1, 1, 0.75))

func _msg(text: String, secs: float = 3.0) -> void:
	if _msg_txt:
		_msg_txt.text = text
	_msg_t = secs

func _update_breath(dt: float) -> void:
	if is_underwater():
		breath = maxf(breath - dt, 0.0)
		if breath <= 5.0 and not _breath_warned:
			_breath_warned = true
			_msg("Running out of air! Swim up to the surface.", 2.5)
		if breath <= 0.0:
			hp -= 7.0 * dt   # drowning
			_hurt_flash = maxf(_hurt_flash, 0.5)
	else:
		breath = minf(breath + 8.0 * dt, max_breath)
		if breath >= max_breath:
			_breath_warned = false

func _update_hud(dt: float) -> void:
	_breath_root.visible = breath < max_breath - 0.05
	_breath_fill.size.x = 300.0 * clampf(breath / max_breath, 0.0, 1.0)
	_breath_fill.color = Color(0.45, 0.85, 0.95) if breath > 5.0 else Color(0.95, 0.4, 0.35)
	_hp_fill.size.x = 290.0 * clampf(hp / max_hp, 0.0, 1.0)
	_hp_txt.text = "Health %d / %d" % [int(hp), int(max_hp)]
	_mp_fill.size.x = 290.0 * clampf(mana / max_mana, 0.0, 1.0)
	_mp_txt.text = "Mana %d / %d" % [int(mana), int(max_mana)]
	_xp_fill.size.x = 600.0 * clampf(xp / _xp_need(), 0.0, 1.0)
	_lvl_txt.text = "Magic level %d" % level
	for i in SPELLS.size():
		_slot_bg[i].visible = (i == spell)
		var sp: Dictionary = SPELLS[i]
		var frac := clampf(cds[i] / float(sp["cd"]), 0.0, 1.0)
		_slot_cd[i].size.y = 60.0 * frac
		if mana < float(sp["cost"]) or whorls[i] < int(WHORL_COST[i]):
			_slot_cd[i].size.y = maxf(_slot_cd[i].size.y, 60.0)
		_slot_cost[i].text = "%d mana  x%d" % [int(sp["cost"]), whorls[i]]
		_inv_count[i].text = "%d" % whorls[i]
	_goal_txt.text = "Light the beacons by the lake: %d / %d%s" % [_lit_count, _beacons.size(), "  (done!)" if _quest_done else ""]
	_hurt_flash = move_toward(_hurt_flash, 0.0, dt * 2.5)
	_flash.color.a = _hurt_flash * 0.35
	if _msg_t > 0.0:
		_msg_t -= dt
		if _msg_t <= 0.0:
			_msg_txt.text = ""

# ------------------------------------------------------------------ whorls
func _whorl_icon(parent: Node, i: int, pos: Vector2, r: float) -> void:
	var col: Color = WHORLS[i]["col"]
	var pts: PackedVector2Array
	match i:
		0: pts = PackedVector2Array([Vector2(0, -1.0), Vector2(0.55, 0.0), Vector2(0.6, 0.4), Vector2(0.3, 0.85), Vector2(0, 1.0), Vector2(-0.3, 0.85), Vector2(-0.6, 0.4), Vector2(-0.55, 0.0)])
		1: pts = PackedVector2Array([Vector2(0, -1), Vector2(0.7, -0.5), Vector2(0.7, 0.5), Vector2(0, 1), Vector2(-0.7, 0.5), Vector2(-0.7, -0.5)])
		2: pts = PackedVector2Array([Vector2(0.25, -1), Vector2(-0.5, 0.15), Vector2(-0.05, 0.15), Vector2(-0.25, 1), Vector2(0.5, -0.2), Vector2(0.05, -0.2)])
		3: pts = PackedVector2Array([Vector2(-0.7, -0.2), Vector2(-0.3, -0.75), Vector2(0.4, -0.7), Vector2(0.75, 0.0), Vector2(0.5, 0.7), Vector2(-0.4, 0.75)])
		4:
			var ring := PackedVector2Array()
			for k in 14:
				ring.append(Vector2(cos(k * TAU / 14.0), sin(k * TAU / 14.0)) * 0.8)
			ring.append(ring[0])
			var ln := Line2D.new()
			ln.points = ring
			ln.width = r * 0.55
			ln.default_color = col
			ln.position = pos
			ln.scale = Vector2(r, r)
			ln.width = 0.5
			parent.add_child(ln)
			return
		_:
			pts = PackedVector2Array()
			for k in 10:
				var rr := 1.0 if k % 2 == 0 else 0.5
				var a := -PI * 0.5 + k * TAU / 10.0
				pts.append(Vector2(cos(a), sin(a)) * rr)
	var back := Polygon2D.new()
	back.polygon = pts
	back.color = Color(0.05, 0.04, 0.1)
	back.position = pos
	back.scale = Vector2(r * 1.2, r * 1.2)
	parent.add_child(back)
	var poly := Polygon2D.new()
	poly.polygon = pts
	poly.color = col
	poly.position = pos
	poly.scale = Vector2(r, r)
	parent.add_child(poly)

func _gem_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = 0.35
	m.roughness = 0.25
	return m

## The 3D look of each whorl type: ember = flame drop, rime = hex crystal, storm = diamond,
## loam = lumpy stone, gale = spinning ring, bloom = flower of seeds.
func _whorl_model(i: int, sc: float) -> Node3D:
	var root := Node3D.new()
	var col: Color = WHORLS[i]["col"]
	var m := _gem_mat(col)
	match i:
		0:
			var b := SphereMesh.new()
			b.radius = 0.2 * sc
			b.height = 0.4 * sc
			_add_mesh(b, m, Vector3(0, 0.0, 0), root)
			var c := CylinderMesh.new()
			c.top_radius = 0.0
			c.bottom_radius = 0.17 * sc
			c.height = 0.5 * sc
			_add_mesh(c, m, Vector3(0, 0.32 * sc, 0), root)
		1:
			var c := CylinderMesh.new()
			c.radial_segments = 6
			c.rings = 1
			c.top_radius = 0.16 * sc
			c.bottom_radius = 0.2 * sc
			c.height = 0.6 * sc
			_add_mesh(c, m, Vector3.ZERO, root)
			var t := CylinderMesh.new()
			t.radial_segments = 6
			t.rings = 1
			t.top_radius = 0.0
			t.bottom_radius = 0.16 * sc
			t.height = 0.25 * sc
			_add_mesh(t, m, Vector3(0, 0.42 * sc, 0), root)
		2:
			var d := SphereMesh.new()
			d.radial_segments = 4
			d.rings = 2
			d.radius = 0.25 * sc
			d.height = 0.9 * sc
			_add_mesh(d, m, Vector3.ZERO, root)
		3:
			var b := BoxMesh.new()
			b.size = Vector3(0.38, 0.3, 0.34) * sc
			var mi := _add_mesh(b, m, Vector3.ZERO, root)
			mi.rotation_degrees = Vector3(18, 30, 12)
			var b2 := BoxMesh.new()
			b2.size = Vector3(0.22, 0.22, 0.2) * sc
			var m2 := _add_mesh(b2, m, Vector3(0.18 * sc, 0.17 * sc, 0.0), root)
			m2.rotation_degrees = Vector3(-10, 50, 28)
		4:
			var tm := TorusMesh.new()
			tm.inner_radius = 0.1 * sc
			tm.outer_radius = 0.3 * sc
			tm.rings = 14
			tm.ring_segments = 8
			var mi := _add_mesh(tm, m, Vector3.ZERO, root)
			mi.rotation_degrees = Vector3(90, 0, 0)
			var core := SphereMesh.new()
			core.radius = 0.07 * sc
			core.height = 0.14 * sc
			_add_mesh(core, m, Vector3.ZERO, root)
		_:
			var seed_m := SphereMesh.new()
			seed_m.radius = 0.11 * sc
			seed_m.height = 0.22 * sc
			for k in 5:
				var a := k * TAU / 5.0
				_add_mesh(seed_m, m, Vector3(cos(a), 0, sin(a)) * 0.2 * sc, root)
			var ctr := SphereMesh.new()
			ctr.radius = 0.13 * sc
			ctr.height = 0.26 * sc
			_add_mesh(ctr, _gem_mat(Color(1.0, 0.98, 0.8)), Vector3(0, 0.05 * sc, 0), root)
	return root

func _node_spot(i: int) -> Vector3:
	for k in 80:
		var x := _rng.randf_range(-40.0, 120.0)
		var z := _rng.randf_range(-30.0, 90.0)
		var h := _gh(x, z)
		if h < WATER_Y + 0.8:
			continue
		match i:
			1:   # lake shore: just above the waterline
				var a := _rng.randf() * TAU
				x = 55.0 + cos(a) * _rng.randf_range(58.0, 70.0)
				z = -60.0 + sin(a) * _rng.randf_range(58.0, 70.0)
				h = _gh(x, z)
				if h < WATER_Y + 0.5 or h > WATER_Y + 2.0:
					continue
			2, 4:   # high ground
				if h < 8.0 + (1.0 if i == 4 else 0.0):
					continue
			_:
				pass
		if Vector2(x - ppos.x, z - ppos.z).length() < 6.0:
			continue
		return Vector3(x, h, z)
	return Vector3(20.0 + i * 8.0, _gh(20.0 + i * 8.0, 40.0), 40.0)

func _build_nodes() -> void:
	var counts := [4, 4, 3, 4, 3, 4]
	for i in WHORLS.size():
		for k in counts[i]:
			_make_node(i, _node_spot(i))

func _make_node(i: int, pos: Vector3) -> void:
	var col: Color = WHORLS[i]["col"]
	var root := Node3D.new()
	root.position = pos
	add_child(root)
	var stone := _rock_mat(Color(0.45, 0.43, 0.42), Color(0.62, 0.58, 0.55), Color(0.34, 0.32, 0.34), 0.2, 0.0, 0.9)
	_rock(Vector3(1.5, 0.6, 1.4), Vector3(0, 0.15, 0), stone, _rng.randf() * 60.0, 0.1, _rng.randf() * TAU, root)
	var crystals := Node3D.new()
	crystals.position = Vector3(0, 0.95, 0)
	root.add_child(crystals)
	var offs := [Vector3(0, 0.1, 0), Vector3(0.45, -0.15, 0.1), Vector3(-0.35, -0.1, -0.25)]
	for k in 3:
		var g := _whorl_model(i, 1.5 if k == 0 else 1.0)
		g.position = offs[k]
		crystals.add_child(g)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 1.2, 0)
	light.light_color = col
	light.light_energy = 0.6
	light.omni_range = 6.0
	root.add_child(light)
	var motes := CPUParticles3D.new()
	motes.position = Vector3(0, 0.8, 0)
	motes.amount = 10
	motes.lifetime = 2.5
	motes.direction = Vector3.UP
	motes.spread = 60.0
	motes.initial_velocity_min = 0.2
	motes.initial_velocity_max = 0.5
	motes.gravity = Vector3.ZERO
	var ms := SphereMesh.new()
	ms.radius = 0.04
	ms.height = 0.08
	ms.radial_segments = 6
	ms.rings = 3
	ms.material = _fx_mat(col)
	motes.mesh = ms
	root.add_child(motes)
	_nodes.append({"type": i, "pos": pos, "root": root, "crystals": crystals, "light": light, "motes": motes, "regrow": 0.0, "ph": _rng.randf() * TAU})

func _give_whorl(i: int, n: int, at: Vector3) -> void:
	whorls[i] += n
	var lb := Label3D.new()
	lb.text = "+%d %s" % [n, WHORLS[i]["name"]]
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.no_depth_test = true
	lb.pixel_size = 0.01
	lb.font_size = 48
	lb.outline_size = 12
	lb.outline_modulate = Color(0.06, 0.04, 0.12)
	lb.modulate = WHORLS[i]["col"]
	lb.position = at + Vector3(0, 1.8, 0)
	add_child(lb)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(lb, "position:y", lb.position.y + 1.0, 1.2)
	tw.tween_property(lb, "modulate:a", 0.0, 0.8).set_delay(0.6)
	tw.chain().tween_callback(lb.queue_free)

func _nearest_node() -> Dictionary:
	var best := {}
	var bd := 3.6
	for n in _nodes:
		if float(n["regrow"]) > 0.0:
			continue
		var d := ((n["pos"] as Vector3) - ppos).length()
		if d < bd:
			bd = d
			best = n
	return best

func _gather() -> void:
	var n := _nearest_node()
	if n.is_empty():
		return
	var i: int = n["type"]
	var amount := 2 + _rng.randi() % 3
	_give_whorl(i, amount, n["pos"])
	_burst((n["pos"] as Vector3) + Vector3(0, 1.0, 0), WHORLS[i]["col"], 24, 3.0, 0.7, 0.08, Vector3(0, 1.0, 0))
	n["regrow"] = NODE_REGROW
	_kick = 0.6
	_gain_xp(6.0)

func _update_nodes(dt: float) -> void:
	for n in _nodes:
		var cr: Node3D = n["crystals"]
		var ready: bool = float(n["regrow"]) <= 0.0
		if not ready:
			n["regrow"] = float(n["regrow"]) - dt
			ready = float(n["regrow"]) <= 0.0
		var target := 1.0 if ready else 0.25
		cr.scale = cr.scale.lerp(Vector3.ONE * target, 1.0 - exp(-4.0 * dt))
		cr.rotation.y += dt * (0.8 if ready else 0.2)
		cr.position.y = 0.95 + sin(_t * 1.6 + float(n["ph"])) * 0.07
		(n["light"] as OmniLight3D).light_energy = lerpf((n["light"] as OmniLight3D).light_energy, 0.6 if ready else 0.05, 1.0 - exp(-3.0 * dt))
		(n["motes"] as CPUParticles3D).emitting = ready
	var near := _nearest_node()
	if near.is_empty():
		_prompt_txt.text = ""
	else:
		_prompt_txt.text = "Press E to gather %s" % WHORLS[int(near["type"])]["plural"]
