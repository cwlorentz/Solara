extends SceneTree
## Landscape concept mockups (rough, not final art): rolling terrain with gentle elevation, flowing
## channels and aqueducts, in the painterly look.
## Run: godot --path . -s tools/mockups/landscape_mock.gd -- <a|b|c> <out prefix>

var concept := "a"
const X0 := -165.0
const X1 := 110.0
const Z0 := -100.0
const Z1 := 100.0
const N := 221
var channels := []     # {pts: [Vector2], w: float, depth: float}
var aq_level := 0.0

func smooth(a: float, b: float, x: float) -> float:
	var t: float = clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)

func gauss(x: float, z: float, cx: float, cz: float, amp: float, sig: float) -> float:
	return amp * exp(-((x - cx) * (x - cx) + (z - cz) * (z - cz)) / (2.0 * sig * sig))

func ridge_noise(x: float, z: float) -> float:
	return 0.9 * sin(x * 0.07 + 1.3) * cos(z * 0.06) + 0.5 * sin(x * 0.15 + z * 0.11)

func base_h(x: float, z: float) -> float:
	var h := 0.0
	match concept:
		"a":
			# gentle slope with broad terraces stepping toward the sea
			var b: float = clampf((72.0 - x) * 0.115, -2.0, 30.0)
			var t: float = b / 3.2
			var fl: float = floorf(t)
			h = (fl + smooth(0.62, 1.0, t - fl)) * 3.2
			h += gauss(x, z, -100.0, 40.0, 7.0, 30.0) + ridge_noise(x, z) * 0.5
		"b":
			var b2: float = clampf((72.0 - x) * 0.06, -2.0, 24.0)
			h = b2 + gauss(x, z, -88.0, -28.0, 19.0, 26.0) + gauss(x, z, -22.0, 30.0, 16.0, 21.0)
			h += gauss(x, z, -110.0, 55.0, 12.0, 24.0) + ridge_noise(x, z)
		"d", "e":
			h = gorge_h(x, z)
		"f":
			h = coast_h(x, z)
		"c":
			# a broad plateau that eases down to the sea, hills behind it
			var plateau: float = 9.0 * (1.0 - smooth(5.0, 62.0, x))
			var back: float = smooth(-70.0, -118.0, x) * 22.0
			h = plateau + back + 0.6 * ridge_noise(x, z)
			h = lerpf(h, -1.5, smooth(70.0, 84.0, x))
	return h

# ---------- concept f: a peninsula city, ocean on several sides, harbour bay on the east ----------
const BOWL := Vector2(-8.0, 4.0)

func coast_s(x: float, z: float) -> float:
	# the sea lies to the east and the south; the land runs inland to the north and west
	var xc: float = 70.0 + 12.0 * sin(z * 0.05 + 0.6) + 7.0 * sin(z * 0.13)
	var zc: float = 62.0 + 9.0 * sin(x * 0.04 + 1.0) + 6.0 * sin(x * 0.11)
	var sx: float = (xc - x) / 100.0
	var sz: float = (zc - z) / 100.0
	var k := 14.0
	var s: float = -log(exp(-k * sx) + exp(-k * sz)) / k
	s -= 0.5 * exp(-((x - 76.0) * (x - 76.0) / (2.0 * 17.0 * 17.0) + (z - 6.0) * (z - 6.0) / (2.0 * 22.0 * 22.0)))   # harbour bay
	s -= 0.20 * exp(-((x + 20.0) * (x + 20.0) + (z - 66.0) * (z - 66.0)) / (2.0 * 13.0 * 13.0))                        # south cove
	s -= 0.18 * exp(-((x + 75.0) * (x + 75.0) + (z - 62.0) * (z - 62.0)) / (2.0 * 11.0 * 11.0))                        # second south cove
	s -= 0.16 * exp(-((x - 74.0) * (x - 74.0) + (z + 42.0) * (z + 42.0)) / (2.0 * 10.0 * 10.0))                        # north-east cove
	s += 0.20 * exp(-((x - 30.0) * (x - 30.0) + (z - 64.0) * (z - 64.0)) / (2.0 * 10.0 * 10.0))                        # lighthouse headland
	s += 0.16 * exp(-((x - 74.0) * (x - 74.0) + (z - 40.0) * (z - 40.0)) / (2.0 * 10.0 * 10.0))                        # south-east cape
	s += 0.42 * exp(-((x - 100.0) * (x - 100.0) + (z + 44.0) * (z + 44.0)) / (2.0 * 6.0 * 6.0))                        # islet east
	s += 0.40 * exp(-((x + 30.0) * (x + 30.0) + (z - 92.0) * (z - 92.0)) / (2.0 * 6.0 * 6.0))                          # islet south
	return s

func f_top(x: float, z: float) -> float:
	var s := coast_s(x, z)
	var t: float = 4.0 + 22.0 * smooth(0.05, 0.35, s)
	t -= gauss(x, z, -50.0, -68.0, 10.0, 16.0)          # north side valley
	t += 2.0 * ridge_noise(x, z) * smooth(0.1, 0.4, s)
	t = maxf(t, 0.0)
	var tt: float = t / 8.0
	var fl: float = floorf(tt)
	var terr: float = (fl + smooth(0.55, 1.0, tt - fl)) * 8.0
	t = lerpf(t, terr, smooth(0.07, 0.25, s))
	# a massive range of steep peaks and ridges behind the city (west and north): the natural edge of the world
	var land: float = smooth(0.08, 0.3, s)
	var wall: float = maxf(smooth(-100.0, -134.0, x), 0.85 * smooth(-74.0, -98.0, z))
	var crag: float = 1.0 + 0.16 * sin(x * 0.09 + z * 0.05) + 0.12 * sin(z * 0.13 - x * 0.07) + 0.08 * sin(x * 0.21 + z * 0.17)
	var peaks := 0.0
	for pk in [[-118.0, -10.0, 80.0, 26.0], [-120.0, -78.0, 66.0, 22.0], [-70.0, -104.0, 84.0, 24.0], [-20.0, -108.0, 60.0, 20.0], [-128.0, 52.0, 62.0, 22.0], [-150.0, -40.0, 95.0, 28.0], [30.0, -112.0, 42.0, 18.0], [-96.0, -54.0, 40.0, 14.0]]:
		peaks = maxf(peaks, gauss(x, z, pk[0], pk[1], pk[2], pk[3]))
	t += (peaks + 45.0 * wall * crag) * land
	var mouth: float = smooth(-12.0, 8.0, x) * (1.0 - smooth(12.0, 30.0, absf(z - 6.0)))   # the amphitheatre opens onto the harbour
	return lerpf(t, 3.0, mouth)

func coast_h(x: float, z: float) -> float:
	var s := coast_s(x, z)
	var tp := f_top(x, z) + 0.8
	var w: float = sqrt((x - BOWL.x) * (x - BOWL.x) + ((z - BOWL.y) / 0.9) * ((z - BOWL.y) / 0.9))
	var u: float = smooth(12.0, 44.0, w)
	var t: float = u * TIERS
	var fl: float = floorf(t)
	var u2: float = minf((fl + smooth(0.5, 1.0, t - fl)) / TIERS, 1.0)
	var h: float = lerpf(2.2, tp, u2) if tp > 2.2 else tp
	# the quay: a flat working apron beside the harbour
	var q: float = (1.0 - smooth(9.0, 14.0, absf(x - 46.0))) * (1.0 - smooth(24.0, 32.0, absf(z - 6.0)))
	h = lerpf(h, 1.3, q)
	return lerpf(-2.5, h, smooth(-0.02, 0.05, s))

