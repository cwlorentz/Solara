@tool
class_name GrassPatch
extends MultiMeshInstance3D
# A patch of swaying grass. Add it with Add Node -> GrassPatch, then change Area,
# Count and the colors in the Inspector. Its origin is the middle of the patch.

@export var area: Vector2 = Vector2(8, 8):
	set(value):
		area = value
		_rebuild()
@export var count: int = 600:
	set(value):
		count = value
		_rebuild()
@export var blade_height: float = 0.7:
	set(value):
		blade_height = value
		_rebuild()
@export var base_color: Color = Color(0.1, 0.36, 0.2):
	set(value):
		base_color = value
		_rebuild()
@export var tip_color: Color = Color(0.65, 0.95, 0.35):
	set(value):
		tip_color = value
		_rebuild()
@export var seed_value: int = 1:
	set(value):
		seed_value = value
		_rebuild()

static var _blade: ArrayMesh
static var _shader: Shader

func _ready() -> void:
	_rebuild()

static func _blade_mesh() -> ArrayMesh:
	if _blade == null:
		# Two crossed upright quads; the shader cuts each into a triangle blade.
		var verts := PackedVector3Array()
		var uvs := PackedVector2Array()
		var idx := PackedInt32Array()
		for k in range(2):
			var a := float(k) * PI * 0.5
			var dx := cos(a) * 0.12
			var dz := sin(a) * 0.12
			var base := verts.size()
			verts.append(Vector3(-dx, 0, -dz))
			verts.append(Vector3(dx, 0, dz))
			verts.append(Vector3(dx, 1, dz))
			verts.append(Vector3(-dx, 1, -dz))
			uvs.append(Vector2(0, 0))
			uvs.append(Vector2(1, 0))
			uvs.append(Vector2(1, 1))
			uvs.append(Vector2(0, 1))
			idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_TEX_UV] = uvs
		arrays[Mesh.ARRAY_INDEX] = idx
		_blade = ArrayMesh.new()
		_blade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return _blade

func _rebuild() -> void:
	if not is_node_ready():
		return
	if _shader == null:
		_shader = load("res://shaders/grass.gdshader") as Shader
	var mat := ShaderMaterial.new()
	mat.shader = _shader
	mat.set_shader_parameter("base_color", base_color)
	mat.set_shader_parameter("tip_color", tip_color)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = _blade_mesh()
	mm.instance_count = count
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	for i in range(count):
		var pos := Vector3(rng.randf_range(-area.x * 0.5, area.x * 0.5), 0.0, rng.randf_range(-area.y * 0.5, area.y * 0.5))
		var h := blade_height * rng.randf_range(0.6, 1.3)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(rng.randf_range(0.8, 1.6), h, 1.0))
		mm.set_instance_transform(i, Transform3D(b, pos))
	multimesh = mm
	material_override = mat
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
