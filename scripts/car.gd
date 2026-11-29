extends CharacterBody3D
# A simple arcade car (no real physics, so it is easy to drive).
# While driven: W/S accelerate and brake/reverse, A/D steer, Space handbrake.
# The front of the car points toward -Z.

@export var max_speed: float = 38.0
@export var max_reverse: float = 12.0
@export var acceleration: float = 22.0
@export var brake_force: float = 40.0
@export var drag: float = 6.0
@export var turn_rate: float = 1.9
@export var gravity: float = 25.0

var driven: bool = false
var speed: float = 0.0   # forward speed, negative = reversing

func _ready() -> void:
	var col := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(2.0, 1.1, 4.2)
	col.shape = shape
	col.position = Vector3(0, 0.75, 0)
	add_child(col)

	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.08, 0.08, 0.12)
	paint.metallic = 0.8
	paint.roughness = 0.2
	var glass := StandardMaterial3D.new()
	glass.albedo_color = Color(0.02, 0.03, 0.06)
	glass.metallic = 0.9
	glass.roughness = 0.1
	var tire := StandardMaterial3D.new()
	tire.albedo_color = Color(0.02, 0.02, 0.02)
	var glow := _emissive(Color(0.1, 0.9, 1.0), 4.0)
	var head := _emissive(Color(1.0, 1.0, 0.85), 6.0)
	var tail := _emissive(Color(1.0, 0.05, 0.2), 5.0)

	_box(Vector3(2.0, 0.7, 4.2), Vector3(0, 0.6, 0), paint)          # body
	_box(Vector3(1.7, 0.6, 2.0), Vector3(0, 1.25, 0.3), glass)       # cabin
	_box(Vector3(2.1, 0.08, 4.3), Vector3(0, 0.28, 0), glow)         # underglow strip
	_box(Vector3(0.45, 0.2, 0.1), Vector3(-0.7, 0.75, -2.1), head)   # headlights
	_box(Vector3(0.45, 0.2, 0.1), Vector3(0.7, 0.75, -2.1), head)
	_box(Vector3(1.8, 0.15, 0.1), Vector3(0, 0.8, 2.1), tail)        # tail light bar
	for x in [-1.0, 1.0]:
		for z in [-1.4, 1.4]:
			var wheel := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.38
			cyl.bottom_radius = 0.38
			cyl.height = 0.3
			wheel.mesh = cyl
			wheel.material_override = tire
			wheel.rotation.z = PI * 0.5
			wheel.position = Vector3(x, 0.38, z)
			add_child(wheel)

	for x in [-0.7, 0.7]:
		var lamp := SpotLight3D.new()
		lamp.position = Vector3(x, 0.8, -2.2)
		lamp.light_energy = 6.0
		lamp.spot_range = 40.0
		lamp.spot_angle = 35.0
		add_child(lamp)   # a SpotLight3D shines toward its local -Z, the car's front

func _emissive(color: Color, energy: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.emission_enabled = true
	m.emission = color
	m.emission_energy_multiplier = energy
	return m

func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	add_child(mi)

func _physics_process(delta: float) -> void:
	var throttle := 0.0
	var steer := 0.0
	var handbrake := false
	if driven:
		if Input.is_key_pressed(KEY_W): throttle += 1.0
		if Input.is_key_pressed(KEY_S): throttle -= 1.0
		if Input.is_key_pressed(KEY_A): steer += 1.0
		if Input.is_key_pressed(KEY_D): steer -= 1.0
		handbrake = Input.is_key_pressed(KEY_SPACE)

	if throttle > 0.0:
		# Pressing forward while reversing acts like a brake first.
		speed += (brake_force if speed < 0.0 else acceleration) * delta
	elif throttle < 0.0:
		speed -= (brake_force if speed > 0.0 else acceleration) * delta
	else:
		speed = move_toward(speed, 0.0, drag * delta)
	if handbrake:
		speed = move_toward(speed, 0.0, brake_force * delta)
	speed = clampf(speed, -max_reverse, max_speed)

	# Steering gets stronger as the car gains speed, and flips when reversing.
	var grip := clampf(speed / 6.0, -1.0, 1.0)
	rotation.y += steer * turn_rate * grip * delta

	var forward := -global_transform.basis.z
	velocity.x = forward.x * speed
	velocity.z = forward.z * speed
	if is_on_floor():
		velocity.y = -1.0
	else:
		velocity.y -= gravity * delta
	move_and_slide()

	# Hitting a wall kills most of the speed.
	if get_slide_collision_count() > 0:
		for i in range(get_slide_collision_count()):
			var n := get_slide_collision(i).get_normal()
			if absf(n.y) < 0.5:
				speed *= 0.3
				break