const TIERS := 5
const FLOOR_H := 1.5

func top_h(x: float) -> float:
	return 60.0 * (1.0 - smooth(0.0, 80.0, x)) + 1.5 + clampf((-x - 40.0) * 0.08, 0.0, 10.0)

func tier_h(k: int, x: float) -> float:
	return FLOOR_H + (top_h(x) - FLOOR_H) * float(k) / TIERS

func wall_w(x: float, z: float) -> float:
	if concept == "d":
		var back: float = maxf(-85.0 - x, 0.0)
		return sqrt(z * z + back * back)
	var bx: float = minf(x + 12.0, 0.0) * 0.95
	return sqrt(z * z + bx * bx)

func gorge_h(x: float, z: float) -> float:
	var w := wall_w(x, z)
	var u: float = smooth(10.0, 62.0, w)
	var t: float = u * TIERS
	var fl: float = floorf(t)
	var u2: float = (fl + smooth(0.5, 1.0, t - fl)) / TIERS
	var tp := top_h(x)
	return lerpf(FLOOR_H, tp, minf(u2, 1.0))

func carve(x: float, z: float) -> float:
	var c := 0.0
	for ch in channels:
		var pts: Array = ch.pts
		var bb: Rect2 = ch.bb
		var wmax: float = ch.w * 0.5 + 3.0
		if x < bb.position.x - wmax or x > bb.end.x + wmax or z < bb.position.y - wmax or z > bb.end.y + wmax:
			continue
		var dmin := 1e9
		for i in range(pts.size() - 1):
			var a: Vector2 = pts[i]
			var b: Vector2 = pts[i + 1]
			var ab := b - a
			var t: float = clampf((Vector2(x, z) - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
			dmin = minf(dmin, (Vector2(x, z) - (a + ab * t)).length())
		var w: float = ch.w
		c = maxf(c, ch.depth * (1.0 - smooth(w * 0.5, w * 0.5 + 3.0, dmin)))
	return c

func height(x: float, z: float) -> float:
	var h := base_h(x, z) - carve(x, z)
	# fade the map edges down to the surrounding meadow so there is no visible border
	var e: float = maxf(smooth(Z1 - 30.0, Z1, absf(z)), smooth(X0 + 30.0, X0, x))
	if concept == "f":
		return lerpf(h, -2.5, smooth(X1 - 8.0, X1, x))
	return lerpf(h, -0.8, e)

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	concept = args[0]
	var out: String = args[1]
	_setup_channels()
	for ch in channels:
		if not ch.has("bb"):
			ch["bb"] = _bbox(ch.pts)
	if concept == "f":
		for pth in paths:
			if not pth.has("bb"):
				pth["bb"] = _bbox(pth.pts)
	if args.size() > 2 and args[2] == "probe":
		_probe()
		quit()
		return
	_world()
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.make_current()
	cam.fov = 60.0
	cam.far = 3000.0
	await process_frame
	var views: Array = _views()
	var i := 0
	for v in views:
		cam.global_position = v[0]
		cam.look_at(v[1], Vector3.UP)
		for f in 8:
			await process_frame
		root.get_viewport().get_texture().get_image().save_png("%s_%d.png" % [out, i])
		i += 1
	quit()

func _views() -> Array:
	match concept:
		"a":
			return [[Vector3(95, 46, 70), Vector3(-55, 6, -5)], [Vector3(70, 14, 55), Vector3(-30, 6, -10)], [Vector3(-10, 190, 1), Vector3(-10, 0, 0)]]
		"b":
			return [[Vector3(105, 50, 75), Vector3(-45, 8, 0)], [Vector3(-20, 20, -30), Vector3(-58, 12, 2)], [Vector3(-10, 190, 1), Vector3(-10, 0, 0)]]
		"d":
			return [[Vector3(100, 26, 6), Vector3(-45, 26, 0)], [Vector3(75, 95, 85), Vector3(-45, 18, 0)], [Vector3(18, 20, 3), Vector3(-95, 32, -2)], [Vector3(-40, 260, 1), Vector3(-40, 0, 0)]]
		"e":
			return [[Vector3(100, 28, 6), Vector3(-20, 28, 0)], [Vector3(70, 95, 85), Vector3(-25, 18, 0)], [Vector3(30, 22, 3), Vector3(-45, 30, -2)], [Vector3(-30, 240, 1), Vector3(-30, 0, 0)]]
		"f":
			return [[Vector3(170, 70, 120), Vector3(-45, 22, -5)], [Vector3(112, 14, 38), Vector3(40, 6, 2)], [Vector3(30, 36, 105), Vector3(-35, 20, 10)], [Vector3(-8, 38, 30), Vector3(-50, 22, -12)], [Vector3(-30, 300, 1), Vector3(-30, 0, 0)]]
		_:
			return [[Vector3(110, 50, 70), Vector3(-25, 6, 0)], [Vector3(30, 14, 50), Vector3(-30, 9, 0)], [Vector3(-10, 190, 1), Vector3(-10, 0, 0)]]

func _setup_channels() -> void:
	match concept:
		"a":
			channels = [{"pts": _line([Vector2(-105, -10), Vector2(-70, -6), Vector2(-40, 6), Vector2(-5, 8), Vector2(30, -2), Vector2(66, 4), Vector2(86, 6)]), "w": 4.0, "depth": 1.2},
				{"pts": _line([Vector2(-60, 40), Vector2(-35, 30), Vector2(-20, 18), Vector2(-12, 8)]), "w": 2.4, "depth": 1.0}]
		"b":
			channels = [{"pts": _line([Vector2(-84, -22), Vector2(-62, -2), Vector2(-48, 8), Vector2(-30, 6), Vector2(0, 0), Vector2(40, -6), Vector2(70, 2), Vector2(90, 4)]), "w": 4.5, "depth": 1.4}]
			aq_level = 17.0
		"d", "e":
			_setup_gorge_channels()
		"f":
			_setup_coast_channels()
		_:
			channels = [{"pts": _line([Vector2(-60, 0), Vector2(-10, 0), Vector2(20, 0), Vector2(46, 0), Vector2(76, 0)]), "w": 4.0, "depth": 1.1},
				{"pts": _line([Vector2(-40, -24), Vector2(-10, -24), Vector2(20, -24), Vector2(52, -24), Vector2(76, -24)]), "w": 3.0, "depth": 1.0},
				{"pts": _line([Vector2(-40, 24), Vector2(-10, 24), Vector2(20, 24), Vector2(52, 24), Vector2(76, 24)]), "w": 3.0, "depth": 1.0},
				{"pts": _line([Vector2(-10, -24), Vector2(-10, 0), Vector2(-10, 24)]), "w": 3.0, "depth": 1.0},
				{"pts": _line([Vector2(20, -24), Vector2(20, 0), Vector2(20, 24)]), "w": 3.0, "depth": 1.0}]
			aq_level = 19.0

func _bbox(pts: Array) -> Rect2:
	var mn := Vector2(1e9, 1e9)
	var mx := Vector2(-1e9, -1e9)
	for q in pts:
		mn = Vector2(minf(mn.x, q.x), minf(mn.y, q.y))
		mx = Vector2(maxf(mx.x, q.x), maxf(mx.y, q.y))
	return Rect2(mn, mx - mn)

var paths := []          # {pts: [Vector2], w: float}
var gorge_x_head := -150.0

func ledge_zone(k: int, x: float, sgn: float) -> Vector2:
	## z range (distance from the centreline) of the flat ledge of tier k at this x
	var L := tier_h(k, x)
	var lo := -1.0
	var hi := -1.0
	var z := 0.0
	while z < 95.0:
		var hh := gorge_h(x, sgn * z)
		if absf(hh - L) < 0.3:
			if lo < 0.0:
				lo = z
			hi = z
		elif lo >= 0.0:
			break
		z += 0.5
	if lo < 0.0:
		return Vector2(-1, -1)
	return Vector2(lo, hi)

func ledge_mid(k: int, x: float, sgn: float) -> float:
	var zr := ledge_zone(k, x, sgn)
	if zr.x < 0.0:
		return -1.0
	return sgn * (zr.x + zr.y) * 0.5

func _setup_gorge_channels() -> void:
	# the great river: from the head of the gorge, down through the tiers, out to the sea
	var xs := [-150.0, -125.0, -100.0, -80.0, -60.0, -35.0, -10.0, 15.0, 40.0, 70.0, 92.0]
	var zs := [0.0, 0.0, 2.0, -3.0, 2.0, 4.0, -3.0, 0.0, 3.0, 0.0, 0.0]
	if concept == "e":
		xs = [-62.0, -45.0, -30.0, -15.0, 5.0, 25.0, 48.0, 70.0, 92.0]
		zs = [0.0, 1.0, -2.0, 2.0, -1.0, 2.0, 0.0, 2.0, 0.0]
	var rp := []
	for i in xs.size():
		rp.append(Vector2(xs[i], zs[i]))
	channels.append({"pts": _line(rp), "w": 12.0, "depth": 1.8})
	# tier canals (lore: sluices off the great river upstream feed the tiers, then return to it)
	var x_start: float = -140.0 if concept == "d" else -55.0
	for k in [4, 2]:
		for sg in [-1.0, 1.0]:
			var pts := []
			var x := x_start
			while x <= 14.0:
				var zm := ledge_mid(k, x, sg)
				if zm != -1.0:
					pts.append(Vector2(x, zm + sg * 1.6))
				x += 14.0
			if pts.size() < 3:
				continue
			pts.append(Vector2(26.0, sg * 18.0))
			pts.append(Vector2(38.0, sg * 5.0))
			channels.append({"pts": _line(pts), "w": 2.2, "depth": 0.9})
	# walking routes: a lane along every tier on both sides
	for k in [1, 2, 3, 4]:
		for sg in [-1.0, 1.0]:
			var pts2 := []
			var x2 := x_start
			while x2 <= 60.0:
				var zm2 := ledge_mid(k, x2, sg)
				if zm2 != -1.0:
					pts2.append(Vector2(x2, zm2 - sg * 1.0))
				x2 += 8.0
			if pts2.size() > 2:
				paths.append({"pts": _line(pts2), "w": 2.6})
	# switchback stairs between tiers
	for x3 in [-120.0, -85.0, -50.0, -15.0, 20.0]:
		for sg in [-1.0, 1.0]:
			for k in [1, 2, 3]:
				var a := ledge_mid(k, x3, sg)
				var b := ledge_mid(k + 1, x3, sg)
				if a == -1.0 or b == -1.0:
					continue
				paths.append({"pts": _line([Vector2(x3, a), Vector2(x3 + 9.0, (a + b) * 0.5), Vector2(x3, b)]), "w": 2.2})
	for pth in paths:
		pth["bb"] = _bbox(pth.pts)

func _switch(a: Vector2, b: Vector2, amp: float, turns: float, w: float) -> Dictionary:
	# a road that zig-zags down a slope between two points
	var pts := []
	var n := 90
	var dirv := (b - a).normalized()
	var nrm := Vector2(-dirv.y, dirv.x)
	for i in n + 1:
		var t := float(i) / n
		var env: float = sin(t * PI) * 0.8 + 0.2
		pts.append(a.lerp(b, t) + nrm * amp * env * sin(t * TAU * turns * 0.5))
	return {"pts": pts, "w": w}

func _setup_coast_channels() -> void:
	# the great river: a mountain lake in the north-west, down through the amphitheatre, out into the harbour
	var river := [Vector2(-66, -32), Vector2(-56, -20), Vector2(-44, -8), Vector2(-30, 0), Vector2(-14, 4), Vector2(0, 5), Vector2(22, 3), Vector2(44, 6), Vector2(62, 6)]
	channels.append({"pts": _line(river), "w": 9.0, "depth": 1.8})
	channels.append({"pts": _line([Vector2(-76, -38), Vector2(-66, -32)]), "w": 17.0, "depth": 2.5})            # mountain lake
	channels.append({"pts": _line([Vector2(-52, -78), Vector2(-46, -58), Vector2(-34, -38), Vector2(-20, -18), Vector2(-14, 2)]), "w": 5.0, "depth": 1.5})   # north tributary
	channels.append({"pts": _line([Vector2(-72, 52), Vector2(-48, 38), Vector2(-28, 22), Vector2(-14, 8)]), "w": 4.0, "depth": 1.4})                         # south tributary
	# roads
	paths.append(_switch(Vector2(-78, -50), Vector2(52, -2), 11.0, 11.0, 3.2))     # north road, rim to quay
	paths.append(_switch(Vector2(-70, 52), Vector2(48, 22), 10.0, 9.0, 3.2))       # south road, rim to quay
	paths.append({"pts": _line([Vector2(48, -16), Vector2(42, -34), Vector2(34, -50), Vector2(30, -62)]), "w": 2.6})          # coast road to the lighthouse
	paths.append({"pts": _line([Vector2(48, 36), Vector2(44, 48), Vector2(38, 60)]), "w": 2.6})                              # coast road to the south cape
	# stairs: straight and steep from the amphitheatre floor to the rim
	for tgt in [Vector2(-8, -56), Vector2(-8, 60), Vector2(-62, 4), Vector2(-40, -45), Vector2(-40, 50)]:
		paths.append({"pts": _line([BOWL + Vector2(0, 0), tgt]), "w": 2.0})

func _probe() -> void:
	for pt in [Vector2(-8, 4), Vector2(30, 66), Vector2(30, 72), Vector2(-85, -20), Vector2(-140, 0), Vector2(-60, 4), Vector2(-100, -29), Vector2(46, 6), Vector2(60, 6), Vector2(30, -62), Vector2(-50, -62), Vector2(-20, -62), Vector2(-90, -62), Vector2(40, 56), Vector2(0, -40), Vector2(0, 45), Vector2(-60, -40), Vector2(-60, 45), Vector2(75, 6), Vector2(100, 0)]:
		print("h", pt, " = ", snappedf(height(pt.x, pt.y), 0.1), "  s=", snappedf(coast_s(pt.x, pt.y), 0.01))
	print("row z=-62: ")
	var x := -110.0
	var line := ""
	while x <= 40.0:
		line += " %d:%.0f" % [int(x), height(x, -62.0)]
		x += 10.0
	print(line)

func _line(p: Array) -> Array:
	# densify a polyline with a smooth curve (Catmull-Rom)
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

func _world() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.22, 0.55, 0.98)
	sm.sky_horizon_color = Color(0.82, 0.93, 1.0)
	sm.ground_horizon_color = Color(0.82, 0.93, 1.0)
	sm.ground_bottom_color = Color(0.5, 0.65, 0.5)
	sky.sky_material = sm
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.95, 0.86)
	env.ambient_light_energy = 0.8
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = true
	env.glow_intensity = 0.9
	env.glow_bloom = 0.2
	env.fog_enabled = true
	env.fog_light_color = Color(0.75, 0.88, 1.0)
	env.fog_density = 0.0004
	var we := WorldEnvironment.new()
	we.environment = env
	root.add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -60, 0)
	sun.light_energy = 0.75
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 400.0
	root.add_child(sun)
	root.add_child(PaintedSky.new())
	root.add_child(PainterlyPost.new())
	_terrain()
	_sea()
	_water_channels()
	_aqueduct()
	if concept == "f":
		_paths_mesh()
		_dense_city()
		_bridges_f()
		_harbour()
	elif concept == "d" or concept == "e":
		_paths_mesh()
		_gorge_city()
		_bridges()
	else:
		_village()
		_trees()

