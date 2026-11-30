"""Round and domed pieces for the modular building system: curved walls with real window and door
openings, round floor slabs, domes, curved balconies and a curved outside stair.
Builds on modkit.py (same materials, props, gutters, planters). Run:
    /home/user/bl/bin/python roundkit.py <output folder>
"""
import math, sys, random
import bpy, bmesh
from mathutils import Vector
import modkit as mk
from modkit import H, SLAB, WALL

TAU = math.tau

def arc_sector(B, cx, cy, r0, r1, z0, z1, a0, a1, mat, inner=None):
    """A solid curved block: the part of a ring between radii r0..r1, heights z0..z1, angles a0..a1."""
    if a1 - a0 < 1e-4 or z1 - z0 < 1e-4:
        return
    bm = B.bm
    vs = [bm.verts.new((cx + r * math.cos(a0), cy + r * math.sin(a0), z)) for r, z in ((r0, z0), (r1, z0), (r1, z1), (r0, z1))]
    f = bm.faces.new(vs)
    steps = max(1, int(math.ceil((a1 - a0) / math.radians(7.5))))
    res = bmesh.ops.spin(bm, geom=[f] + list(f.edges) + vs, cent=(cx, cy, 0), axis=(0, 0, 1), angle=a1 - a0, steps=steps, use_merge=False, use_duplicate=False)
    mi = B._mi(mat)
    mi_in = B._mi(inner) if inner else mi
    for g in res["geom_last"]:
        if isinstance(g, bmesh.types.BMFace):
            g.material_index = mi
            if inner:
                g.normal_update()
                c = g.calc_center_median()
                rad = Vector((c.x - cx, c.y - cy, 0.0))
                if rad.length > 1e-6 and abs(rad.length - r0) < 0.02 and g.normal.dot(rad) < 0:
                    g.material_index = mi_in
    f.material_index = mi

def round_wall(cx, cy, z0, h, R, holes, t=WALL, mat="concrete"):
    """A full ring of wall (outer radius R) with openings. holes: list of dicts
    {a: centre angle (rad), w: width (m), v0, v1: heights above z0, kind: 'win'|'door'}."""
    S, D = mk.S, mk.D
    hs = sorted(holes, key=lambda k: k["a"])
    cur = hs[0]["a"] + hs[0]["w"] / R / 2 if hs else 0.0
    start = cur
    n = len(hs)
    for i, hh in enumerate(hs):
        nxt = hs[(i + 1) % n]
        a_end = nxt["a"] - nxt["w"] / R / 2 + (TAU if i == n - 1 else 0)
        arc_sector(S, cx, cy, R - t, R, z0, z0 + h, cur, a_end, mat, inner="plaster")
        cur = nxt["a"] + nxt["w"] / R / 2 + (TAU if i == n - 1 else 0)
    if not hs:
        arc_sector(S, cx, cy, R - t, R, z0, z0 + h, 0, TAU, mat, inner="plaster")
    for hh in hs:
        a0 = hh["a"] - hh["w"] / R / 2
        a1 = hh["a"] + hh["w"] / R / 2
        arc_sector(S, cx, cy, R - t, R, z0, z0 + hh["v0"], a0, a1, mat, inner="plaster") if hh["v0"] > 0.02 else None
        arc_sector(S, cx, cy, R - t, R, z0 + hh["v1"], z0 + h, a0, a1, mat, inner="plaster")
        # frame: slightly proud surround
        e = 0.07 / R
        arc_sector(S, cx, cy, R - t - 0.02, R + 0.04, z0 + hh["v1"], z0 + hh["v1"] + 0.09, a0 - e, a1 + e, "concrete_dark")
        arc_sector(S, cx, cy, R - t - 0.02, R + 0.04, z0 + hh["v0"] - 0.09, z0 + hh["v0"], a0 - e, a1 + e, "concrete_dark") if hh["v0"] > 0.3 else None
        arc_sector(S, cx, cy, R - t - 0.02, R + 0.04, z0 + hh["v0"], z0 + hh["v1"], a0 - e, a0, "concrete_dark")
        arc_sector(S, cx, cy, R - t - 0.02, R + 0.04, z0 + hh["v0"], z0 + hh["v1"], a1, a1 + e, "concrete_dark")
        if hh["kind"] == "win":
            arc_sector(S, cx, cy, R - t / 2 - 0.02, R - t / 2 + 0.02, z0 + hh["v0"], z0 + hh["v1"], a0, a1, "glass")
            am = hh["a"]
            S.box((cx + (R - t / 2) * math.cos(am), cy + (R - t / 2) * math.sin(am), z0 + (hh["v0"] + hh["v1"]) / 2),
                  (0.05, 0.05, hh["v1"] - hh["v0"]), "metal", rz=am)
        # record for vines / planters: approximate by centre point
        mk.WIN_ROUND.append(dict(cx=cx, cy=cy, R=R, a=hh["a"], w=hh["w"], z0=z0 + hh["v0"], z1=z0 + hh["v1"], kind=hh["kind"]))

