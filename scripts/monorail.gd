@tool
class_name Monorail
extends Node3D
# An elevated rail loop with a train that circles it forever.
# The loop is a rounded square. Half Size is the distance from the middle to each side
# (it should run along roads), Height is how high the track sits.

@export var half_size: float = 44.0:
	set(value):
		half_size = value
		_rebuild()
@export var height: float = 16.0:
	set(value):
		height = value
		_rebuild()
@export var corner_radius: float = 10.0:
	set(value):
		corner_radius = value
		_rebuild()
@export var cars: int = 3:
	set(value):
		cars = value
		_rebuild()
@export var speed: float = 14.0
@export var glow_color: Color = Color(0.1, 1.0, 0.8):
	set(value):
		glow_color = value
		_rebuild()

const CAR_LENGTH := 9.0
const CAR_GAP := 1.0

var _pts: PackedVector3Array = PackedVector3Array()
var _cum: PackedFloat32Array = PackedFloat32Array()
var _total := 0.0
var _train: Array[Node3D] = []
var _dist := 0.0

func _ready() -> void:
	_rebuild()

func _build_path() -> void:
	_pts = PackedVector3Array()
	var h := half_size
	var r := minf(corner_radius, h * 0.5)
	# Corner arcs, going around counter-clockwise when seen from above.
	var corners := [
		[Vector3(h - r, 0, -h + r), -PI * 0.5],
		[Vector3(h - r, 0, h - r), 0.0],
		[Vector3(-h + r, 0, h - r), PI * 0.5],
		[Vector3(-h + r, 0, -h + r), PI],
	]
	for k in range(4):
		var cc: Vector3 = corners[k][0]
		var a0: float = corners[k][1]
		for i in range(9):
			var a := a0 + (PI * 0.5) * float(i) / 8.0
			_pts.append(Vector3(cc.x + cos(a) * r, height, cc.z + sin(a) * r))
		# Straight run to the next corner, sampled every ~4 m.
		var nxt: Vector3 = corners[(k + 1) % 4][0]
		var next_a: float = corners[(k + 1) % 4][1]
		var end_pt := Vector3(nxt.x + cos(next_a) * r, height, nxt.z + sin(next_a) * r)
		var start_pt: Vector3 = _pts[_pts.size() - 1]
		var seg := int(start_pt.distance_to(end_pt) / 4.0)
		for i in range(1, seg):
			_pts.append(start_pt.lerp(end_pt, float(i) / seg))
	_pts.append(_pts[0])
	_cum = PackedFloat32Array()
	_cum.append(0.0)
	for i in range(1, _pts.size()):
		_cum.append(_cum[i - 1] + _pts[i].distance_to(_pts[i - 1]))
	_total = _cum[_cum.size() - 1]

func _sample(dist: float) -> Transform3D:
	var d := fposmod(dist, _total)
	var lo := 0
	var hi := _cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) / 2
		if _cum[mid] <= d:
			lo = mid
		else:
			hi = mid
	var a := _pts[lo]
	var b := _pts[hi]
	var t := (d - _cum[lo]) / maxf(_cum[hi] - _cum[lo], 0.0001)
	var p := a.lerp(b, t)
	var dir := (b - a).normalized()
	return Transform3D(Basis.looking_at(dir, Vector3.UP), p)

func _rebuild() -> void:
	if not is_node_ready():
		return
	for c in get_children():
		remove_child(c)
		c.free()
	_train.clear()
	_build_path()

	var beam_mat := Toon.material(Color(0.62, 0.7, 0.8), 0.08)
	var glow := Toon.glow(glow_color, 2.0)
	# Track beam segments with glowing side strips.
	for i in range(_pts.size() - 1):
		var a := _pts[i]
		var b := _pts[i + 1]
		var seg_len := a.distance_to(b)
		if seg_len < 0.01:
			continue
		var xf := Transform3D(Basis.looking_at((b - a).normalized(), Vector3.UP), (a + b) * 0.5)
		_beam(xf, Vector3(2.6, 0.9, seg_len + 0.1), Vector3.ZERO, beam_mat)
		_beam(xf, Vector3(0.12, 0.12, seg_len + 0.1), Vector3(1.25, 0.5, 0), glow)
		_beam(xf, Vector3(0.12, 0.12, seg_len + 0.1), Vector3(-1.25, 0.5, 0), glow)

	# Pylons down the middle of the road, every ~24 m.
	var step := maxi(int(24.0 / 4.0), 1)
	for i in range(0, _pts.size() - 1, step):
		var p := _pts[i]
		var col := StaticBody3D.new()
		col.position = Vector3(p.x, 0, p.z)
		add_child(col)
		var shape := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(1.4, height, 1.4)
		shape.shape = bs
		shape.position = Vector3(0, height * 0.5, 0)
		col.add_child(shape)
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(1.4, height - 0.5, 1.4)
		mi.mesh = bm
		mi.material_override = beam_mat
		mi.position = Vector3(0, (height - 0.5) * 0.5, 0)
		col.add_child(mi)
		Greenery.vine(col, Vector3(0, height - 1.0, 0.7), height * 0.6, Vector3(0, 0, 1), i)

	# The train.
	for c in range(cars):
		var car := Node3D.new()
		add_child(car)
		var body := MeshInstance3D.new()
		var cm := BoxMesh.new()
		cm.size = Vector3(2.8, 2.6, CAR_LENGTH)
		body.mesh = cm
		body.material_override = Toon.material(Color(0.92, 0.96, 0.98), 0.07)
		body.position = Vector3(0, 1.9, 0)
		car.add_child(body)
		var windows := MeshInstance3D.new()
		var wm := BoxMesh.new()
		wm.size = Vector3(2.9, 0.8, CAR_LENGTH - 1.2)
		windows.mesh = wm
		windows.material_override = Toon.glow(glow_color, 1.5)
		windows.position = Vector3(0, 2.2, 0)
		car.add_child(windows)
		var roof := MeshInstance3D.new()
		var rm := BoxMesh.new()
		rm.size = Vector3(2.4, 0.15, CAR_LENGTH - 2.0)
		roof.mesh = rm
		roof.material_override = Toon.material(Color(0.1, 0.2, 0.42), 0.0)
		roof.position = Vector3(0, 3.28, 0)
		car.add_child(roof)
		_train.append(car)
	_dist = 0.0
	_update_train()

func _beam(xf: Transform3D, box_size: Vector3, offset: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = box_size
	mi.mesh = bm
	mi.material_override = mat
	mi.transform = Transform3D(xf.basis, xf.origin + xf.basis * offset)
	add_child(mi)

func _update_train() -> void:
	if _total <= 0.0:
		return
	for i in range(_train.size()):
		_train[i].transform = _sample(_dist - i * (CAR_LENGTH + CAR_GAP))

func _process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	_dist += speed * delta
	_update_train()