func _terrain() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var dx := (X1 - X0) / (N - 1)
	var dz := (Z1 - Z0) / (N - 1)
	var hs := PackedFloat32Array()
	hs.resize(N * N)
	for j in N:
		for i in N:
			hs[j * N + i] = height(X0 + i * dx, Z0 + j * dz)
	var cols := PackedColorArray()
	cols.resize(N * N)
	for j in N:
		for i in N:
			var x := X0 + i * dx
			var z := Z0 + j * dz
			var h := hs[j * N + i]
			var hx := hs[j * N + mini(i + 1, N - 1)] - hs[j * N + maxi(i - 1, 0)]
			var hz := hs[mini(j + 1, N - 1) * N + i] - hs[maxi(j - 1, 0) * N + i]
			var slope := Vector2(hx, hz).length() / (2.0 * dx)
			var n := 0.5 + 0.5 * sin(x * 0.11 + sin(z * 0.07) * 2.0) * cos(z * 0.09 + 1.0)
			var c := Color(0.13, 0.32, 0.06).lerp(Color(0.26, 0.42, 0.08), n)
			if h < 1.4 and (x > 35.0 or concept == "f"):
				c = c.lerp(Color(0.5, 0.45, 0.3), smooth(1.4, -0.2, h))
			if concept == "f":
				if h < -0.2:
					c = c.lerp(Color(0.12, 0.34, 0.38), smooth(-0.3, -2.4, h))
				if absf(x - 46.0) < 11.0 and absf(z - 6.0) < 27.0 and h > 1.0 and h < 1.6:
					c = Color(0.42, 0.4, 0.37)   # quay paving
			if concept == "f":
				c = c.lerp(Color(0.06, 0.2, 0.07), smooth(10.0, 26.0, h) * 0.9)
				c = c.lerp(Color(0.46, 0.4, 0.32), smooth(1.5, 2.6, slope) * 0.85 + smooth(90.0, 125.0, h) * 0.6)
			else:
				c = c.lerp(Color(0.46, 0.39, 0.3), smooth(0.7, 1.4, slope))
			cols[j * N + i] = c
	for j in N - 1:
		for i in N - 1:
			for tri in [[0, 0, 1, 0, 0, 1], [1, 0, 1, 1, 0, 1]]:
				for k in 3:
					var ii: int = i + tri[k * 2]
					var jj: int = j + tri[k * 2 + 1]
					st.set_color(cols[jj * N + ii])
					st.add_vertex(Vector3(X0 + ii * dx, hs[jj * N + ii], Z0 + jj * dz))
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = 1.0
	mi.material_override = m
	root.add_child(mi)

