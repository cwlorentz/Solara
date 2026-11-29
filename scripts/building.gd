@tool
class_name Building
extends StaticBody3D
# A neon building you can place and edit right in Godot's editor.
#
# How to use:
#   - Scene panel: click "+" (Add Node), search "Building", add it.
#   - Move it with the arrows in the 3D view. Its origin is the centre of its base.
#   - Pick it, then change Style, Size, colors, Window Bands and Sign in the Inspector.
#   - Copy one with Ctrl+D to make more.
# It has collision, so you can't walk or drive through it.
# For building from separate pieces instead, see BuildingPiece and scenes/kit/.

enum Style { BOX, STEPPED, TOWER, SHOP, ROUND }

@export var style: Style = Style.BOX:
	set(value):
		style = value
		_rebuild()
@export var size: Vector3 = Vector3(24, 30, 24):
	set(value):
		size = value
		_rebuild()
@export var wall_color: Color = Color(0.93, 0.86, 0.72):
	set(value):
		wall_color = value
		_rebuild()
@export var neon_color: Color = Color(1.0, 0.1, 0.6):
	set(value):
		neon_color = value
		_rebuild()
@export_range(0, 10) var window_bands: int = 0:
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

var _seed := 1.0

func _ready() -> void:
	_rebuild()

func _rebuild() -> void:
	# Setters also run while the scene is loading; wait until we are in the tree.
	if not is_node_ready():
		return
	for c in get_children():
		remove_child(c)
		c.free()
	_seed = float(int(absf(position.x * 7.0 + position.z * 13.0)) % 97)

	match style:
		Style.BOX:
			_build_box()
		Style.STEPPED:
			_build_stepped()
		Style.TOWER:
			_build_tower()
		Style.SHOP:
			_build_shop()
		Style.ROUND:
			_build_round()

# --- Styles -----------------------------------------------------------------

func _build_box() -> void:
	_block(size, Vector3(0, size.y * 0.5, 0))
	_trim(size, size.y)
	for i in range(window_bands):
		var y := size.y * float(i + 1) / float(window_bands + 1)
		_mesh_box(Vector3(size.x + 0.2, 0.35, size.z + 0.2), Vector3(0, y, 0), Toon.glow(neon_color))
	_add_sign(size)

func _build_stepped() -> void:
	var heights := [size.y * 0.5, size.y * 0.3, size.y * 0.2]
	var scales := [1.0, 0.75, 0.5]
	var y := 0.0
	for i in range(3):
		var tier := Vector3(size.x * scales[i], heights[i], size.z * scales[i])
		_block(tier, Vector3(0, y + tier.y * 0.5, 0))
		_trim(tier, y + tier.y)
		y += tier.y
	_add_sign(Vector3(size.x, heights[0], size.z))

func _build_tower() -> void:
	var low := Vector3(size.x, size.y * 0.7, size.z)
	var high := Vector3(size.x * 0.6, size.y * 0.3, size.z * 0.6)
	_block(low, Vector3(0, low.y * 0.5, 0))
	_trim(low, low.y)
	_block(high, Vector3(0, low.y + high.y * 0.5, 0))
	_trim(high, low.y + high.y)
	# A slim glowing spire on top.
	var spire_h := maxf(size.y * 0.25, 4.0)
	_mesh_box(Vector3(0.5, spire_h, 0.5), Vector3(0, size.y + spire_h * 0.5, 0), Toon.material(wall_color * 0.8, 0.06))
	_mesh_box(Vector3(0.9, 0.9, 0.9), Vector3(0, size.y + spire_h, 0), Toon.glow(sign_color, 4.0))
	_add_sign(low)

func _build_shop() -> void:
	var h := minf(size.y, 8.0)
	var shop := Vector3(size.x, h, size.z)
	_block(shop, Vector3(0, h * 0.5, 0))
	_trim(shop, h)
	# Slanted awning over the street-facing (+Z) side.
	var awning := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(size.x * 0.9, 0.35, 3.0)
	awning.mesh = am
	awning.material_override = Toon.material(neon_color.lerp(Color.WHITE, 0.2), 0.06)
	awning.position = Vector3(0, 3.6, size.z * 0.5 + 1.2)
	awning.rotation.x = deg_to_rad(18)
	add_child(awning)
	# A big glowing sign panel up on the roof.
	_mesh_box(Vector3(size.x * 0.6, 3.0, 0.5), Vector3(0, h + 2.0, size.z * 0.5 - 1.0), Toon.glow(sign_color, 2.5))

func _build_round() -> void:
	var r := minf(size.x, size.z) * 0.5
	var shape := CollisionShape3D.new()
	var cyl_shape := CylinderShape3D.new()
	cyl_shape.radius = r
	cyl_shape.height = size.y
	shape.shape = cyl_shape
	shape.position = Vector3(0, size.y * 0.5, 0)
	add_child(shape)
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = size.y
	mi.mesh = cm
	mi.material_override = Toon.wall_material(wall_color, Vector3(r * 2.0, size.y, r * 2.0), Color(1.0, 0.85, 0.5), sign_color, _seed, r)
	mi.position = Vector3(0, size.y * 0.5, 0)
	add_child(mi)
	# Glowing ring on the roof edge.
	var ring := MeshInstance3D.new()
	var rm := CylinderMesh.new()
	rm.top_radius = r + 0.3
	rm.bottom_radius = r + 0.3
	rm.height = 0.5
	ring.mesh = rm
	ring.material_override = Toon.glow(neon_color)
	ring.position = Vector3(0, size.y + 0.25, 0)
	add_child(ring)

# --- Helpers ----------------------------------------------------------------

# A walled block with windows and collision. `pos` is the block's centre.
func _block(block_size: Vector3, pos: Vector3) -> void:
	var shape := CollisionShape3D.new()
	var box_shape := BoxShape3D.new()
	box_shape.size = block_size
	shape.shape = box_shape
	shape.position = pos
	add_child(shape)
	var mat := Toon.wall_material(wall_color, block_size, Color(1.0, 0.85, 0.5), sign_color, _seed)
	_mesh_box(block_size, pos, mat)

func _trim(tier: Vector3, top_y: float) -> void:
	_mesh_box(Vector3(tier.x + 0.4, 0.5, tier.z + 0.4), Vector3(0, top_y + 0.25, 0), Toon.glow(neon_color))

func _add_sign(face: Vector3) -> void:
	if not sign_enabled:
		return
	var sign_h := minf(face.y * 0.4, 12.0)
	_mesh_box(Vector3(1.2, sign_h, 0.4), Vector3(face.x * 0.5 - 2.0, 4.0 + sign_h * 0.5, face.z * 0.5 + 0.3), Toon.glow(sign_color))

func _mesh_box(box_size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = box_size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)
