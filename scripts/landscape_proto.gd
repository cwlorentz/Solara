class_name LandscapeProto
extends Node3D
## Walkable prototype of the approved landscape: a dense coastal hillside city with the sea to the
## east and south, a harbour, a river from a mountain lake, and a mountain range behind it.
## Built at human scale (the player is 1.8 m tall) with real textures. Rough prototype, not final art:
## buildings are simple kit blocks with windows, doors, tiled roofs and stone footings.
##
## World layout is designed in "map units" (x, z) and scaled up: 1 map unit = S metres across,
## and heights are multiplied by VS.

const S := 3.0            # metres per map unit, horizontally
const VS := 1.7           # height multiplier
const X0 := -165.0
const X1 := 110.0
const Z0 := -100.0
const Z1 := 100.0
const GX := 300           # terrain grid vertices
const GZ := 218
const TIERS := 5
const BOWL := Vector2(-8.0, 4.0)
const CELL := 14.0 / S    # city block pitch in map units (14 m)
const TEX := "res://assets/textures/"

var channels := []
var paths := []
var occupied := {}        # Vector2i cell -> true (building or street) for the paved mask
var groves: Array = []
var _tex_cache := {}

# ---------------------------------------------------------------- terrain maths (map units)
func smooth(a: float, b: float, x: float) -> float:
	var t: float = clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func gauss(x: float, z: float, cx: float, cz: float, amp: float, sig: float) -> float:
	return amp * exp(-((x - cx) * (x - cx) + (z - cz) * (z - cz)) / (2.0 * sig * sig))

func ridge_noise(x: float, z: float) -> float:
	return 0.9 * sin(x * 0.07 + 1.3) * cos(z * 0.06) + 0.5 * sin(x * 0.15 + z * 0.11)

func coast_s(x: float, z: float) -> float:
	var xc: float = 70.0 + 12.0 * sin(z * 0.05 + 0.6) + 7.0 * sin(z * 0.13)
	var zc: float = 62.0 + 9.0 * sin(x * 0.04 + 1.0) + 6.0 * sin(x * 0.11)
	var sx: float = (xc - x) / 100.0
	var sz: float = (zc - z) / 100.0
	var k := 14.0
	var s: float = -log(exp(-k * sx) + exp(-k * sz)) / k
	s -= 0.5 * exp(-((x - 76.0) * (x - 76.0) / (2.0 * 17.0 * 17.0) + (z - 6.0) * (z - 6.0) / (2.0 * 22.0 * 22.0)))
	s -= 0.20 * exp(-((x + 20.0) * (x + 20.0) + (z - 66.0) * (z - 66.0)) / (2.0 * 13.0 * 13.0))
	s -= 0.18 * exp(-((x + 75.0) * (x + 75.0) + (z - 62.0) * (z - 62.0)) / (2.0 * 11.0 * 11.0))
	s -= 0.16 * exp(-((x - 74.0) * (x - 74.0) + (z + 42.0) * (z + 42.0)) / (2.0 * 10.0 * 10.0))
	s += 0.20 * exp(-((x - 30.0) * (x - 30.0) + (z - 64.0) * (z - 64.0)) / (2.0 * 10.0 * 10.0))
	s += 0.16 * exp(-((x - 74.0) * (x - 74.0) + (z - 40.0) * (z - 40.0)) / (2.0 * 10.0 * 10.0))
	s += 0.42 * exp(-((x - 100.0) * (x - 100.0) + (z + 44.0) * (z + 44.0)) / (2.0 * 6.0 * 6.0))
	s += 0.40 * exp(-((x + 30.0) * (x + 30.0) + (z - 92.0) * (z - 92.0)) / (2.0 * 6.0 * 6.0))
	return s

func f_top(x: float, z: float) -> float:
	var s := coast_s(x, z)
	var t: float = 4.0 + 22.0 * smooth(0.05, 0.35, s)
	t -= gauss(x, z, -50.0, -68.0, 10.0, 16.0)
	t += 2.0 * ridge_noise(x, z) * smooth(0.1, 0.4, s)
	t = maxf(t, 0.0)
	var tt: float = t / 8.0
	var fl: float = floorf(tt)
	var terr: float = (fl + smooth(0.15, 1.0, tt - fl)) * 8.0
	t = lerpf(t, terr, smooth(0.07, 0.25, s))
	var land: float = smooth(0.08, 0.3, s)
	var wall: float = maxf(smooth(-100.0, -134.0, x), 0.85 * smooth(-74.0, -98.0, z))
	var crag: float = 1.0 + 0.16 * sin(x * 0.09 + z * 0.05) + 0.12 * sin(z * 0.13 - x * 0.07) + 0.08 * sin(x * 0.21 + z * 0.17)
	var peaks := 0.0
	for pk in [[-118.0, -10.0, 80.0, 26.0], [-120.0, -78.0, 66.0, 22.0], [-70.0, -104.0, 84.0, 24.0], [-20.0, -108.0, 60.0, 20.0], [-128.0, 52.0, 62.0, 22.0], [-150.0, -40.0, 95.0, 28.0], [30.0, -112.0, 42.0, 18.0], [-96.0, -54.0, 40.0, 14.0]]:
		peaks = maxf(peaks, gauss(x, z, pk[0], pk[1], pk[2], pk[3]))
	t += (peaks + 45.0 * wall * crag) * land
	var mouth: float = smooth(-12.0, 8.0, x) * (1.0 - smooth(12.0, 30.0, absf(z - 6.0)))
	return lerpf(t, 3.0, mouth)

