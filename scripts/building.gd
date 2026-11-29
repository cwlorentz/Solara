@tool
class_name Building
extends StaticBody3D
# A neon building you can place and edit right in Godot's editor.
#
# How to use:
#   - Scene panel: click "+" (Add Node), search "Building", add it.
#   - Move it with the arrows in the 3D view. Its origin is the centre of its base.
#   - Pick it, then change Size, Neon Color, Window Bands and Sign in the Inspector.
#   - Copy one with Ctrl+D to make more.
# It has collision, so you can't walk or drive through it.

@export var size: Vector3 = Vector3(24, 30, 24):
	set(value):
		size = value
		_rebuild()
@export var neon_color: Color = Color(1.0, 0.1, 0.6):
	set(value):
		neon_color = value
		_rebuild()
@export_range(0, 10) var window_bands: int = 3:
	set(value):
		window_bands = value
		_rebuild()
@export var sign_enabled: bool = true:
	set(value):
		sign_enabled = value
		_rebuild()
@export var sign_color: Color = Color(0.1, 0.9, 1.0):
	set(value):
		sign_color = value
		_rebuild()

func _ready() -> void:
	_rebuild()

func _rebuild() -> void:
	# Setters also run while the scene is loading; wait until we are in the tree.
	if not is_node_ready():
		return
	for c in get_children():
		remove_child(c)
		c.free()

	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = size
	shape.shape = box_shape
	shape.position = Vector3(0, size.y * 0.5, 0)
	add_child(shape)

	var wall := StandardMaterial3D.new()
	wall.albedo_color = Color(0.16, 0.17, 0.26)
	wall.roughness = 0.6
	wall.metallic = 0.1
	var neon := _emissive(neon_color, 2.5)

	_box(Vector3(size.x, size.y, size.z), Vector3(0, size.y * 0.5, 0), wall)
	# Neon trim along the roof edge.
	_box(Vector3(size.x + 0.4, 0.5, size.z + 0.4), Vector3(0, size.y + 0.25, 0), neon)
	# Evenly spaced glowing bands up the sides.
	for i in range(window_bands):
		var y := size.y * float(i + 1) / float(window_bands + 1)
		_box(Vector3(size.x + 0.2, 0.35, size.z + 0.2), Vector3(0, y, 0), neon)
	# A tall glowing sign on the +Z face.
	if sign_enabled:
		var sign_h := minf(size.y * 0.4, 12.0)
		_box(Vector3(1.2, sign_h, 0.4), Vector3(size.x * 0.5 - 2.0, 4.0 + sign_h * 0.5, size.z * 0.5 + 0.3), _emissive(sign_color, 2.5))

func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

func _box(box_size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box_size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
