@tool
extends Node3D
# Builds the roads and streetlights of the neon city block.
# Buildings are separate "Building" nodes in the scene, so you can move and edit them by hand.
# Tweak the exported numbers in the editor.

@export var lot_size: float = 30.0      # width/depth of each building lot
@export var road_width: float = 14.0
@export var lots_per_side: int = 2       # 2 = a 2x2 block of buildings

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
	box_shape.size = Vector3(ext * 2.0 + 120.0, 1.0, ext * 2.0 + 120.0)
	shape.shape = box_shape
	shape.position = Vector3(0, -0.5, 0)
	body.add_child(shape)
	_box(Vector3(ext * 2.0 + 120.0, 0.1, ext * 2.0 + 120.0), Vector3(0, -0.05, 0), _road_mat)
	# Glowing centre lines along each road.
	var n := lots_per_side
	var start := -_pitch() * n * 0.5
	for i in range(n + 1):
		var p := start + i * _pitch()
		_box(Vector3(0.4, 0.05, ext * 2.0), Vector3(p, 0.03, 0), _line_mat)
		_box(Vector3(ext * 2.0, 0.05, 0.4), Vector3(0, 0.03, p), _line_mat)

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
					Greenery.tree(self, pos, rng.randf_range(6.0, 9.0), rng.randf_range(2.6, 3.6), rng.randi() % 1000)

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
