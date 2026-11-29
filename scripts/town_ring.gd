@tool
class_name TownRing
extends Node3D
# The dense town around the hill: paved ground, a ring of garden lawns, and blocks of
# cream stepped buildings separated by narrow lanes. Each block has a few stacked
# stages, roof gardens, solar panels and domes, so the skyline is layered.

@export var seed_value: int = 12
@export var pitch: float = 17.0           # block spacing; lanes are pitch - block size wide
@export var blocks_each_side: int = 5     # blocks run from -5 to +5
@export var clear_radius: float = 49.0    # keep the forum around the hill free

var _rng := RandomNumberGenerator.new()
var _solid: StaticBody3D
var _cream: Material
var _terra: Material
var _blue: Material
var _panel: Material
var _kerb: Material

func _ready() -> void:
	_rng.seed = seed_value
	_cream = Toon.material(Color(0.8, 0.75, 0.65), 0.06)
	_terra = Toon.material(Color(0.78, 0.38, 0.24), 0.06)
	_blue = Toon.material(Color(0.2, 0.5, 0.8), 0.06)
	_panel = Toon.material(Color(0.1, 0.2, 0.45), 0.03)
	_kerb = Toon.material(Color(0.78, 0.74, 0.66), 0.04)
	_solid = StaticBody3D.new()
	add_child(_solid)
	_build_ground()
	_build_forum()
	_build_blocks()

func _box(size: Vector3, pos: Vector3, mat: Material, solid: bool = true) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	if solid:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.position = pos
		_solid.add_child(cs)

func _build_ground() -> void:
	var paving := Toon.surface("patterned_paving", Color(0.85, 0.79, 0.68), 0.7, 0.2, 0.0, 1.0, 0.0)
	_box(Vector3(200.0, 0.3, 200.0), Vector3(0, 0.14 - 0.15, 0), paving)
	var land := Toon.surface("leafy_grass", Color(0.4, 0.58, 0.26), 0.7, 0.1, 0.0, 1.0, 0.0)
	_box(Vector3(3000.0, 0.1, 3000.0), Vector3(0, -0.16, 0), land)

# A ring of proper lawns with kerbs and trees around the hill, beside the paved walkway.
func _build_forum() -> void:
	var lawn_mat := Toon.surface("leafy_grass", Color(0.45, 0.62, 0.28), 0.5, 0.35, 0.0, 1.0, 0.0)
	var d := 45.5
	for side in 4:
		var n := Vector3(0, 0, 1)
		match side:
			1: n = Vector3(1, 0, 0)
			2: n = Vector3(0, 0, -1)
			3: n = Vector3(-1, 0, 0)
		var t := Vector3.UP.cross(n)
		var s := -38.0
		while s < 38.0:
			var w := 12.0
			var p := t * (s + w * 0.5) + n * d
			var xf_basis := Basis(t, Vector3.UP, n)
			var node := Node3D.new()
			node.transform = Transform3D(xf_basis, p)
			add_child(node)
			var kerb := MeshInstance3D.new()
			var kb := BoxMesh.new()
			kb.size = Vector3(w, 0.22, 3.6)
			kerb.mesh = kb
			kerb.material_override = _kerb
			kerb.position = Vector3(0, 0.25, 0)
			node.add_child(kerb)
			var lawn := MeshInstance3D.new()
			var lb := BoxMesh.new()
			lb.size = Vector3(w - 0.4, 0.1, 3.2)
			lawn.mesh = lb
			lawn.material_override = lawn_mat
			lawn.position = Vector3(0, 0.38, 0)
			node.add_child(lawn)
			var cs := CollisionShape3D.new()
			var bs := BoxShape3D.new()
			bs.size = Vector3(w, 0.22, 3.6)
			cs.shape = bs
			cs.transform = Transform3D(xf_basis, p + Vector3(0, 0.25, 0))
			_solid.add_child(cs)
			Greenery.grass(node, Vector3(0, 0.43, 0), Vector2(w - 0.8, 2.8), _rng.randi() % 1000, 3.0)
			Greenery.tree(node, Vector3(_rng.randf_range(-3, 3), 0.4, 0), _rng.randf_range(3.5, 5.0), _rng.randf_range(1.6, 2.3), _rng.randi() % 1000)
			s += w + 3.0