func _sea() -> void:
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400, 2400)
	mi.mesh = pm
	mi.material_override = _water_mat()
	mi.position = Vector3(1200.0 + 66.0, -0.5, 0)
	if concept == "f":
		pm.size = Vector2(3200, 3200)
		mi.position = Vector3(0, -0.5, 0)
		root.add_child(mi)
		return
	root.add_child(mi)
	# far meadow behind
	var far := MeshInstance3D.new()
	var pf := PlaneMesh.new()
	pf.size = Vector2(3000, 3000)
	far.mesh = pf
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.14, 0.3, 0.07)
	far.material_override = fm
	far.position = Vector3(-1600, -1.0, 0)
	root.add_child(far)

func _water_mat() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.06, 0.38, 0.5, 0.9)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.12
	m.emission_enabled = true
	m.emission = Color(0.02, 0.14, 0.18)
	return m

func _water_channels() -> void:
	for ch in channels:
		var pts: Array = ch.pts
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var prev_l := Vector3.ZERO
		var prev_r := Vector3.ZERO
		for i in pts.size():
			var p: Vector2 = pts[i]
			var dir: Vector2 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var nrm := Vector2(-dir.y, dir.x)
			var wl: float = ch.w * 0.5
			var y: float = height(p.x, p.y) + 0.45
			var l := Vector3(p.x + nrm.x * wl, y, p.y + nrm.y * wl)
			var r := Vector3(p.x - nrm.x * wl, y, p.y - nrm.y * wl)
			if i > 0:
				st.add_vertex(prev_l); st.add_vertex(prev_r); st.add_vertex(l)
				st.add_vertex(l); st.add_vertex(prev_r); st.add_vertex(r)
			prev_l = l
			prev_r = r
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = _water_mat()
		root.add_child(mi)
	if concept == "b":
		# reservoir pond on the western hilltop that feeds the aqueduct
		_pond(Vector3(-84.0, base_h(-84.0, -22.0) - 0.9, -22.0), 7.0)
	if concept == "a":
		_pond(Vector3(-100.0, height(-100.0, 5.0) + 0.1, 5.0), 9.0)
	if concept == "c":
		_pond(Vector3(-82.0, base_h(-82.0, 0.0) - 0.6, 0.0), 11.0)

func _pond(pos: Vector3, r: float) -> void:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = 0.15
	mi.mesh = cm
	mi.material_override = _water_mat()
	mi.position = pos + Vector3(0, 0.1, 0)
	root.add_child(mi)

