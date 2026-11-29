extends CharacterBody3D
# The on-foot character. Controlled by game.gd, which sets `yaw` (camera direction).
# WASD move, Shift run, Space jump.

@export var walk_speed: float = 6.0
@export var run_speed: float = 11.0
@export var jump_velocity: float = 6.5
@export var gravity: float = 20.0

var yaw: float = 0.0      # set by game.gd each frame (camera heading)
var active: bool = true   # false while sitting in the car

var _visual: Node3D

func _ready() -> void:
	var col := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.4
	cap.height = 1.8
	col.shape = cap
	col.position = Vector3(0, 0.9, 0)
	add_child(col)

	_visual = Node3D.new()
	add_child(_visual)
	var body := MeshInstance3D.new()
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.4
	body_mesh.height = 1.8
	body.mesh = body_mesh
	body.position = Vector3(0, 0.9, 0)
	body.material_override = Toon.material(Color(0.35, 0.5, 0.85), 0.05, 2)
	_visual.add_child(body)
	# Glowing visor so you can tell which way the character faces (front = -Z).
	var visor := MeshInstance3D.new()
	var visor_mesh := BoxMesh.new()
	visor_mesh.size = Vector3(0.55, 0.15, 0.2)
	visor.mesh = visor_mesh
	visor.position = Vector3(0, 1.45, -0.32)
	var visor_mat := StandardMaterial3D.new()
	visor_mat.albedo_color = Color(0.1, 0.9, 1.0)
	visor_mat.emission_enabled = true
	visor_mat.emission = Color(0.1, 0.9, 1.0)
	visor_mat.emission_energy_multiplier = 5.0
	visor.material_override = visor_mat
	_visual.add_child(visor)

func set_body_visible(v: bool) -> void:
	_visual.visible = v

# Lets the player climb small lips (stair tops, door sills) up to STEP_HEIGHT.
const STEP_HEIGHT := 0.4

func _step_up() -> void:
	if not is_on_floor():
		return
	var horiz := Vector3(velocity.x, 0, velocity.z)
	if horiz.length() < 0.1:
		return
	var motion := horiz.normalized() * 0.15
	if not test_move(global_transform, motion):
		return
	var raised := global_transform.translated(Vector3.UP * STEP_HEIGHT)
	if test_move(global_transform, Vector3.UP * STEP_HEIGHT):
		return
	if test_move(raised, motion):
		return
	global_position.y += STEP_HEIGHT

func _physics_process(delta: float) -> void:
	if not active:
		return
	var input := Vector2.ZERO
	if Input.is_key_pressed(KEY_W): input.y -= 1.0
	if Input.is_key_pressed(KEY_S): input.y += 1.0
	if Input.is_key_pressed(KEY_A): input.x -= 1.0
	if Input.is_key_pressed(KEY_D): input.x += 1.0
	input = input.normalized()

	# Move relative to where the camera is looking.
	var cam_basis := Basis(Vector3.UP, yaw)
	var dir := cam_basis * Vector3(input.x, 0, input.y)
	var speed := run_speed if Input.is_key_pressed(KEY_SHIFT) else walk_speed
	velocity.x = move_toward(velocity.x, dir.x * speed, 60.0 * delta)
	velocity.z = move_toward(velocity.z, dir.z * speed, 60.0 * delta)

	if is_on_floor():
		if Input.is_key_pressed(KEY_SPACE):
			velocity.y = jump_velocity
	else:
		velocity.y -= gravity * delta

	_step_up()
	move_and_slide()

	# Turn the visible character toward the direction of travel.
	if dir.length() > 0.1:
		var target := atan2(-dir.x, -dir.z)
		_visual.rotation.y = lerp_angle(_visual.rotation.y, target, 1.0 - exp(-14.0 * delta))
