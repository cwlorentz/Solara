@tool
extends Node3D
# Builds the roads and streetlights of the neon city block.
# Buildings are separate "Building" nodes in the scene, so you can move and edit them by hand.
# Tweak the exported numbers in the editor.

@export var lot_size: float = 30.0      # width/depth of each building lot
@export var road_width: float = 14.0
@export var lots_per_side: int = 4       # 4 = a 4x4 grid of blocks

const NEON_COLORS := [
	Color(0.1, 1.0, 0.8),   # teal
	Color(1.0, 0.7, 0.2),   # amber
	Color(0.6, 1.0, 0.3),   # lime
	Color(0.2, 0.8, 1.0),   # cyan
	Color(1.0, 0.25, 0.65), # magenta accent
]

var _building_mat: Material
var _road_mat: Material
var _line_mat: StandardMaterial3D

func _ready() -> void:
	_make_materials()
	_build_roads()
	_build_lots()
	_build_streetlights()

func _make_materials() -> void:
	_building_mat = Toon.material(Color(0.2, 0.23, 0.3), 0.06)
	_road_mat = Toon.surface("asphalt_04", Color(0.22, 0.25, 0.3), 0.7, 0.14, 0.0, 1.0, 0.0)
	_line_mat = _emissive(Color(0.7, 1.0, 0.95), 1.4)

func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

