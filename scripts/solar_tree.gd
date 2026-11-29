@tool
class_name SolarTree
extends StaticBody3D
# A stylised tree with a textured trunk, a leafy swaying canopy and glowing lantern fruit.
# Add with Add Node -> SolarTree; change Height, Canopy Radius and colors in the Inspector.
# Its origin is the bottom of the trunk.

@export var height: float = 8.0:
	set(value):
		height = value
		_rebuild()
@export var canopy_radius: float = 4.0:
	set(value):
		canopy_radius = value
		_rebuild()
@export var leaf_low: Color = Color(0.08, 0.32, 0.2):
	set(value):
		leaf_low = value
		_rebuild()
@export var leaf_high: Color = Color(0.55, 0.9, 0.3):
	set(value):
		leaf_high = value
		_rebuild()
@export var glow_color: Color = Color(1.0, 0.75, 0.25):
	set(value):
		glow_color = value
		_rebuild()
@export var lanterns: int = 6:
	set(value):
		lanterns = value
		_rebuild()
@export var seed_value: int = 1:
	set(value):
		seed_value = value
		_rebuild()

func _ready() -> void:
	_rebuild()

func _rebuild() -> void:
	if not is_node_ready():
		return
	for c in get_children():
		remove_child(c)
		c.free()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value

	var trunk_h := height * 0.6
	var trunk_r := maxf(canopy_radius * 0.09, 0.15)

	var shape := CollisionShape3D.new()
	var cs := CylinderShape3D.new()
	cs.radius = trunk_r
	cs.height = trunk_h
	shape.shape = cs
	shape.position = Vector3(0, trunk_h * 0.5, 0)
	add_child(shape)

	var trunk := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = trunk_r * 0.65
	tm.bottom_radius = trunk_r
	tm.height = trunk_h
	tm.radial_segments = 10
	trunk.mesh = tm
	var bark := Toon.surface("bark_brown_01", Color(0.9, 0.8, 0.7), 0.3, 0.6, 0.0, 1.0, 0.0)
	bark.next_pass = Toon.outline(0.05, 1)
	trunk.material_override = bark
	trunk.position = Vector3(0, trunk_h * 0.5, 0)
	add_child(trunk)

	# Canopy: a cluster of overlapping leafy blobs.
	var blobs := 6
	var top := Vector3(0, trunk_h + canopy_radius * 0.3, 0)
	for i in range(blobs):
		var r := canopy_radius * rng.randf_range(0.55, 0.8)
		var off := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 0.7), rng.randf_range(-1, 1)).normalized() * canopy_radius * rng.randf_range(0.3, 0.7)
		if i == 0:
			off = Vector3.ZERO
			r = canopy_radius
		var blob := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = r
		sm.height = r * 2.0
		sm.radial_segments = 12
		sm.rings = 6
		blob.mesh = sm
		blob.material_override = Toon.foliage(leaf_low, leaf_high, r)
		blob.position = top + off
		add_child(blob)

	# Glowing lantern fruit hanging in the canopy.
	var glow := Toon.glow(glow_color, 3.0)
	for i in range(lanterns):
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.5, 0.6), rng.randf_range(-1, 1)).normalized()
		var fruit := MeshInstance3D.new()
		var fm := SphereMesh.new()
		fm.radius = 0.18
		fm.height = 0.36
		fm.radial_segments = 8
		fm.rings = 4
		fruit.mesh = fm
		fruit.material_override = glow
		fruit.position = top + dir * canopy_radius * 0.95
		add_child(fruit)
