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
enum WallLook { METAL_PANEL, RIBBED_METAL, SLATTED_METAL, MOSSY_PLASTER }

@export var style: Style = Style.BOX:
	set(value):
		style = value
		_rebuild()
@export var size: Vector3 = Vector3(24, 30, 24):
	set(value):
		size = value
		_rebuild()
@export var wall_look: WallLook = WallLook.METAL_PANEL:
	set(value):
		wall_look = value
		_rebuild()
@export var wall_color: Color = Color(0.62, 0.7, 0.8):
	set(value):
		wall_color = value
		_rebuild()
@export_range(0.0, 1.0) var moss_growth: float = 0.5:
	set(value):
		moss_growth = value
		_rebuild()
@export var roof_garden: bool = true:
	set(value):
		roof_garden = value
		_rebuild()
@export_range(0, 12) var vines: int = 4:
	set(value):
		vines = value
		_rebuild()
@export var signage_text: String = "":
	set(value):
		signage_text = value
		_rebuild()
@export var wind_turbine: bool = false:
	set(value):
		wind_turbine = value
		_rebuild()
@export var solar_roof: bool = false:
	set(value):
		solar_roof = value
		_rebuild()
@export var conduits: bool = true:
	set(value):
		conduits = value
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
var _tops: Array = []   # roof tops, for gardens: {pos, size}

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
	_tops.clear()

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
	if roof_garden:
		_add_roof_gardens()
	if wind_turbine or solar_roof:
		_add_roof_tech()
	if signage_text != "":
		_add_signage()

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
	mi.material_override = Toon.wall_material(wall_color, Vector3(r * 2.0, size.y, r * 2.0), Color(1.0, 0.85, 0.5), sign_color, _seed, r, true, int(wall_look), moss_growth)
	mi.position = Vector3(0, size.y * 0.5, 0)
	add_child(mi)
	_tops.append({"pos": Vector3(0, size.y + 0.5, 0), "size": Vector2(r * 1.6, r * 1.6)})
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
	var mat := Toon.wall_material(wall_color, block_size, Color(1.0, 0.85, 0.5), sign_color, _seed, 0.0, true, int(wall_look), moss_growth)
	_mesh_box(block_size, pos, mat)
	if conduits:
		_add_conduits(block_size, pos)
	if pos.y - block_size.y * 0.5 < 0.1:   # only the ground-level block grows vines
		_add_vines(block_size, pos)

func _trim(tier: Vector3, top_y: float) -> void:
	_tops.append({"pos": Vector3(0, top_y + 0.5, 0), "size": Vector2(tier.x, tier.z)})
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

# Glowing conduits up the corners and a bundle of pipes on one face: the metal-and-wire look.
func _add_conduits(block_size: Vector3, pos: Vector3) -> void:
	var glow := Toon.glow(neon_color, 1.8)
	var dark := Toon.material(Color(0.14, 0.16, 0.22), 0.0)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := Vector3(sx * (block_size.x * 0.5 + 0.12), pos.y, sz * (block_size.z * 0.5 + 0.12))
			_mesh_box(Vector3(0.4, block_size.y, 0.4), c, dark)
			_mesh_box(Vector3(0.16, block_size.y, 0.16), c + Vector3(sx * 0.12, 0, sz * 0.12), glow)
	# Pipe bundle on the +X face with glowing clamps.
	for i in range(3):
		var z := -block_size.z * 0.18 + i * 0.7
		_mesh_box(Vector3(0.3, block_size.y * 0.96, 0.3), Vector3(block_size.x * 0.5 + 0.18, pos.y, z), dark)
	var clamps := int(block_size.y / 6.0)
	for k in range(clamps):
		_mesh_box(Vector3(0.45, 0.22, 2.0), Vector3(block_size.x * 0.5 + 0.2, 3.0 + k * 6.0, -block_size.z * 0.18 + 0.7), glow)

