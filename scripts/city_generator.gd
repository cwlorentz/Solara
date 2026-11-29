@tool
class_name CityGenerator
extends Node3D
# Fills the city's empty lots with a varied skyline of Building nodes and links tall
# neighbours with skybridges. Hand-placed buildings in the middle are left alone.
# Change Seed to get a different city. Runs when the game starts (and in the editor
# only if Generate In Editor is ticked; those buildings are not saved).

@export var seed_value: int = 42
@export var lots_per_side: int = 4
@export var lot_size: float = 30.0
@export var road_width: float = 14.0
@export var keep_central_radius: float = 30.0   # lots closer than this to the middle are hand-built
@export var generate_in_editor: bool = false

const PALETTE := [
	[Color(0.1, 1.0, 0.8), Color(1.0, 0.7, 0.2)],
	[Color(1.0, 0.7, 0.2), Color(0.1, 1.0, 0.8)],
	[Color(0.6, 1.0, 0.3), Color(0.2, 0.8, 1.0)],
	[Color(0.2, 0.8, 1.0), Color(1.0, 0.7, 0.2)],
	[Color(1.0, 0.3, 0.65), Color(0.1, 1.0, 0.8)],
]
const WALL_COLORS := [
	Color(0.6, 0.68, 0.78), Color(0.72, 0.74, 0.76), Color(0.55, 0.65, 0.72),
	Color(0.66, 0.72, 0.8), Color(0.7, 0.78, 0.74), Color(0.78, 0.74, 0.7),
]
const SIGNS := ["BIO-MARKET", "SOLAR CAFE", "SKY GARDEN", "CLEAN TRANSIT", "NOVA TECH", "GREEN GRID", "LUMEN", "TERRA LAB", "HYDRO BAR", "AERO HUB", "SEED BANK", "WIND & CO"]

var _placed: Array = []   # {pos: Vector3, size: Vector3, style: int, round: bool}

func _ready() -> void:
	if Engine.is_editor_hint() and not generate_in_editor:
		return
	_generate()

func _generate() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var pitch := lot_size + road_width
	var start := -pitch * lots_per_side * 0.5 + road_width * 0.5 + lot_size * 0.5
	var max_dist := pitch * lots_per_side * 0.5
	for ix in range(lots_per_side):
		for iz in range(lots_per_side):
			var c := Vector3(start + ix * pitch, 0, start + iz * pitch)
			if absf(c.x) < keep_central_radius and absf(c.z) < keep_central_radius:
				continue
			var dist := Vector2(c.x, c.z).length() / max_dist   # 0 = middle, ~1.4 = far corner
			var b := _make_building(rng, c, dist)
			add_child(b)
	_link_neighbours(rng, pitch)

func _make_building(rng: RandomNumberGenerator, c: Vector3, dist: float) -> Building:
	var b := Building.new()
	var r := rng.randf()
	var style := Building.Style.BOX
	if r < 0.2:
		style = Building.Style.STEPPED
	elif r < 0.5:
		style = Building.Style.TOWER
	elif r < 0.62:
		style = Building.Style.ROUND
	var tallness := clampf(1.25 - dist * 0.55, 0.45, 1.2)
	var h := rng.randf_range(26.0, 62.0) * tallness
	if rng.randf() < 0.12 and dist > 0.9:
		style = Building.Style.SHOP
		h = 8.0
	h = snappedf(h, 2.0)
	var w := rng.randf_range(17.0, 25.0)
	var d := rng.randf_range(17.0, 25.0)
	b.position = c
	b.style = style
	b.size = Vector3(w, h, d)
	var pal: Array = PALETTE[rng.randi() % PALETTE.size()]
	b.neon_color = pal[0]
	b.sign_color = pal[1]
	b.wall_color = WALL_COLORS[rng.randi() % WALL_COLORS.size()]
	b.wall_look = rng.randi() % 3
	b.moss_growth = rng.randf_range(0.3, 0.7)
	b.vines = rng.randi_range(3, 8)
	b.wind_turbine = rng.randf() < 0.4 and h > 24.0
	b.solar_roof = rng.randf() < 0.45
	if rng.randf() < 0.75:
		b.signage_text = SIGNS[rng.randi() % SIGNS.size()]
	_placed.append({"pos": c, "size": b.size, "style": style})
	return b

func _half_extent(info: Dictionary, along_x: bool) -> float:
	var s: Vector3 = info["size"]
	if info["style"] == Building.Style.ROUND:
		return minf(s.x, s.z) * 0.5
	return (s.x if along_x else s.z) * 0.5

# Skybridges between neighbouring tall buildings across a road, high above the monorail.
func _link_neighbours(rng: RandomNumberGenerator, pitch: float) -> void:
	for i in range(_placed.size()):
		for j in range(i + 1, _placed.size()):
			var a: Dictionary = _placed[i]
			var b: Dictionary = _placed[j]
			var pa: Vector3 = a["pos"]
			var pb: Vector3 = b["pos"]
			var along_x := absf(pa.z - pb.z) < 1.0 and absf(absf(pa.x - pb.x) - pitch) < 1.0
			var along_z := absf(pa.x - pb.x) < 1.0 and absf(absf(pa.z - pb.z) - pitch) < 1.0
			if not (along_x or along_z):
				continue
			var ha: float = (a["size"] as Vector3).y
			var hb: float = (b["size"] as Vector3).y
			var y := snappedf(minf(ha, hb) * 0.72, 4.0)
			if y < 24.0 or y > minf(ha, hb) - 5.0 or rng.randf() < 0.3:
				continue
			var br := BuildingPiece.new()
			br.kind = BuildingPiece.Kind.SKYBRIDGE
			br.glow_color = Color(0.1, 1.0, 0.8)
			if along_x:
				var lo := (pa if pa.x < pb.x else pb)
				var hi := (pb if pa.x < pb.x else pa)
				var lo_info := a if pa.x < pb.x else b
				var hi_info := b if pa.x < pb.x else a
				var x0 := lo.x + _half_extent(lo_info, true) - 0.5
				var x1 := hi.x - _half_extent(hi_info, true) + 0.5
				br.size = Vector3(x1 - x0, 1, 5.0)
				br.position = Vector3((x0 + x1) * 0.5, y, pa.z)
			else:
				var lo := (pa if pa.z < pb.z else pb)
				var hi := (pb if pa.z < pb.z else pa)
				var lo_info := a if pa.z < pb.z else b
				var hi_info := b if pa.z < pb.z else a
				var z0 := lo.z + _half_extent(lo_info, false) - 0.5
				var z1 := hi.z - _half_extent(hi_info, false) + 0.5
				br.size = Vector3(z1 - z0, 1, 5.0)
				br.position = Vector3(pa.x, y, (z0 + z1) * 0.5)
				br.rotation.y = PI * 0.5
			add_child(br)