def round_slab(cx, cy, z_top, R, holes=(), over=0.12, mat="concrete", top=None, bottom=None):
    """Round floor slab whose top is at z_top. holes: boxes (x0,x1,y0,y1) relative to (cx,cy) cut through it."""
    S = mk.S
    before = {f for f in S.bm.faces}
    me = bpy.data.meshes.new("slabtmp")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=64, radius1=R - WALL, radius2=R - WALL, depth=SLAB,
                          matrix=bpy.app.driver_namespace.get("I") or __import__("mathutils").Matrix.Translation((cx, cy, z_top - SLAB / 2)))
    bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new("slabtmp", me)
    bpy.context.collection.objects.link(ob)
    for k, (x0, x1, y0, y1) in enumerate(holes):
        cm = bpy.data.meshes.new("h%d" % k)
        b2 = bmesh.new()
        bmesh.ops.create_cube(b2, size=1.0, matrix=__import__("mathutils").Matrix.Translation((cx + (x0 + x1) / 2, cy + (y0 + y1) / 2, z_top - SLAB / 2)) @
                              __import__("mathutils").Matrix.Diagonal((x1 - x0, y1 - y0, SLAB * 3, 1.0)))
        b2.to_mesh(cm); b2.free()
        co = bpy.data.objects.new("h%d" % k, cm)
        bpy.context.collection.objects.link(co)
        mod = ob.modifiers.new("cut", "BOOLEAN")
        mod.operation = "DIFFERENCE"; mod.object = co; mod.solver = "EXACT"
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.modifier_apply(modifier="cut")
        bpy.data.objects.remove(co)
    dg = bpy.context.evaluated_depsgraph_get()
    S.bm.from_mesh(ob.data)
    bpy.data.objects.remove(ob)
    mi = S._mi(mat)
    mt = S._mi(top) if top else mi
    mb = S._mi(bottom) if bottom else mi
    for f in S.bm.faces:
        if f not in before:
            f.normal_update()
            f.material_index = mt if f.normal.z > 0.9 else (mb if f.normal.z < -0.9 else mi)
    # the part under and outside the wall ring stays plain concrete
    arc_sector(S, cx, cy, R - WALL, R + over, z_top - SLAB, z_top, 0, TAU, mat)

