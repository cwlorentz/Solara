@tool
class_name Cable
extends Node3D
# A thick cable that sags between two points, with little glowing beads along it.
# Place the node where the cable starts, then set End to where it finishes (relative
# to the start) and Sag for how much it droops.

@export var end: Vector3 = Vector3(10, 0, 0):
	set(value):
		end = value
		_rebuild()
@export var sag: float = 2.0:
	set(value):
		sag = value
		_rebuild()
@export var thickness: float = 0.22:
	set(value):
		thickness = value
		_rebuild()
@export var glow_color: Color = Color(0.1, 0.95, 0.8):
	set(value):
		glow_color = value
		_rebuild()
@export var segments: int = 18:
	set(value):
		segments = value
		_rebuild()

func _ready() -> void:
	_rebuild()

func _point(t: float) -> Vector3:
	return end * t + Vector3(0, -sag * 4.0 * t * (1.0 - t), 0)

func _rebuild() -> void:
	if not is_node_ready():
		return
	for c in get_children():
		remove_child(c)
		c.free()
	var wire_mat := Toon.material(Color(0.12, 0.14, 0.2), 0.0)
	var bead_mat := Toon.glow(glow_color, 3.0)
	var n := maxi(segments, 2)
	for i in range(n):
		var a := _point(float(i) / n)
		var b := _point(float(i + 1) / n)
		var seg_len := a.distance_to(b)
		if seg_len < 0.001:
			continue
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(thickness, thickness, seg_len + 0.02)
		mi.mesh = bm
		mi.material_override = wire_mat
		mi.transform = Transform3D(Basis.looking_at(b - a, Vector3.UP), (a + b) * 0.5)
		add_child(mi)
		if i % 3 == 1:
			var bead := MeshInstance3D.new()
			var sm := SphereMesh.new()
			sm.radius = thickness * 1.4
			sm.height = thickness * 2.8
			sm.radial_segments = 8
			sm.rings = 4
			bead.mesh = sm
			bead.material_override = bead_mat
			bead.position = a
			add_child(bead)
