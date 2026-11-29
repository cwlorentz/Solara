extends Node3D
# Ties everything together: spawns the player and car, runs the third-person
# camera, and handles getting in and out of the car.
#
# Controls
#   Walking: W/A/S/D move, Shift run, Space jump, mouse look
#   Car:     W/S gas/brake-reverse, A/D steer, Space handbrake, mouse look
#   F  get in / out of the car (stand close to it)
#   Esc  free the mouse cursor, click the window to grab it again

const PlayerScript := preload("res://scripts/player.gd")
const CarScript := preload("res://scripts/car.gd")

@export var mouse_sensitivity: float = 0.003
@export var enter_distance: float = 5.0
## Walk in first person (the car is still driven from behind). Press V to switch.
@export var first_person: bool = true
@export var player_start := Vector3(0, 0.3, 38)
@export var car_start := Vector3(-6, 0.3, 40)

var player: CharacterBody3D
var car: CharacterBody3D
var in_car := false

var _rig: Node3D
var _cam: Camera3D
var _yaw := 0.0
var _pitch := -0.25
var _cam_distance := 6.0

func _ready() -> void:
	player = PlayerScript.new()
	player.name = "Player"
	player.position = player_start
	add_child(player)
	player.add_to_group("traffic_obstacle")

	car = CarScript.new()
	car.name = "Car"
	car.position = car_start
	add_child(car)
	car.add_to_group("traffic_obstacle")

	_rig = Node3D.new()
	_rig.name = "CameraRig"
	_rig.top_level = true
	add_child(_rig)
	_cam = Camera3D.new()
	_cam.far = 1200.0
	_cam.near = 0.05
	_cam.position = Vector3(0, 0, _cam_distance)
	_rig.add_child(_cam)
	_cam.make_current()
	_rig.global_position = player.global_position + Vector3(0, 1.6, 0)

	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_yaw -= event.relative.x * mouse_sensitivity
		_pitch = clampf(_pitch - event.relative.y * mouse_sensitivity, -1.2, 0.5)
	elif event is InputEventMouseButton and event.pressed:
		# Don't grab the mouse back while the debug panel is open.
		var dn := get_node_or_null("DayNight")
		if dn == null or not dn.get("panel_open"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		elif event.keycode == KEY_F:
			_toggle_car()
		elif event.keycode == KEY_V:
			first_person = not first_person
			if not first_person:
				_cam_distance = 1.0

func _toggle_car() -> void:
	if in_car:
		# Step out on the car's left side.
		in_car = false
		car.driven = false
		player.global_position = car.global_position + car.global_transform.basis.x * -2.6 + Vector3(0, 0.3, 0)
		player.velocity = Vector3.ZERO
		player.visible = true
		player.active = true
		player.process_mode = Node.PROCESS_MODE_INHERIT
	elif player.global_position.distance_to(car.global_position) <= enter_distance:
		in_car = true
		car.driven = true
		player.active = false
		player.visible = false
		player.process_mode = Node.PROCESS_MODE_DISABLED

func _process(delta: float) -> void:
	player.yaw = _yaw
	player.set_body_visible(not (first_person and not in_car))
	if first_person and not in_car:
		# First person: the camera sits at the player's eyes and the body is hidden.
		_cam_distance = 0.0
		_cam.position = Vector3.ZERO
		_rig.global_position = player.global_position + Vector3(0, 1.62, 0)
		_rig.rotation = Vector3(_pitch, _yaw, 0)
		return
	var target: Node3D = car if in_car else player
	var focus := target.global_position + Vector3(0, 1.6, 0)
	_rig.global_position = _rig.global_position.lerp(focus, 1.0 - exp(-12.0 * delta))
	_rig.rotation = Vector3(_pitch, _yaw, 0)
	var want := 9.0 if in_car else 6.0
	_cam_distance = lerpf(_cam_distance, want, 1.0 - exp(-5.0 * delta))
	_cam.position = Vector3(0, 0, _cam_distance)
