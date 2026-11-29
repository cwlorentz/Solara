@tool
class_name CoastalStart
extends Node3D
## Start area for the coastal solarpunk city: a lawn, a stretch of sea, and the first modular
## layered building (assets/models/coastal/layered_a.glb) with its real textures and props.

const BUILDING := "res://assets/models/coastal/layered_a.glb"
const GRASS := "res://assets/textures/leafy_grass/"

func _ready() -> void:
	_ground()
	_sea()
	var b: Node3D = (load(BUILDING) as PackedScene).instantiate()
	b.name = "LayeredBuilding"
	add_child(b)
	CoastalMaterials.apply(b)
	CoastalProps.apply(b)

func _ground() -> void:
	var body := StaticBody3D.new()
	body.name = "Lawn"
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(110, 1, 110)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(GRASS + "albedo.jpg")
	m.normal_enabled = true
	m.normal_texture = load(GRASS + "normal.jpg")
	m.roughness_texture = load(GRASS + "rough.jpg")
	m.albedo_color = Color(0.55, 0.8, 0.45)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3.ONE * 0.25
	mi.material_override = m
	body.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = bm.size
	cs.shape = bs
	body.add_child(cs)
	body.position = Vector3(-40, -0.5 - 0.02, 0)
	add_child(body)

func _sea() -> void:
	var mi := MeshInstance3D.new()
	mi.name = "Sea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(900, 900)
	mi.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.5, 0.62)
	m.roughness = 0.25
	m.metallic = 0.0
	mi.material_override = m
	# The sea starts at the lawn's +x edge and stretches to the horizon.
	mi.position = Vector3(15 + 450, -1.2, 0)
	add_child(mi)
