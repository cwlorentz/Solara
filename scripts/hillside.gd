@tool
class_name Hillside
extends Node3D
# The starting district: a terraced hill town. Four stacked terraces rise from the
# ground, each reached by a ramp from the one below. Cream houses with terracotta
# roofs, domes and solar panels line the lanes, with garden pockets between them.
# A skybridge links the top terrace to a tower, and a columned temple crowns the summit.
#
# Layout: terrace k has a half-width H[k] and its top is Y(k) high. The ring of walkway
# around terrace k (between H[k+1] and H[k]) is the street of that level.
# "Side" 0..3 means the +Z, +X, -Z, -X edge. Along a side, `s` runs along the edge,
# `d` is the distance out from the middle.

const H: Array[float] = [42.0, 34.0, 26.0, 17.0, 8.0]
const RISE := 5.0
const GROUND := 0.14
const RAMP_LEN := 17.0
const RAMP_W := 3.5
const LAND_W := 5.0
const HOUSE_D := 3.8
const BRIDGE_X := 11.0
const NORMALS: Array[Vector3] = [Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 0, -1), Vector3(-1, 0, 0)]

@export var seed_value: int = 5

var _body: StaticBody3D
var _rng := RandomNumberGenerator.new()
var _wall: Material
var _paving: Material
var _cream: Material
var _terra: Material
var _blue: Material
var _dark: Material
var _glass: Material
var _wood: Material
var _panel: Material

func _ready() -> void:
	_rng.seed = seed_value
	_make_materials()
	_body = StaticBody3D.new()
	_body.name = "Solid"
	add_child(_body)
	_build_terraces()
	for k in range(1, 5):
		_build_parapets(k)
		_build_ramp(k)
	_build_houses()
	_build_lamps()
	_build_summit()
	_build_bridge_and_tower()

func _make_materials() -> void:
	_wall = Toon.surface("worn_mossy_plasterwall", Color(0.9, 0.84, 0.72), 0.8, 0.1, 0.0, 1.0, 0.0)
	_paving = Toon.surface("patterned_paving", Color(0.85, 0.79, 0.68), 0.7, 0.2, 0.0, 1.0, 0.0)
	_cream = Toon.material(Color(0.8, 0.75, 0.65), 0.06)
	_terra = Toon.material(Color(0.78, 0.38, 0.24), 0.06)
	_blue = Toon.material(Color(0.2, 0.5, 0.8), 0.06)
	_dark = Toon.material(Color(0.25, 0.27, 0.34), 0.04)
	_glass = Toon.material(Color(0.35, 0.6, 0.8), 0.04)
	_wood = Toon.material(Color(0.5, 0.33, 0.2), 0.05)
	_panel = Toon.material(Color(0.1, 0.2, 0.45), 0.03)

# --- small helpers -----------------------------------------------------------

func _y(k: int) -> float:
	return GROUND + RISE * k

func _tangent(i: int) -> Vector3:
	return Vector3.UP.cross(NORMALS[i])

func _pos(i: int, s: float, d: float, y: float) -> Vector3:
	return _tangent(i) * s + NORMALS[i] * d + Vector3(0, y, 0)

func _side_basis(i: int) -> Basis:
	return Basis(_tangent(i), Vector3.UP, NORMALS[i])