func _aqueduct() -> void:
	if concept == "a":
		return
	var a: Vector3
	var b: Vector3
	if concept == "b":
		a = Vector3(-84.0, aq_level, -18.0)
		b = Vector3(-30.0, aq_level, 22.0)
	elif concept == "f":
		a = Vector3(-45.0, 30.0, -63.0)
		b = Vector3(32.0, 30.0, -63.0)
	else:
		a = Vector3(-110.0, aq_level, 0.0)
		b = Vector3(-60.0, aq_level, 0.0)
	var len := (b - a).length()
	var dirv := (b - a).normalized()
	var bay := 7.0
	var count := int(len / bay)
	var yaw := atan2(dirv.x, dirv.z)
	var cream := StandardMaterial3D.new()
	cream.albedo_color = Color(0.6, 0.54, 0.42)
	cream.roughness = 1.0
	for k in count:
		var c := a + dirv * (bay * (k + 0.5))
		var g := height(c.x, c.z)
		var wall_h := aq_level - g
		if wall_h < 1.0:
			continue
		var cs := CSGCombiner3D.new()
		cs.use_collision = false
		var wall := CSGBox3D.new()
		wall.size = Vector3(1.8, wall_h, bay)
		wall.position = Vector3(0, g + wall_h * 0.5 - c.y, 0)
		wall.material = cream
		cs.add_child(wall)
		var rad := minf(bay * 0.36, wall_h * 0.45)
		var hole := CSGCylinder3D.new()
		hole.radius = rad
		hole.height = 3.0
		hole.sides = 24
		hole.operation = CSGShape3D.OPERATION_SUBTRACTION
		hole.rotation = Vector3(0, 0, PI / 2)
		hole.position = Vector3(0, g + rad + 0.2 - c.y + 0.0, 0)
		cs.add_child(hole)
		var below := CSGBox3D.new()
		below.size = Vector3(3.0, rad + 0.2, rad * 2)
		below.operation = CSGShape3D.OPERATION_SUBTRACTION
		below.position = Vector3(0, g + (rad + 0.2) * 0.5 - c.y - 0.0, 0)
		cs.add_child(below)
		cs.position = c
		cs.rotation.y = yaw
		root.add_child(cs)
	# canal trough on top, with water
	var trough := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(3.0, 0.7, len)
	trough.mesh = bm
	trough.material_override = cream
	trough.position = (a + b) * 0.5 + Vector3(0, 0.0, 0)
	trough.rotation.y = yaw
	root.add_child(trough)
	var wat := MeshInstance3D.new()
	var wm := BoxMesh.new()
	wm.size = Vector3(2.1, 0.2, len)
	wat.mesh = wm
	wat.material_override = _water_mat()
	wat.position = (a + b) * 0.5 + Vector3(0, 0.4, 0)
	wat.rotation.y = yaw
	root.add_child(wat)

func _house(pos: Vector3, yaw: float, s: float) -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = [Color(0.62, 0.57, 0.46), Color(0.6, 0.5, 0.4), Color(0.55, 0.58, 0.53)][randi() % 3]
	m.roughness = 1.0
	var n := Node3D.new()
	n.position = pos
	n.rotation.y = yaw
	var bx := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(5, 3.4, 5) * s
	bx.mesh = bm
	bx.material_override = m
	bx.position.y = 1.7 * s
	n.add_child(bx)
	var dm := MeshInstance3D.new()
	var sp := SphereMesh.new()
	sp.radius = 2.5 * s
	sp.height = 2.6 * s
	dm.mesh = sp
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.55, 0.36, 0.1)
	dm.material_override = gold
	dm.position.y = 3.4 * s
	n.add_child(dm)
	root.add_child(n)

func _village() -> void:
	seed(7)
	var spots: Array = []
	match concept:
		"a":
			for r in 5:
				for c in 3:
					spots.append(Vector2(-60 + r * 18, -26 + c * 22 + (r % 2) * 6))
		"b":
			for r in 4:
				for c in 3:
					spots.append(Vector2(-18 + r * 12 + c * 3, 26 + c * 13 - r * 4))
		_:
			for r in 5:
				for c in 2:
					spots.append(Vector2(-6 + r * 16, -12 + c * 24))
	for p in spots:
		if carve(p.x, p.y) > 0.1:
			continue
		var h := height(p.x, p.y)
		if h < 0.8:
			continue
		_house(Vector3(p.x, h, p.y), randf() * 0.4, 0.9 + randf() * 0.4)

func _trees() -> void:
	seed(11)
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.1, 0.27, 0.05)
	leaf.roughness = 1.0
	var trunk := StandardMaterial3D.new()
	trunk.albedo_color = Color(0.22, 0.14, 0.08)
	var placed := 0
	var tries := 0
	while placed < 160 and tries < 4000:
		tries += 1
		var x := randf_range(X0 + 5, 66)
		var z := randf_range(Z0 + 5, Z1 - 5)
		if carve(x, z) > 0.05 or height(x, z) < 1.5:
			continue
		var skip := false
		for ch in channels:
			for q in ch.pts:
				if Vector2(x, z).distance_to(q) < 5.0:
					skip = true
					break
			if skip:
				break
		if skip:
			continue
		var s := randf_range(0.8, 1.5)
		var h := height(x, z)
		var t := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.2 * s
		cm.bottom_radius = 0.3 * s
		cm.height = 2.2 * s
		t.mesh = cm
		t.material_override = trunk
		t.position = Vector3(x, h + 1.1 * s, z)
		root.add_child(t)
		var l := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.8 * s
		sm.height = 3.2 * s
		l.mesh = sm
		l.material_override = leaf
		l.position = Vector3(x, h + 3.3 * s, z)
		root.add_child(l)
		placed += 1


func _near_net(x: float, z: float, r: float) -> bool:
	var p := Vector2(x, z)
	for group in [channels, paths]:
		for ch in group:
			var bb: Rect2 = ch.bb
			if x < bb.position.x - r or x > bb.end.x + r or z < bb.position.y - r or z > bb.end.y + r:
				continue
			var rr: float = r + ch.w * 0.5
			for q in ch.pts:
				if p.distance_to(q) < rr:
					return true
	return false

func _paths_mesh() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.62, 0.55, 0.42)
	m.roughness = 1.0
	for pth in paths:
		var pts: Array = pth.pts
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var pl := Vector3.ZERO
		var pr := Vector3.ZERO
		for i in pts.size():
			var q: Vector2 = pts[i]
			var dir: Vector2 = (pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]).normalized()
			var nrm := Vector2(-dir.y, dir.x)
			var hw: float = pth.w * 0.5
			var y: float = height(q.x, q.y) + 0.14
			var l := Vector3(q.x + nrm.x * hw, y, q.y + nrm.y * hw)
			var r := Vector3(q.x - nrm.x * hw, y, q.y - nrm.y * hw)
			if i > 0:
				st.add_vertex(pl); st.add_vertex(pr); st.add_vertex(l)
				st.add_vertex(l); st.add_vertex(pr); st.add_vertex(r)
			pl = l
			pr = r
		st.generate_normals()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		mi.material_override = m
		root.add_child(mi)