def dome_cap(cx, cy, z, R, rise=0.62, oculus=0.35):
    """A smooth domed roof with a rounded cornice ring at its foot and a glazed oculus."""
    S = mk.S
    bm = S.bm
    steps = 10
    prof = []
    for i in range(steps + 1):
        a = i / steps * math.pi / 2
        prof.append(bm.verts.new((cx + R * math.cos(a), cy, z + R * rise * math.sin(a))))
    for i in range(steps, -1, -1):
        a = i / steps * math.pi / 2
        prof.append(bm.verts.new((cx + (R - 0.2) * math.cos(a), cy, z + (R - 0.2) * rise * math.sin(a) - 0.02)))
    edges = [bm.edges.new((prof[i], prof[(i + 1) % len(prof)])) for i in range(len(prof))]
    r = bmesh.ops.spin(bm, geom=prof + edges, cent=(cx, cy, 0), axis=(0, 0, 1), angle=TAU, steps=32, use_merge=True)
    for g in r["geom_last"]:
        if isinstance(g, bmesh.types.BMFace):
            g.material_index = S._mi("concrete")
    ring = [bm.verts.new((cx + R + 0.06 + 0.15 * math.cos(a), cy, z + 0.02 + 0.15 * math.sin(a))) for a in [i / 10 * TAU for i in range(10)]]
    red = [bm.edges.new((ring[i], ring[(i + 1) % 10])) for i in range(10)]
    r2 = bmesh.ops.spin(bm, geom=ring + red, cent=(cx, cy, 0), axis=(0, 0, 1), angle=TAU, steps=40, use_merge=True)
    for g in r2["geom_last"]:
        if isinstance(g, bmesh.types.BMFace):
            g.material_index = S._mi("concrete")
    S.cyl((cx, cy, z + R * rise), oculus, 0.08, "glass", 16)
    S.cyl((cx, cy, z + R * rise + 0.12), oculus * 0.5, 0.2, "concrete", 12, r2=oculus * 0.2)

def arc_rail(cx, cy, r, a0, a1, z0, z1, hgt=1.05):
    """Handrail along an arc; the base height goes linearly from z0 to z1 (flat balcony: z0 == z1)."""
    D, S = mk.D, mk.S
    n = max(2, int(abs(a1 - a0) * r / 0.9))
    prev = None
    for i in range(n + 1):
        t = i / n
        a = a0 + (a1 - a0) * t
        z = z0 + (z1 - z0) * t
        p = (cx + r * math.cos(a), cy + r * math.sin(a))
        S.box((p[0], p[1], z + hgt / 2), (0.06, 0.06, hgt), "metal")
        if prev is not None:
            q, zq = prev
            S.tube((q[0], q[1], zq + hgt), (p[0], p[1], z + hgt), 0.035, "metal", 6)
            S.tube((q[0], q[1], zq + 0.4), (p[0], p[1], z + 0.4), 0.02, "metal", 6)
            m = ((q[0] + p[0]) / 2, (q[1] + p[1]) / 2, (zq + z) / 2 + 0.72)
            ang = math.atan2(p[1] - q[1], p[0] - q[0])
            S.box(m, (math.hypot(p[0] - q[0], p[1] - q[1]), 0.025, 0.55), "glass", rz=ang)
        prev = (p, z)

def round_balcony(cx, cy, z, R, a0, a1, depth=1.4):
    """A curved balcony slab outside the wall with a full guard rail around its outer edge and both ends."""
    arc_sector(mk.S, cx, cy, R - 0.05, R + depth, z - SLAB, z, a0, a1, "concrete")
    arc_rail(cx, cy, R + depth - 0.06, a0 + 0.02, a1 - 0.02, z, z)
    for a in (a0 + 0.02, a1 - 0.02):
        mk.S.tube((cx + (R + 0.04) * math.cos(a), cy + (R + 0.04) * math.sin(a), z + 1.05), (cx + (R + depth - 0.06) * math.cos(a), cy + (R + depth - 0.06) * math.sin(a), z + 1.05), 0.035, "metal", 6)
        mk.S.box((cx + (R + depth / 2) * math.cos(a), cy + (R + depth / 2) * math.sin(a), z + 0.52), (depth, 0.03, 0.04), "metal", rz=a)