func _add_vines(block_size: Vector3, pos: Vector3) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_seed) + 11
	var faces := [Vector3.RIGHT, Vector3.LEFT, Vector3(0, 0, 1), Vector3(0, 0, -1)]
	for i in range(vines):
		var normal: Vector3 = faces[rng.randi() % 4]
		var along := Vector3(normal.z, 0, -normal.x)
		var half := block_size.z * 0.5 if absf(normal.x) > 0.5 else block_size.x * 0.5
		var top_y := rng.randf_range(0.4, 0.95) * block_size.y
		var length := minf(rng.randf_range(5.0, 18.0), top_y)
		var anchor := Vector3(normal.x * block_size.x * 0.5, 0, normal.z * block_size.z * 0.5) + along * rng.randf_range(-0.4, 0.4) * half * 2.0
		Greenery.vine(self, Vector3(anchor.x, top_y, anchor.z), length, normal, i + int(_seed))

func _add_roof_gardens() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(_seed) + 5
	var first := 0
	if style == Style.STEPPED or style == Style.TOWER:
		first = maxi(_tops.size() - 1, 0)   # lower tiers are covered by the tiers above
	for i in range(first, _tops.size()):
		var t: Dictionary = _tops[i]
		var area: Vector2 = (t["size"] as Vector2) * 0.78
		if area.x < 4.0 or area.y < 4.0:
			continue
		var top: Vector3 = t["pos"]
		Greenery.lawn(self, top, area, 0.35)
		Greenery.grass(self, top + Vector3(0, 0.35, 0), area * 0.95, i + int(_seed), 2.2)
		for b in range(2):
			Greenery.bush(self, top + Vector3(rng.randf_range(-0.4, 0.4) * area.x, 0.35, rng.randf_range(-0.4, 0.4) * area.y), rng.randf_range(0.9, 1.5), b + i * 3 + int(_seed))
		if minf(area.x, area.y) > 12.0:
			Greenery.tree(self, top + Vector3(rng.randf_range(-0.3, 0.3) * area.x, 0.35, rng.randf_range(-0.3, 0.3) * area.y), 6.5, 2.6, i + int(_seed))

# Wind turbine and solar panels on the largest roof.
func _add_roof_tech() -> void:
	if _tops.is_empty():
		return
	var t: Dictionary = _tops[_tops.size() - 1]
	var area: Vector2 = t["size"]
	var top: Vector3 = t["pos"]
	if wind_turbine and minf(area.x, area.y) > 6.0:
		var turbine := WindTurbine.new()
		turbine.position = top + Vector3(area.x * 0.32, 0.4, area.y * 0.28)
		turbine.height = clampf(size.y * 0.35, 9.0, 18.0)
		add_child(turbine)
	if solar_roof and minf(area.x, area.y) > 8.0:
		var cols := clampi(int(area.x / 6.0), 1, 3)
		for i in range(cols):
			var panel := BuildingPiece.new()
			panel.kind = BuildingPiece.Kind.SOLAR_PANEL
			panel.size = Vector3(4.0, 1.4, 2.4)
			panel.glow_color = neon_color
			panel.position = top + Vector3(-area.x * 0.3 + i * 5.0, 0.4, -area.y * 0.3)
			add_child(panel)

# A neon shop sign with text on the street-facing (+Z) side of the ground-level block.
func _add_signage() -> void:
	var w := clampf(size.x * 0.55, 6.0, 12.0)
	var z := size.z * 0.5
	if style == Style.ROUND:
		z = minf(size.x, size.z) * 0.5
	var y := 6.5
	_mesh_box(Vector3(w + 0.6, 2.6, 0.35), Vector3(0, y, z + 0.35), Toon.material(Color(0.07, 0.1, 0.14), 0.0))
	_mesh_box(Vector3(w + 0.8, 0.12, 0.45), Vector3(0, y + 1.35, z + 0.35), Toon.glow(neon_color, 2.5))
	_mesh_box(Vector3(w + 0.8, 0.12, 0.45), Vector3(0, y - 1.35, z + 0.35), Toon.glow(neon_color, 2.5))
	var label := Label3D.new()
	label.text = signage_text
	label.font_size = 96
	label.pixel_size = 0.0115 * (w / 10.0) * 1.0
	label.modulate = sign_color.lerp(Color.WHITE, 0.55)
	label.outline_size = 12
	label.outline_modulate = sign_color.darkened(0.5)
	label.position = Vector3(0, y, z + 0.6)
	add_child(label)