func _gorge_city() -> void:
	seed(5)
	var cream := [Color(0.64, 0.58, 0.46), Color(0.6, 0.5, 0.4), Color(0.56, 0.6, 0.55), Color(0.66, 0.6, 0.5)]
	var domes := [Color(0.18, 0.42, 0.38), Color(0.55, 0.36, 0.1), Color(0.18, 0.42, 0.38), Color(0.45, 0.2, 0.12)]
	var plinth_m := StandardMaterial3D.new()
	plinth_m.albedo_color = Color(0.5, 0.44, 0.35)
	plinth_m.roughness = 1.0
	var leaf := StandardMaterial3D.new()
	leaf.albedo_color = Color(0.1, 0.27, 0.05)
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	var count := 0
	var x := X0 + 14.0
	while x < (110.0 if concept == "f" else 62.0):
		var z := Z0 + 12.0
		while z < Z1 - 12.0:
			var jx := x + randf_range(-2.0, 2.0)
			var jz := z + randf_range(-2.0, 2.0)
			z += 5.0
			var h := height(jx, jz)
			if h < (4.5 if concept == "f" else 3.5) or (concept == "f" and h > 46.0) or absf(carve(jx, jz)) > 0.05 or _near_net(jx, jz, 2.2):
				continue
			var sl: float = maxf(absf(height(jx + 3, jz) - h), absf(height(jx, jz + 3) - h)) / 3.0
			if sl > 0.8 or randf() > 0.9:
				continue
			var w := randf_range(4.2, 7.0)
			var hgt := randf_range(3.6, 7.0)
			var tower := randf() < 0.14
			if tower:
				w = randf_range(3.4, 4.6)
				hgt = randf_range(10.0, 16.0)
			var yaw := randf() * PI
			var base_y := h - 0.2
			var pl := MeshInstance3D.new()
			pl.mesh = box
			pl.scale = Vector3(w * 0.9, 7.0, w * 0.9)
			pl.material_override = plinth_m
			pl.position = Vector3(jx, base_y - 3.4, jz)
			pl.rotation.y = yaw
			root.add_child(pl)
			var bm := StandardMaterial3D.new()
			bm.albedo_color = cream[randi() % cream.size()]
			bm.roughness = 1.0
			var b := MeshInstance3D.new()
			b.mesh = cyl if tower else box
			b.scale = Vector3(w, hgt, w)
			b.material_override = bm
			b.position = Vector3(jx, base_y + hgt * 0.5, jz)
			b.rotation.y = yaw
			root.add_child(b)
			var dm := StandardMaterial3D.new()
			dm.albedo_color = domes[randi() % domes.size()]
			dm.roughness = 0.8
			var d := MeshInstance3D.new()
			d.mesh = sph
			d.scale = Vector3(w * 1.05, w * 0.7, w * 1.05)
			d.material_override = dm
			d.position = Vector3(jx, base_y + hgt, jz)
			root.add_child(d)
			if randf() < 0.8:
				var t := MeshInstance3D.new()
				t.mesh = sph
				var ts := randf_range(2.0, 3.4)
				t.scale = Vector3(ts, ts * 0.9, ts)
				t.material_override = leaf
				t.position = Vector3(jx + randf_range(-3.2, 3.2), base_y + ts * 0.4, jz + randf_range(-3.2, 3.2))
				root.add_child(t)
			count += 1
		x += 5.5
	print("houses ", count)

func _bridges() -> void:
	var cream := StandardMaterial3D.new()
	cream.albedo_color = Color(0.62, 0.56, 0.45)
	cream.roughness = 1.0
	var specs: Array = []
	if concept == "d":
		specs = [[-95.0, 4], [-60.0, 3], [-28.0, 2], [2.0, 4], [26.0, 1], [-10.0, 3]]
	else:
		specs = [[-48.0, 4], [-30.0, 3], [-8.0, 2], [14.0, 4], [32.0, 1]]
	for sp in specs:
		var bx: float = sp[0]
		var k: int = sp[1]
		var zn := ledge_zone(k, bx, -1.0)
		var zp := ledge_zone(k, bx, 1.0)
		if zn.x < 0.0 or zp.x < 0.0:
			continue
		var z0 := -(zn.x + 0.5)
		var z1 := zp.x + 0.5
		var L := tier_h(k, bx)
		var span := z1 - z0
		var rad := span * 0.5 - 2.0
		var cs := CSGCombiner3D.new()
		var deck := CSGBox3D.new()
		deck.size = Vector3(3.2, 1.1, span)
		deck.material = cream
		cs.add_child(deck)
		var hgt := L - 0.5
		var wall := CSGBox3D.new()
		wall.size = Vector3(2.6, hgt, span)
		wall.position = Vector3(0, -hgt * 0.5 - 0.5, 0)
		wall.material = cream
		cs.add_child(wall)
		var poly := CSGPolygon3D.new()
		var pts := PackedVector2Array()
		var a_h: float = span * 0.5 - 2.5
		var b_v: float = maxf(hgt - 2.2, 2.0)
		var bottom: float = -hgt - 0.5
		pts.append(Vector2(-a_h, bottom - 1.0))
		for i in range(0, 25):
			var t := PI * float(i) / 24.0
			pts.append(Vector2(-a_h * cos(t), bottom + b_v * sin(t)))
		pts.append(Vector2(a_h, bottom - 1.0))
		poly.polygon = pts
		poly.depth = 6.0
		poly.operation = CSGShape3D.OPERATION_SUBTRACTION
		poly.rotation = Vector3(0, PI * 0.5, 0)
		poly.position = Vector3(3.0, 0, 0)
		cs.add_child(poly)
		cs.position = Vector3(bx, L - 0.5 + 1.0, (z0 + z1) * 0.5)
		root.add_child(cs)