def outside_stair(cx, cy, R, a_start, sweep, z0, rise_total, width=1.2, steps=16):
    """Solid curved stair climbing CCW around the outside of a round wall (a flight of blocks).
    Returns the top-landing centre angle."""
    da = sweep / steps
    r0, r1 = R + 0.05, R + 0.05 + width
    for i in range(steps):
        a0 = a_start + i * da
        zt = z0 + rise_total * (i + 1) / steps
        arc_sector(mk.S, cx, cy, r0, r1, z0, zt, a0, a0 + da + 0.003, "concrete")
    # landing at the top, then the guard rail on the open edge
    a_end = a_start + sweep
    arc_sector(mk.S, cx, cy, r0, r1 + 0.6, z0 + rise_total - SLAB, z0 + rise_total, a_end, a_end + math.radians(28), "concrete")
    arc_rail(cx, cy, r1 - 0.04, a_start, a_end, z0, z0 + rise_total)
    arc_rail(cx, cy, r1 + 0.56, a_end, a_end + math.radians(28), z0 + rise_total, z0 + rise_total)
    return a_end

def solar_post(x, y, z, face=0.0):
    """A small solar panel on a post, wired down to a battery box and a vent fan (rooftop utilities)."""
    D = mk.D
    D.cyl((x, y, z + 0.6), 0.04, 1.2, "metal", 8)
    D.box((x, y, z + 1.3), (1.0, 0.7, 0.04), "solar", rz=face, rx=math.radians(-28))
    D.box((x, y, z + 1.3), (1.06, 0.76, 0.03), "metal", rz=face, rx=math.radians(-28))
    bx, by = x + math.cos(face + math.pi / 2) * 0.55, y + math.sin(face + math.pi / 2) * 0.55
    D.box((bx, by, z + 0.25), (0.4, 0.3, 0.5), "white", rz=face)
    D.tube((x, y, z + 1.0), (bx, by, z + 0.5), 0.015, "metal", 5)
    fx, fy = x + math.cos(face + math.pi / 2) * 1.5, y + math.sin(face + math.pi / 2) * 1.5
    D.tube((bx, by, z + 0.3), (fx, fy, z + 0.3), 0.015, "metal", 5)
    D.cyl((fx, fy, z + 0.35), 0.15, 0.7, "metal", 10)
    D.cyl((fx, fy, z + 0.76), 0.34, 0.12, "white", 14)
    for k in range(4):
        a = k * math.pi / 2 + 0.4
        D.box((fx + math.cos(a) * 0.17, fy + math.sin(a) * 0.17, z + 0.84), (0.3, 0.06, 0.012), "metal", rz=a)

def add_curved_passage(cx, cy, z, a, length, width=1.6, h=2.7):
    """A short covered passage (two walls and a roof slab) running straight out from a round wall at angle a."""
    S = mk.S
    dx, dy = math.cos(a), math.sin(a)
    mx, my = cx + (0.0) * dx, cy + (0.0) * dy
    px_, py_ = -dy, dx
    for sgn in (-1, 1):
        S.box((mx + dx * length / 2 + px_ * sgn * (width / 2 + 0.12), my + dy * length / 2 + py_ * sgn * (width / 2 + 0.12), z + h / 2),
              (length if abs(dx) > 0.5 else 0.24, 0.24 if abs(dx) > 0.5 else length, h), "concrete")
    S.box((mx + dx * length / 2, my + dy * length / 2, z + h + 0.15), (length + 0.4 if abs(dx) > 0.5 else width + 0.8, width + 0.8 if abs(dx) > 0.5 else length + 0.4, 0.3), "concrete")
    S.box((mx + dx * length / 2, my + dy * length / 2, z - SLAB / 2), (length if abs(dx) > 0.5 else width + 0.24, width + 0.24 if abs(dx) > 0.5 else length, SLAB), "concrete")


# ----------------------------------------------------------------------------------------------
# Furniture for round rooms: every piece stands against the curved wall (back to the wall, front to
# the room), chairs face their table, nothing near doors or the stair well.
# ----------------------------------------------------------------------------------------------
def _polar(cx, cy, r, a):
    return cx + r * math.cos(a), cy + r * math.sin(a)