func _mesh(parent: Node3D, size: Vector3, xf: Transform3D, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.transform = xf
	parent.add_child(mi)
	return mi

func _solid(size: Vector3, xf: Transform3D) -> void:
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.transform = xf
	_body.add_child(cs)

func _block(size: Vector3, xf: Transform3D, mat: Material, solid: bool = true) -> void:
	_mesh(self, size, xf, mat)
	if solid:
		_solid(size, xf)

func _at(p: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY, p)

func _round(parent: Node3D, mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _column(parent: Node3D, pos: Vector3, height: float, radius: float = 0.28) -> void:
	var cm := CylinderMesh.new()
	cm.top_radius = radius * 0.85
	cm.bottom_radius = radius
	cm.height = height
	cm.radial_segments = 12
	_round(parent, cm, pos + Vector3(0, height * 0.5, 0), _cream)
	var cap := BoxMesh.new()
	cap.size = Vector3(radius * 2.6, 0.18, radius * 2.6)
	_round(parent, cap, pos + Vector3(0, height + 0.09, 0), _cream)

# --- terraces ----------------------------------------------------------------

func _build_terraces() -> void:
	var trim := Toon.material(Color(0.8, 0.74, 0.62), 0.05)
	var niche := Toon.material(Color(0.2, 0.42, 0.62), 0.04)
	for k in range(1, 5):
		var hh: float = H[k]
		var rise := _y(k) - _y(k - 1)
		for i in 4:
			var s := -hh + 3.0
			while s < hh - 2.0:
				# Pilasters with arched blue niches between them, and a cornice on top.
				_mesh(self, Vector3(0.7, rise, 0.35), Transform3D(_side_basis(i), _pos(i, s, hh + 0.17, _y(k - 1) + rise * 0.5)), trim)
				_mesh(self, Vector3(2.4, 2.4, 0.1), Transform3D(_side_basis(i), _pos(i, s + 2.5, hh + 0.04, _y(k - 1) + 1.4)), niche)
				_mesh(self, Vector3(2.4, 0.1, 0.1), Transform3D(_side_basis(i), _pos(i, s + 2.5, hh + 0.06, _y(k - 1) + 2.65)), trim)
				s += 5.0
			_mesh(self, Vector3(hh * 2.0 + 0.6, 0.35, 0.7), Transform3D(_side_basis(i), _pos(i, 0.0, hh + 0.2, _y(k) - 0.17)), trim)
	for k in range(1, 5):
		var h: float = H[k]
		var top := _y(k)
		_block(Vector3(h * 2.0, top, h * 2.0), _at(Vector3(0, top * 0.5, 0)), _wall)
		_block(Vector3(h * 2.0, 0.02, h * 2.0), _at(Vector3(0, top + 0.01, 0)), _paving, false)

# A low wall segment along side i between tangent positions a and b, at distance d.
func _rail(i: int, a: float, b: float, d: float, base_y: float, height: float = 0.9) -> void:
	var mid := (a + b) * 0.5
	var xf := Transform3D(_side_basis(i), _pos(i, mid, d, base_y + height * 0.5))
	_mesh(self, Vector3(b - a, height, 0.3), xf, _cream)

func _build_parapets(k: int) -> void:
	var h: float = H[k]
	var top := _y(k)
	var ramp_side := (k - 1) % 4
	for i in 4:
		var a := -h
		var b := h
		if i == ramp_side:
			b = h - 3.0
		if k == 3 and i == 2:
			# Gap for the skybridge: world x = -s on this side, bridge at BRIDGE_X.
			var gs := -BRIDGE_X
			_rail(i, a, gs - 2.4, h - 0.15, top)
			_rail(i, gs + 2.4, b, h - 0.15, top)
		else:
			_rail(i, a, b, h - 0.15, top)

# --- ramps and landings ---------------------------------------------------------

func _build_ramp(k: int) -> void:
	var i := (k - 1) % 4
	var h: float = H[k]
	var s1 := h - 3.0
	var s0 := s1 - RAMP_LEN
	var d := h + RAMP_W * 0.5
	var p0 := _pos(i, s0, d, _y(k - 1))
	var p1 := _pos(i, s1, d, _y(k))
	var xa := (p1 - p0).normalized()
	var za: Vector3 = NORMALS[i]
	var ya := za.cross(xa)
	var length := p0.distance_to(p1)
	var basis := Basis(xa, ya, za)
	var xf := Transform3D(basis, (p0 + p1) * 0.5 - ya * 0.2)
	_block(Vector3(length, 0.4, RAMP_W), xf, _paving)
	# Low kerb on the open side, with a night-time neon strip on top.
	var kerb_xf := Transform3D(basis, (p0 + p1) * 0.5 + za * (RAMP_W * 0.5 - 0.1) + ya * 0.3)
	_mesh(self, Vector3(length, 0.6, 0.2), kerb_xf, _cream)
	var strip_xf := Transform3D(basis, (p0 + p1) * 0.5 + za * (RAMP_W * 0.5 - 0.1) + ya * 0.62)
	_mesh(self, Vector3(length, 0.06, 0.12), strip_xf, Toon.glow(Color(1.0, 0.7, 0.3), 3.0))
	# Landing at the top, flush with the terrace above.
	var lh: float = H[k - 1]
	var land_len := lh - s1
	var base := _y(k - 1)
	var rise := _y(k) - base
	var lxf := Transform3D(_side_basis(i), _pos(i, (s1 + lh) * 0.5, h + LAND_W * 0.5, base + rise * 0.5))
	_block(Vector3(land_len, rise, LAND_W), lxf, _wall)
	var slab := Transform3D(_side_basis(i), _pos(i, (s1 + lh) * 0.5, h + LAND_W * 0.5, _y(k) + 0.01))
	_mesh(self, Vector3(land_len, 0.02, LAND_W), slab, _paving)
	_rail(i, s1, lh, h + LAND_W - 0.15, _y(k))
	var end_xf := Transform3D(_side_basis(i), _pos(i, lh - 0.15, h + LAND_W * 0.5, _y(k) + 0.45))
	_mesh(self, Vector3(0.3, 0.9, LAND_W), end_xf, _cream)
	# Gate at the foot of the ramp: two columns and a beam with a solar canopy.
	var gs := s0 + 0.6
	var g_in := _pos(i, gs, h + 0.5, _y(k - 1))
	var g_out := _pos(i, gs, h + RAMP_W - 0.5, _y(k - 1))
	_column(self, g_in, 4.2)
	_column(self, g_out, 4.2)
	var beam_xf := Transform3D(_side_basis(i), _pos(i, gs, h + RAMP_W * 0.5, _y(k - 1) + 4.5))
	_mesh(self, Vector3(0.7, 0.45, RAMP_W + 0.6), beam_xf, _terra)
	var canopy := Transform3D(_side_basis(i) * Basis(Vector3(1, 0, 0), -0.18), _pos(i, gs, h + RAMP_W * 0.5, _y(k - 1) + 4.95))
	_mesh(self, Vector3(2.6, 0.1, RAMP_W + 1.4), canopy, _panel)

# --- houses and garden pockets --------------------------------------------------

func _build_houses() -> void:
	for r in range(0, 4):
		for i in 4:
			if i == r % 4:
				continue
			if r == 0 and i != 1 and i != 3:
				continue
			var wall_d: float = H[r + 1]
			var s := -(wall_d - 1.0)
			var s_end := wall_d - 1.0
			while s < s_end - 4.0:
				var w := _rng.randf_range(5.0, 8.5)
				if s + w > s_end:
					w = s_end - s
				if _rng.randf() < 0.3:
					_pocket(i, r, s + w * 0.5, w)
					s += w + 0.3
				else:
					_house(i, r, s + w * 0.5, w)
					s += w + _rng.randf_range(1.2, 2.2)

func _house(i: int, r: int, s: float, w: float) -> void:
	var wall_d: float = H[r + 1]
	var floor_y := _y(r)
	var height := _rng.randf_range(3.2, 4.5)
	var node := Node3D.new()
	node.transform = Transform3D(_side_basis(i), _pos(i, s, wall_d + HOUSE_D * 0.5, floor_y))
	add_child(node)
	var size := Vector3(w, height, HOUSE_D)
	var tints: Array[Color] = [Color(0.82, 0.77, 0.69), Color(0.83, 0.83, 0.80), Color(0.79, 0.71, 0.57), Color(0.71, 0.77, 0.79), Color(0.80, 0.65, 0.53)]
	var tint: Color = tints[_rng.randi() % 5]
	var mat := Toon.wall_material(tint, size, Color(1.0, 0.85, 0.5), Color(0.5, 0.9, 1.0), _rng.randf() * 50.0, 0.0, true, 3, 0.05)
	_mesh(node, size, Transform3D(Basis.IDENTITY, Vector3(0, height * 0.5, 0)), mat)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	cs.position = Vector3(0, height * 0.5, 0)
	var sb := StaticBody3D.new()
	sb.add_child(cs)
	node.add_child(sb)
	var front := HOUSE_D * 0.5
	# Blue door and a shop awning on the lane side.
	_mesh(node, Vector3(1.0, 2.0, 0.12), Transform3D(Basis.IDENTITY, Vector3(-w * 0.25, 1.0, front + 0.03)), _blue)
	var awns: Array[Color] = [Color(0.85, 0.35, 0.25), Color(0.25, 0.55, 0.8), Color(0.95, 0.75, 0.25), Color(0.3, 0.65, 0.45)]
	var awn_col: Color = awns[_rng.randi() % 4]
	_mesh(node, Vector3(w * 0.45, 0.1, 1.2), Transform3D(Basis(Vector3(1, 0, 0), 0.35), Vector3(w * 0.2, 2.45, front + 0.6)), Toon.material(awn_col, 0.04))
	# A sign that glows at night.
	_mesh(node, Vector3(1.6, 0.4, 0.08), Transform3D(Basis.IDENTITY, Vector3(w * 0.2, 3.0, front + 0.06)), Toon.glow(Color(0.2, 1.0, 0.85) if _rng.randf() < 0.5 else Color(1.0, 0.6, 0.25), 2.5))
	# Roof.
	var variant := _rng.randi() % 3
	if variant == 0:
		_mesh(node, Vector3(w + 0.3, 0.25, HOUSE_D + 0.3), Transform3D(Basis.IDENTITY, Vector3(0, height + 0.12, 0)), _cream)
		for p in 2:
			var px := -w * 0.22 + p * w * 0.44
			_mesh(node, Vector3(w * 0.36, 0.08, 1.6), Transform3D(Basis(Vector3(1, 0, 0), -0.45), Vector3(px, height + 0.55, 0)), _panel)
	elif variant == 1:
		var prism := PrismMesh.new()
		prism.size = Vector3(HOUSE_D + 0.7, 1.4, w + 0.5)
		var rm := MeshInstance3D.new()
		rm.mesh = prism
		rm.material_override = _terra
		rm.position = Vector3(0, height + 0.7, 0)
		rm.rotation.y = PI * 0.5
		node.add_child(rm)
	else:
		_mesh(node, Vector3(w + 0.3, 0.25, HOUSE_D + 0.3), Transform3D(Basis.IDENTITY, Vector3(0, height + 0.12, 0)), _cream)
		var sm := SphereMesh.new()
		sm.radius = minf(w, HOUSE_D) * 0.36
		sm.height = sm.radius * 1.6
		_round(node, sm, Vector3(0, height + 0.25, 0), _blue)
	if _rng.randf() < 0.55:
		Greenery.bush(node, Vector3(w * 0.38, 0, front + 0.5), 0.5, _rng.randi() % 1000)
	if _rng.randf() < 0.5:
		Greenery.vine(node, Vector3(-w * 0.4, height, front + 0.1), minf(height - 0.5, 2.5), Vector3(0, 0, 1), _rng.randi() % 1000)

# A real garden bed set back from the walkway, with a kerb, grass, a tree and a bench.
func _pocket(i: int, r: int, s: float, w: float) -> void:
	var wall_d: float = H[r + 1]
	var floor_y := _y(r)
	var node := Node3D.new()
	node.transform = Transform3D(_side_basis(i), _pos(i, s, wall_d + HOUSE_D * 0.5, floor_y))
	add_child(node)
	var kerb := Toon.material(Color(0.78, 0.74, 0.66), 0.04)
	_mesh(node, Vector3(w, 0.22, HOUSE_D), Transform3D(Basis.IDENTITY, Vector3(0, 0.11, 0)), kerb)
	var lawn := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(w - 0.4, 0.1, HOUSE_D - 0.4)
	lawn.mesh = bm
	lawn.material_override = Toon.surface("leafy_grass", Color(0.45, 0.62, 0.28), 0.5, 0.35, 0.0, 1.0, 0.0)
	lawn.position = Vector3(0, 0.25, 0)
	node.add_child(lawn)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, 0.22, HOUSE_D)
	cs.shape = bs
	cs.position = Vector3(0, 0.11, 0)
	var sb := StaticBody3D.new()
	sb.add_child(cs)
	node.add_child(sb)
	Greenery.grass(node, Vector3(0, 0.3, 0), Vector2(w - 0.8, HOUSE_D - 0.8), _rng.randi() % 1000, 3.0)
	Greenery.tree(node, Vector3(0, 0.3, -0.5), 3.0, 1.5, _rng.randi() % 1000)
	_mesh(node, Vector3(1.6, 0.12, 0.45), Transform3D(Basis.IDENTITY, Vector3(w * 0.3, 0.7, 0.9)), _wood)

func _build_lamps() -> void:
	# Lantern posts along the outer edge of each walkway ring.
	for r in range(0, 4):
		var out: float = H[r] - 1.0 if r > 0 else H[1] + 6.0
		var half: float = H[r] - 2.0 if r > 0 else H[1] + 4.0
		var step := 11.0
		for i in 4:
			if i == r % 4 and r > 0:
				continue
			var s := -half + 3.0
			while s < half - 2.0:
				var p := _pos(i, s, out, _y(r))
				var post := Transform3D(Basis.IDENTITY, p + Vector3(0, 1.3, 0))
				_mesh(self, Vector3(0.14, 2.6, 0.14), post, _dark)
				_mesh(self, Vector3(0.4, 0.4, 0.4), _at(p + Vector3(0, 2.8, 0)), Toon.glow(Color(1.0, 0.8, 0.45), 3.0))
				s += step

# --- summit temple -----------------------------------------------------------------

func _build_summit() -> void:
	var y := _y(4)
	var node := Node3D.new()
	node.position = Vector3(0, y, 0)
	add_child(node)
	var base := CylinderMesh.new()
	base.top_radius = 5.2
	base.bottom_radius = 5.4
	base.height = 0.35
	_round(node, base, Vector3(0, 0.17, 0), _cream)
	var base_shape := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 5.3
	cyl.height = 0.35
	base_shape.shape = cyl
	base_shape.position = Vector3(0, y + 0.17, 0)
	_body.add_child(base_shape)
	for c in 10:
		var a := TAU * c / 10.0
		_column(node, Vector3(cos(a) * 4.5, 0.35, sin(a) * 4.5), 3.6, 0.3)
	var ring := CylinderMesh.new()
	ring.top_radius = 5.0
	ring.bottom_radius = 5.0
	ring.height = 0.45
	_round(node, ring, Vector3(0, 4.35, 0), _cream)
	var dome := SphereMesh.new()
	dome.radius = 3.9
	dome.height = 6.0
	_round(node, dome, Vector3(0, 4.6, 0), _blue)
	var spire := CylinderMesh.new()
	spire.top_radius = 0.04
	spire.bottom_radius = 0.18
	spire.height = 2.5
	_round(node, spire, Vector3(0, 8.9, 0), _cream)
	_round(node, SphereMesh.new(), Vector3(0, 10.2, 0), Toon.glow(Color(1.0, 0.8, 0.4), 3.0)).scale = Vector3(0.35, 0.35, 0.35)
	# A turbine and solar canopy in the corners, powering the hill.
	var wt := WindTurbine.new()
	wt.height = 11.0
	wt.blade_length = 4.2
	wt.position = Vector3(6.2, 0, 6.2)
	node.add_child(wt)
	var sp := Transform3D(Basis(Vector3(1, 0, 0), -0.4), Vector3(-6.0, 1.6, -5.8))
	_mesh(node, Vector3(3.0, 0.1, 2.0), sp, _panel)
	_mesh(node, Vector3(0.12, 1.5, 0.12), _at(Vector3(-6.0, 0.8, -5.5)), _dark)

# --- skybridge and tower -----------------------------------------------------------------

func _build_bridge_and_tower() -> void:
	var deck_y := _y(3)
	var z_from := -H[3]
	var z_to := -31.0
	var len := absf(z_to - z_from)
	var mid := (z_from + z_to) * 0.5
	_block(Vector3(4.0, 0.4, len), _at(Vector3(BRIDGE_X, deck_y - 0.2, mid)), _paving)
	for sx in [-1.0, 1.0]:
		_mesh(self, Vector3(0.2, 1.0, len), _at(Vector3(BRIDGE_X + sx * 1.9, deck_y + 0.5, mid)), _cream)
		_mesh(self, Vector3(0.1, 0.07, len), _at(Vector3(BRIDGE_X + sx * 1.9, deck_y + 1.03, mid)), Toon.glow(Color(0.2, 1.0, 0.85), 3.0))
		# Arched trusses under the deck.
		_mesh(self, Vector3(0.3, 0.9, len), _at(Vector3(BRIDGE_X + sx * 1.6, deck_y - 0.7, mid)), _terra)
	# Cable-stayed masts for a more engineered look.
	for zz in [z_from - 3.0, z_to + 3.0]:
		_mesh(self, Vector3(0.3, 4.5, 0.3), _at(Vector3(BRIDGE_X - 1.9, deck_y + 2.2, zz)), _dark)
	# Tower with a lookout platform where the bridge lands.
	var tx := BRIDGE_X
	var tz := -40.0
	var tsize := Vector3(10.0, 30.0, 10.0)
	_make_tower(Vector3(tx, 0, tz), tsize, 0)
	_block(Vector3(10.0, 0.5, 4.2), _at(Vector3(tx, deck_y - 0.25, -33.1)), _paving)
	_rail_world(Vector3(tx - 4.9, deck_y, -33.1), Vector3(0.2, 1.0, 4.2))
	_rail_world(Vector3(tx + 4.9, deck_y, -33.1), Vector3(0.2, 1.0, 4.2))
	_rail_world(Vector3(tx, deck_y, -31.1), Vector3(10.0, 1.0, 0.2))
	Greenery.tree(self, Vector3(tx - 3.0, deck_y, -33.5), 3.0, 1.4, 77)
	for sx in [-1.0, 1.0]:
		_mesh(self, Vector3(0.3, 4.0, 0.3), Transform3D(Basis(Vector3(1, 0, 0), 0.7), Vector3(tx + sx * 4.5, deck_y - 2.0, -33.8)), _dark)
	# Two more towers flanking it, for skyline.
	_make_tower(Vector3(-22.0, 0, -40.0), Vector3(10.0, 24.0, 10.0), 1)
	_make_tower(Vector3(38.0, 0, -40.0), Vector3(10.0, 20.0, 10.0), 2)

func _rail_world(pos: Vector3, size: Vector3) -> void:
	_mesh(self, size, _at(pos + Vector3(0, size.y * 0.5, 0)), _cream)

func _make_tower(base: Vector3, size: Vector3, seed_i: int) -> void:
	var tints: Array[Color] = [Color(0.82, 0.79, 0.72), Color(0.76, 0.80, 0.82), Color(0.82, 0.73, 0.62)]
	var tint: Color = tints[seed_i % 3]
	var mat := Toon.wall_material(tint, size, Color(1.0, 0.85, 0.5), Color(0.5, 0.9, 1.0), 10.0 + seed_i, 0.0, true, 3, 0.1)
	_block(size, _at(base + Vector3(0, size.y * 0.5, 0)), mat)
	# Setback crown with a roof garden and solar petals.
	var crown := Vector3(size.x * 0.7, 3.0, size.z * 0.7)
	_block(crown, _at(base + Vector3(0, size.y + 1.5, 0)), _wall)
	var top := base + Vector3(0, size.y + 3.0, 0)
	var lawn := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(crown.x, 0.15, crown.z)
	lawn.mesh = bm
	lawn.material_override = Toon.surface("leafy_grass", Color(0.45, 0.62, 0.28), 0.5, 0.35, 0.0, 1.0, 0.0)
	lawn.position = top + Vector3(0, 0.07, 0)
	add_child(lawn)
	Greenery.tree(self, top + Vector3(1.0, 0.1, 1.0), 3.0, 1.6, 31 + seed_i)
	for p in 4:
		var a := TAU * p / 4.0 + PI * 0.25
		var xf := Transform3D(Basis(Vector3.UP, a) * Basis(Vector3(1, 0, 0), -0.5), top + Vector3(cos(a) * 2.8, 1.4, sin(a) * 2.8))
		_mesh(self, Vector3(2.2, 0.08, 2.6), xf, _panel)
	# Planter bands and neon corner strips.
	for band in range(1, int(size.y / 6.0)):
		var by := band * 6.0
		_mesh(self, Vector3(size.x + 0.8, 0.4, 1.0), _at(base + Vector3(0, by, size.z * 0.5 + 0.4)), _cream)
		Greenery.bush(self, base + Vector3(-2.5, by + 0.2, size.z * 0.5 + 0.4), 0.6, seed_i * 10 + band)
		Greenery.bush(self, base + Vector3(2.0, by + 0.2, size.z * 0.5 + 0.4), 0.6, seed_i * 10 + band + 5)
	for sx in [-1.0, 1.0]:
		_mesh(self, Vector3(0.2, size.y, 0.2), _at(base + Vector3(sx * size.x * 0.5, size.y * 0.5, size.z * 0.5)), Toon.glow(Color(0.2, 1.0, 0.85), 3.0))
