extends Node3D
# Drop 3D model files (.glb, .gltf, .obj, .fbx) into res://assets/imported/ and
# press Play: every model is loaded, scaled to a sensible size and lined up on
# the street with a name label above it. No code needed.
#
# Tips
#  - .glb is the best format (a single file, includes textures).
#  - Models too big or small? They are auto-scaled so the largest side is
#    `target_size` metres. Turn off `auto_scale` to keep original sizes.

const EXTENSIONS := ["glb", "gltf", "obj", "fbx"]

@export_dir var folder: String = "res://assets/imported"
@export var auto_scale: bool = true
@export var target_size: float = 4.0
@export var spacing: float = 7.0

func _ready() -> void:
	var files := _list_models()
	if files.is_empty():
		print("[AssetShowcase] No models found in ", folder)
		return
	var i := 0
	for file_name in files:
		var path := folder.path_join(file_name)
		var res := load(path)
		if res == null:
			push_warning("[AssetShowcase] Could not load %s (is it imported in the editor?)" % path)
			continue
		if not (res is PackedScene):
			push_warning("[AssetShowcase] %s is not a 3D scene, skipping" % path)
			continue
		var model: Node3D = (res as PackedScene).instantiate() as Node3D
		if model == null:
			continue
		var holder := Node3D.new()
		holder.name = file_name.get_basename()
		holder.position = Vector3(0, 0, i * spacing)
		add_child(holder)
		holder.add_child(model)
		_fit(model)
		_add_label(holder, file_name.get_basename())
		i += 1
	print("[AssetShowcase] Placed %d model(s) from %s" % [i, folder])

func _list_models() -> Array[String]:
	var found: Array[String] = []
	var dir := DirAccess.open(folder)
	if dir == null:
		return found
	for f in dir.get_files():
		# In the editor and in exported games the real file can show up with an
		# .import or .remap suffix, so strip that and de-duplicate.
		var name_clean := f.trim_suffix(".import").trim_suffix(".remap")
		if name_clean.get_extension().to_lower() in EXTENSIONS and not found.has(name_clean):
			found.append(name_clean)
	found.sort()
	return found

func _collect_meshes(node: Node, out: Array) -> void:
	if node is MeshInstance3D:
		out.append(node)
	for c in node.get_children():
		_collect_meshes(c, out)

# Scale the model to target_size and sit it on the ground, centred on its spot.
func _fit(model: Node3D) -> void:
	var meshes: Array = []
	_collect_meshes(model, meshes)
	if meshes.is_empty():
		return
	var box := AABB()
	var first := true
	for m in meshes:
		var mi: MeshInstance3D = m
		# Measure in the model's own space so the spot it is placed at doesn't matter.
		var b: AABB = (model.global_transform.affine_inverse() * mi.global_transform) * mi.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var biggest := maxf(box.size.x, maxf(box.size.y, box.size.z))
	var s := 1.0
	if auto_scale and biggest > 0.0001:
		s = target_size / biggest
	model.scale = Vector3.ONE * s
	var centre := box.get_center() * s
	model.position = Vector3(-centre.x, -box.position.y * s, -centre.z)

func _add_label(holder: Node3D, text: String) -> void:
	var label := Label3D.new()
	label.text = text
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.font_size = 64
	label.pixel_size = 0.01
	label.modulate = Color(0.4, 1.0, 1.0)
	label.outline_modulate = Color(0.0, 0.0, 0.1)
	label.no_depth_test = true
	label.position = Vector3(0, target_size + 1.0, 0)
	holder.add_child(label)
