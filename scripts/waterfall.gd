@tool
class_name Waterfall
extends Node3D
# A waterfall: a sheet of falling water with a glowing pool and foam at the bottom.
# Its origin is the bottom, at the middle of the sheet. The sheet faces +Z.
# Turn it with the rotate tool to face a different way.

@export var width: float = 3.0:
	set(value):
		width = value
		_rebuild()
@export var height: float = 20.0:
	set(value):
		height = value
		_rebuild()
@export var pool_radius: float = 2.5:
	set(value):
		pool_radius = value
		_rebuild()

static var _shader: Shader

func _ready() -> void:
	_rebuild()

func _rebuild() -> void:
	if not is_node_ready():
		return
	for c in get_children():
		remove_child(c)
		c.free()
	if _shader == null:
		_shader = load("res://shaders/water.gdshader") as Shader

	var sheet := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(width, height)
	sheet.mesh = qm
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	sheet.material_override = mat
	sheet.position = Vector3(0, height * 0.5, 0)
	sheet.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(sheet)

	# Pool.
	var pool := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = pool_radius
	cm.bottom_radius = pool_radius
	cm.height = 0.2
	pool.mesh = cm
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.1, 0.65, 0.8, 0.75)
	pm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pm.emission_enabled = true
	pm.emission = Color(0.1, 0.8, 0.9)
	pm.emission_energy_multiplier = 0.8
	pool.material_override = pm
	pool.position = Vector3(0, 0.1, pool_radius * 0.5)
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pool)

	# A soft glow where the water lands.
	var glow := OmniLight3D.new()
	glow.light_color = Color(0.4, 0.95, 1.0)
	glow.light_energy = 1.5
	glow.omni_range = pool_radius * 4.0
	glow.position = Vector3(0, 1.0, pool_radius * 0.6)
	add_child(glow)