func coast_h(x: float, z: float) -> float:
	var s := coast_s(x, z)
	var tp := f_top(x, z) + 0.8
	var w: float = sqrt((x - BOWL.x) * (x - BOWL.x) + ((z - BOWL.y) / 0.9) * ((z - BOWL.y) / 0.9))
	var u: float = smooth(12.0, 44.0, w)
	var t: float = u * TIERS
	var fl: float = floorf(t)
	var u2: float = minf((fl + smooth(0.15, 1.0, t - fl)) / TIERS, 1.0)
	var h: float = lerpf(2.2, tp, u2) if tp > 2.2 else tp
	var q: float = (1.0 - smooth(9.0, 14.0, absf(x - 46.0))) * (1.0 - smooth(24.0, 32.0, absf(z - 6.0)))
	h = lerpf(h, 1.3, q)
	return lerpf(-2.5, h, smooth(-0.02, 0.05, s))

func carve(x: float, z: float) -> float:
	var c := 0.0
	for ch in channels:
		var bb: Rect2 = ch.bb
		var wmax: float = ch.w * 0.5 + 3.0
		if x < bb.position.x - wmax or x > bb.end.x + wmax or z < bb.position.y - wmax or z > bb.end.y + wmax:
			continue
		var pts: Array = ch.pts
		var dmin := 1e9
		var p := Vector2(x, z)
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var ab: Vector2 = pts[i + 1] - a
			var t: float = clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			dmin = minf(dmin, (p - (a + ab * t)).length())
		c = maxf(c, ch.depth * (1.0 - smooth(ch.w * 0.5, ch.w * 0.5 + 3.0, dmin)))
	return c

func height(x: float, z: float) -> float:
	var h := coast_h(x, z) - carve(x, z)
	var e: float = maxf(smooth(Z1 - 30.0, Z1, absf(z)), smooth(X0 + 30.0, X0, x))
	return lerpf(h, -2.5, smooth(X1 - 8.0, X1, x))

func gy(x: float, z: float) -> float:
	## ground height in metres at a map position
	return height(x, z) * VS

func W(x: float, z: float, up := 0.0) -> Vector3:
	return Vector3(x * S, gy(x, z) + up, z * S)

# ---------------------------------------------------------------- set-up
func _bbox(pts: Array) -> Rect2:
	var mn := Vector2(1e9, 1e9)
	var mx := Vector2(-1e9, -1e9)
	for q in pts:
		mn = Vector2(minf(mn.x, q.x), minf(mn.y, q.y))
		mx = Vector2(maxf(mx.x, q.x), maxf(mx.y, q.y))
	return Rect2(mn, mx - mn)

func _line(p: Array) -> Array:
	var out := []
	for i in range(p.size() - 1):
		var p0: Vector2 = p[maxi(i - 1, 0)]
		var p1: Vector2 = p[i]
		var p2: Vector2 = p[i + 1]
		var p3: Vector2 = p[mini(i + 2, p.size() - 1)]
		for s in 8:
			var t := s / 8.0
			out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t * t + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t * t * t))
	out.append(p[p.size() - 1])
	return out

func _switch(a: Vector2, b: Vector2, amp: float, turns: float, w: float) -> Dictionary:
	var pts := []
	var n := 120
	var dirv := (b - a).normalized()
	var nrm := Vector2(-dirv.y, dirv.x)
	for i in n + 1:
		var t := float(i) / n
		var env: float = sin(t * PI) * 0.8 + 0.2
		pts.append(a.lerp(b, t) + nrm * amp * env * sin(t * TAU * turns * 0.5))
	return {"pts": pts, "w": w}

func _setup_net() -> void:
	var river := [Vector2(-66, -32), Vector2(-56, -20), Vector2(-44, -8), Vector2(-30, 0), Vector2(-14, 4), Vector2(0, 5), Vector2(22, 3), Vector2(44, 6), Vector2(62, 6)]
	channels.append({"pts": _line(river), "w": 4.0, "depth": 1.6})
	channels.append({"pts": _line([Vector2(-76, -38), Vector2(-66, -32)]), "w": 9.0, "depth": 2.2})
	channels.append({"pts": _line([Vector2(-52, -78), Vector2(-46, -58), Vector2(-34, -38), Vector2(-20, -18), Vector2(-14, 2)]), "w": 2.2, "depth": 1.2})
	channels.append({"pts": _line([Vector2(-72, 52), Vector2(-48, 38), Vector2(-28, 22), Vector2(-14, 8)]), "w": 1.8, "depth": 1.1})
	for ch in channels:
		ch["bb"] = _bbox(ch.pts)
	paths.append(_switch(Vector2(-78, -50), Vector2(52, -2), 11.0, 11.0, 1.7))
	paths.append(_switch(Vector2(-70, 52), Vector2(48, 22), 10.0, 9.0, 1.7))
	paths.append({"pts": _line([Vector2(48, -16), Vector2(42, -34), Vector2(34, -50), Vector2(30, -62)]), "w": 1.5})
	paths.append({"pts": _line([Vector2(48, 36), Vector2(44, 48), Vector2(38, 60)]), "w": 1.5})
	for pth in paths:
		pth["bb"] = _bbox(pth.pts)

func _near_net(x: float, z: float, r: float) -> bool:
	var p := Vector2(x, z)
	for group in [channels, paths]:
		for ch in group:
			var bb: Rect2 = ch.bb
			if x < bb.position.x - r - ch.w or x > bb.end.x + r + ch.w or z < bb.position.y - r - ch.w or z > bb.end.y + r + ch.w:
				continue
			var rr: float = r + ch.w * 0.5
			for q in ch.pts:
				if p.distance_to(q) < rr:
					return true
	return false

func _tex(name: String) -> Texture2D:
	if not _tex_cache.has(name):
		_tex_cache[name] = load(TEX + name + "/albedo.jpg")
	return _tex_cache[name]

