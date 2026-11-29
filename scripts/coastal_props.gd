class_name CoastalProps
extends RefCounted
## Replaces the PROP_* marker points in a coastal building .glb with free CC0 models from
## Poly Haven (barrels, potted plants, clay pots...). The marker's scale is the prop's height in metres.

const DIR := "res://assets/models/polyhaven/"
const ALIASES := {"potted_plant": "potted_plant_01"}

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
	for n in root.find_children("PROP_*", "Node3D", true, false):
		var kind := ""
		for k in ["planter_pot_clay", "potted_plant", "wine_barrel_01"]:
			if String(n.name).begins_with("PROP_" + k):
				kind = k
		if kind == "":
			continue
		var model: String = ALIASES.get(kind, kind)
		var path := DIR + model + "/" + model + ".gltf"
		if not ResourceLoader.exists(path):
			continue
		var height := (n as Node3D).scale.y
		var inst: Node3D = (load(path) as PackedScene).instantiate()
		var bb := _aabb(inst)
		if bb.size.y < 0.001:
			continue
		var s := height / bb.size.y
		(n as Node3D).scale = Vector3.ONE
		inst.scale = Vector3.ONE * s
		inst.position = Vector3(-(bb.position.x + bb.size.x / 2) * s, -bb.position.y * s, -(bb.position.z + bb.size.z / 2) * s)
		n.add_child(inst)
