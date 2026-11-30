class_name ScaleRef
extends RefCounted
## Real-world reference sizes, in metres. Everything in the landscape prototype is built from these,
## so buildings, doors, containers, boats and streets keep believable proportions next to the
## 1.8 m player. Poly Haven models are authored in real metres; use `measure()` to check any model.
##
## Sources (typical standards, all rounded):
##  - ISO 668 shipping containers: 20 ft = 6.058 x 2.438 x 2.591 m, 40 ft = 12.192 x 2.438 x 2.591 m
##  - Doors: 0.9-1.0 m wide x 2.1-2.2 m high (building codes); roll-up warehouse doors 3.5-4.5 m
##  - Storeys: 2.7-3.2 m floor to floor; windows ~1.2 x 1.4 m with the sill ~0.9 m above the floor
##  - Stairs: riser 0.15-0.18 m, tread 0.26-0.30 m; street lanes 3-6 m, alleys 1.5-3 m
##  - Vehicles: small car 4.5 x 1.8 x 1.5 m; quay edge 1.5-2.5 m above the water line
##  - Roads: comfortable grade up to ~8-10 %, hard limit about 15 %; steeper means stairs

const HUMAN_HEIGHT := 1.8
const EYE_HEIGHT := 1.65
const DOOR := Vector2(1.0, 2.1)
const GARAGE_DOOR := Vector2(4.0, 4.2)
const STOREY := 3.0
const WINDOW := Vector2(1.2, 1.5)
const WINDOW_SILL := 0.9
const STAIR_RISER := 0.17
const STAIR_TREAD := 0.28
const CONTAINER_20 := Vector3(6.058, 2.591, 2.438)    # length, height, width
const CONTAINER_40 := Vector3(12.192, 2.591, 2.438)
const CAR := Vector3(4.5, 1.5, 1.8)
const PALLET := Vector3(1.2, 0.15, 0.8)
const ROAD_WIDTH := 6.0
const ROAD_MAX_GRADE := 0.12
const QUAY_HEIGHT := 2.2          # quay top above sea level
const SMALL_SHIP := Vector3(24.0, 6.0, 7.0)   # a coastal trading ship (the Poly Haven dutch_ship_medium)

static func measure(node: Node3D) -> AABB:
	## Bounding box of every mesh under a node, in the node's own space (metres if the model is).
	var mn := Vector3(1e9, 1e9, 1e9)
	var mx := Vector3(-1e9, -1e9, -1e9)
	var inv := node.global_transform.affine_inverse() if node.is_inside_tree() else Transform3D.IDENTITY
	for m in node.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var t: Transform3D = inv * mi.global_transform if node.is_inside_tree() else mi.transform
		var bb := mi.mesh.get_aabb()
		for i in 8:
			var c: Vector3 = t * bb.get_endpoint(i)
			mn = mn.min(c)
			mx = mx.max(c)
	return AABB(mn, mx - mn)
