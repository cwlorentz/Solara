class_name TrafficManager
extends Node3D
# Drives a crowd of computer-controlled cars, vans and buses around the road grid.
# They keep to the right-hand lane, keep a gap to the vehicle ahead, stop at every
# junction, take turns crossing it (one vehicle in a junction at a time), and pick
# a random way to go: straight on, left or right.

@export var car_count: int = 28
@export var bus_count: int = 3
@export var seed_value: int = 7
@export var road_centers: Array[float] = [-88.0, -44.0, 0.0, 44.0, 88.0]
@export var half_road: float = 7.0

const PAINTS := [
	Color(0.9, 0.9, 0.85), Color(0.15, 0.7, 0.55), Color(0.95, 0.75, 0.2),
	Color(0.25, 0.45, 0.85), Color(0.85, 0.3, 0.35), Color(0.55, 0.85, 0.35),
	Color(0.3, 0.32, 0.4), Color(0.9, 0.5, 0.15),
]

var _cars: Array[AiCar] = []
var _owners := {}          # junction key -> AiCar currently crossing
var _rng := RandomNumberGenerator.new()

func _ready() -> void:
	if Engine.is_editor_hint():
		return
	_rng.seed = seed_value
	# Wait a frame so the roads and obstacles exist.
	await get_tree().process_frame
	_spawn()

func _spawn() -> void:
	var n := road_centers.size()
	var used := {}
	var total := car_count + bus_count
	var tries := 0
	while _cars.size() < total and tries < 2000:
		tries += 1
		var ax := _rng.randi() % 2
		var k := _rng.randi() % n
		var d := 1 if _rng.randi() % 2 == 0 else -1
		var s := _rng.randi() % (n - 1)
		var key := "%d_%d_%d_%d" % [ax, k, d, s]
		if used.has(key):
			continue
		used[key] = true
		var is_bus := _cars.size() < bus_count
		var kind: int = AiCar.Kind.BUS if is_bus else (AiCar.Kind.VAN if _rng.randf() < 0.2 else AiCar.Kind.SEDAN)
		var car := AiCar.new()
		car.name = "Traffic%d" % _cars.size()
		var paint: Color = Color(0.1, 0.65, 0.5) if is_bus else PAINTS[_rng.randi() % PAINTS.size()]
		add_child(car)
		car.setup(kind, paint)
		car.axis = ax
		car.k = k
		car.dir = d
		car.t = road_centers[s] + _rng.randf_range(15.0, 29.0)
		car.cruise = _rng.randf_range(9.0, 13.0) if not is_bus else _rng.randf_range(8.0, 10.0)
		car.speed = car.cruise * 0.5
		car.place(road_centers[k])
		_cars.append(car)

func _junction(c: AiCar, m: int) -> Vector2i:
	return Vector2i(c.k, m) if c.axis == 0 else Vector2i(m, c.k)

func _key(j: Vector2i) -> int:
	return j.x * 10 + j.y

func _physics_process(delta: float) -> void:
	if _cars.is_empty():
		return
	# Longest waiters get served first, so nobody starves.
	var order := _cars.duplicate()
	order.sort_custom(func(a: AiCar, b: AiCar) -> bool: return a.wait_time > b.wait_time)
	var obstacles := get_tree().get_nodes_in_group("traffic_obstacle")
	for c: AiCar in order:
		if c.state == AiCar.State.TURN:
			_step_turn(c, delta)
		else:
			_step_drive(c, delta, obstacles)

func _step_turn(c: AiCar, delta: float) -> void:
	c.speed = move_toward(c.speed, 6.5, 6.0 * delta)
	if c.advance_turn(delta):
		c.state = AiCar.State.DRIVE
		var j := _junction_from_hold(c)
		c.axis = c.plan_axis
		c.k = c.plan_k
		c.dir = c.plan_dir
		# Centre of the held junction measured along the new road.
		c.hold_c = road_centers[j.x] if c.axis == 1 else road_centers[j.y]
		c.t = c.hold_c + c.dir * (half_road)
		c.plan_turn = 0
		c.place(road_centers[c.k])

func _junction_from_hold(c: AiCar) -> Vector2i:
	return Vector2i(c.hold_key / 10, c.hold_key % 10)

