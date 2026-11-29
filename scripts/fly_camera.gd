extends Camera3D
# Simple free-fly camera for looking around the scene.
# WASD = move, Q/E = down/up, hold right mouse button + move mouse = look, Shift = faster.

@export var speed: float = 12.0
@export var fast_multiplier: float = 3.0
@export var mouse_sensitivity: float = 0.003

var _looking := false

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT:
		_looking = event.pressed
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if _looking else Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and _looking:
		rotation.y -= event.relative.x * mouse_sensitivity
		rotation.x = clamp(rotation.x - event.relative.y * mouse_sensitivity, -1.5, 1.5)

func _process(delta: float) -> void:
	var dir := Vector3.ZERO
	if Input.is_key_pressed(KEY_W): dir -= transform.basis.z
	if Input.is_key_pressed(KEY_S): dir += transform.basis.z
	if Input.is_key_pressed(KEY_A): dir -= transform.basis.x
	if Input.is_key_pressed(KEY_D): dir += transform.basis.x
	if Input.is_key_pressed(KEY_E): dir += Vector3.UP
	if Input.is_key_pressed(KEY_Q): dir += Vector3.DOWN
	var s := speed * (fast_multiplier if Input.is_key_pressed(KEY_SHIFT) else 1.0)
	position += dir.normalized() * s * delta
