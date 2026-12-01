class_name WaterGround
extends RefCounted
## How water bodies find the ground (and rocks, banks, debris) beneath them.
## A node in the group "water_ground" with `ground_height_at(Vector2) -> float` supplies the terrain; physics
## colliders (a ray straight down from a little above the water) supply anything solid that sits in the water.

static func height(node: Node3D, x: float, z: float, level: float, use_colliders: bool) -> float:
	var h := -1.0e9
	for n in node.get_tree().get_nodes_in_group("water_ground"):
		if n.has_method("ground_height_at"):
			h = n.ground_height_at(Vector2(x, z))
			break
	if use_colliders or h < -1.0e8:
		var space := node.get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, level + 3.0, z), Vector3(x, level - 400.0, z))
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			h = maxf(h, hit.position.y)
	if h < -1.0e8:
		return level - 400.0
	return h
