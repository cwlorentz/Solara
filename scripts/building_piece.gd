@tool
class_name BuildingPiece
extends StaticBody3D
# One snap-together piece of a building or of the city around it. Stack and place pieces to build your own.
#
# How to use:
#   - In the FileSystem panel open scenes/kit/ and drag a piece into your scene.
#   - Or Add Node -> search "BuildingPiece" and pick a Kind in the Inspector.
#   - Pieces snap to a grid when you move them (set Snap in the Inspector),
#     and turn in 90 degree steps.
#   - A piece's origin is the centre of its base, so to stack one on another,
#     set the upper piece's Y to the lower piece's height (usually 4 or 8).
#   - Change Size, Wall Color and Glow Color in the Inspector.
#
# Kinds: WALL_BLOCK, ROOF_CAP, BALCONY, AWNING, PILLARS, TANK, ANTENNA, SIGN_PANEL,
#   SOLAR_PANEL, ROOF_GARDEN, PLANTER, VINES (hangs down from its origin),
#   SKYBRIDGE (Size X = length, Z = width; walkable, with a garden),
#   WALKWAY_RING (Size = the footprint it goes around; Ring Width = how wide the walkway is),
#   RAMP (Size X = width, Y = how high it rises, Z = how long; it climbs toward -Z).

enum Kind { WALL_BLOCK, ROOF_CAP, BALCONY, AWNING, PILLARS, TANK, ANTENNA, SIGN_PANEL, SOLAR_PANEL, ROOF_GARDEN, PLANTER, VINES, SKYBRIDGE, WALKWAY_RING, RAMP }

@export var kind: Kind = Kind.WALL_BLOCK:
	set(value):
		kind = value
		_rebuild()
@export var size: Vector3 = Vector3(12, 4, 12):
	set(value):
		size = value
		_rebuild()
@export var wall_color: Color = Color(0.62, 0.7, 0.8):
	set(value):
		wall_color = value
		_rebuild()
@export var glow_color: Color = Color(0.1, 0.95, 0.8):
	set(value):
		glow_color = value
		_rebuild()
@export var ring_width: float = 3.0:
	set(value):
		ring_width = value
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

func _metal(tint_strength: float = 0.75) -> ShaderMaterial:
	var m := Toon.surface("blue_metal_plate", wall_color, tint_strength, 0.25, 0.1, 3.0)
	m.next_pass = Toon.outline(0.06, 0)
	return m

func _rebuild() -> void:
	if not is_node_ready():
		return
	for c in get_children():
		remove_child(c)
		c.free()
	var seed_value := int(absf(position.x * 7.0 + position.z * 13.0)) % 97
	match kind:
		Kind.WALL_BLOCK:
			_solid(size, Vector3(0, size.y * 0.5, 0), Toon.wall_material(wall_color, size, Color(1.0, 0.85, 0.5), glow_color, float(seed_value), 0.0, true, 0, 0.2))
		Kind.ROOF_CAP:
			_solid(size, Vector3(0, size.y * 0.5, 0), _metal())
			_visual_box(Vector3(size.x + 0.2, 0.3, size.z + 0.2), Vector3(0, size.y + 0.15, 0), Toon.glow(glow_color))
		Kind.BALCONY:
			_solid(Vector3(size.x, 0.4, size.z), Vector3(0, 0.2, 0), _metal())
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
					_solid(Vector3(col_w, size.y, col_w), p, _metal())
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
			var tm := Toon.surface("blue_metal_plate", wall_color, 0.7, 0.3, 0.0, 1.0, 0.0)
			tm.next_pass = Toon.outline(0.06, 1)
			mi.material_override = tm
			mi.position = Vector3(0, size.y * 0.5, 0)
			add_child(mi)
		Kind.ANTENNA:
			_solid(Vector3(minf(size.x, 0.4), size.y, minf(size.z, 0.4)), Vector3(0, size.y * 0.5, 0), _metal())
			_visual_box(Vector3(0.8, 0.8, 0.8), Vector3(0, size.y, 0), Toon.glow(glow_color, 4.0))
		Kind.SIGN_PANEL:
			_solid(size, Vector3(0, size.y * 0.5, 0), Toon.glow(glow_color, 2.2))
		Kind.SOLAR_PANEL:
			_build_solar_panel()
		Kind.ROOF_GARDEN:
			_collider(Vector3(size.x, 0.4, size.z), Vector3(0, 0.2, 0))
			_visual_box(Vector3(size.x + 0.4, 0.5, size.z + 0.4), Vector3(0, 0.25, 0), _metal())
			Greenery.lawn(self, Vector3(0, 0.4, 0), Vector2(size.x, size.z), 0.25)
			Greenery.grass(self, Vector3(0, 0.65, 0), Vector2(size.x, size.z) * 0.95, seed_value, 2.5)
			Greenery.bush(self, Vector3(size.x * 0.25, 0.65, size.z * 0.2), 1.1, seed_value)
			Greenery.bush(self, Vector3(-size.x * 0.3, 0.65, -size.z * 0.25), 1.3, seed_value + 1)
			if minf(size.x, size.z) > 9.0:
				Greenery.tree(self, Vector3(0, 0.65, 0), 6.0, 2.4, seed_value)
		Kind.PLANTER:
			_solid(Vector3(size.x, 1.0, size.z), Vector3(0, 0.5, 0), _metal())
			_visual_box(Vector3(size.x * 0.96, 0.15, size.z * 0.9), Vector3(0, 1.0, 0), Toon.glow(glow_color, 1.5))
			Greenery.lawn(self, Vector3(0, 1.0, 0), Vector2(size.x * 0.9, size.z * 0.8), 0.15)
			var n := maxi(int(size.x / 2.2), 1)
			for i in range(n):
				var x := (-size.x * 0.5 + (float(i) + 0.5) * size.x / n)
				Greenery.bush(self, Vector3(x, 1.1, 0), 0.8, seed_value + i)
			Greenery.vine(self, Vector3(0, 0.9, size.z * 0.5), 2.2, Vector3(0, 0, 1), seed_value)
		Kind.VINES:
			var count := maxi(int(size.x / 1.1), 1)
			for i in range(count):
				var x := -size.x * 0.5 + (float(i) + 0.5) * size.x / count
				var rng := RandomNumberGenerator.new()
				rng.seed = seed_value + i
				Greenery.vine(self, Vector3(x, 0, 0), size.y * rng.randf_range(0.55, 1.0), Vector3(0, 0, 1), seed_value + i)
		Kind.SKYBRIDGE:
			_build_skybridge(seed_value)
		Kind.WALKWAY_RING:
			_build_ring(seed_value)
		Kind.RAMP:
			_build_ramp()