def _on_wall(cx, cy, z, r_in, a, model, h, lift=0.0):
    """Back to the wall at angle a; returns (x, y, depth). Front models face -Z, so yaw gets +pi."""
    w, d = mk.fp(model, h)
    if model == "modern_arm_chair_01":
        w, d = d, w
        yaw = math.atan2(-math.sin(a), -math.cos(a))
    else:
        yaw = mk.face(-math.cos(a), -math.sin(a)) + math.pi
    r = r_in - d / 2 - 0.22
    x, y = _polar(cx, cy, r, a)
    mk.prop(model, (x, y, z + lift), h, yaw)
    return x, y, d, r

def round_furnish(cx, cy, z, r_in, kind, a_deg, pot_deg=None):
    a = math.radians(a_deg)
    inward = (-math.cos(a), -math.sin(a))
    if kind == "lounge":
        x, y, d, r = _on_wall(cx, cy, z, r_in, a, "Sofa_01", 0.8)
        ct = mk.fp("modern_coffee_table_01", 0.4)
        tx, ty = _polar(cx, cy, r - d / 2 - 0.4 - ct[0] / 2, a)
        mk.prop("modern_coffee_table_01", (tx, ty, z), 0.4, mk.face(*inward) + math.pi / 2)
        _on_wall(cx, cy, z, r_in, a + math.radians(50), "modern_arm_chair_01", 0.85)
    elif kind == "bed":
        x, y, d, r = _on_wall(cx, cy, z, r_in, a, "vintage_day_bed", 0.85)
        w = mk.fp("vintage_day_bed", 0.85)[0]
        a2 = a + (w / 2 + 0.45) / (r_in - 0.5)
        sx_, sy_, _, _ = _on_wall(cx, cy, z, r_in, a2, "side_table_01", 0.5)
        mk.prop("desk_lamp_arm_01", (sx_, sy_, z + 0.5), 0.4, mk.face(*inward))
    elif kind == "study":
        x, y, d, r = _on_wall(cx, cy, z, r_in, a, "WoodenTable_01", 0.6)
        mk.prop("desk_lamp_arm_01", (x, y, z + 0.6), 0.4, mk.face(*inward))
        chx, chy = _polar(cx, cy, r - d / 2 - 0.42, a)
        mk.prop_f("painted_wooden_chair_01", (chx, chy, z), 0.9, mk.face(math.cos(a), math.sin(a)))   # faces the desk
    elif kind == "kitchen":
        x, y, d, r = _on_wall(cx, cy, z, r_in, a, "dining_table", 0.72)
        mk.prop("brass_pot_01", (x, y, z + 0.72), 0.2, 0.0)
        for da in (-0.22, 0.22):
            chx, chy = _polar(cx, cy, r - d / 2 - 0.4, a + da)
            mk.prop_f("painted_wooden_chair_01", (chx, chy, z), 0.9, mk.face(math.cos(a), math.sin(a)))
    if pot_deg is not None:
        px, py = _polar(cx, cy, r_in - 0.4, math.radians(pot_deg))
        mk.prop("planter_pot_clay", (px, py, z), 0.45)
    mk.D.cyl((cx, cy, z + H - SLAB - 0.05), 0.25, 0.08, "glow", 12)
    mk.LIGHTS.append((cx, cy, z + H - SLAB - 0.3))