func _build_blocks() -> void:
	var tints := [Color(0.82, 0.78, 0.71), Color(0.83, 0.83, 0.80), Color(0.79, 0.71, 0.57), Color(0.71, 0.77, 0.79), Color(0.80, 0.65, 0.53)]
	var n := blocks_each_side
	for ix in range(-n, n + 1):
		for iz in range(-n, n + 1):
			var x := ix * pitch
			var z := iz * pitch
			if maxf(absf(x), absf(z)) < clear_radius:
				continue
			var dist := Vector2(x, z).length()
			var w := _rng.randf_range(9.5, 12.0)
			var dpt := _rng.randf_range(9.5, 12.0)
			var stages := 1 + _rng.randi() % 2
			var total_h := _rng.randf_range(5.0, 8.5) + (dist - 50.0) * 0.03
			var y := 0.14
			for st in stages:
				var sh := total_h / stages
				var fw := w * (1.0 - 0.18 * st)
				var fd := dpt * (1.0 - 0.18 * st)
				var size := Vector3(fw, sh, fd)
				var tint: Color = tints[_rng.randi() % tints.size()]
				var mat := Toon.wall_material(tint, size, Color(1.0, 0.85, 0.5), Color(0.5, 0.9, 1.0), _rng.randf() * 90.0, 0.0, true, 3, 0.08)
				var off := Vector3(_rng.randf_range(-0.8, 0.8) * st, 0, _rng.randf_range(-0.8, 0.8) * st)
				var c := Vector3(x, y + sh * 0.5, z) + off
				_box(size, c, mat)
				# Roof: garden, solar panels or dome.
				var roof := c + Vector3(0, sh * 0.5, 0)
				_box(Vector3(fw + 0.3, 0.25, fd + 0.3), roof + Vector3(0, 0.12, 0), _cream, false)
				if st == stages - 1:
					var kind := _rng.randi() % 3
					if kind == 0:
						var lawn := MeshInstance3D.new()
						var lb := BoxMesh.new()
						lb.size = Vector3(fw - 1.0, 0.15, fd - 1.0)
						lawn.mesh = lb
						lawn.material_override = Toon.surface("leafy_grass", Color(0.45, 0.62, 0.28), 0.5, 0.35, 0.0, 1.0, 0.0)
						lawn.position = roof + Vector3(0, 0.3, 0)
						add_child(lawn)
						Greenery.tree(self, roof + Vector3(0, 0.3, 0), 2.6, 1.4, _rng.randi() % 1000)
					elif kind == 1:
						for p in 2:
							_box(Vector3(fw * 0.7, 0.08, 1.8), roof + Vector3(0, 0.7, -1.4 + p * 2.8), _panel, false)
					else:
						var sm := SphereMesh.new()
						sm.radius = minf(fw, fd) * 0.34
						sm.height = sm.radius * 1.7
						var mi := MeshInstance3D.new()
						mi.mesh = sm
						mi.material_override = _blue
						mi.position = roof + Vector3(0, 0.25, 0)
						add_child(mi)
				else:
					# Terrace garden on each step.
					var gx := fw * 0.5 - 0.9
					Greenery.bush(self, roof + Vector3(gx * (1.0 if _rng.randf() < 0.5 else -1.0), 0.2, 0), 0.8, _rng.randi() % 1000)
				y += sh
			# A hanging vine or two down the street faces.
			if _rng.randf() < 0.6:
				Greenery.vine(self, Vector3(x - w * 0.3, total_h * 0.9, z + dpt * 0.5 + 0.1), minf(total_h * 0.6, 7.0), Vector3(0, 0, 1), _rng.randi() % 1000)
