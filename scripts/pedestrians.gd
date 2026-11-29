class_name Pedestrians
extends Node3D
# Little townsfolk strolling around the edge of every city lot.

@export var per_lot: int = 3
@export var lot_centers: Array[float] = [-66.0, -22.0, 22.0, 66.0]
@export var walk_half: float = 13.2
@export var seed_value: int = 11

const CLOTHES := [
	Color(0.95, 0.6, 0.2), Color(0.2, 0.7, 0.6), Color(0.85, 0.3, 0.45),
	Color(0.35, 0.5, 0.9), Color(0.9, 0.85, 0.3), Color(0.6, 0.4, 0.8),
]
const SKIN := [Color(0.95, 0.75, 0.6), Color(0.75, 0.55, 0.4), Color(0.5, 0.35, 0.25), Color(0.35, 0.24, 0.18)]

var _people: Array[Dictionary] = []

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var perimeter := walk_half * 8.0
	for cx in lot_centers:
		for cz in lot_centers:
			for i in per_lot:
				var root := Node3D.new()
				add_child(root)
				var legs := _build(root, rng)
				_people.append({
					"node": root, "legs": legs,
					"centre": Vector3(cx, 0.14, cz),
					"d": rng.randf() * perimeter,
					"speed": rng.randf_range(1.3, 2.0) * (1.0 if rng.randf() < 0.5 else -1.0),
					"phase": rng.randf() * TAU,
				})
	set_process(true)

func _build(root: Node3D, rng: RandomNumberGenerator) -> Array[Node3D]:
	var cloth := Toon.material(CLOTHES[rng.randi() % CLOTHES.size()], 0.03)
	var skin := Toon.material(SKIN[rng.randi() % SKIN.size()], 0.03)
	var dark := Toon.material(Color(0.18, 0.2, 0.28), 0.03)
	var s := rng.randf_range(0.92, 1.08)
	root.scale = Vector3(s, s, s)
	var body := MeshInstance3D.new()
	var bm := CapsuleMesh.new()
	bm.radius = 0.24
	bm.height = 0.85
	body.mesh = bm
	body.material_override = cloth
	body.position.y = 1.05
	root.add_child(body)
	var head := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.17
	hm.height = 0.34
	head.mesh = hm
	head.material_override = skin
	head.position.y = 1.68
	root.add_child(head)
	var legs: Array[Node3D] = []
	for sx in [-0.11, 0.11]:
		var pivot := Node3D.new()
		pivot.position = Vector3(sx, 0.62, 0)
		var leg := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.14, 0.62, 0.16)
		leg.mesh = lm
		leg.material_override = dark
		leg.position.y = -0.31
		pivot.add_child(leg)
		root.add_child(pivot)
		legs.append(pivot)
	return legs

func _process(delta: float) -> void:
	var perim := walk_half * 8.0
	for p in _people:
		p["d"] = fposmod(p["d"] + p["speed"] * delta, perim)
		p["phase"] += absf(p["speed"]) * delta * 4.2
		var pos := _square_point(p["d"])
		var ahead := _square_point(p["d"] + signf(p["speed"]) * 0.5)
		var node: Node3D = p["node"]
		var bob := absf(sin(p["phase"])) * 0.05
		node.global_position = p["centre"] + Vector3(pos.x, bob, pos.y)
		var dir := Vector3(ahead.x - pos.x, 0, ahead.y - pos.y)
		if dir.length() > 0.01:
			node.global_transform.basis = Basis.looking_at(dir.normalized(), Vector3.UP).scaled(node.scale)
		var legs: Array = p["legs"]
		legs[0].rotation.x = sin(p["phase"]) * 0.6
		legs[1].rotation.x = -sin(p["phase"]) * 0.6

# Point on a square path of half-width walk_half, d metres around.
func _square_point(d: float) -> Vector2:
	var h := walk_half
	var side := h * 2.0
	d = fposmod(d, side * 4.0)
	if d < side:
		return Vector2(-h + d, -h)
	d -= side
	if d < side:
		return Vector2(h, -h + d)
	d -= side
	if d < side:
		return Vector2(h - d, h)
	d -= side
	return Vector2(-h, h - d)
