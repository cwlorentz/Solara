class_name CoastalProps
extends RefCounted
## Swaps the marker points in a coastal building .glb for real, sourced models (Poly Haven, CC0):
##   PROP__<model>__<n>            a whole model, e.g. wine_barrel_01. The marker's scale is its height in metres.
##   PROP__<model>--<part>__<n>    one object out of a model that holds several (e.g. a single rock).
##   KIT__<model>__<part>__<n>     one part of a kit (gutter, pipe...). The marker's scale stretches the part;
##                                 its position is the centre of the part.

const DIR := "res://assets/models/polyhaven/"

static var _scenes: Dictionary = {}

static func _load(model: String) -> PackedScene:
	if not _scenes.has(model):
		var path := DIR + model + "/" + model + ".gltf"
		_scenes[model] = load(path) if ResourceLoader.exists(path) else null
	return _scenes[model]

static func _aabb(n: Node, xf := Transform3D.IDENTITY) -> AABB:
	var out := AABB()
	var first := true
	if n is MeshInstance3D:
		out = xf * (n as MeshInstance3D).get_aabb()
		first = false
	for c in n.get_children():
		if c is Node3D:
			var a := _aabb(c, xf * (c as Node3D).transform)
			if a.size != Vector3.ZERO:
				out = a if first else out.merge(a)
				first = false
	return out

static func apply(root: Node) -> void:
	for n in root.find_children("PROP__*", "Node3D", true, false):
		var bits := String(n.name).split("__")
		if bits.size() < 3:
			continue
		var kind := bits[1]
		var model := kind
		var part := ""
		if "--" in kind:
			model = kind.split("--")[0]
			part = kind.split("--")[1]
		var ps := _load(model)
		if ps == null:
			continue
		var inst: Node3D = ps.instantiate()
		if part != "":
			var found := _find_part(inst, model + "_" + part, part)
			if found == null:
				inst.free()
				continue
			inst = _isolate(inst, found)
		var bb := _aabb(inst)
		if bb.size.y < 0.001:
			continue
		var height := (n as Node3D).scale.y
		var s := height / bb.size.y
		(n as Node3D).scale = Vector3.ONE
		inst.scale = Vector3.ONE * s
		inst.position = Vector3(-(bb.position.x + bb.size.x / 2) * s, -bb.position.y * s, -(bb.position.z + bb.size.z / 2) * s)
		n.add_child(inst)
	for n in root.find_children("LIGHT__*", "Node3D", true, false):
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.88, 0.7)
		l.light_energy = 0.9
		l.omni_range = 5.0
		l.shadow_enabled = false
		n.add_child(l)
	for n in root.find_children("KIT__*", "Node3D", true, false):
		var bits := String(n.name).split("__")
		if bits.size() < 4:
			continue
		var ps := _load(bits[1])
		if ps == null:
			continue
		var inst: Node3D = ps.instantiate()
		# a part name ending in _ORIGIN keeps the model's own origin (so pipe joints line up exactly)
		var keep_origin := bits[2].ends_with("_ORIGIN")
		var part_name := bits[2].trim_suffix("_ORIGIN")
		var found := inst.find_child(part_name, true, false) as Node3D
		if found == null:
			inst.free()
			continue
		inst = _isolate(inst, found)
		var bb := _aabb(inst)
		if not keep_origin:
			inst.position = -(bb.position + bb.size / 2)
		var holder := Node3D.new()
		holder.add_child(inst)
		n.add_child(holder)

# Pulls one named object out of a multi-object model and recentres it.
static func _find_part(inst: Node, full: String, short: String) -> Node3D:
	var f := inst.find_child(full, true, false)
	if f == null:
		f = inst.find_child(short, true, false)
	return f as Node3D

static func _isolate(inst: Node3D, part: Node3D) -> Node3D:
	var copy := part.duplicate() as Node3D
	copy.transform = Transform3D.IDENTITY
	inst.free()
	return copy
