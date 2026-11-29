@tool
class_name BuildingPiece
extends StaticBody3D
# One snap-together piece of a building. Stack and place pieces to build your own.
#
# How to use:
#   - In the FileSystem panel open scenes/kit/ and drag a piece into your scene.
#   - Or Add Node -> search "BuildingPiece" and pick a Kind in the Inspector.
#   - Pieces snap to a grid when you move them (set Snap in the Inspector),
#     and turn in 90 degree steps.
#   - A piece's origin is the centre of its base, so to stack one on another,
#     set the upper piece's Y to the lower piece's height (usually 4 or 8).
#   - Change Size, Wall Color and Glow Color in the Inspector.

enum Kind { WALL_BLOCK, ROOF_CAP, BALCONY, AWNING, PILLARS, TANK, ANTENNA, SIGN_PANEL }

@export var kind: Kind = Kind.WALL_BLOCK:
	set(value):
		kind = value
		_rebuild()
@export var size: Vector3 = Vector3(12, 4, 12):
	set(value):
		size = value
		_rebuild()
@export var wall_color: Color = Color(0.93, 0.86, 0.72):
	set(value):
		wall_color = value
		_rebuild()
@export var glow_color: Color = Color(1.0, 0.1, 0.6):
	set(value):
		glow_color = value
		_rebuild()
@export var snap: float = 1.0
@export var snap_in_game: bool = false

var _snapping := false

func _ready() -> void:
	set_notify_local_transform(true)
	_rebuild()

func _notification(what: int) -> void:
	if what == NOTIFICATION_LOCAL_TRANSFORM_CHANGED and not _snapping:
		if (Engine.is_editor_hint() or snap_in_game) and snap > 0.0:
			_snapping = true
			position = position.snapped(Vector3.ONE * snap)
			rotation.y = snappedf(rotation.y, PI * 0.5)
			_snapping = false

func _rebuild() -> void:
	if not is_node_ready():
		return
	for c in get_children():
		remove_child(c)
		c.free()
	var seed_value := float(int(absf(position.x * 7.0 + position.z * 13.0)) % 97)
	match kind:
		Kind.WALL_BLOCK:
			_solid(size, Vector3(0, size.y * 0.5, 0), Toon.wall_material(wall_color, size, Color(1.0, 0.85, 0.5), glow_color, seed_value))
		Kind.ROOF_CAP:
			_solid(size, Vector3(0, size.y * 0.5, 0), Toon.material(wall_color * 0.85, 0.1))
			_visual_box(Vector3(size.x + 0.2, 0.3, size.z + 0.2), Vector3(0, size.y + 0.15, 0), Toon.glow(glow_color))
		Kind.BALCONY:
			_solid(Vector3(size.x, 0.4, size.z), Vector3(0, 0.2, 0), Toon.material(wall_color * 0.9, 0.06))
			# Railing: a low glowing bar around the outer edge.
			_visual_box(Vector3(size.x, 0.15, 0.15), Vector3(0, 1.1, size.z * 0.5), Toon.glow(glow_color))
			for x in [-size.x * 0.5, size.x * 0.5]:
				_visual_box(Vector3(0.15, 1.1, size.z), Vector3(x, 0.95, 0), Toon.glow(glow_color))
		Kind.AWNING:
			var mi := _visual_box(Vector3(size.x, 0.35, size.z), Vector3(0, size.y, 0), Toon.material(glow_color.lerp(Color.WHITE, 0.2), 0.06))
			mi.rotation.x = deg_to_rad(18)
			_collider(Vector3(size.x, 0.4, size.z), Vector3(0, size.y, 0))
		Kind.PILLARS:
			var col_w := minf(size.x, size.z) * 0.12
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					var p := Vector3(sx * (size.x * 0.5 - col_w * 0.5), size.y * 0.5, sz * (size.z * 0.5 - col_w * 0.5))
					_solid(Vector3(col_w, size.y, col_w), p, Toon.material(wall_color, 0.08))
		Kind.TANK:
			var r := minf(size.x, size.z) * 0.5
			var shape := CollisionShape3D.new()
			var cs := CylinderShape3D.new()
			cs.radius = r
			cs.height = size.y
			shape.shape = cs
			shape.position = Vector3(0, size.y * 0.5, 0)
			add_child(shape)
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = r
			cm.bottom_radius = r
			cm.height = size.y
			mi.mesh = cm
			mi.material_override = Toon.material(wall_color * 0.8, 0.08, 1)
			mi.position = Vector3(0, size.y * 0.5, 0)
			add_child(mi)
		Kind.ANTENNA:
			_solid(Vector3(minf(size.x, 0.4), size.y, minf(size.z, 0.4)), Vector3(0, size.y * 0.5, 0), Toon.material(wall_color * 0.7, 0.04))
			_visual_box(Vector3(0.8, 0.8, 0.8), Vector3(0, size.y, 0), Toon.glow(glow_color, 4.0))
		Kind.SIGN_PANEL:
			_solid(size, Vector3(0, size.y * 0.5, 0), Toon.glow(glow_color, 2.2))

func _collider(box_size: Vector3, pos: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = box_size
	shape.shape = bs
	shape.position = pos
	add_child(shape)

func _visual_box(box_size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box_size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
	return mi

func _solid(box_size: Vector3, pos: Vector3, mat: Material) -> void:
	_collider(box_size, pos)
	_visual_box(box_size, pos, mat)