func _pbr(folder: String, scale: float, tint := Color.WHITE, rough := 1.0, vcol := false, normal := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(folder)
	m.albedo_color = tint
	m.roughness = rough
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3.ONE * scale
	m.vertex_color_use_as_albedo = vcol
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	if normal:
		m.normal_enabled = true
		m.normal_texture = load(TEX + folder + "/normal.jpg")
	return m

func _mat(c: Color, rough := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _water_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.06, 0.4, 0.5, 0.85)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.1
	m.metallic_specular = 0.8
	m.emission_enabled = true
	m.emission = Color(0.02, 0.14, 0.18)
	return m

func _mm(mesh: Mesh, xf: Array, cols: Array, mat: Material) -> void:
	if xf.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_color(i, cols[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	add_child(mi)

func _xf(pos: Vector3, scl: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(scl), pos)

func _box(parent: Node, pos: Vector3, size: Vector3, m: Material, yaw := 0.0, solid := false) -> Node3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation.y = yaw
	parent.add_child(mi)
	if solid:
		var sb := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		sb.add_child(cs)
		mi.add_child(sb)
	return mi

# ---------------------------------------------------------------- build
func _ready() -> void:
	seed(21)
	_setup_net()
	var t0 := Time.get_ticks_msec()
	_plan_city()
	print("plan ", Time.get_ticks_msec() - t0, " ms")
	_terrain()
	print("terrain ", Time.get_ticks_msec() - t0, " ms")
	_sea()
	_water()
	_roads()
	_city_meshes()
	_groves()
	_harbour()
	_bridges()
	_aqueduct()
	_heroes()
	_check_roads()
	print("built in ", Time.get_ticks_msec() - t0, " ms")
	if not Engine.is_editor_hint():
		add_child(PainterlyPost.new())
		var sky := PaintedSky.new()
		sky.name = "PaintedSky"
		add_child(sky)
	call_deferred("_tune_player")

func _tune_player() -> void:
	var main := get_parent()
	if main and "player" in main and main.player:
		# start on the harbour quay, a little above the paving so the player always lands on it
		main.player.global_position = Vector3(140.0, 6.0, 24.0)
		main.player.velocity = Vector3.ZERO
		if "car" in main and main.car:
			main.car.global_position = Vector3(160.0, 6.0, 44.0)
		main.player.floor_max_angle = deg_to_rad(62.0)
		main.player.floor_snap_length = 0.8
	if main and "_cam" in main and main._cam:
		main._cam.far = 3000.0

# ---------------------------------------------------------------- city planning
var bldgs: Array = []     # {pos: Vector3 (metres, base), w, d, hgt, yaw, col, tower}
var stalls: Array = []

func _plan_city() -> void:
	# groves first (scattered, spaced apart)
	var tries := 0
	while groves.size() < 14 and tries < 3000:
		tries += 1
		var gp := Vector2(randf_range(-120.0, 60.0), randf_range(-70.0, 60.0))
		var gh := height(gp.x, gp.y)
		if gh < 5.0 or gh > 40.0 or carve(gp.x, gp.y) > 0.05 or _near_net(gp.x, gp.y, 5.0):
			continue
		var sl: float = maxf(absf(height(gp.x + 3, gp.y) - gh), absf(height(gp.x, gp.y + 3) - gh)) / 3.0
		if sl > 0.35:
			continue
		var ok := true
		for g in groves:
			if gp.distance_to(g) < 24.0:
				ok = false
				break
		if ok:
			groves.append(gp)
	var walls := [Color(1.1, 1.05, 0.9), Color(1.1, 0.88, 0.5), Color(1.05, 0.62, 0.5), Color(1.15, 1.13, 1.08), Color(0.95, 0.78, 0.62), Color(1.05, 0.8, 0.4), Color(0.82, 0.95, 0.92), Color(1.1, 0.85, 0.75)]
	var ix := 0
	var x := -150.0
	while x < 70.0:
		var iz := 0
		var z := -96.0
		while z < 80.0:
			iz += 1
			var cx := x + CELL * 0.5
			var cz := z + CELL * 0.5
			z += CELL
			var h := height(cx, cz)
			if h < 4.5 or h > 64.0 or carve(cx, cz) > 0.05 or _near_net(cx, cz, 1.2):
				continue
			var sl: float = maxf(absf(height(cx + 3, cz) - h), absf(height(cx, cz + 3) - h)) / 3.0
			if sl > 2.2:
				continue
			var in_grove := false
			for g in groves:
				if Vector2(cx, cz).distance_to(g) < 7.6:
					in_grove = true
					break
			if in_grove:
				continue
			var cell := Vector2i(ix, iz)
			var lane_z: bool = (iz % 7 == 0)
			var lane_x: bool = (ix % 9 == 0)
			occupied[cell] = true
			if lane_z or lane_x:
				if lane_z and sl < 0.45 and randf() < 0.8:
					var side := 1.0 if (ix % 2 == 0) else -1.0
					stalls.append({"pos": W(cx, cz, 0.0) + Vector3(0, 0, side * 3.2), "col": [Color(0.75, 0.2, 0.18), Color(0.18, 0.5, 0.55), Color(0.85, 0.65, 0.15), Color(0.8, 0.4, 0.5), Color(0.25, 0.5, 0.25)][randi() % 5]})
				continue
			if randf() < 0.06:
				occupied.erase(cell)
				continue
			var w := randf_range(8.2, 11.0)
			var d := randf_range(8.2, 11.0)
			var gm := h * VS
			var floors := 2 + randi() % 3
			if gm < 40.0 and randf() < 0.4:
				floors += 1
			var tower := randf() < 0.07
			var b := {"w": w, "d": d, "floors": floors, "yaw": randf_range(-0.1, 0.1), "col": walls[randi() % walls.size()], "tower": tower}
			b["hgt"] = floors * 3.1 + 0.9
			if tower:
				b["rad"] = randf_range(3.4, 4.4)
				b["hgt"] = randf_range(24.0, 38.0)
			b["pos"] = Vector3(cx * S, gm - 0.4, cz * S)
			bldgs.append(b)
		ix += 1
		x += CELL
	print("buildings ", bldgs.size(), " stalls ", stalls.size(), " groves ", groves.size())

func _paved(x: float, z: float) -> float:
	var ix := int(floor((x + 150.0) / CELL))
	var iz := int(floor((z + 96.0) / CELL)) + 1
	var v := 1.0 if occupied.has(Vector2i(ix, iz)) else 0.0
	# the quay
	var qd: float = maxf(absf(x - 47.0) - 10.0, absf(z - 6.0) - 26.0)
	if qd < 0.0:
		v = 1.0
	return v

# ---------------------------------------------------------------- terrain
const TERRAIN_SHADER := """
shader_type spatial;
uniform sampler2D grass_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D rock_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D sand_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
uniform sampler2D stone_tex : source_color, filter_linear_mipmap_anisotropic, repeat_enable;
varying vec3 wpos;
varying vec3 wnrm;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	vec2 u = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), u.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), u.x), u.y);
}
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnrm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
}
void fragment() {
	vec3 n = normalize(wnrm);
	float slope = 1.0 - n.y;
	vec3 g = texture(grass_tex, wpos.xz * 0.11).rgb;
	g = mix(g, texture(grass_tex, wpos.xz * 0.023).rgb, 0.5);
	float v = noise(wpos.xz * 0.02);
	vec3 grass = g * mix(vec3(0.46, 0.7, 0.3), vec3(0.62, 0.82, 0.34), v);
	float forest = smoothstep(30.0, 70.0, wpos.y) * (1.0 - smoothstep(170.0, 250.0, wpos.y));
	grass = mix(grass, grass * vec3(0.5, 0.8, 0.55), forest * 0.8);
	vec3 bx = pow(abs(n), vec3(4.0)); bx /= (bx.x + bx.y + bx.z);
	vec3 rock = texture(rock_tex, wpos.zy * 0.05).rgb * bx.x + texture(rock_tex, wpos.xz * 0.05).rgb * bx.y + texture(rock_tex, wpos.xy * 0.05).rgb * bx.z;
	rock *= vec3(0.78, 0.8, 0.76);
	vec3 sand = texture(sand_tex, wpos.xz * 0.12).rgb * vec3(1.0, 0.95, 0.85);
	vec3 stone = texture(stone_tex, wpos.xz * 0.3).rgb * vec3(0.85, 0.82, 0.78);
	float rockw = smoothstep(0.45, 0.7, slope) + smoothstep(170.0, 250.0, wpos.y) * 0.8;
	rockw = clamp(rockw, 0.0, 1.0);
	vec3 col = mix(grass, rock, rockw);
	col = mix(col, sand, COLOR.g * (1.0 - rockw * 0.5));
	col = mix(col, stone, COLOR.r * (1.0 - rockw));
	col = mix(col, col * vec3(0.35, 0.7, 0.8), COLOR.b);
	ALBEDO = col * 0.62;
	ROUGHNESS = 0.95;
}
"""

func _terrain() -> void:
	var dx := (X1 - X0) / (GX - 1)
	var dz := (Z1 - Z0) / (GZ - 1)
	var hs := PackedFloat32Array()
	hs.resize(GX * GZ)
	for j in GZ:
		for i in GX:
			hs[j * GX + i] = gy(X0 + i * dx, Z0 + j * dz)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(GX * GZ)
	norms.resize(GX * GZ)
	cols.resize(GX * GZ)
	var wdx := dx * S
	var wdz := dz * S
	for j in GZ:
		for i in GX:
			var x := X0 + i * dx
			var z := Z0 + j * dz
			var h := hs[j * GX + i]
			verts[j * GX + i] = Vector3(x * S, h, z * S)
			var hx := hs[j * GX + mini(i + 1, GX - 1)] - hs[j * GX + maxi(i - 1, 0)]
			var hz := hs[mini(j + 1, GZ - 1) * GX + i] - hs[maxi(j - 1, 0) * GX + i]
			norms[j * GX + i] = Vector3(-hx / (2.0 * wdx), 1.0, -hz / (2.0 * wdz)).normalized()
			var paved := _paved(x, z)
			var sand: float = smooth(3.0, -0.5, h) * (1.0 - paved)
			var sea: float = smooth(-1.0, -6.0, h)
			cols[j * GX + i] = Color(paved, sand, sea, 1.0)
	var idx := PackedInt32Array()
	for j in GZ - 1:
		for i in GX - 1:
			var a := j * GX + i
			var b := a + 1
			var c := a + GX
			var d := c + 1
			idx.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_COLOR] = cols
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = mesh
	var sh := Shader.new()
	sh.code = TERRAIN_SHADER
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("grass_tex", _tex("grass_path_2"))
	m.set_shader_parameter("rock_tex", _tex("rock_face"))
	m.set_shader_parameter("sand_tex", _tex("coast_sand_01"))
	m.set_shader_parameter("stone_tex", _tex("cobblestone_pavement"))
	mi.material_override = m
	add_child(mi)
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shp := mesh.create_trimesh_shape()
	shp.backface_collision = true
	cs.shape = shp
	sb.add_child(cs)
	mi.add_child(sb)

func _sea() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(6000, 6000)
	mi.mesh = pm
	mi.material_override = _water_mat()
	mi.position = Vector3(0, -1.0, 0)
	add_child(mi)
	# far ground behind the mountains so the world has no visible edge to the west and north
	var far := MeshInstance3D.new()
	var fm := PlaneMesh.new()
	fm.size = Vector2(6000, 6000)
	far.mesh = fm
	far.material_override = _mat(Color(0.1, 0.22, 0.08))
	far.position = Vector3(-3600, 20.0, 0)
	add_child(far)

func _ribbon(pts: Array, w: float, lift: float, m: Material, collide := false) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pl := Vector3.ZERO
	var pr := Vector3.ZERO
	for i in pts.size():
		var p: Vector2 = pts[i]
		var dirv: Vector2 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
		var nrm := Vector2(-dirv.y, dirv.x)
		var hw: float = w * 0.5
		var y: float = gy(p.x, p.y) + lift
		var l := Vector3((p.x + nrm.x * hw) * S, y, (p.y + nrm.y * hw) * S)
		var r := Vector3((p.x - nrm.x * hw) * S, y, (p.y - nrm.y * hw) * S)
		if i > 0:
			st.add_vertex(pl); st.add_vertex(pr); st.add_vertex(l)
			st.add_vertex(l); st.add_vertex(pr); st.add_vertex(r)
		pl = l
		pr = r
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = m
	add_child(mi)

func _water() -> void:
	for ch in channels:
		_ribbon(ch.pts, ch.w, 0.7, _water_mat())

func _roads() -> void:
	var m := _pbr("cobblestone_pavement", 0.3, Color(0.8, 0.78, 0.74))
	for pth in paths:
		_ribbon(pth.pts, pth.w, 0.15, m)

func _check_roads() -> void:
	for k in paths.size():
		var pts: Array = paths[k].pts
		var worst := 0.0
		for i in range(0, pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var run: float = a.distance_to(b) * S
			if run > 0.5:
				worst = maxf(worst, absf(gy(b.x, b.y) - gy(a.x, a.y)) / run)
		print("road ", k, " steepest ", snappedf(worst, 0.01), " (", snappedf(rad_to_deg(atan(worst)), 1.0), " deg)")

# ---------------------------------------------------------------- city meshes
func _city_meshes() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	cyl.radial_segments = 16
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	sph.radial_segments = 16
	sph.rings = 8
	var roofs := [Color(1.0, 0.62, 0.5), Color(0.95, 0.55, 0.42), Color(0.9, 0.7, 0.45), Color(1.0, 0.7, 0.55)]
	var domes := [Color(0.18, 0.5, 0.45), Color(0.7, 0.48, 0.14), Color(0.18, 0.5, 0.45), Color(0.55, 0.25, 0.15)]
	var body_x := []; var body_c := []
	var base_x := []; var base_c := []
	var roof_x := []; var roof_c := []
	var dome_x := []; var dome_c := []
	var tow_x := []; var tow_c := []
	var win_x := []; var win_c := []
	var shu_x := []; var shu_c := []
	var door_x := []; var door_c := []
	var body := StaticBody3D.new()
	body.name = "CityCollision"
	add_child(body)
	var shutter_cols := [Color(0.2, 0.5, 0.45), Color(0.25, 0.45, 0.25), Color(0.5, 0.3, 0.2), Color(0.25, 0.4, 0.6)]
	for b in bldgs:
		var p: Vector3 = b.pos
		var yaw: float = b.yaw
		var w: float = b.w
		var d: float = b.d
		var hgt: float = b.hgt
		var basis := Basis(Vector3.UP, yaw)
		base_x.append(_xf(p + Vector3(0, -8.0, 0), Vector3(w * 1.03, 16.0, d * 1.03), yaw))
		base_c.append(Color(0.8, 0.76, 0.7))
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		if b.tower:
			var r: float = b.rad
			tow_x.append(_xf(p + Vector3(0, hgt * 0.5, 0), Vector3(r * 2.0, hgt, r * 2.0), yaw))
			tow_c.append(b.col)
			dome_x.append(_xf(p + Vector3(0, hgt, 0), Vector3(r * 2.3, r * 1.7, r * 2.3), yaw))
			dome_c.append(domes[randi() % 4])
			bs.size = Vector3(r * 2.0, hgt + 8.0, r * 2.0)
			cs.position = p + Vector3(0, (hgt - 8.0) * 0.5, 0)
			# narrow window slits up the tower
			var nf := int(hgt / 3.4)
			for f in range(1, nf):
				for k in 4:
					var ang := k * PI * 0.5 + yaw
					win_x.append(Transform3D(Basis(Vector3.UP, ang) * Basis.from_scale(Vector3(0.9, 1.5, 0.2)), p + Vector3(sin(ang) * (r + 0.03), f * 3.4, cos(ang) * (r + 0.03))))
					win_c.append(Color(0.1, 0.2, 0.26))
		else:
			body_x.append(_xf(p + Vector3(0, hgt * 0.5, 0), Vector3(w, hgt, d), yaw))
			body_c.append(b.col)
			bs.size = Vector3(w, hgt + 8.0, d)
			cs.position = p + Vector3(0, (hgt - 8.0) * 0.5, 0)
			if randf() < 0.3:
				dome_x.append(_xf(p + Vector3(0, hgt, 0), Vector3(w * 0.9, w * 0.55, d * 0.9), yaw))
				dome_c.append(domes[randi() % 4])
			else:
				roof_x.append(_xf(p + Vector3(0, hgt + 0.2, 0), Vector3(w + 0.8, 0.5, d + 0.8), yaw))
				roof_c.append(roofs[randi() % roofs.size()])
				if randf() < 0.5:
					# a shallow gabled cap so the roofline is varied
					roof_x.append(_xf(p + Vector3(0, hgt + 0.9, 0), Vector3(w * 0.7, 0.9, d * 0.7), yaw))
					roof_c.append(roofs[randi() % roofs.size()])
			# windows and shutters on all four faces, a door on one
			var door_face := randi() % 4
			for k in 4:
				var ang := k * PI * 0.5 + yaw
				var along: float = w if k % 2 == 0 else d
				var half: float = (d if k % 2 == 0 else w) * 0.5
				var nrm := Vector3(sin(ang), 0, cos(ang))
				var tg := Vector3(cos(ang), 0, -sin(ang))
				var nwin := maxi(int((along - 1.6) / 3.3), 1)
				for f in b.floors:
					for q in nwin:
						var off: float = (q - (nwin - 1) * 0.5) * 3.2
						if f == 0 and k == door_face and q == nwin / 2:
							door_x.append(Transform3D(Basis(Vector3.UP, ang) * Basis.from_scale(Vector3(1.5, 2.5, 0.25)), p + nrm * (half + 0.05) + tg * off + Vector3(0, 1.45, 0)))
							door_c.append(Color(0.4, 0.26, 0.15))
							continue
						var wy: float = f * 3.1 + 1.9
						var wp: Vector3 = p + nrm * (half + 0.04) + tg * off + Vector3(0, wy, 0)
						win_x.append(Transform3D(Basis(Vector3.UP, ang) * Basis.from_scale(Vector3(1.05, 1.5, 0.2)), wp))
						win_c.append(Color(0.1, 0.2, 0.26))
						if (q + f + k) % 3 == 0:
							var sc: Color = shutter_cols[(q + k) % 4]
							shu_x.append(Transform3D(Basis(Vector3.UP, ang) * Basis.from_scale(Vector3(0.5, 1.5, 0.15)), wp + tg * 0.8 + nrm * 0.02))
							shu_c.append(sc)
							shu_x.append(Transform3D(Basis(Vector3.UP, ang) * Basis.from_scale(Vector3(0.5, 1.5, 0.15)), wp - tg * 0.8 + nrm * 0.02))
							shu_c.append(sc)
		cs.shape = bs
		cs.rotation.y = yaw
		body.add_child(cs)
	_mm(box, base_x, base_c, _pbr("rock_wall_08", 0.16, Color(0.8, 0.78, 0.74), 1.0, true))
	_mm(box, body_x, body_c, _pbr("speckle_wall", 0.35, Color.WHITE, 1.0, true))
	_mm(cyl, tow_x, tow_c, _pbr("speckle_wall", 0.35, Color.WHITE, 1.0, true))
	_mm(box, roof_x, roof_c, _pbr("roof_tiles_14", 0.4, Color.WHITE, 0.9, true))
	_mm(sph, dome_x, dome_c, _vcol_mat(0.5))
	_mm(box, win_x, win_c, _vcol_mat(0.15))
	_mm(box, shu_x, shu_c, _vcol_mat(0.8))
	_mm(box, door_x, door_c, _vcol_mat(0.8))
	# market stalls: a counter with a striped awning, at real size
	var st_x := []; var st_c := []; var aw_x := []; var aw_c := []; var gd_x := []; var gd_c := []
	for s in stalls:
		var p: Vector3 = s.pos
		p.y = gy(p.x / S, p.z / S)
		st_x.append(_xf(p + Vector3(0, 0.55, 0), Vector3(3.0, 1.1, 1.4), 0.0))
		st_c.append(Color(0.5, 0.34, 0.2))
		aw_x.append(_xf(p + Vector3(0, 2.5, -0.1), Vector3(3.6, 0.15, 2.4), 0.0))
		aw_c.append(s.col)
		for k in 3:
			gd_x.append(_xf(p + Vector3(-1.0 + k, 1.3, 0.0), Vector3(0.5, 0.4, 0.5), 0.0))
			gd_c.append([Color(0.8, 0.25, 0.2), Color(0.9, 0.7, 0.2), Color(0.35, 0.6, 0.25)][k])
		for sx in [-1.6, 1.6]:
			st_x.append(_xf(p + Vector3(sx, 1.25, -0.9), Vector3(0.12, 2.5, 0.12), 0.0))
			st_c.append(Color(0.4, 0.28, 0.16))
	_mm(box, st_x, st_c, _vcol_mat(0.9))
	_mm(box, aw_x, aw_c, _vcol_mat(0.9))
	_mm(box, gd_x, gd_c, _vcol_mat(0.8))

func _vcol_mat(rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	return m

# ---------------------------------------------------------------- groves
func _groves() -> void:
	var tr_x := []; var tr_c := []; var cr_x := []; var cr_c := []; var fl_x := []; var fl_c := []
	var greens := [Color(0.3, 0.6, 0.2), Color(0.38, 0.68, 0.25), Color(0.2, 0.55, 0.3), Color(0.5, 0.72, 0.28)]
	var petals := [Color(0.95, 0.3, 0.35), Color(1.0, 0.8, 0.2), Color(0.95, 0.55, 0.7), Color(1.0, 0.95, 0.9), Color(0.6, 0.45, 0.85)]
	var stone := _pbr("rock_wall_08", 0.2, Color(0.9, 0.88, 0.84))
	var k := -1
	for g in groves:
		k += 1
		var c := W(g.x, g.y)
		if k >= 4:
			# fountain with water
			var basin := MeshInstance3D.new()
			var bc := CylinderMesh.new()
			bc.top_radius = 3.2
			bc.bottom_radius = 3.5
			bc.height = 1.1
			basin.mesh = bc
			basin.material_override = stone
			basin.position = c + Vector3(0, 0.5, 0)
			add_child(basin)
			var sbd := StaticBody3D.new()
			var csh := CollisionShape3D.new()
			var cyl := CylinderShape3D.new()
			cyl.radius = 3.4
			cyl.height = 1.4
			csh.shape = cyl
			sbd.add_child(csh)
			basin.add_child(sbd)
			var wat := MeshInstance3D.new()
			var wc := CylinderMesh.new()
			wc.top_radius = 2.8
			wc.bottom_radius = 2.8
			wc.height = 0.1
			wat.mesh = wc
			wat.material_override = _water_mat()
			wat.position = c + Vector3(0, 1.0, 0)
			add_child(wat)
			var ped := MeshInstance3D.new()
			var pc := CylinderMesh.new()
			pc.top_radius = 0.35
			pc.bottom_radius = 0.55
			pc.height = 2.8
			ped.mesh = pc
			ped.material_override = stone
			ped.position = c + Vector3(0, 2.0, 0)
			add_child(ped)
		var nt := 8 + randi() % 4
		for i in nt:
			var a := TAU * i / nt + randf() * 0.5
			var r := randf_range(11.0, 19.0)
			var tp := W(g.x + cos(a) * r / S, g.y + sin(a) * r / S)
			var ts := randf_range(0.8, 1.35)
			tr_x.append(_xf(tp + Vector3(0, 1.8 * ts, 0), Vector3(0.7 * ts, 3.6 * ts, 0.7 * ts), 0.0))
			tr_c.append(Color(0.4, 0.28, 0.18))
			cr_x.append(_xf(tp + Vector3(0, 6.2 * ts, 0), Vector3(7.5 * ts, 6.5 * ts, 7.5 * ts), 0.0))
			cr_c.append(greens[randi() % greens.size()])
		for i in 40:
			var a2 := randf() * TAU
			var r2 := randf_range(5.0, 21.0)
			var fp := W(g.x + cos(a2) * r2 / S, g.y + sin(a2) * r2 / S)
			fl_x.append(_xf(fp + Vector3(0, 0.15, 0), Vector3(0.32, 0.24, 0.32), 0.0))
			fl_c.append(petals[randi() % petals.size()])
	var cyl2 := CylinderMesh.new()
	cyl2.top_radius = 0.5
	cyl2.bottom_radius = 0.5
	cyl2.height = 1.0
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	sph.radial_segments = 14
	sph.rings = 7
	_mm(cyl2, tr_x, tr_c, _pbr("bark_brown_01", 0.5, Color.WHITE, 1.0, true))
	_mm(sph, cr_x, cr_c, _pbr("leafy_grass", 0.25, Color.WHITE, 0.9, true))
	_mm(sph, fl_x, fl_c, _vcol_mat(0.7))

# ---------------------------------------------------------------- harbour
func _harbour() -> void:
	var stone := _pbr("cobblestone_pavement", 0.3, Color(0.8, 0.78, 0.74))
	var plank := _pbr("brown_planks_03", 0.3, Color(0.9, 0.8, 0.65))
	var q := Node3D.new()
	q.name = "Harbour"
	add_child(q)
	# quay apron reaching out over the water (top at ~2.9 m above sea level)
	var qy := 2.7
	_box(q, Vector3(52.0 * S, qy - 1.6, 6.0 * S), Vector3(22.0 * S, 3.2, 56.0 * S), stone, 0.0, true)
	for pz in [-14.0, -2.0, 10.0, 22.0]:
		_box(q, Vector3(70.0 * S, qy - 0.5, pz * S), Vector3(26.0 * S, 1.0, 10.0), plank, 0.0, true)
	var hulls := [Color(0.55, 0.12, 0.1), Color(0.12, 0.3, 0.4), Color(0.3, 0.3, 0.32), Color(0.5, 0.4, 0.15)]
	var spots := [Vector3(70.0 * S, 0, -8.0 * S), Vector3(72.0 * S, 0, 4.0 * S), Vector3(68.0 * S, 0, 16.0 * S), Vector3(100.0 * S, 0, 10.0 * S)]
	for i in spots.size():
		var sp: Vector3 = spots[i]
		var big := 1.5 if i == 3 else 1.0
		var hull := _box(q, sp + Vector3(0, 0.5, 0), Vector3(58.0, 7.0, 11.0) * big, _mat(hulls[i]), 0.0, true)
		_box(q, sp + Vector3(-12.0 * big, 6.5 * big, 0), Vector3(14.0, 6.0, 9.0) * big, _mat(Color(0.8, 0.77, 0.7)), 0.0, true)
		_box(q, sp + Vector3(8.0 * big, 12.0 * big, 0), Vector3(0.8, 18.0, 0.8) * big, _mat(Color(0.35, 0.25, 0.15)))
	# warehouses
	for k in 4:
		var wz := (-16.0 + k * 13.0) * S
		_box(q, Vector3(38.0 * S, qy + 5.0, wz), Vector3(27.0, 10.0, 27.0), _pbr("clay_plaster", 0.3, Color(0.95, 0.85, 0.65)), 0.0, true)
		_box(q, Vector3(38.0 * S, qy + 10.6, wz), Vector3(29.0, 1.4, 29.0), _pbr("roof_tiles_14", 0.4, Color(1.0, 0.6, 0.5)))
		_box(q, Vector3(38.0 * S + 13.6, qy + 3.0, wz), Vector3(0.4, 5.0, 8.0), _mat(Color(0.35, 0.25, 0.18)))
	# container stacks (real container size 6 x 2.6 x 2.4)
	var cols := [Color(0.65, 0.2, 0.15), Color(0.15, 0.42, 0.55), Color(0.6, 0.5, 0.12), Color(0.22, 0.48, 0.28)]
	var ctn := _pbr("corrugated_iron_03", 0.4, Color.WHITE, 0.6, false)
	for k in 26:
		var cx := (50.0 + randf() * 5.0) * S
		var cz := (-20.0 + randf() * 52.0) * S
		for lv in 1 + randi() % 3:
			var cm := ctn.duplicate()
			cm.albedo_color = cols[randi() % 4]
			_box(q, Vector3(cx, qy + 1.3 + lv * 2.6, cz), Vector3(6.0, 2.6, 2.4), cm, 0.0 if randi() % 2 == 0 else PI * 0.5, lv == 0)
	# gantry cranes
	var cm2 := _mat(Color(0.85, 0.42, 0.1), 0.6)
	for cz in [-8.0, 4.0, 16.0]:
		for sz in [-6.0, 6.0]:
			_box(q, Vector3(60.0 * S, qy + 16.0, cz * S + sz), Vector3(1.4, 32.0, 1.4), cm2)
		_box(q, Vector3(66.0 * S, qy + 32.0, cz * S), Vector3(60.0, 2.0, 14.0), cm2)
	# lighthouse on the south headland
	var lh := W(30.0, 70.0)
	for k in 5:
		var seg := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 3.8 - k * 0.45
		cyl.bottom_radius = 4.3 - k * 0.45
		cyl.height = 9.0
		seg.mesh = cyl
		seg.material_override = _mat(Color(0.95, 0.93, 0.88) if k % 2 == 0 else Color(0.8, 0.2, 0.15))
		seg.position = lh + Vector3(0, 4.5 + k * 9.0, 0)
		add_child(seg)
		if k == 0:
			var sbd := StaticBody3D.new()
			var csh := CollisionShape3D.new()
			var cs := CylinderShape3D.new()
			cs.radius = 4.0
			cs.height = 50.0
			csh.shape = cs
			sbd.add_child(csh)
			seg.add_child(sbd)
			sbd.position.y = 20.0
	var lamp := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 3.0
	sm.height = 6.0
	lamp.mesh = sm
	var lmat := _mat(Color(1.0, 0.85, 0.4))
	lmat.emission_enabled = true
	lmat.emission = Color(1.0, 0.8, 0.3)
	lmat.emission_energy_multiplier = 2.0
	lamp.material_override = lmat
	lamp.position = lh + Vector3(0, 47.0, 0)
	add_child(lamp)

# ---------------------------------------------------------------- bridges, aqueduct
func _bridges() -> void:
	var made := 0
	for spec in [[PI * 0.5, 9.0], [PI * 0.5 + 0.35, 17.0], [0.0, 12.0]]:
		var ang: float = spec[0]
		var lv: float = spec[1]
		var dirv := Vector2(cos(ang), sin(ang))
		var ends := []
		for sg in [-1.0, 1.0]:
			var r := 10.0
			var found := -1.0
			while r < 90.0:
				var p: Vector2 = BOWL + dirv * sg * r
				if height(p.x, p.y) >= lv:
					found = r
					break
				r += 0.5
			ends.append(found)
		if ends[0] < 0.0 or ends[1] < 0.0:
			continue
		var A: Vector2 = BOWL - dirv * (ends[0] + 1.0)
		var B: Vector2 = BOWL + dirv * (ends[1] + 1.0)
		_bridge(A * S, B * S, (lv + 0.4) * VS)
		made += 1
	print("bridges ", made)

func _bridge(A: Vector2, B: Vector2, L: float) -> void:
	var stone := _pbr("rock_wall_08", 0.15, Color(0.95, 0.92, 0.85))
	var span := A.distance_to(B)
	var d := (B - A).normalized()
	var cs := CSGCombiner3D.new()
	cs.use_collision = true
	var deck := CSGBox3D.new()
	deck.size = Vector3(8.0, 1.6, span)
	deck.material = stone
	cs.add_child(deck)
	var hgt := L - 1.0
	var wall := CSGBox3D.new()
	wall.size = Vector3(7.0, hgt, span)
	wall.position = Vector3(0, -hgt * 0.5 - 0.8, 0)
	wall.material = stone
	cs.add_child(wall)
	var poly := CSGPolygon3D.new()
	var pts := PackedVector2Array()
	var a_h: float = span * 0.5 - 8.0
	var b_v: float = maxf(hgt - 5.0, 4.0)
	var bottom: float = -hgt - 0.8
	pts.append(Vector2(-a_h, bottom - 1.0))
	for i in range(0, 25):
		var t := PI * float(i) / 24.0
		pts.append(Vector2(-a_h * cos(t), bottom + b_v * sin(t)))
	pts.append(Vector2(a_h, bottom - 1.0))
	poly.polygon = pts
	poly.depth = 14.0
	poly.operation = CSGShape3D.OPERATION_SUBTRACTION
	poly.rotation = Vector3(0, PI * 0.5, 0)
	poly.position = Vector3(7.0, 0, 0)
	cs.add_child(poly)
	cs.position = Vector3((A.x + B.x) * 0.5, L, (A.y + B.y) * 0.5)
	cs.rotation.y = atan2(d.x, d.y)
	add_child(cs)

func _aqueduct() -> void:
	var stone := _pbr("rock_wall_08", 0.15, Color(0.95, 0.9, 0.8))
	var a := Vector3(-45.0 * S, 60.0, -63.0 * S)
	var b := Vector3(32.0 * S, 60.0, -63.0 * S)
	var len := (b - a).length()
	var dirv := (b - a).normalized()
	var bay := 21.0
	var yaw := atan2(dirv.x, dirv.z)
	for k in int(len / bay):
		var c := a + dirv * (bay * (k + 0.5))
		var g := gy(c.x / S, c.z / S)
		var wall_h := a.y - g
		if wall_h < 2.0:
			continue
		var cs := CSGCombiner3D.new()
		var wall := CSGBox3D.new()
		wall.size = Vector3(5.0, wall_h, bay)
		wall.position = Vector3(0, g + wall_h * 0.5 - c.y, 0)
		wall.material = stone
		cs.add_child(wall)
		var rad := minf(bay * 0.36, wall_h * 0.45)
		var hole := CSGCylinder3D.new()
		hole.radius = rad
		hole.height = 8.0
		hole.sides = 24
		hole.operation = CSGShape3D.OPERATION_SUBTRACTION
		hole.rotation = Vector3(0, 0, PI / 2)
		hole.position = Vector3(0, g + rad + 0.5 - c.y, 0)
		cs.add_child(hole)
		var below := CSGBox3D.new()
		below.size = Vector3(8.0, rad + 0.5, rad * 2)
		below.operation = CSGShape3D.OPERATION_SUBTRACTION
		below.position = Vector3(0, g + (rad + 0.5) * 0.5 - c.y, 0)
		cs.add_child(below)
		cs.position = c
		cs.rotation.y = yaw
		add_child(cs)
	var q := Node3D.new()
	add_child(q)
	_box(q, (a + b) * 0.5, Vector3(7.0, 1.6, len), stone, yaw, true)
	var wat := _box(q, (a + b) * 0.5 + Vector3(0, 1.0, 0), Vector3(5.0, 0.3, len), _water_mat(), yaw)

# ---------------------------------------------------------------- hero buildings from the kit
func _heroes() -> void:
	var kit := [
		["res://assets/models/coastal/layered_a.glb", 0],
		["res://assets/models/coastal/tower_a.glb", 1],
		["res://assets/models/coastal/dome_house_a.glb", 2],
		["res://assets/models/coastal/layered_a.glb", 3],
	]
	for e in kit:
		var g: Vector2 = groves[e[1]]
		var b: Node3D = (load(e[0]) as PackedScene).instantiate()
		b.position = W(g.x, g.y, 0.1)
		add_child(b)
		CoastalMaterials.apply(b)
		CoastalProps.apply(b)
