extends Node3D
# Builds a small neon city block out of simple boxes when the game starts.
# Later we can swap the plain boxes for free CC0 models (e.g. Kenney City Kit)
# without changing the layout. Tweak the exported numbers in the editor.

@export var seed_value: int = 7
@export var lot_size: float = 30.0      # width/depth of each building lot
@export var road_width: float = 14.0
@export var lots_per_side: int = 2       # 2 = a 2x2 block of buildings
@export var min_height: float = 14.0
@export var max_height: float = 46.0

const NEON_COLORS := [
	Color(1.0, 0.1, 0.6),   # hot pink
	Color(0.1, 0.9, 1.0),   # cyan
	Color(0.6, 0.2, 1.0),   # purple
	Color(1.0, 0.6, 0.1),   # orange
	Color(0.2, 1.0, 0.5),   # green
]

var _rng := RandomNumberGenerator.new()
var _building_mat: StandardMaterial3D
var _road_mat: StandardMaterial3D
var _line_mat: StandardMaterial3D
var _neon_mats: Array[StandardMaterial3D] = []

func _ready() -> void:
	_rng.seed = seed_value
	_make_materials()
	_build_roads()
	_build_buildings()
	_build_streetlights()

func _make_materials() -> void:
	_building_mat = StandardMaterial3D.new()
	_building_mat.albedo_color = Color(0.07, 0.07, 0.11)
	_building_mat.roughness = 0.5
	_building_mat.metallic = 0.3
	_road_mat = StandardMaterial3D.new()
	_road_mat.albedo_color = Color(0.03, 0.03, 0.05)
	_road_mat.roughness = 0.25
	_road_mat.metallic = 0.5
	_line_mat = _emissive(Color(0.9, 0.9, 1.0), 1.5)
	for c in NEON_COLORS:
		_neon_mats.append(_emissive(c, 4.0))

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

func _build_buildings() -> void:
	var n := lots_per_side
	var start := -_pitch() * n * 0.5 + road_width * 0.5 + lot_size * 0.5
	for ix in range(n):
		for iz in range(n):
			var cx := start + ix * _pitch()
			var cz := start + iz * _pitch()
			_build_building(Vector3(cx, 0, cz))

func _build_building(center: Vector3) -> void:
	var h := _rng.randf_range(min_height, max_height)
	var w := lot_size * _rng.randf_range(0.7, 0.9)
	var d := lot_size * _rng.randf_range(0.7, 0.9)
	var holder := StaticBody3D.new()
	holder.position = center
	add_child(holder)
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(w, h, d)
	shape.shape = bs
	shape.position = Vector3(0, h * 0.5, 0)
	holder.add_child(shape)
	_box(Vector3(w, h, d), Vector3(0, h * 0.5, 0), _building_mat, holder)
	# Neon trim around the roof and a few glowing window bands up the sides.
	var neon := _neon_mats[_rng.randi() % _neon_mats.size()]
	_box(Vector3(w + 0.4, 0.5, d + 0.4), Vector3(0, h + 0.25, 0), neon, holder)
	var bands := _rng.randi_range(2, 5)
	for b in range(bands):
		var y := _rng.randf_range(3.0, h - 2.0)
		var band_mat := _neon_mats[_rng.randi() % _neon_mats.size()]
		_box(Vector3(w + 0.2, 0.35, d + 0.2), Vector3(0, y, 0), band_mat, holder)
	# A big vertical "sign" on the street-facing side.
	var sign_mat := _neon_mats[_rng.randi() % _neon_mats.size()]
	var sign_h := _rng.randf_range(6.0, 12.0)
	_box(Vector3(1.2, sign_h, 0.4), Vector3(w * 0.5 - 2.0, minf(h - sign_h * 0.5, 4.0 + sign_h * 0.5), d * 0.5 + 0.3), sign_mat, holder)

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
			add_child(light)