func _box(size: Vector3, pos: Vector3, mat: Material, parent: Node = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	if parent == null:
		parent = self
	parent.add_child(mi)
	return mi

func _pitch() -> float:
	return lot_size + road_width

func _extent() -> float:
	# Half of the total width, including the road ring around the outside.
	return _pitch() * lots_per_side * 0.5 + road_width * 0.5

func _build_roads() -> void:
	var ext := _extent()
	var body := StaticBody3D.new()
	body.name = "RoadBody"
	add_child(body)
	# One big road slab. Solid collision so the player and car can stand on it.
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = Vector3(3000.0, 1.0, 3000.0)
	shape.shape = box_shape
	shape.position = Vector3(0, -0.5, 0)
	body.add_child(shape)
	_box(Vector3(ext * 2.0 + 24.0, 0.1, ext * 2.0 + 24.0), Vector3(0, -0.05, 0), _road_mat)
	# Green land all around the city.
	_box(Vector3(3000.0, 0.1, 3000.0), Vector3(0, -0.16, 0), Toon.surface("leafy_grass", Color(0.2, 0.36, 0.17), 0.7, 0.1, 0.0, 1.0, 0.0))
	_build_markings()

# Dashed lane lines, green bike lanes and crosswalks.
func _build_markings() -> void:
	var n := lots_per_side
	var start := -_pitch() * n * 0.5
	var ext := _extent()
	var centers: Array[float] = []
	for i in range(n + 1):
		centers.append(start + i * _pitch())
	var dash_xf: Array[Transform3D] = []
	var bike_mat := Toon.material(Color(0.1, 0.55, 0.38), 0.0)
	var half_road := road_width * 0.5
	for ri in range(centers.size()):
		var c := centers[ri]
		# Segments of road between the crossing roads.
		for si in range(centers.size() - 1):
			var a := centers[si] + half_road
			var b := centers[si + 1] - half_road
			var mid := (a + b) * 0.5
			var length := b - a
			# Bike lanes along both edges (road running along Z at x = c, and along X at z = c).
			for side in [-1.0, 1.0]:
				var off: float = side * (half_road - 1.5)
				_box(Vector3(2.2, 0.04, length), Vector3(c + off, 0.03, mid), bike_mat)
				_box(Vector3(length, 0.04, 2.2), Vector3(mid, 0.03, c + off), bike_mat)
			# Dashes down the middle.
			var d := a + 2.0
			while d < b - 2.0:
				dash_xf.append(Transform3D(Basis.IDENTITY, Vector3(c, 0.045, d)))
				dash_xf.append(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(d, 0.045, c)))
				d += 6.0
		# Crosswalk stripes on every arm of each intersection.
		for cj in range(centers.size()):
			var cx := c
			var cz := centers[cj]
			for arm in range(4):
				var dir := Vector3.ZERO
				match arm:
					0: dir = Vector3(1, 0, 0)
					1: dir = Vector3(-1, 0, 0)
					2: dir = Vector3(0, 0, 1)
					3: dir = Vector3(0, 0, -1)
				var base := Vector3(cx, 0.045, cz) + dir * (half_road + 1.2)
				var across := Vector3(dir.z, 0, dir.x)
				for k in range(-4, 5):
					var p := base + across * (k * 1.4)
					var xf := Transform3D(Basis(Vector3.UP, PI * 0.5 if absf(dir.x) > 0.5 else 0.0), p)
					dash_xf.append(xf)
	# One multimesh for every dash and stripe.
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var bm := BoxMesh.new()
	bm.size = Vector3(0.28, 0.03, 2.6)
	mm.mesh = bm
	mm.instance_count = dash_xf.size()
	for i in range(dash_xf.size()):
		mm.set_instance_transform(i, dash_xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = _line_mat
	add_child(mmi)

# Paved plazas under the buildings, with grass at the edges and trees along the roadside.
func _build_lots() -> void:
	var n := lots_per_side
	var start := -_pitch() * n * 0.5 + road_width * 0.5 + lot_size * 0.5
	var paving := Toon.surface("patterned_paving", Color(0.4, 0.45, 0.5), 0.6, 0.2, 0.0, 1.0, 0.0)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	for ix in range(n):
		for iz in range(n):
			var c := Vector3(start + ix * _pitch(), 0, start + iz * _pitch())
			_box(Vector3(lot_size, 0.14, lot_size), c + Vector3(0, 0.07, 0), paving)
			var h := lot_size * 0.5
			# Grass strips along the four lot edges.
			Greenery.grass(self, c + Vector3(0, 0.14, h - 1.2), Vector2(lot_size - 1.0, 2.2), ix * 7 + iz * 3 + 1, 3.0)
			Greenery.grass(self, c + Vector3(0, 0.14, -h + 1.2), Vector2(lot_size - 1.0, 2.2), ix * 7 + iz * 3 + 2, 3.0)
			Greenery.grass(self, c + Vector3(h - 1.2, 0.14, 0), Vector2(2.2, lot_size - 1.0), ix * 7 + iz * 3 + 3, 3.0)
			Greenery.grass(self, c + Vector3(-h + 1.2, 0.14, 0), Vector2(2.2, lot_size - 1.0), ix * 7 + iz * 3 + 4, 3.0)
			# Trees in the road verge, two per side.
			for side in range(4):
				for k in [-1.0, 1.0]:
					var along: float = k * 8.0
					var out := h + 1.6
					var pos := c
					match side:
						0: pos += Vector3(along, 0, out)
						1: pos += Vector3(along, 0, -out)
						2: pos += Vector3(out, 0, along)
						3: pos += Vector3(-out, 0, along)
					Greenery.tree(self, pos, rng.randf_range(5.5, 8.0), rng.randf_range(2.2, 3.0), rng.randi() % 1000)

func _build_streetlights() -> void:
	var n := lots_per_side
	var start := -_pitch() * n * 0.5
	var color_i := 0
	for i in range(n + 1):
		for j in range(n + 1):
			# One lamp at every road intersection corner.
			var pos := Vector3(start + i * _pitch() + road_width * 0.5 - 1.0, 0, start + j * _pitch() + road_width * 0.5 - 1.0)
			var col: Color = NEON_COLORS[color_i % NEON_COLORS.size()]
			color_i += 1
			_box(Vector3(0.3, 8.0, 0.3), pos + Vector3(0, 4.0, 0), _building_mat)
			_box(Vector3(0.9, 0.5, 0.9), pos + Vector3(0, 8.2, 0), _emissive(col, 6.0))
			var light := OmniLight3D.new()
			light.position = pos + Vector3(0, 7.5, 0)
			light.light_color = col
			light.light_energy = 3.0
			light.omni_range = 22.0
			light.add_to_group("night_lights")
			add_child(light)