func _step_drive(c: AiCar, delta: float, obstacles: Array) -> void:
	var centre := road_centers[c.k]
	var target := c.cruise
	var fwd := c.forward_vec()
	var right := fwd.cross(Vector3.UP)

	var m := _next_junction(c)
	var is_head := true       # nobody queued between this car and the junction
	# Vehicle ahead in the same lane.
	var gap := INF
	var lead_speed := 0.0
	for o: AiCar in _cars:
		if o == c or o.state != AiCar.State.DRIVE:
			continue
		if o.axis == c.axis and o.k == c.k and o.dir == c.dir:
			var d := (o.t - c.t) * c.dir - (o.car_length + c.car_length) * 0.5
			if d > -1.0 and d < gap:
				gap = d
				lead_speed = o.speed
			if d > -1.0 and m >= 0 and (road_centers[m] - o.t) * c.dir > 0.0:
				is_head = false
	# Player and player car (treated as standing still).
	for ob: Node in obstacles:
		var n3 := ob as Node3D
		if n3 == null or not n3.visible:
			continue
		var rel := n3.global_position - c.global_position
		var fd := rel.dot(fwd) - c.car_length * 0.5 - 1.2
		if fd > -1.0 and fd < gap and absf(rel.dot(right)) < 2.3 and absf(rel.y) < 3.0:
			gap = fd
			lead_speed = 0.0
	if gap < INF:
		var follow := lead_speed + (gap - 5.0) * 1.0
		var brake := sqrt(2.0 * 10.0 * maxf(gap - 2.0, 0.0))
		target = minf(target, minf(follow, brake))

	# Junctions.
	var holding := c.hold_key >= 0
	if holding and (c.t - c.hold_c) * c.dir > half_road + c.car_length * 0.5:
		_owners.erase(c.hold_key)
		c.hold_key = -1
		holding = false
	if m >= 0:
		var j := _junction(c, m)
		var key := _key(j)
		var mine := holding and c.hold_key == key
		if not mine:
			var dist := (road_centers[m] - c.t) * c.dir - half_road - 0.5 - c.car_length * 0.5
			if dist < 12.0 and is_head and _try_acquire(c, m, j, key):
				mine = true
			if not mine:
				target = minf(target, sqrt(2.0 * 8.0 * maxf(dist, 0.0)))
				if dist < 1.0 and c.speed < 0.6:
					c.wait_time += delta
		if mine:
			c.wait_time = 0.0
			if c.plan_turn != 0:
				target = minf(target, 7.5)
				var to_start := (road_centers[m] - c.t) * c.dir - half_road
				if to_start <= 0.3:
					_begin_turn(c, j, centre)
					return
	c.speed = move_toward(c.speed, target, (6.0 if target > c.speed else 14.0) * delta)
	c.t += c.speed * delta * c.dir
	c.place(centre)

# Nearest junction centre still ahead of the car, or -1.
func _next_junction(c: AiCar) -> int:
	var best := -1
	var best_d := INF
	for i in road_centers.size():
		var d := (road_centers[i] - c.t) * c.dir
		if d > 0.0 and d < best_d:
			best_d = d
			best = i
	return best

# Which ways may a car leave this junction? Returns [turn_kind, axis, k, dir] entries.
func _options(c: AiCar, j: Vector2i) -> Array:
	var res: Array = []
	var n := road_centers.size()
	var along := j.y if c.axis == 0 else j.x       # index of this junction along the car's road
	if along + c.dir >= 0 and along + c.dir < n:
		res.append([0, c.axis, c.k, c.dir])
	var fwd := c.forward_vec()
	var r := fwd.cross(Vector3.UP)
	var right_dir := 1 if (r.x + r.z) > 0.0 else -1
	for kind in [1, 2]:
		var nd := right_dir if kind == 1 else -right_dir
		var new_axis := 1 - c.axis
		var new_k := j.y if new_axis == 1 else j.x
		var idx := j.x if new_axis == 1 else j.y
		if idx + nd >= 0 and idx + nd < n:
			res.append([kind, new_axis, new_k, nd])
	return res

func _exit_clear(c: AiCar, opt: Array, j: Vector2i) -> bool:
	var cc := road_centers[j.x] if opt[1] == 1 else road_centers[j.y]
	for o: AiCar in _cars:
		if o == c:
			continue
		if o.state == AiCar.State.DRIVE and o.axis == opt[1] and o.k == opt[2] and o.dir == opt[3]:
			var d: float = (o.t - cc) * float(opt[3])
			if d > -o.car_length * 0.5 and d < half_road + c.car_length + 7.0:
				return false
	return true

func _try_acquire(c: AiCar, m: int, j: Vector2i, key: int) -> bool:
	if _owners.has(key) and _owners[key] != c:
		return false
	var opts := _options(c, j)
	if opts.is_empty():
		return false
	# Weighted random pick, straight on preferred.
	var pool := opts.duplicate()
	while not pool.is_empty():
		var weights: Array[float] = []
		var sum := 0.0
		for o in pool:
			var w := 3.0 if o[0] == 0 else 1.0
			weights.append(w)
			sum += w
		var roll := _rng.randf() * sum
		var pick := 0
		for i in weights.size():
			roll -= weights[i]
			if roll <= 0.0:
				pick = i
				break
		var opt: Array = pool[pick]
		if c.wait_time > 20.0 or _exit_clear(c, opt, j):
			_owners[key] = c
			c.hold_key = key
			c.hold_c = road_centers[m]
			c.plan_turn = opt[0]
			c.plan_axis = opt[1]
			c.plan_k = opt[2]
			c.plan_dir = opt[3]
			return true
		pool.remove_at(pick)
	return false

func _begin_turn(c: AiCar, j: Vector2i, centre: float) -> void:
	var cx := road_centers[j.x]
	var cz := road_centers[j.y]
	var p0 := c.lane_point(centre)
	var off := 3.5
	var p2: Vector3
	var p1: Vector3
	if c.plan_axis == 1:
		p2 = Vector3(cx + c.plan_dir * half_road, 0.1, cz + off * c.plan_dir)
	else:
		p2 = Vector3(cx - off * c.plan_dir, 0.1, cz + c.plan_dir * half_road)
	# Corner where the two lane lines cross.
	if c.axis == 0:
		p1 = Vector3(p0.x, 0.1, p2.z)
	else:
		p1 = Vector3(p2.x, 0.1, p0.z)
	c.start_turn(p0, p1, p2)