func _mat(c: Color, rough := 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	return m

func _box(pos: Vector3, size: Vector3, m: Material, yaw := 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = pos
	mi.rotation.y = yaw
	root.add_child(mi)
	return mi

func _bridges_f() -> void:
	# viaducts across the amphitheatre between opposite rim ledges
	var made := 0
	for spec in [[PI * 0.5, 9.0], [PI * 0.5 + 0.35, 17.0], [PI * 0.5 - 0.3, 25.0], [0.0, 12.0], [0.25, 20.0]]:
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
		var A: Vector2 = BOWL - dirv * (ends[0] + 1.5)
		var B: Vector2 = BOWL + dirv * (ends[1] + 1.5)
		_bridge(A, B, lv + 0.4)
		made += 1
	print("bridges ", made)

func _bridge(A: Vector2, B: Vector2, L: float) -> void:
	var cream := _mat(Color(0.62, 0.56, 0.45))
	var span := A.distance_to(B)
	var d := (B - A).normalized()
	var cs := CSGCombiner3D.new()
	var deck := CSGBox3D.new()
	deck.size = Vector3(3.2, 1.1, span)
	deck.material = cream
	cs.add_child(deck)
	var hgt := L - 0.8
	var wall := CSGBox3D.new()
	wall.size = Vector3(2.6, hgt, span)
	wall.position = Vector3(0, -hgt * 0.5 - 0.5, 0)
	wall.material = cream
	cs.add_child(wall)
	var poly := CSGPolygon3D.new()
	var pts := PackedVector2Array()
	var a_h: float = span * 0.5 - 2.5
	var b_v: float = maxf(hgt - 2.2, 2.0)
	var bottom: float = -hgt - 0.5
	pts.append(Vector2(-a_h, bottom - 1.0))
	for i in range(0, 25):
		var t := PI * float(i) / 24.0
		pts.append(Vector2(-a_h * cos(t), bottom + b_v * sin(t)))
	pts.append(Vector2(a_h, bottom - 1.0))
	poly.polygon = pts
	poly.depth = 6.0
	poly.operation = CSGShape3D.OPERATION_SUBTRACTION
	poly.rotation = Vector3(0, PI * 0.5, 0)
	poly.position = Vector3(3.0, 0, 0)
	cs.add_child(poly)
	cs.position = Vector3((A.x + B.x) * 0.5, L, (A.y + B.y) * 0.5)
	cs.rotation.y = atan2(d.x, d.y)
	root.add_child(cs)

func _harbour() -> void:
	var stone := _mat(Color(0.4, 0.38, 0.34))
	var plank := _mat(Color(0.34, 0.24, 0.15))
	# quay apron slab reaching out over the water
	_box(Vector3(52.0, 0.6, 6.0), Vector3(22.0, 1.4, 56.0), stone)
	# piers
	for pz in [-14.0, -2.0, 10.0, 22.0]:
		_box(Vector3(66.0, 0.3, pz), Vector3(24.0, 0.8, 3.2), plank)
	# ships moored between the piers, and one at anchor
	var hulls := [Color(0.55, 0.12, 0.1), Color(0.12, 0.3, 0.4), Color(0.3, 0.3, 0.32), Color(0.5, 0.4, 0.15)]
	var ship_spots := [Vector3(68.0, -0.1, -8.0), Vector3(70.0, -0.1, 4.0), Vector3(66.0, -0.1, 16.0), Vector3(96.0, -0.1, 8.0)]
	var i := 0
	for sp in ship_spots:
		var big: float = 1.6 if i == 3 else 1.0
		_box(sp, Vector3(20.0, 2.2, 5.0) * big, _mat(hulls[i % 4]))
		_box(sp + Vector3(-4.0 * big, 2.4 * big, 0), Vector3(6.0, 3.0, 4.0) * big, _mat(Color(0.75, 0.72, 0.65)))
		_box(sp + Vector3(2.0 * big, 3.5 * big, 0), Vector3(0.4, 7.0, 0.4) * big, _mat(Color(0.3, 0.2, 0.12)))
		i += 1
	# warehouses with golden roofs
	for k in 4:
		var wz := -16.0 + k * 13.0
		_box(Vector3(40.0, 3.2, wz), Vector3(9.0, 4.0, 9.0), _mat(Color(0.6, 0.5, 0.38)))
		_box(Vector3(40.0, 5.6, wz), Vector3(9.6, 1.0, 9.6), _mat(Color(0.5, 0.2, 0.12)))
	# container stacks
	var cols := [Color(0.6, 0.2, 0.15), Color(0.15, 0.4, 0.5), Color(0.55, 0.45, 0.12), Color(0.2, 0.45, 0.25)]
	seed(3)
	for k in 14:
		var cx := 50.0 + randf() * 5.0
		var cz := -20.0 + randf() * 52.0
		for lv in 1 + randi() % 3:
			_box(Vector3(cx, 2.4 + lv * 2.4, cz), Vector3(6.0, 2.4, 2.5), _mat(cols[randi() % 4]))
	# cranes
	for cz in [-8.0, 4.0, 16.0]:
		var cm := _mat(Color(0.7, 0.35, 0.1))
		_box(Vector3(56.0, 6.0, cz - 2.2), Vector3(0.7, 12.0, 0.7), cm)
		_box(Vector3(56.0, 6.0, cz + 2.2), Vector3(0.7, 12.0, 0.7), cm)
		_box(Vector3(58.0, 12.0, cz), Vector3(14.0, 0.8, 5.0), cm)
	# lighthouse on the north headland
	var lh := Vector3(30.0, 0.0, 70.0)
	var gh := maxf(height(lh.x, lh.z), 0.0)
	for k in 4:
		var seg := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = 1.6 - k * 0.2
		cyl.bottom_radius = 1.9 - k * 0.2
		cyl.height = 4.0
		seg.mesh = cyl
		seg.material_override = _mat(Color(0.7, 0.68, 0.62) if k % 2 == 0 else Color(0.6, 0.15, 0.12))
		seg.position = Vector3(lh.x, gh + 2.0 + k * 4.0, lh.z)
		root.add_child(seg)
	var lamp := MeshInstance3D.new()
	var sm := SphereMesh.new()
	lamp.mesh = sm
	var lm := _mat(Color(1.0, 0.85, 0.4))
	lm.emission_enabled = true
	lm.emission = Color(1.0, 0.8, 0.3)
	lamp.material_override = lm
	lamp.position = Vector3(lh.x, gh + 17.0, lh.z)
	lamp.scale = Vector3.ONE * 2.0
	root.add_child(lamp)

func _mm(mesh: Mesh, xf: Array, cols: Array, rough := 1.0) -> void:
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
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	mi.material_override = m
	root.add_child(mi)

func _xf(pos: Vector3, scl: Vector3, yaw: float) -> Transform3D:
	return Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(scl), pos)

func _dense_city() -> void:
	## A packed hillside city: tightly spaced buildings with narrow alleys, market lanes with stalls,
	## and small groves with trees, flowers and fountains scattered through it.
	seed(21)
	var walls := [Color(0.64, 0.58, 0.46), Color(0.62, 0.5, 0.22), Color(0.6, 0.32, 0.26), Color(0.63, 0.62, 0.58), Color(0.52, 0.4, 0.3), Color(0.55, 0.42, 0.18), Color(0.5, 0.56, 0.52), Color(0.62, 0.46, 0.4)]
	var roofs := [Color(0.5, 0.2, 0.12), Color(0.45, 0.18, 0.1), Color(0.18, 0.42, 0.38), Color(0.55, 0.36, 0.1), Color(0.5, 0.2, 0.12)]
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	var sph := SphereMesh.new()
	sph.radius = 0.5
	sph.height = 1.0
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.5
	cyl.bottom_radius = 0.5
	cyl.height = 1.0
	var body_x := []; var body_c := []
	var base_x := []; var base_c := []
	var dome_x := []; var dome_c := []
	var roof_x := []; var roof_c := []
	var tow_x := []; var tow_c := []
	var stall_x := []; var stall_c := []
	var awn_x := []; var awn_c := []
	# groves: scattered through the city
	var groves: Array = []
	var tries := 0
	while groves.size() < 26 and tries < 2000:
		tries += 1
		var gp := Vector2(randf_range(-120.0, 60.0), randf_range(-70.0, 60.0))
		var gh := height(gp.x, gp.y)
		if gh < 5.0 or gh > 44.0 or carve(gp.x, gp.y) > 0.05 or _near_net(gp.x, gp.y, 4.0):
			continue
		var sl: float = maxf(absf(height(gp.x + 3, gp.y) - gh), absf(height(gp.x, gp.y + 3) - gh)) / 3.0
		if sl > 0.5:
			continue
		var ok := true
		for g in groves:
			if gp.distance_to(g) < 26.0:
				ok = false
				break
		if ok:
			groves.append(gp)
	# cells
	var cell := 4.3
	var count := 0
	var stalls := 0
	var ix := 0
	var x := -150.0
	while x < 70.0:
		var iz := 0
		var z := -96.0
		while z < 80.0:
			iz += 1
			var cx := x + cell * 0.5
			var cz := z + cell * 0.5
			z += cell
			var h := height(cx, cz)
			if h < 4.5 or h > 64.0 or carve(cx, cz) > 0.05 or _near_net(cx, cz, 1.6):
				continue
			var sl: float = maxf(absf(height(cx + 3, cz) - h), absf(height(cx, cz + 3) - h)) / 3.0
			if sl > 2.2:
				continue
			var in_grove := false
			for g in groves:
				if Vector2(cx, cz).distance_to(g) < 7.5:
					in_grove = true
					break
			if in_grove:
				continue
			var lane_z: bool = (iz % 7 == 0)
			var lane_x: bool = (ix % 9 == 0)
			if lane_z or lane_x:
				# a street cell; market lanes get stalls on the flatter stretches
				if lane_z and sl < 0.45 and randf() < 0.75:
					var sy: float = h
					var side := 1.0 if (int(cx / cell) % 2 == 0) else -1.0
					stall_x.append(_xf(Vector3(cx, sy + 0.9, cz + side * 1.1), Vector3(2.0, 1.8, 1.0), 0.0))
					stall_c.append(Color(0.45, 0.3, 0.18))
					var ac: Color = [Color(0.75, 0.2, 0.18), Color(0.18, 0.5, 0.55), Color(0.85, 0.65, 0.15), Color(0.8, 0.4, 0.5), Color(0.25, 0.5, 0.25)][randi() % 5]
					awn_x.append(_xf(Vector3(cx, sy + 2.0, cz + side * 1.0), Vector3(2.5, 0.2, 1.7), 0.0))
					awn_c.append(ac)
					stalls += 1
				continue
			if randf() < 0.06:
				continue
			var w := randf_range(2.6, 3.4)
			var d := randf_range(2.6, 3.4)
			var up: float = clampf((60.0 - h) / 60.0, 0.1, 1.0)
			var hgt := randf_range(3.0, 6.0) + randf() * 5.0 * up * up
			var yaw := randf_range(-0.12, 0.12)
			var by := h - 0.3
			var wc: Color = walls[randi() % walls.size()]
			base_x.append(_xf(Vector3(cx, by - 8.0, cz), Vector3(w * 1.05, 16.0, d * 1.05), yaw))
			base_c.append(Color(0.5, 0.44, 0.35))
			if randf() < 0.07:
				var tr := randf_range(1.6, 2.0)
				var th := randf_range(9.0, 15.0)
				tow_x.append(_xf(Vector3(cx, by + th * 0.5, cz), Vector3(tr * 2.0, th, tr * 2.0), yaw))
				tow_c.append(wc)
				dome_x.append(_xf(Vector3(cx, by + th, cz), Vector3(tr * 2.2, tr * 1.5, tr * 2.2), yaw))
				dome_c.append(roofs[randi() % roofs.size()])
			else:
				body_x.append(_xf(Vector3(cx, by + hgt * 0.5, cz), Vector3(w, hgt, d), yaw))
				body_c.append(wc)
				if randf() < 0.3:
					dome_x.append(_xf(Vector3(cx, by + hgt, cz), Vector3(w * 0.95, w * 0.6, d * 0.95), yaw))
					dome_c.append(roofs[randi() % roofs.size()])
				else:
					roof_x.append(_xf(Vector3(cx, by + hgt + 0.15, cz), Vector3(w + 0.4, 0.35, d + 0.4), yaw))
					roof_c.append(roofs[randi() % roofs.size()])
			count += 1
		ix += 1
		x += cell
	_mm(box, base_x, base_c)
	_mm(box, body_x, body_c)
	_mm(sph, dome_x, dome_c, 0.8)
	_mm(box, roof_x, roof_c)
	_mm(cyl, tow_x, tow_c)
	_mm(box, stall_x, stall_c)
	_mm(box, awn_x, awn_c)
	# grove contents
	var tr_x := []; var tr_c := []
	var cr_x := []; var cr_c := []
	var fl_x := []; var fl_c := []
	var greens := [Color(0.1, 0.27, 0.05), Color(0.16, 0.36, 0.08), Color(0.08, 0.3, 0.14), Color(0.2, 0.4, 0.1)]
	var petals := [Color(0.85, 0.25, 0.3), Color(0.9, 0.7, 0.15), Color(0.85, 0.45, 0.6), Color(0.95, 0.9, 0.85), Color(0.5, 0.35, 0.75)]
	var stone_m := _mat(Color(0.52, 0.5, 0.46))
	for g in groves:
		var gy := height(g.x, g.y)
		# fountain
		var basin := MeshInstance3D.new()
		var bc := CylinderMesh.new()
		bc.top_radius = 1.5; bc.bottom_radius = 1.7; bc.height = 0.7
		basin.mesh = bc
		basin.material_override = stone_m
		basin.position = Vector3(g.x, gy + 0.35, g.y)
		root.add_child(basin)
		var wat := MeshInstance3D.new()
		var wc2 := CylinderMesh.new()
		wc2.top_radius = 1.3; wc2.bottom_radius = 1.3; wc2.height = 0.1
		wat.mesh = wc2
		wat.material_override = _water_mat()
		wat.position = Vector3(g.x, gy + 0.68, g.y)
		root.add_child(wat)
		var ped := MeshInstance3D.new()
		var pc := CylinderMesh.new()
		pc.top_radius = 0.2; pc.bottom_radius = 0.3; pc.height = 1.6
		ped.mesh = pc
		ped.material_override = stone_m
		ped.position = Vector3(g.x, gy + 1.2, g.y)
		root.add_child(ped)
		# trees ringed around, flowers between
		var nt := 7 + randi() % 4
		for k in nt:
			var a := TAU * k / nt + randf() * 0.5
			var r := randf_range(3.6, 6.2)
			var tx: float = g.x + cos(a) * r
			var tz: float = g.y + sin(a) * r
			var ty := height(tx, tz)
			var ts := randf_range(0.9, 1.5)
			tr_x.append(_xf(Vector3(tx, ty + 1.2 * ts, tz), Vector3(0.5, 2.4 * ts, 0.5), 0.0))
			tr_c.append(Color(0.22, 0.14, 0.08))
			cr_x.append(_xf(Vector3(tx, ty + 3.4 * ts, tz), Vector3(3.6 * ts, 3.2 * ts, 3.6 * ts), 0.0))
			cr_c.append(greens[randi() % greens.size()])
		for k in 26:
			var a2 := randf() * TAU
			var r2 := randf_range(2.2, 6.8)
			var fx: float = g.x + cos(a2) * r2
			var fz: float = g.y + sin(a2) * r2
			fl_x.append(_xf(Vector3(fx, height(fx, fz) + 0.25, fz), Vector3(0.55, 0.45, 0.55), 0.0))
			fl_c.append(petals[randi() % petals.size()])
	_mm(box, tr_x, tr_c)
	_mm(sph, cr_x, cr_c)
	_mm(sph, fl_x, fl_c)
	print("dense houses ", count, " stalls ", stalls, " groves ", groves.size())
