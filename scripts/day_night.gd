extends Node
# Day-night cycle: moves the sun and moon, changes the sky colours, ambient light
# and fog, and switches the streetlights on at night.
#
# Tweak in the Inspector:
#   day_length_seconds  how long a full 24 hour day lasts in real seconds
#   start_hour          the time of day when the game starts (0-24, 19 = dusk)
#   paused              freeze the clock
# In game: press T to jump forward one hour, F3 to open the debug panel
# (time-of-day slider, pause, day length).

@export var day_length_seconds: float = 240.0
@export_range(0.0, 24.0) var start_hour: float = 18.5
@export var paused: bool = false

var hour: float = 18.5

var _env: Environment
var _sky: ProceduralSkyMaterial
var _sun: DirectionalLight3D
var _moon: DirectionalLight3D
var _lights: Array[Light3D] = []
var _label: Label
var _panel: PanelContainer
var _slider: HSlider
var _pause_box: CheckBox
var _length_label: Label
var _dragging := false
var panel_open := false

# Sky colour keyframes.
const NIGHT_TOP := Color(0.1, 0.1, 0.32)
const NIGHT_HORIZON := Color(0.5, 0.3, 0.55)
const DAY_TOP := Color(0.28, 0.52, 0.92)
const DAY_HORIZON := Color(0.78, 0.88, 0.97)
const DUSK_TOP := Color(0.32, 0.22, 0.58)
const DUSK_HORIZON := Color(1.0, 0.52, 0.28)

func _ready() -> void:
	hour = start_hour
	var we := get_node_or_null("../WorldEnvironment") as WorldEnvironment
	if we:
		_env = we.environment
		if _env and _env.sky:
			_sky = _env.sky.sky_material as ProceduralSkyMaterial
	_sun = get_node_or_null("../Sun") as DirectionalLight3D
	_moon = get_node_or_null("../Moon") as DirectionalLight3D
	for n in get_tree().get_nodes_in_group("night_lights"):
		if n is Light3D:
			_lights.append(n)
			n.set_meta("base_energy", (n as Light3D).light_energy)

	var layer := CanvasLayer.new()
	add_child(layer)
	_label = Label.new()
	_label.position = Vector2(16, 8)
	_label.add_theme_font_size_override("font_size", 20)
	layer.add_child(_label)
	_build_debug_panel(layer)
	_apply()

func _build_debug_panel(layer: CanvasLayer) -> void:
	_panel = PanelContainer.new()
	_panel.position = Vector2(16, 48)
	_panel.custom_minimum_size = Vector2(340, 0)
	_panel.visible = false
	layer.add_child(_panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	_panel.add_child(box)

	var title := Label.new()
	title.text = "Debug (F3 to close)"
	box.add_child(title)

	var time_title := Label.new()
	time_title.text = "Time of day (0-24h)"
	box.add_child(time_title)
	_slider = HSlider.new()
	_slider.min_value = 0.0
	_slider.max_value = 24.0
	_slider.step = 0.05
	_slider.custom_minimum_size = Vector2(300, 24)
	_slider.value_changed.connect(_on_time_slider_changed)
	_slider.drag_started.connect(func(): _dragging = true)
	_slider.drag_ended.connect(func(_changed: bool): _dragging = false)
	box.add_child(_slider)

	_pause_box = CheckBox.new()
	_pause_box.text = "Pause the clock"
	_pause_box.toggled.connect(func(on: bool): paused = on)
	box.add_child(_pause_box)

	_length_label = Label.new()
	box.add_child(_length_label)
	var length_slider := HSlider.new()
	length_slider.min_value = 20.0
	length_slider.max_value = 900.0
	length_slider.step = 10.0
	length_slider.value = day_length_seconds
	length_slider.custom_minimum_size = Vector2(300, 24)
	length_slider.value_changed.connect(func(v: float):
		day_length_seconds = v
		_update_length_label())
	box.add_child(length_slider)
	_update_length_label()

func _update_length_label() -> void:
	_length_label.text = "Full day lasts %d seconds" % int(day_length_seconds)

func _on_time_slider_changed(value: float) -> void:
	hour = clampf(value, 0.0, 23.999)
	_apply()

func _toggle_panel() -> void:
	_panel.visible = not _panel.visible
	panel_open = _panel.visible
	# Free the mouse so you can use the slider; take it back when the panel closes.
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if _panel.visible else Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_T:
			hour = fmod(hour + 1.0, 24.0)
		elif event.keycode == KEY_F3:
			_toggle_panel()

func _process(delta: float) -> void:
	if not paused and day_length_seconds > 0.0:
		hour = fmod(hour + delta * 24.0 / day_length_seconds, 24.0)
	_apply()

func _apply() -> void:
	# Sun height: 0 at 6:00 and 18:00, +1 at noon, -1 at midnight.
	var elev := sin((hour - 6.0) / 24.0 * TAU)
	var day := smoothstep(-0.12, 0.28, elev)
	var dusk := 1.0 - smoothstep(0.0, 0.45, absf(elev))   # strongest near sunrise and sunset

	if _sun:
		_sun.rotation_degrees = Vector3(-asin(elev) * 57.3, lerpf(-70.0, 70.0, clampf((hour - 6.0) / 12.0, 0.0, 1.0)), 0.0)
		_sun.light_energy = 0.75 * day
		_sun.light_color = Color(1.0, 0.97, 0.9).lerp(Color(1.0, 0.78, 0.55), dusk)
		_sun.visible = day > 0.01
	if _moon:
		_moon.rotation_degrees = Vector3(asin(elev) * 57.3 - 20.0, 120.0, 0.0)
		_moon.light_energy = 0.7 * (1.0 - day)
		_moon.visible = day < 0.99

	var top := NIGHT_TOP.lerp(DAY_TOP, day).lerp(DUSK_TOP, dusk * 0.6)
	var horizon := NIGHT_HORIZON.lerp(DAY_HORIZON, day).lerp(DUSK_HORIZON, dusk * 0.75)
	if _sky:
		_sky.sky_top_color = top
		_sky.sky_horizon_color = horizon
		_sky.ground_horizon_color = horizon
		_sky.ground_bottom_color = horizon * lerpf(0.25, 0.55, day)
	if _env:
		_env.ambient_light_color = Color(0.55, 0.52, 0.85).lerp(Color(1.0, 0.95, 0.86), day)
		_env.ambient_light_energy = lerpf(1.5, 0.6, day)
		_env.fog_light_color = horizon.lerp(Color(0.6, 0.66, 0.82), 0.55) * 0.85
		_env.fog_density = 0.0007
		_env.glow_intensity = lerpf(1.2, 0.5, day)

	var night := 1.0 - day
	RenderingServer.global_shader_parameter_set("night", night)
	var glow_level := lerpf(0.08, 1.0, night)
	var alive: Array = []
	for g in Toon.glows:
		var gm = g[0].get_ref()
		if gm != null:
			gm.emission_energy_multiplier = float(g[1]) * glow_level
			alive.append(g)
	Toon.glows = alive
	for l in _lights:
		l.light_energy = float(l.get_meta("base_energy")) * night

	if _slider and not _dragging:
		_slider.set_value_no_signal(hour)
	if _label:
		var h := int(hour)
		var m := int((hour - h) * 60.0)
		_label.text = "%02d:%02d   (T = skip an hour, F3 = debug)" % [h, m]
