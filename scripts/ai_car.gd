class_name AiCar
extends AnimatableBody3D
# A computer-driven car or bus. TrafficManager steers it along the road lanes.
# It is solid, so the player's car bumps into it.

enum Kind { SEDAN, VAN, BUS }
enum State { DRIVE, TURN }

# Lane position. axis 0 = road running along Z (at x = centre of road `k`),
# axis 1 = road running along X (at z = centre of road `k`). dir is +1 or -1.
var axis := 0
var k := 0
var dir := 1
var t := 0.0               # position along the road
var speed := 0.0
var cruise := 12.0
var state: int = State.DRIVE
var car_length := 4.2
var kind: int = Kind.SEDAN

var hold_key := -1         # intersection this car owns, or -1
var hold_c := 0.0          # that intersection's centre along the current road
var wait_time := 0.0
var plan_turn := 0         # 0 straight, 1 right, 2 left (chosen when the permit is granted)
var plan_axis := 0
var plan_k := 0
var plan_dir := 1

var _p0 := Vector3.ZERO
var _p1 := Vector3.ZERO
var _p2 := Vector3.ZERO
var _u := 0.0
var _turn_len := 1.0
var _exit_t := 0.0

func setup(kind_in: int, paint: Color) -> void:
	kind = kind_in
	sync_to_physics = true
	var size := Vector3(2.0, 1.1, 4.2)
	var cabin := Vector3(1.7, 0.6, 2.0)
	var cabin_z := 0.3
	match kind:
		Kind.VAN:
			size = Vector3(2.1, 1.7, 4.8)
			cabin = Vector3(1.9, 0.7, 1.4)
			cabin_z = -1.4
		Kind.BUS:
			size = Vector3(2.5, 2.4, 11.0)
			cabin = Vector3(2.55, 0.9, 10.0)
			cabin_z = 0.0
	car_length = size.z
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	col.shape = bs
	col.position = Vector3(0, size.y * 0.5 + 0.25, 0)
	add_child(col)
	var body_mat := Toon.material(paint, 0.07)
	var glass := Toon.material(Color(0.25, 0.35, 0.55), 0.04)
	var glow_head := Toon.glow(Color(1.0, 1.0, 0.85), 5.0)
	var glow_tail := Toon.glow(Color(1.0, 0.05, 0.2), 4.0)
	_mesh(Vector3(size.x, size.y * 0.7, size.z), Vector3(0, 0.25 + size.y * 0.35, 0), body_mat)
	if kind == Kind.BUS:
		_mesh(Vector3(size.x + 0.04, 0.8, size.z - 1.0), Vector3(0, 1.55, 0), glass)
		_mesh(Vector3(size.x * 0.9, 0.15, size.z - 0.6), Vector3(0, 2.7, 0), Toon.glow(Color(0.1, 1.0, 0.8), 1.2))
		_mesh(Vector3(0.9, 0.6, 0.1), Vector3(0, 2.0, -size.z * 0.5 - 0.02), Toon.glow(Color(0.1, 1.0, 0.8), 2.5))
	else:
		_mesh(cabin, Vector3(0, 0.25 + size.y * 0.7 + cabin.y * 0.5, cabin_z), glass)
	_mesh(Vector3(0.45, 0.2, 0.1), Vector3(-size.x * 0.35, 0.8, -size.z * 0.5), glow_head)
	_mesh(Vector3(0.45, 0.2, 0.1), Vector3(size.x * 0.35, 0.8, -size.z * 0.5), glow_head)
	_mesh(Vector3(size.x * 0.85, 0.15, 0.1), Vector3(0, 0.85, size.z * 0.5), glow_tail)
	# Solar roof on vans and sedans, a nod to the setting.
	if kind != Kind.BUS:
		_mesh(Vector3(size.x * 0.8, 0.05, minf(size.z * 0.4, 1.8)), Vector3(0, 0.25 + size.y * 0.7 + cabin.y + 0.03, cabin_z), Toon.material(Color(0.1, 0.2, 0.45), 0.0))
	var tire := Toon.material(Color(0.12, 0.12, 0.16), 0.04, 1)
	var wz := size.z * 0.5 - 0.9
	for sx in [-1.0, 1.0]:
		for sz in [-wz, wz]:
			var w := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.38
			cyl.bottom_radius = 0.38
			cyl.height = 0.3
			w.mesh = cyl
			w.material_override = tire
			w.rotation.z = PI * 0.5
			w.position = Vector3(sx * size.x * 0.5, 0.38, sz)
			add_child(w)

func _mesh(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)

# World position and facing for the current lane position.
func lane_point(c: float) -> Vector3:
	var off := 3.5
	if axis == 0:
		return Vector3(c - off * dir, 0.1, t)
	return Vector3(t, 0.1, c + off * dir)

func forward_vec() -> Vector3:
	return Vector3(0, 0, float(dir)) if axis == 0 else Vector3(float(dir), 0, 0)

func place(c: float) -> void:
	var p := lane_point(c)
	global_transform = Transform3D(Basis.looking_at(forward_vec(), Vector3.UP), p)

func start_turn(p0: Vector3, p1: Vector3, p2: Vector3) -> void:
	state = State.TURN
	_p0 = p0
	_p1 = p1
	_p2 = p2
	_u = 0.0
	_turn_len = maxf(p0.distance_to(p1) + p1.distance_to(p2), 1.0) * 0.9

# Moves along the turn; returns true when finished.
func advance_turn(delta: float) -> bool:
	_u = minf(_u + speed * delta / _turn_len, 1.0)
	var a := _p0.lerp(_p1, _u)
	var b := _p1.lerp(_p2, _u)
	var p := a.lerp(b, _u)
	var tangent := (b - a)
	if tangent.length() < 0.001:
		tangent = _p2 - _p0
	tangent.y = 0.0
	global_transform = Transform3D(Basis.looking_at(tangent.normalized(), Vector3.UP), Vector3(p.x, 0.1, p.z))
	return _u >= 1.0
