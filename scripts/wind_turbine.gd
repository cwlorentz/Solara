@tool
class_name WindTurbine
extends Node3D
# A slow-spinning wind turbine. Origin is the bottom of the tower; the blades face -Z.
# Change Height, Blade Length and Spin Speed in the Inspector.

@export var height: float = 14.0:
	set(value):
		height = value
		_rebuild()
@export var blade_length: float = 5.5:
	set(value):
		blade_length = value
		_rebuild()
@export var spin_speed: float = 1.1
@export var color: Color = Color(0.92, 0.95, 0.97):
	set(value):
		color = value
		_rebuild()

var _rotor: Node3D

func _ready() -> void:
	_rebuild()

func _rebuild() -> void:
	if not is_node_ready():
		return
	for c in get_children():
		remove_child(c)
		c.free()
	var mat := Toon.material(color, 0.05)
	var tower := MeshInstance3D.new()
	var tm := CylinderMesh.new()
	tm.top_radius = 0.25
	tm.bottom_radius = 0.45
	tm.height = height
	tm.radial_segments = 10
	tower.mesh = tm
	tower.material_override = Toon.material(color, 0.05, 1)
	tower.position = Vector3(0, height * 0.5, 0)
	add_child(tower)
	var nacelle := MeshInstance3D.new()
	var nm := BoxMesh.new()
	nm.size = Vector3(0.8, 0.8, 2.0)
	nacelle.mesh = nm
	nacelle.material_override = mat
	nacelle.position = Vector3(0, height, 0)
	add_child(nacelle)
	_rotor = Node3D.new()
	_rotor.position = Vector3(0, height, -1.2)
	add_child(_rotor)
	var hub := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.35
	hm.height = 0.7
	hm.radial_segments = 8
	hm.rings = 4
	hub.mesh = hm
	hub.material_override = Toon.glow(Color(0.2, 1.0, 0.8), 2.5)
	_rotor.add_child(hub)
	for i in range(3):
		var blade := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.35, blade_length, 0.08)
		blade.mesh = bm
		blade.material_override = mat
		var arm := Node3D.new()
		arm.rotation.z = TAU * i / 3.0
		blade.position = Vector3(0, blade_length * 0.5 + 0.3, 0)
		arm.add_child(blade)
		_rotor.add_child(arm)

func _process(delta: float) -> void:
	if _rotor and not Engine.is_editor_hint():
		_rotor.rotation.z += spin_speed * delta