func _build_solar_panel() -> void:
	var tilt := deg_to_rad(-28.0)
	var panel := _visual_box(Vector3(size.x, 0.12, size.z), Vector3(0, size.y, 0), Toon.material(Color(0.1, 0.2, 0.42), 0.05))
	panel.rotation.x = tilt
	var line_mat := Toon.glow(glow_color, 1.2)
	var cols := maxi(int(size.x / 1.0), 2)
	for i in range(1, cols):
		var l := _visual_box(Vector3(0.06, 0.14, size.z * 0.98), Vector3(-size.x * 0.5 + i * size.x / cols, size.y, 0), line_mat)
		l.rotation.x = tilt
	for x in [-size.x * 0.4, size.x * 0.4]:
		_solid(Vector3(0.2, size.y, 0.2), Vector3(x, size.y * 0.5, 0), _metal())

func _build_skybridge(seed_value: int) -> void:
	var length := size.x
	var width := size.z
	var deck := Vector3(length, 0.6, width)
	_solid(deck, Vector3(0, 0.3, 0), _metal())
	# Glowing underside and edge strips.
	_visual_box(Vector3(length, 0.15, 0.3), Vector3(0, 0.05, width * 0.5 - 0.2), Toon.glow(glow_color, 2.5))
	_visual_box(Vector3(length, 0.15, 0.3), Vector3(0, 0.05, -width * 0.5 + 0.2), Toon.glow(glow_color, 2.5))
	# Support beams under the deck.
	for sz in [-1.0, 1.0]:
		_visual_box(Vector3(length, 0.5, 0.4), Vector3(0, -0.2, sz * (width * 0.5 - 0.4)), _metal())
	# Garden strip down the middle.
	var garden := Vector2(length - 1.0, width * 0.45)
	Greenery.lawn(self, Vector3(0, 0.6, 0), garden, 0.25)
	Greenery.grass(self, Vector3(0, 0.85, 0), garden * 0.97, seed_value, 3.0)
	var n := maxi(int(length / 5.0), 1)
	for i in range(n):
		var x := -length * 0.5 + (float(i) + 0.5) * length / n
		var side := 1.0 if i % 2 == 0 else -1.0
		Greenery.bush(self, Vector3(x, 0.85, side * width * 0.1), 0.9, seed_value + i)
		if i % 3 == 1:
			Greenery.tree(self, Vector3(x, 0.85, -side * width * 0.1), 5.0, 2.0, seed_value + i)
	# Railings with glowing top rails, posts and lamps.
	for sz in [-1.0, 1.0]:
		_visual_box(Vector3(length, 0.12, 0.12), Vector3(0, 1.5, sz * width * 0.5), Toon.glow(glow_color, 1.6))
		var posts := maxi(int(length / 3.0), 2)
		for i in range(posts + 1):
			var x := -length * 0.5 + i * length / posts
			_visual_box(Vector3(0.12, 0.9, 0.12), Vector3(x, 1.05, sz * width * 0.5), _metal())
	var lamps := maxi(int(length / 7.0), 1)
	for i in range(lamps):
		var x := -length * 0.5 + (float(i) + 0.5) * length / lamps
		_visual_box(Vector3(0.14, 3.2, 0.14), Vector3(x, 2.2, width * 0.5), _metal())
		_visual_box(Vector3(0.5, 0.3, 0.5), Vector3(x, 3.9, width * 0.5), Toon.glow(Color(1.0, 0.8, 0.45), 4.0))