# ----------------------------------------------------------------------------------------------
# Example building: smooth round tower
# ----------------------------------------------------------------------------------------------
def build_tower(floors=5, R=3.6, seed=11):
    rng = random.Random(seed)
    mk.RNG = rng
    mk.new_scene()
    mk.WIN_ROUND = []
    mk.RAMPS.clear()
    S, D = mk.S, mk.D
    cx = cy = 0.0
    hw = 1.0
    stair_hole = mk.stair_hole(False)
    for f in range(floors + 1):
        zt = f * H
        holes = []
        if 1 <= f <= floors - 1:
            # one clean opening: the three boxes overlap (touching faces would leave a paper-thin sheet in the slab)
            holes = [(0.4, 2.0, -2.0, 1.9), (-0.95, 0.5, 0.25, 1.9), (-0.95, 0.5, -0.9, 0.45)]
        round_slab(cx, cy, zt, R, holes, top=("floor_wood" if f < floors else None), bottom=("ceiling" if f >= 1 else None))
    # the stairs: one U-stair per storey, stacked
    for f in range(floors - 1):
        mk.stair(cx, cy, f * H, mirror=False)
        # guard rails round the opening, leaving the first steps of the next flight (west lane) clear
        zr = (f + 1) * H
        mk.rail_line((cx - 0.95, cy - 0.9), (cx - 0.95, cy + 1.8), zr)
        mk.rail_line((cx + 0.4, cy - 1.65), (cx + 0.4, cy + 0.4), zr)
    # walls
    for f in range(floors):
        z0 = f * H
        h = H - SLAB
        holes = []
        for k in range(8):
            a = math.radians(22.5 + 45 * k)
            if f == 0 and abs(math.degrees(a) - 247.5) < 1:
                continue
            if f == 2 and abs(math.degrees(a) - 22.5) < 1:
                continue
            holes.append(dict(a=a, w=1.0, v0=0.9, v1=2.4, kind="win"))
        if f == 0:
            holes.append(dict(a=math.radians(270), w=1.2, v0=0.0, v1=2.3, kind="door"))
            holes = [x for x in holes if abs(math.degrees(x["a"]) - 247.5) > 1 and abs(math.degrees(x["a"]) - 292.5) > 1]
        if f == 2:
            holes.append(dict(a=0.0, w=1.3, v0=0.0, v1=2.3, kind="door"))
            holes = [x for x in holes if abs(math.degrees(x["a"]) - 22.5) > 1 and abs(math.degrees(x["a"]) - 337.5) > 1]
        round_wall(cx, cy, z0, h, R, holes)
    # interiors: everything in the west half, clear of the stair well (x > -1) and the doors (south, east)
    rin = R - WALL
    for f, (kind, ang, pot) in enumerate((("lounge", 180, 90), ("bed", 180, 110), ("study", 150, 60), ("kitchen", 180, 100), ("bed", 175, 90))):
        round_furnish(cx, cy, f * H, rin, kind, ang, pot)
    # curved balcony on floor 2 (door at angle 0)
    round_balcony(cx, cy, 3 * H - 0.0 - 0.0 if False else 2 * H, R, math.radians(-38), math.radians(38))
    # dome on top
    top = floors * H
    dome_cap(cx, cy, top, R)
    # rain: ring of three downspouts into barrels, one into a garden pond
    for k, ang in enumerate((math.radians(90), math.radians(200), math.radians(330))):
        nx, ny = math.cos(ang), math.sin(ang)
        mk.downspout(cx + (R + 0.1) * nx, cy + (R + 0.1) * ny, top - 0.1, 1.5, nx, ny)
        mk.barrel(cx + (R + 0.5) * nx, cy + (R + 0.5) * ny, 0.0, 0.42, 1.05, (0, -1))
    mk.garden_pond(cx + 6.5, cy - 1.0, 1.5, 1.05)
    # vines between windows (angles halfway between window centres) and window planters
    for f in range(floors):
        for k in range(8):
            if rng.random() < 0.5:
                continue
            a = math.radians(45 * k)
            if f == 2 and abs(math.degrees(a)) < 10:
                continue
            if f == 0 and abs(math.degrees(a) - 270) < 10:
                continue
            mk.vine_round(cx, cy, R, a, f * H + 0.2, H - 0.5)
    for r in mk.WIN_ROUND:
        if r["kind"] == "win" and r["z0"] > 0.5 and rng.random() < 0.55:
            a = r["a"]
            o = 0.3 + WALL / 2
            mk.prop("planter_box_01", (r["cx"] + (r["R"] + o - WALL / 2) * math.cos(a), r["cy"] + (r["R"] + o - WALL / 2) * math.sin(a), r["z0"] - 0.55), 0.4, a + math.pi / 2)
            mk.prop("fern_02", (r["cx"] + (r["R"] + o - WALL / 2) * math.cos(a), r["cy"] + (r["R"] + o - WALL / 2) * math.sin(a), r["z0"] - 0.25), 0.3, a + math.pi / 2)
    # entrance planters
    mk.pot(1.6, -R - 0.6, 0.0, 0.3, 0.5)
    mk.pot(-1.6, -R - 0.6, 0.0, 0.3, 0.5)
    for (nm, a, z) in (("SOCKET_F2_east", 0.0, 2 * H), ("SOCKET_F3_west", math.pi, 3 * H), ("SOCKET_F4_north", math.pi / 2, 4 * H), ("SOCKET_F1_south", -math.pi / 2, H)):
        mk.SOCKETS.append((nm, (cx + (R + 0.15) * math.cos(a), cy + (R + 0.15) * math.sin(a), z), (math.cos(a), math.sin(a))))
    root = mk.finish("tower_a")
    return root

