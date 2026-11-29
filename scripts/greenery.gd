class_name Greenery
extends RefCounted
# Helpers that add plants to a node: bushes, hanging vines, grass and trees.
# Shared by Building, BuildingPiece and the city.

const LEAF_LOW := Color(0.07, 0.3, 0.2)
const LEAF_HIGH := Color(0.5, 0.88, 0.3)

static func bush(parent: Node3D, pos: Vector3, radius: float, seed_value: int = 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in range(3):
		var mi := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r := radius * rng.randf_range(0.6, 1.0)
		sm.radius = r
		sm.height = r * 1.7
		sm.radial_segments = 10
		sm.rings = 5
		mi.mesh = sm
		mi.material_override = Toon.foliage(LEAF_LOW, LEAF_HIGH, r, 0.04)
		mi.position = pos + Vector3(rng.randf_range(-1, 1), r * 0.7, rng.randf_range(-1, 1)) * radius * 0.5
		parent.add_child(mi)

# A vine hanging down from `top` (the top end). `normal` is the direction pointing out from the wall.
static func vine(parent: Node3D, top: Vector3, length: float, normal: Vector3, seed_value: int = 1) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var mat := Toon.foliage(LEAF_LOW, LEAF_HIGH, 1.0, 0.0)
	var stem := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, length, 0.12)
	stem.mesh = bm
	stem.material_override = Toon.material(Color(0.2, 0.3, 0.15), 0.0)
	stem.position = top + normal * 0.12 + Vector3(0, -length * 0.5, 0)
	parent.add_child(stem)
	var n := int(length / 1.6)
	for i in range(n):
		var leaf := MeshInstance3D.new()
		var sm := SphereMesh.new()
		var r := rng.randf_range(0.35, 0.6)
		sm.radius = r
		sm.height = r * 1.6
		sm.radial_segments = 8
		sm.rings = 4
		leaf.mesh = sm
		leaf.material_override = mat
		var side := Vector3(normal.z, 0, -normal.x) * rng.randf_range(-0.35, 0.35)
		leaf.position = top + normal * (0.25 + rng.randf() * 0.15) + side + Vector3(0, -length * (float(i) + 0.5) / n, 0)
		parent.add_child(leaf)

static func grass(parent: Node3D, pos: Vector3, area: Vector2, seed_value: int = 1, density: float = 3.0) -> void:
	var g := GrassPatch.new()
	g.area = area
	g.count = clampi(int(area.x * area.y * density), 20, 1400)
	g.seed_value = seed_value
	g.position = pos
	parent.add_child(g)

static func tree(parent: Node3D, pos: Vector3, height: float, canopy: float, seed_value: int = 1) -> void:
	var t := SolarTree.new()
	t.height = height
	t.canopy_radius = canopy
	t.seed_value = seed_value
	t.position = pos
	parent.add_child(t)

# A soil/lawn slab to sit grass on. Origin at the middle of its base.
static func lawn(parent: Node3D, pos: Vector3, area: Vector2, thickness: float = 0.3) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(area.x, thickness, area.y)
	mi.mesh = bm
	mi.material_override = Toon.surface("leafy_grass", Color(0.45, 0.6, 0.3), 0.5, 0.35, 0.0, 1.0, 0.0)
	mi.position = pos + Vector3(0, thickness * 0.5, 0)
	parent.add_child(mi)