func _build_ring(seed_value: int) -> void:
	var rw := ring_width
	var th := 0.5
	var ox := size.x * 0.5 + rw * 0.5
	var oz := size.z * 0.5 + rw * 0.5
	var slabs := [
		[Vector3(size.x + rw * 2.0, th, rw), Vector3(0, th * 0.5, oz)],
		[Vector3(size.x + rw * 2.0, th, rw), Vector3(0, th * 0.5, -oz)],
		[Vector3(rw, th, size.z), Vector3(ox, th * 0.5, 0)],
		[Vector3(rw, th, size.z), Vector3(-ox, th * 0.5, 0)],
	]
	var glow := Toon.glow(glow_color, 1.6)
	for k in range(slabs.size()):
		var sb: Vector3 = slabs[k][0]
		var sp: Vector3 = slabs[k][1]
		_solid(sb, sp, _metal())
		# Planting strip on the outer half of the walkway.
		var outward := Vector3(signf(sp.x), 0, signf(sp.z))
		var strip := Vector2(sb.x, sb.z)
		if absf(sp.x) > absf(sp.z):
			strip.x = rw * 0.4
			Greenery.grass(self, sp + Vector3(outward.x * rw * 0.28, th, 0), Vector2(strip.x, strip.y * 0.95), seed_value + k, 3.0)
		else:
			strip.y = rw * 0.4
			Greenery.grass(self, sp + Vector3(0, th, outward.z * rw * 0.28), Vector2(strip.x * 0.95, strip.y), seed_value + k, 3.0)
	# Outer railing.
	var ex := size.x * 0.5 + rw
	var ez := size.z * 0.5 + rw
	_visual_box(Vector3(ex * 2.0, 0.12, 0.12), Vector3(0, 1.5, ez), glow)
	_visual_box(Vector3(ex * 2.0, 0.12, 0.12), Vector3(0, 1.5, -ez), glow)
	_visual_box(Vector3(0.12, 0.12, ez * 2.0), Vector3(ex, 1.5, 0), glow)
	_visual_box(Vector3(0.12, 0.12, ez * 2.0), Vector3(-ex, 1.5, 0), glow)
	for corner in [Vector3(1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, 1), Vector3(-1, 0, -1)]:
		_visual_box(Vector3(0.18, 1.5, 0.18), Vector3(corner.x * ex, 0.75 + th, corner.z * ez), _metal())
		Greenery.bush(self, Vector3(corner.x * (ex - 0.9), th, corner.z * (ez - 0.9)), 0.8, seed_value)

func _build_ramp() -> void:
	var run := size.z
	var rise := size.y
	var angle := atan2(rise, run)
	var length := sqrt(run * run + rise * rise)
	var slab := Vector3(size.x, 0.5, length)
	var holder := Node3D.new()
	holder.position = Vector3(0, rise * 0.5, 0)
	holder.rotation.x = angle   # +X rotation raises the -Z end
	add_child(holder)
	var shape := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = slab
	shape.shape = bs
	shape.position = holder.position
	shape.rotation.x = angle
	add_child(shape)
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = slab
	mi.mesh = bm
	mi.material_override = _metal()
	holder.add_child(mi)
	for sx in [-1.0, 1.0]:
		var edge := MeshInstance3D.new()
		var em := BoxMesh.new()
		em.size = Vector3(0.15, 0.2, length)
		edge.mesh = em
		edge.material_override = Toon.glow(glow_color, 2.0)
		edge.position = Vector3(sx * (size.x * 0.5 - 0.1), 0.3, 0)
		holder.add_child(edge)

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