# ----------------------------------------------------------------------------------------------
# Example building: round dome house with a roof terrace, outside stair, a dome pod and a satellite dome
# ----------------------------------------------------------------------------------------------
def build_dome_house(seed=21):
    rng = random.Random(seed)
    mk.RNG = rng
    mk.new_scene()
    mk.WIN_ROUND = []
    mk.RAMPS.clear()
    S, D = mk.S, mk.D
    R = 3.9
    cx = cy = 0.0
    # --- main round house: floor, walls, roof terrace
    round_slab(cx, cy, 0.0, R, top="floor_wood")
    round_slab(cx, cy, H, R, bottom="ceiling")
    holes = [dict(a=math.radians(d), w=1.0, v0=0.9, v1=2.3, kind="win") for d in (130, 155, 205, 230)]
    holes.append(dict(a=math.radians(270), w=1.2, v0=0.0, v1=2.3, kind="door"))
    holes.append(dict(a=math.radians(180), w=1.2, v0=0.0, v1=2.3, kind="door"))    # to the satellite dome
    round_wall(cx, cy, 0.0, H - SLAB, R, holes)
    # interiors
    round_furnish(cx, cy, 0.0, R - WALL, "lounge", 0, 310)
    round_furnish(cx, cy, 0.0, R - WALL, "kitchen", 90)
    # --- outside curved stair up to the roof terrace (starts east side, climbs CCW round to the north)
    a_start = math.radians(-35)
    a_end = outside_stair(cx, cy, R, a_start, math.radians(125), 0.0, H, 1.2, 16)
    gap0, gap1 = a_end, a_end + math.radians(28)
    # terrace guard rail all round except where the stair lands
    arc_rail(cx, cy, R + 0.06, gap1, gap0 + TAU, H, H)
    # --- dome pod on the terrace, its door facing the stair landing
    ad = (gap0 + gap1) / 2
    mk.dome_pod(cx, cy, H, 1.9, 2.3, (math.cos(ad), math.sin(ad)))
    mk.pot(cx - 0.8, cy - 0.5, H, 0.3, 0.5)
    mk.PROPS.append(("wooden_stool_01", (cx + 0.7, cy - 0.6, H), 0.5, None))
    # utilities on the terrace ring (south side, away from the stair)
    solar_post(cx - 0.0, cy - 2.85, H, math.radians(0))
    solar_post(cx - 2.2, cy - 2.3, H, math.radians(0))
    # terrace garden beds and pots on the remaining ring
    mk.pot(cx + 2.6, cy - 1.8, H, 0.3, 0.45)
    mk.pot(cx - 3.0, cy + 1.2, H, 0.28, 0.4)
    # --- satellite dome to the west, joined by a short covered passage
    sx = -(R + 1.4 + 2.4)
    add_curved_passage(cx - R + 0.1, cy, 0.0, math.pi, 1.4 + 0.1)
    round_slab(sx, cy, 0.0, 2.4, top="floor_wood")
    round_slab(sx, cy, H - 0.2, 2.4, bottom="ceiling")
    sh = []
    for k in range(4):
        a = math.radians(45 + 90 * k)
        if abs(math.degrees(a) - 135) < 1 or abs(math.degrees(a) - 225) < 1:
            pass
        sh.append(dict(a=a, w=1.0, v0=0.9, v1=2.2, kind="win"))
    sh = [x for x in sh if not (math.radians(100) < x["a"] < math.radians(260))]
    sh.append(dict(a=0.0, w=1.2, v0=0.0, v1=2.2, kind="door"))
    round_wall(sx, cy, 0.0, H - 0.2 - SLAB, 2.4, sh)
    dome_cap(sx, cy, H - 0.2, 2.4, 0.7, 0.3)
    round_furnish(sx, cy, 0.0, 2.4 - WALL, "bed", 180, 90)
    # --- water: a downspout from the terrace edge into a barrel, and a garden pond in front of the door
    for ang in (math.radians(100), math.radians(235)):
        nx, ny = math.cos(ang), math.sin(ang)
        mk.downspout(cx + (R + 0.1) * nx, cy + (R + 0.1) * ny, H - 0.1, 1.5, nx, ny)
        mk.barrel(cx + (R + 0.5) * nx, cy + (R + 0.5) * ny, 0.0, 0.42, 1.05, (0, -1))
    mk.garden_pond(5.8, -4.2, 1.6, 1.1)
    # vines and planters on the main wall and the satellite
    for k in range(12):
        a = math.radians(15 + 30 * k)
        if rng.random() < 0.55 and not (math.radians(250) < a < math.radians(290)):
            mk.vine_round(cx, cy, R, a, 0.2, H - 0.6)
    for k in range(4):
        mk.vine_round(sx, cy, 2.4, math.radians(100 + 70 * k), 0.2, H - 0.8)
    for r in mk.WIN_ROUND:
        if r["kind"] == "win" and r["z0"] > 0.5 and rng.random() < 0.7:
            a = r["a"]
            rr = r["R"] + 0.3
            mk.prop("planter_box_01", (r["cx"] + rr * math.cos(a), r["cy"] + rr * math.sin(a), r["z0"] - 0.55), 0.4, a + math.pi / 2)
            mk.prop("fern_02", (r["cx"] + rr * math.cos(a), r["cy"] + rr * math.sin(a), r["z0"] - 0.25), 0.3, a + math.pi / 2)
    mk.pot(1.5, -R - 0.7, 0.0, 0.3, 0.5)
    mk.pot(-1.5, -R - 0.7, 0.0, 0.3, 0.5)
    for (nm, a, z) in (("SOCKET_terrace_north", math.pi / 2, H), ("SOCKET_satellite_west", math.pi, 0.0)):
        rr = R + 0.15 if nm.startswith("SOCKET_terrace") else 0
        mk.SOCKETS.append((nm, (cx + (R + 0.15) * math.cos(a) if rr else sx - 2.55, cy + (R + 0.15) * math.sin(a) if rr else 0.0, z), (math.cos(a), math.sin(a))))
    mk.finish("dome_house_a", bevel=False)

if __name__ == "__main__":
    which = sys.argv[2] if len(sys.argv) > 2 else "tower"
    if which == "tower":
        build_tower()
        mk.export_all(mk.OUT + "/tower_a.glb")
    elif which == "dome":
        build_dome_house()
        mk.export_all(mk.OUT + "/dome_house_a.glb")
