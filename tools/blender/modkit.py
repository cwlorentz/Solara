"""Modular coastal-solarpunk building kit (Blender / bpy).

Everything is built from a few standard pieces on a 4 m grid so they fit together:
  * CELL = 4 m wide rooms, FLOOR_H = 3.2 m storeys, 0.3 m slabs and walls
  * wall segments (solid / window / door / balcony door / skywalk door) with frames
  * floor slabs with stair openings, U-shaped stairs, balconies with full railings
  * roof gear: sloped roofs + gutters + downspouts, solar panels wired to fans,
    greenhouses, planter beds, pots, vines
  * dome pods, skywalk sockets (a door + stub + bolted flange) and skywalk bridge pieces

Run:  python modkit.py <output_dir>        (needs `pip install bpy`)
Axes: x east, y north (building front), z up. The exported root is turned 180 deg so the
front faces +Z in Godot. Object names ending in "-col" become solid collision in Godot
and "-colonly" becomes invisible collision (used for the stair ramps).
"""
import bpy, bmesh, math, os, random, sys
from mathutils import Matrix, Vector

OUT = sys.argv[1] if len(sys.argv) > 1 else "."

CELL = 4.0
H = 3.2          # storey height
SLAB = 0.3
WALL = 0.3

MATS = {}
def material(name, color, rough=0.85, emit=None, double=False, metal=0.0):
    if name in MATS:
        return MATS[name]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = 3.0
    if double:
        m.use_backface_culling = False
    MATS[name] = m
    return m

def make_materials():
    MATS.clear()
    material("concrete", (0.72, 0.72, 0.7))
    material("concrete_dark", (0.45, 0.46, 0.46))
    material("glass", (0.25, 0.45, 0.55), 0.1)
    material("metal", (0.5, 0.54, 0.56), 0.4, metal=0.6)
    material("solar", (0.05, 0.1, 0.28), 0.25)
    material("leaf", (0.2, 0.55, 0.18), 0.8, double=True)
    material("vine_stem", (0.28, 0.22, 0.12))
    material("terracotta", (0.7, 0.35, 0.2))
    material("soil", (0.25, 0.17, 0.1))
    material("wood", (0.55, 0.38, 0.24))
    material("fabric", (0.85, 0.5, 0.2), double=True)
    material("glow", (1.0, 0.8, 0.45), 0.5, emit=(1.0, 0.7, 0.3))
    material("white", (0.85, 0.85, 0.82))
    material("water", (0.2, 0.55, 0.7), 0.05)
    material("barrel", (0.42, 0.3, 0.2), 0.8)
    material("plaster", (0.95, 0.92, 0.86))
    material("ceiling", (0.97, 0.96, 0.93))
    material("floor_wood", (0.6, 0.45, 0.3))
    material("paint_teal", (0.4, 0.7, 0.7), 0.6)
    material("paint_coral", (0.9, 0.5, 0.42), 0.6)
    material("paint_butter", (0.95, 0.82, 0.45), 0.6)
    material("lily", (0.25, 0.55, 0.2), 0.5, double=True)
    material("petal", (0.95, 0.6, 0.75), 0.6, double=True)
    material("pollen", (0.95, 0.8, 0.2), 0.6)

class Builder:
    """Collects boxes, cylinders and spheres into one mesh with several materials."""
    def __init__(self):
        self.bm = bmesh.new()
        self.bm.loops.layers.uv.verify()
        self.names = []

    def _mi(self, mat):
        if mat not in self.names:
            self.names.append(mat)
        return self.names.index(mat)

    def _tag(self, verts, mat):
        mi = self._mi(mat)
        seen = set()
        for v in verts:
            for f in v.link_faces:
                if f not in seen:
                    f.material_index = mi
                    seen.add(f)

    def box(self, c, s, mat, rz=0.0, rx=0.0, faces=None):
        """A box. faces={"top": mat, "bottom": mat, "+x": mat, "-x": mat, "+y": mat, "-y": mat} paints single faces
        (only for boxes that are not rotated)."""
        m = Matrix.Translation(Vector(c)) @ Matrix.Rotation(rz, 4, "Z") @ Matrix.Rotation(rx, 4, "X") @ Matrix.Diagonal(Vector((s[0], s[1], s[2], 1.0)))
        r = bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)
        self._tag(r["verts"], mat)
        if faces:
            seen = set()
            for v in r["verts"]:
                for f in v.link_faces:
                    if f in seen:
                        continue
                    seen.add(f)
                    f.normal_update()
                    n = f.normal
                    key = None
                    if n.z > 0.9: key = "top"
                    elif n.z < -0.9: key = "bottom"
                    elif n.x > 0.9: key = "+x"
                    elif n.x < -0.9: key = "-x"
                    elif n.y > 0.9: key = "+y"
                    elif n.y < -0.9: key = "-y"
                    if key in faces and faces[key]:
                        f.material_index = self._mi(faces[key])

    def cyl(self, c, r, h, mat, segs=12, r2=None, axis="z"):
        rot = {"z": Matrix.Identity(4), "x": Matrix.Rotation(math.pi / 2, 4, "Y"), "y": Matrix.Rotation(math.pi / 2, 4, "X")}[axis]
        m = Matrix.Translation(Vector(c)) @ rot
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=(r if r2 is None else r2), depth=h, matrix=m)
        self._tag(res["verts"], mat)

    def sphere(self, c, r, mat, scale=(1, 1, 1), segs=8):
        m = Matrix.Translation(Vector(c)) @ Matrix.Diagonal(Vector((r * scale[0], r * scale[1], r * scale[2], 1.0)))
        res = bmesh.ops.create_uvsphere(self.bm, u_segments=segs, v_segments=max(4, segs // 2), radius=1.0, matrix=m)
        self._tag(res["verts"], mat)

    def tube(self, a, b, r, mat, segs=6):
        """A thin cylinder from point a to point b (pipes, conduit, stems)."""
        a, b = Vector(a), Vector(b)
        d = b - a
        if d.length < 1e-4:
            return
        up = Vector((0, 0, 1))
        rot = up.rotation_difference(d.normalized()).to_matrix().to_4x4()
        m = Matrix.Translation((a + b) / 2) @ rot
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=segs, radius1=r, radius2=r, depth=d.length, matrix=m)
        self._tag(res["verts"], mat)

    def quad(self, p0, p1, p2, p3, mat):
        v = [self.bm.verts.new(p) for p in (p0, p1, p2, p3)]
        f = self.bm.faces.new(v)
        f.material_index = self._mi(mat)

    def tri(self, p0, p1, p2, mat):
        v = [self.bm.verts.new(p) for p in (p0, p1, p2)]
        f = self.bm.faces.new(v)
        f.material_index = self._mi(mat)

    def poly_prism(self, pts, z0, z1, mat, cx=0.0, cy=0.0):
        n = len(pts)
        bot = [self.bm.verts.new((x + cx, y + cy, z0)) for x, y in pts]
        top = [self.bm.verts.new((x + cx, y + cy, z1)) for x, y in pts]
        mi = self._mi(mat)
        faces = [self.bm.faces.new(bot[::-1]), self.bm.faces.new(top)]
        for i in range(n):
            faces.append(self.bm.faces.new((bot[i], bot[(i + 1) % n], top[(i + 1) % n], top[i])))
        for f in faces:
            f.material_index = mi

    def rprism(self, cx, cy, w, d, r, z0, z1, mat):
        self.poly_prism(rrect(w, d, r), z0, z1, mat, cx, cy)

    def build(self, name):
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces)
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        for n in self.names:
            me.materials.append(MATS[n])
        o = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(o)
        return o

def rrect(w, d, r, seg=5):
    r = min(r, w / 2 - 0.01, d / 2 - 0.01)
    pts = []
    for cx, cy, a0 in ((w / 2 - r, d / 2 - r, 0), (-w / 2 + r, d / 2 - r, 90), (-w / 2 + r, -d / 2 + r, 180), (w / 2 - r, -d / 2 + r, 270)):
        for i in range(seg + 1):
            a = math.radians(a0 + 90 * i / seg)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts

# Two builders: S = solid (collides), D = detail (plants, pipes, furniture, no collision).
S = None
D = None
SOCKETS = []
WIN_ROUND = []
WIN_RECTS = []   # every exterior window/door hole, so vines and planters know where they are
KITS = []   # real modelled parts (Poly Haven kits) placed in Godot
PROPS = []   # free Poly Haven models placed in Godot: (kind, (x,y,z), height_m)
USE_PROPS = True

def new_scene():
    global S, D, SOCKETS, PROPS
    bpy.ops.wm.read_factory_settings(use_empty=True)
    make_materials()
    S, D = Builder(), Builder()
    SOCKETS = []
    PROPS = []
    WIN_RECTS.clear()
    KITS.clear()

# --------------------------------------------------------------------------
# Walls
# --------------------------------------------------------------------------
def wall(px, py, axis, z0, height, holes, out, exterior=True, door_leaf=True):
    """One 4 m wall segment centred at (px, py). axis 'x' runs east-west, 'y' north-south.
    holes: list of dicts {u0,u1,v0,v1,kind} in metres along the wall / above z0.
    out: +1/-1 which side is the outside (for trim and door leaves)."""
    holes = sorted(holes, key=lambda h: h["u0"])
    def put(u0, u1, v0, v1):
        if u1 - u0 < 0.01 or v1 - v0 < 0.01:
            return
        uc, vc = (u0 + u1) / 2, (v0 + v1) / 2
        if exterior:
            inner = {("+y" if axis == "x" else "+x") if out < 0 else ("-y" if axis == "x" else "-x"): "plaster"}
        else:
            inner = {"+y": "plaster", "-y": "plaster"} if axis == "x" else {"+x": "plaster", "-x": "plaster"}
        if axis == "x":
            S.box((px + uc, py, z0 + vc), (u1 - u0, WALL, v1 - v0), "concrete", faces=inner)
        else:
            S.box((px, py + uc, z0 + vc), (WALL, u1 - u0, v1 - v0), "concrete", faces=inner)
    cur = -CELL / 2
    for h in holes:
        put(cur, h["u0"], 0, height)
        put(h["u0"], h["u1"], 0, h["v0"])
        put(h["u0"], h["u1"], h["v1"], height)
        cur = h["u1"]
    put(cur, CELL / 2, 0, height)
    for h in holes:
        h["paint"] = RNG.choice(PAINTS)
        h["shutter"] = bool(exterior and h["kind"] == "win" and h["v0"] > 0.5 and RNG.random() < 0.4)
        trim(px, py, axis, z0, h, out, exterior, door_leaf)
        if exterior and h["shutter"]:
            base = px if axis == "x" else py
            WIN_RECTS.append(dict(axis=axis, plane=(py if axis == "x" else px), u0=base + h["u0"] - (h["u1"] - h["u0"]) / 2 - 0.1,
                                  u1=base + h["u1"] + (h["u1"] - h["u0"]) / 2 + 0.1, z0=z0 + h["v0"], z1=z0 + h["v1"], kind="shutter", out=out))
        if exterior:
            base = px if axis == "x" else py
            WIN_RECTS.append(dict(axis=axis, plane=(py if axis == "x" else px), u0=base + h["u0"], u1=base + h["u1"],
                                  z0=z0 + h["v0"], z1=z0 + h["v1"], kind=h.get("kind", "win"), out=out))

def pos_on(px, py, axis, u, z, off=0.0, out=1):
    if axis == "x":
        return (px + u, py + out * off, z)
    return (px + out * off, py + u, z)

PAINTS = ["paint_teal", "paint_coral", "paint_butter"]

def trim(px, py, axis, z0, h, out, exterior, door_leaf):
    """Surround, frame, glazing, sill, shutters and door leaf for one opening."""
    u0, u1, v0, v1, kind = h["u0"], h["u1"], h["v0"], h["v1"], h["kind"]
    w, ht = u1 - u0, v1 - v0
    uc = (u0 + u1) / 2
    t = 0.08
    d = WALL + 0.1
    paint = h.get("paint", "paint_teal")
    def b(u, v, su, sv, mat=None, depth=None, off=0.0, builder=None):
        dd = d if depth is None else depth
        c = pos_on(px, py, axis, u, z0 + v, off, out)
        sz = (su, dd, sv) if axis == "x" else (dd, su, sv)
        (builder or S).box(c, sz, mat or ("concrete_dark" if kind != "sky" else "metal"))
    # concrete surround (kept chunky so openings read as cut into thick concrete)
    b(uc, v1 + t / 2, w + 2 * t, t)
    b(u0 - t / 2, (v0 + v1) / 2, t, ht)
    b(u1 + t / 2, (v0 + v1) / 2, t, ht)
    if v0 > 0.05:
        b(uc, v0 - t / 2, w + 2 * t, t)
    if kind == "win":
        f = 0.045
        # slim metal frame, centre mullion, transom, glass
        b(uc, v0 + f / 2, w, f, "metal", 0.07)
        b(uc, v1 - f / 2, w, f, "metal", 0.07)
        b(u0 + f / 2, (v0 + v1) / 2, f, ht, "metal", 0.07)
        b(u1 - f / 2, (v0 + v1) / 2, f, ht, "metal", 0.07)
        b(uc, (v0 + v1) / 2, 0.04, ht, "metal", 0.06)
        b(uc, v0 + ht * 0.7, w, 0.035, "metal", 0.06)
        b(uc, (v0 + v1) / 2, w, ht, "glass", 0.03)
        # opening sash: a casement held ajar on one side (handle on the frame)
        b(uc + w * 0.25, v0 + ht * 0.35, 0.03, 0.12, "metal", 0.12, off=-out * 0.0, builder=D)
        if exterior and v0 > 0.4:
            # projecting sill with a drip edge
            b(uc, v0 - t - 0.025, w + 0.24, 0.05, "concrete", 0.2, off=0.06)
            if h.get("shutter"):
                for sgn in (-1, 1):
                    ucs = (u0 - 0.06 - w / 4) if sgn < 0 else (u1 + 0.06 + w / 4)
                    c = pos_on(px, py, axis, ucs, z0 + (v0 + v1) / 2, WALL / 2 + 0.04, out)
                    lw = w / 2 - 0.02
                    sz = (lw, 0.035, ht) if axis == "x" else (0.035, lw, ht)
                    D.box(c, sz, h["paint"])
                    n = int(ht / 0.16)
                    for k in range(n):
                        zc = z0 + v0 + 0.1 + k * (ht - 0.2) / max(1, n - 1)
                        cc2 = pos_on(px, py, axis, ucs, zc, WALL / 2 + 0.075, out)
                        if axis == "x":
                            D.box(cc2, (lw - 0.08, 0.05, 0.035), h["paint"], rx=math.radians(-35 * out))
                        else:
                            D.box(cc2, (lw - 0.08, 0.05, 0.035), h["paint"], rz=math.pi / 2, rx=math.radians(-35 * out))
    if kind in ("door", "bdoor", "sky") and door_leaf:
        # a panelled leaf swung open into the room, with a handle
        hinge = u0 + 0.05
        leaf_w = w - 0.1
        inward = -out
        lmat = paint if (exterior and kind == "door") else ("wood" if kind == "door" else "glass")
        pm = "wood" if kind == "door" else "glass"
        if axis == "x":
            lc = (px + hinge + 0.03, py + inward * (leaf_w / 2 + 0.1))
            D.box((lc[0], lc[1], z0 + ht / 2), (0.05, leaf_w, ht - 0.05), lmat)
            if kind == "door":
                for zc in (0.3, 0.72):
                    D.box((lc[0], lc[1], z0 + ht * zc + 0.05), (0.07, leaf_w - 0.3, ht * 0.32), pm)
            D.cyl((lc[0] + 0.04, py + inward * (0.1 + leaf_w - 0.12), z0 + 1.05), 0.02, 0.1, "metal", 8, axis="x")
        else:
            lc = (px + inward * (leaf_w / 2 + 0.1), py + hinge + 0.03)
            D.box((lc[0], lc[1], z0 + ht / 2), (leaf_w, 0.05, ht - 0.05), lmat)
            if kind == "door":
                for zc in (0.3, 0.72):
                    D.box((lc[0], lc[1], z0 + ht * zc + 0.05), (leaf_w - 0.3, 0.07, ht * 0.32), pm)
            D.cyl((px + inward * (0.1 + leaf_w - 0.12), lc[1] + 0.04, z0 + 1.05), 0.02, 0.1, "metal", 8, axis="y")

def win(u, w=1.3, v0=0.9, v1=2.3, kind="win"):
    return dict(u0=u - w / 2, u1=u + w / 2, v0=v0, v1=v1, kind=kind)

def door(u=0.0, w=1.1, h=2.2, kind="door"):
    return dict(u0=u - w / 2, u1=u + w / 2, v0=0.0, v1=h, kind=kind)

def bdoor(u=0.0):
    return door(u, 1.5, 2.3, "bdoor")

def skydoor(u=0.0):
    return door(u, 1.8, 2.4, "sky")

# --------------------------------------------------------------------------
# Floors, stairs
# --------------------------------------------------------------------------
def slab(cx, cy, z_top, holes=(), over=(0.0, 0.0, 0.0, 0.0), mat="concrete", top=None, bottom=None):
    """A 4x4 floor slab whose top is at z_top. holes = list of (x0,x1,y0,y1) in cell-local
    coordinates to leave open (stair wells). Built from boxes around the holes."""
    FACES = {"top": top, "bottom": bottom}
    ow, oe, osth, onth = over
    x0, x1 = -CELL / 2 - ow, CELL / 2 + oe
    y0, y1 = -CELL / 2 - osth, CELL / 2 + onth
    if not holes:
        S.box((cx, cy, z_top - SLAB / 2), (x1 - x0, y1 - y0, SLAB), mat, faces=FACES)
        return
    # sweep in y strips
    ys = sorted(set([y0, y1] + [h[2] for h in holes] + [h[3] for h in holes]))
    for ya, yb in zip(ys[:-1], ys[1:]):
        if yb - ya < 0.01:
            continue
        ym = (ya + yb) / 2
        xs = [x0, x1]
        spans = sorted([(h[0], h[1]) for h in holes if h[2] <= ym <= h[3]])
        cur = x0
        for a, b in spans:
            if a > cur:
                S.box((cx + (cur + a) / 2, cy + ym, z_top - SLAB / 2), (a - cur, yb - ya, SLAB), mat, faces=FACES)
            cur = max(cur, b)
        if cur < x1:
            S.box((cx + (cur + x1) / 2, cy + ym, z_top - SLAB / 2), (x1 - cur, yb - ya, SLAB), mat, faces=FACES)

# Stair well geometry in cell-local metres. Flight 1 climbs north from y=-2, a landing at the
# north end, and flight 2 returns south to y=-2, where you step into the room to the south.
LANE1 = (-0.9, 0.4)
LANE2 = (0.5, 1.9)
STEPS = 8
RUN = 0.3

def stair_hole(mirror=False):
    holes = [(0.4, 2.0, -2.0, 1.9), (-0.95, 0.5, 0.35, 1.9), (-0.95, 0.4, -0.9, 0.35)]
    if mirror:
        holes = [(a, b, -d, -c) for (a, b, c, d) in holes]
    return holes

RAMPS = []

def stair(cx, cy, z0, mirror=False):
    """U-shaped stair rising one storey inside a 4x4 cell. Flight 1 climbs from one edge,
    a landing turns you round, flight 2 brings you back to that edge one storey up, where a
    door in the wall leads into the room beyond. Visible steps go in D, ramps give collision."""
    sy = -1.0 if mirror else 1.0
    rise = H / (2 * STEPS)
    for lane, direction, base in ((LANE1, 1, 0), (LANE2, -1, 1)):
        xm = (lane[0] + lane[1]) / 2
        wd = lane[1] - lane[0]
        for i in range(STEPS):
            yy = -2.0 + RUN * (i + 0.5) if direction > 0 else 0.4 - RUN * (i + 0.5)
            zt = z0 + rise * (base * STEPS + i + 1)
            D.box((cx + xm, cy + sy * yy, z0 + (zt - z0) / 2), (wd, RUN, zt - z0), "concrete")
        y_start, y_end = (-2.0, 0.4) if direction > 0 else (0.4, -2.0)
        za = z0 + rise * base * STEPS
        zb = z0 + rise * (base * STEPS + STEPS)
        RAMPS.append((cx + xm, cy + sy * (y_start + y_end) / 2, wd, sy * y_start, sy * y_end, za, zb, cy))
    S.box((cx + 0.5, cy + sy * 1.15, z0 + H / 2 - 0.15), (2.9, 1.5, 0.3), "concrete")
    # handrails on the open sides
    D.box((cx + 0.45, cy - sy * 0.8, z0 + 1.0), (0.04, 2.4, 0.04), "metal")
    D.box((cx - 0.95, cy + sy * 1.0, z0 + 1.0), (0.04, 1.6, 0.04), "metal")

def stair_rails(cx, cy, z, mirror=False):
    """Guard rail round the stair opening on the upper floor (leaves the arrival edge open)."""
    sy = -1.0 if mirror else 1.0
    segs = [((-0.95, -0.9), (-0.95, 1.8)), ((-0.95, -0.9), (0.4, -0.9)), ((0.4, -0.9), (0.4, -1.65))]
    for (a, b) in segs:
        rail_line((cx + a[0], cy + sy * a[1]), (cx + b[0], cy + sy * b[1]), z)

def build_ramps(root):
    for k, (x, y, wd, ys, ye, za, zb, cy) in enumerate(RAMPS):
        dy = ye - ys
        length = math.hypot(dy, zb - za)
        ang = math.atan((zb - za) / dy)
        b = Builder()
        b.box((0, 0, 0), (wd, length, 0.12), "concrete", rx=ang)
        o = b.build("ramp%d-colonly" % k)
        o.location = (x, y, (za + zb) / 2 - 0.06)
        o.parent = root

# --------------------------------------------------------------------------
# Rails, balconies
# --------------------------------------------------------------------------
def rail_line(a, b, z, mat_post="metal", glass=True):
    """Guard rail from point a to point b (x,y) with posts, top rail and a glass panel."""
    a, b = Vector((a[0], a[1], 0)), Vector((b[0], b[1], 0))
    d = b - a
    L = d.length
    if L < 0.05:
        return
    n = max(1, int(round(L / 1.0)))
    for i in range(n + 1):
        p = a + d * (i / n)
        S.box((p.x, p.y, z + 0.55), (0.06, 0.06, 1.1), mat_post)
    mid = (a + b) / 2
    ang = math.atan2(d.y, d.x)
    S.box((mid.x, mid.y, z + 1.1), (L, 0.07, 0.06), mat_post, rz=ang)
    S.box((mid.x, mid.y, z + 0.4), (L, 0.04, 0.04), mat_post, rz=ang)
    if glass:
        S.box((mid.x, mid.y, z + 0.78), (L, 0.025, 0.6), "glass", rz=ang)

def rail_rect(x0, y0, x1, y1, z, skip=()):
    """Railing round a rectangle, leaving the sides in `skip` ('n','s','e','w') open."""
    sides = {"s": ((x0, y0), (x1, y0)), "n": ((x0, y1), (x1, y1)), "w": ((x0, y0), (x0, y1)), "e": ((x1, y0), (x1, y1))}
    for k, (a, b) in sides.items():
        if k not in skip:
            rail_line(a, b, z)

def balcony(cx, cy, z, side, width=2.6, depth=1.5):
    """Cantilevered balcony on a building face. side: 'n','s','e','w' = which face it hangs on.
    The door that leads onto it is cut into that wall by the caller."""
    if side in ("n", "s"):
        sy = 1 if side == "n" else -1
        c = (cx, cy + sy * (CELL / 2 + depth / 2 - 0.1))
        w, d = width, depth
    else:
        sx = 1 if side == "e" else -1
        c = (cx + sx * (CELL / 2 + depth / 2 - 0.1), cy)
        w, d = depth, width
    S.rprism(c[0], c[1], w, d, 0.35, z - 0.25, z, "concrete")
    # support brackets below
    for sgn in (-1, 1):
        if side in ("n", "s"):
            bx = c[0] + sgn * (w / 2 - 0.25)
            by = cy + (1 if side == "n" else -1) * (CELL / 2 - 0.05)
            S.box((bx, by + (0.45 if side == "n" else -0.45), z - 0.65), (0.14, 0.12, 0.8), "concrete_dark", rx=0.0)
        else:
            bx = cx + (1 if side == "e" else -1) * (CELL / 2 - 0.05)
            by = c[1] + sgn * (d / 2 - 0.25)
            S.box((bx + (0.45 if side == "e" else -0.45), by, z - 0.65), (0.12, 0.14, 0.8), "concrete_dark")
    x0, x1 = c[0] - w / 2 + 0.05, c[0] + w / 2 - 0.05
    y0, y1 = c[1] - d / 2 + 0.05, c[1] + d / 2 - 0.05
    skip = {"n": ("s",), "s": ("n",), "e": ("w",), "w": ("e",)}[side]
    rail_rect(x0, y0, x1, y1, z, skip=skip)
    # a planter trough along the rail and a pot
    if side in ("n", "s"):
        yy = c[1] + (d / 2 - 0.35) * (1 if side == "n" else -1)
        planter_bed(c[0], yy, z, w - 0.8, 0.4, 0.4, density=4)
    else:
        xx = c[0] + (w / 2 - 0.35) * (1 if side == "e" else -1)
        planter_bed(xx, c[1], z, 0.4, d - 0.8, 0.4, density=4)

# --------------------------------------------------------------------------
# Plants
# --------------------------------------------------------------------------
RNG = random.Random(7)

def shrub(x, y, z, r):
    for i in range(3):
        D.sphere((x + RNG.uniform(-r, r) * 0.5, y + RNG.uniform(-r, r) * 0.5, z + r * (0.6 + 0.2 * i)), r * RNG.uniform(0.6, 0.9), "leaf", (1, 1, 0.85), 6)

def pot(x, y, z, r=0.28, h=0.4, plant=True):
    if USE_PROPS:
        PROPS.append(("potted_plant_01" if plant else "planter_pot_clay", (x, y, z), (2.2 * h + 0.25) if plant else h, None))
        return
    D.cyl((x, y, z + h / 2), r, h, "terracotta", 12, r2=r * 0.75)
    D.cyl((x, y, z + h - 0.02), r * 0.9, 0.04, "soil", 12)
    if plant:
        shrub(x, y, z + h, r * 1.3)

def planter_bed(cx, cy, z, w, d, h, density=5):
    """Raised concrete bed with soil and plants."""
    S.box((cx, cy, z + h / 2), (w, d, h), "concrete_dark")
    D.box((cx, cy, z + h + 0.01), (w - 0.1, d - 0.1, 0.03), "soil")
    n = max(2, int(max(w, d) * density / 2))
    for i in range(n):
        t = (i + 0.5) / n - 0.5
        if w >= d:
            shrub(cx + t * (w - 0.3), cy + RNG.uniform(-0.05, 0.05), z + h, 0.22)
        else:
            shrub(cx + RNG.uniform(-0.05, 0.05), cy + t * (d - 0.3), z + h, 0.22)

def _blocked(x, y, z, nx, ny, m=0.25):
    """True if a point on the wall plane sits on or near a window or door."""
    for r in WIN_RECTS:
        if r["axis"] == "x" and ny != 0 and abs(y - r["plane"]) < 0.6:
            if r["u0"] - m < x < r["u1"] + m and r["z0"] - m < z < r["z1"] + m:
                return True
        if r["axis"] == "y" and nx != 0 and abs(x - r["plane"]) < 0.6:
            if r["u0"] - m < y < r["u1"] + m and r["z0"] - m < z < r["z1"] + m:
                return True
    return False

def _leaf(c, t, n, s, ang, mat="leaf"):
    """One ivy-like leaf: a pointed heart shape with a fold along the midrib, lying on the wall."""
    outline = [(0, 1.0), (0.38, 0.62), (0.62, 0.35), (0.5, -0.05), (0.18, -0.35), (0, -0.55),
               (-0.18, -0.35), (-0.5, -0.05), (-0.62, 0.35), (-0.38, 0.62)]
    ca, sa = math.cos(ang), math.sin(ang)
    verts = []
    for (u, v) in outline:
        uu, vv = u * s, v * s
        ru, rv = uu * ca - vv * sa, uu * sa + vv * ca
        fold = abs(u) * 0.35 * s
        verts.append(c + t * ru + Vector((0, 0, rv)) + n * fold)
    mid = c + n * 0.0
    for i in range(len(verts)):
        D.tri(mid, verts[i], verts[(i + 1) % len(verts)], mat)

def vine(x, y, z0, nx, ny, length, grow=1, rng=None, sway=0.18):
    """A climbing (grow=1) or hanging (grow=-1) vine against a wall: a woody main stem that wanders,
    side shoots with tendrils, and ivy-shaped leaves on short stalks. Never covers windows or doors:
    it slides sideways to a clear strip, and any piece that would touch a window is left out."""
    rng = rng or RNG
    tx, ty = -ny, nx
    # slide to a clear strip along the wall
    for off in (0, 0.25, -0.25, 0.5, -0.5, 0.8, -0.8, 1.1, -1.1, 1.5, -1.5):
        px_, py_ = x + tx * off, y + ty * off
        if not any(_blocked(px_ + tx * w, py_ + ty * w, z0 + grow * length * k / 6, nx, ny, 0.35)
                   for k in range(7) for w in (-0.3, 0.0, 0.3)):
            x, y = px_, py_
            break
    else:
        return
    n = Vector((nx, ny, 0))
    t = Vector((tx, ty, 0))
    def stem(ox, oy, oz, ln, thick, depth):
        pts = []
        steps = max(3, int(ln / 0.3))
        u = 0.0
        for i in range(steps + 1):
            u += rng.uniform(-0.09, 0.09)
            u = max(-sway * 1.4, min(sway * 1.4, u))
            pts.append(Vector((ox, oy, oz + grow * ln * i / steps)) + t * u + n * (0.04 + 0.012 * math.sin(i * 1.7)))
        for a, b in zip(pts[:-1], pts[1:]):
            mid = (a + b) / 2
            if _blocked(mid.x, mid.y, mid.z, nx, ny, 0.1):
                continue
            D.tube(a, b, thick, "vine_stem", 5)
        # leaves
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            for k in range(6):
                p = a.lerp(b, rng.random()) + t * rng.uniform(-0.12, 0.12)
                p.z += rng.uniform(-0.05, 0.05)
                if _blocked(p.x, p.y, p.z, nx, ny, 0.12):
                    continue
                sz = rng.uniform(0.1, 0.18) * (1.0 if depth == 0 else 0.85)
                D.tube(a.lerp(b, 0.5), p + n * 0.05, 0.006, "vine_stem", 4)
                _leaf(p + n * 0.05, t, n, sz, rng.uniform(0, math.tau))
        return pts
    main = stem(x, y, z0, length, 0.022, 0)
    if main:
        for i in range(2, len(main) - 1, 2):
            if rng.random() < 0.7:
                b0 = main[i]
                side = rng.choice((-1, 1))
                ln = rng.uniform(0.5, 1.1)
                sp = []
                cur = Vector(b0)
                for k in range(4):
                    cur = cur + t * side * rng.uniform(0.08, 0.16) + Vector((0, 0, grow * rng.uniform(0.04, 0.14)))
                    sp.append(Vector(cur))
                prev = b0
                for p in sp:
                    if not _blocked(p.x, p.y, p.z, nx, ny, 0.2):
                        D.tube(prev, p, 0.008, "vine_stem", 4)
                        _leaf(p + n * 0.04, t, n, rng.uniform(0.09, 0.15), rng.uniform(0, math.tau))
                    prev = p

def vine_round(cx, cy, R, a, z0, length, grow=1):
    """A vine on a curved wall at angle a: it runs straight up the wall's tangent plane (curvature is small over a
    vine's width), starting at the wall surface."""
    nx, ny = math.cos(a), math.sin(a)
    px_, py_ = cx + (R + 0.0) * nx, cy + (R + 0.0) * ny
    # keep clear of window openings: skip if the vine's strip crosses one
    for r in WIN_ROUND:
        if r["R"] == R and abs(math.atan2(math.sin(a - r["a"]), math.cos(a - r["a"])) * R) < r["w"] / 2 + 0.45 and r["z0"] - 0.4 < z0 + length and r["z1"] + 0.4 > z0:
            return
    vine(px_, py_, z0, nx, ny, length, grow)

# --------------------------------------------------------------------------
# Roof equipment
# --------------------------------------------------------------------------
def gutter(x0, y0, x1, y1, z):
    """Real metal gutter sections (Poly Haven kit) laid end to end along an edge at height z."""
    d = Vector((x1 - x0, y1 - y0, 0))
    L = d.length
    ang = math.atan2(d.y, d.x)
    n = max(1, round(L / 1.51))
    for i in range(n):
        t = (i + 0.5) / n
        kit("modular_metal_gutter", "modular_metal_gutter", (x0 + d.x * t, y0 + d.y * t, z), ang, False, (L / n / 1.51, 1, 1))

def downspout(x, y, z_gutter, z_bottom, nx, ny):
    """Real downspout (Poly Haven gutter kit) hanging from the gutter at (x, y): the outlet sits on the
    gutter's channel centre, straight sections run down to an elbow that discharges outward (nx, ny).
    Parts are placed by their own origins so every joint meets exactly. (x, y) is the pipe axis."""
    G = "modular_metal_gutter"
    ang = math.atan2(-nx, ny)                    # discharge direction (native +z) -> (nx, ny)
    kit(G, G + "_outlet_ORIGIN", (x, y, z_gutter), ang, False)
    top = z_gutter - 0.27 + 0.02                 # underside of the outlet
    L = top - z_bottom
    kit(G, G + "_section_ORIGIN", (x, y, z_bottom), ang, False, (1, L / 1.0, 1))
    kit(G, G + "_bend_ORIGIN", (x, y, z_bottom), ang, False)

def kit(model, part, pos, rotz=0.0, flip=False, scale_g=(1.0, 1.0, 1.0)):
    """Place one real modelled part from a Poly Haven kit. pos is the part's centre; scale_g is the
    stretch in the part's own (Godot) x/y/z, e.g. y for the length of a vertical pipe section."""
    KITS.append((model, part, pos, rotz, flip, (scale_g[0], scale_g[2], scale_g[1])))

def barrel(x, y, z, r=0.42, h=1.05, tap_dir=(0, -1)):
    """Rain barrel: staved body, metal hoops, lid with an inlet hole and a tap."""
    if USE_PROPS:
        PROPS.append(("wine_barrel_01", (x, y, z), h, None))
        D.cyl((x, y, z + h + 0.02), 0.09, 0.03, "water", 10)   # water visible at the inlet
        D.tube((x + tap_dir[0] * r, y + tap_dir[1] * r, z + 0.3), (x + tap_dir[0] * (r + 0.14), y + tap_dir[1] * (r + 0.14), z + 0.3), 0.025, "metal", 6)
        return
    D.cyl((x, y, z + h / 2), r, h, "barrel", 16, r2=r * 0.92)
    for k in (0.2, 0.8):
        D.cyl((x, y, z + h * k), r * (1.0 + 0.02 - 0.06 * k * 0), 0.06, "metal", 16)
    D.cyl((x, y, z + h + 0.02), r * 0.93, 0.05, "wood", 16)
    D.cyl((x, y, z + h + 0.05), 0.09, 0.03, "water", 10)
    D.tube((x + tap_dir[0] * r, y + tap_dir[1] * r, z + 0.3), (x + tap_dir[0] * (r + 0.14), y + tap_dir[1] * (r + 0.14), z + 0.3), 0.025, "metal", 6)

def prop(kind, pos, height, rot=None):
    PROPS.append((kind, pos, height, rot))

def window_planters(every=2):
    """Small planter boxes hanging under upper-floor windows (a real wooden box from Poly Haven on
    two brackets, with a fern and trailing flowers). Ground-floor windows get a shrub along the wall."""
    n = 0
    for r in WIN_RECTS:
        if r["kind"] != "win" or r["z0"] < 0.5:
            n += 1 if r["kind"] == "win" else 0
            continue
        n += 1
        if n % every:
            continue
        uc = (r["u0"] + r["u1"]) / 2
        w = r["u1"] - r["u0"]
        o = r["out"]
        ground = r["z0"] < H - 0.3
        if ground:
            off = WALL / 2 + 0.35
            c = (uc, r["plane"] + o * off) if r["axis"] == "x" else (r["plane"] + o * off, uc)
            rot = 0.0 if r["axis"] == "x" else math.pi / 2
            # a thick green hedge of real plants: two staggered rows of large-leaf plants
            mix = ("anthurium_botany_01--a", "calathea_orbifolia_01--a", "anthurium_botany_01--b", "calathea_orbifolia_01--c",
                   "anthurium_botany_01--c", "calathea_orbifolia_01--e", "fern_02", "calathea_orbifolia_01--b")
            for k in range(8):
                du = -0.85 + (k % 4) * 0.57
                dn = 0.0 if k < 4 else 0.3
                if r["axis"] == "x":
                    pp = (c[0] + du, c[1] + o * (dn - 0.1))
                else:
                    pp = (c[0] + o * (dn - 0.1), c[1] + du)
                prop(mix[(k + n) % len(mix)], (pp[0], pp[1], 0.0), 0.7 + 0.1 * ((k * 7) % 3), None)
            continue
        off = WALL / 2 + 0.2
        zb = r["z0"] - 0.4
        cnt = max(1, int(round(w / 1.3)))
        for k in range(cnt):
            uk = uc + (k - (cnt - 1) / 2) * 0.75 if cnt > 1 else uc
            if r["axis"] == "x":
                c = (uk, r["plane"] + o * off); rot = 0.0
                for sgn in (-1, 1):
                    D.box((uk + sgn * 0.22, r["plane"] + o * (WALL / 2 + 0.1), zb - 0.02), (0.03, 0.2, 0.03), "metal")
            else:
                c = (r["plane"] + o * off, uk); rot = math.pi / 2
                for sgn in (-1, 1):
                    D.box((r["plane"] + o * (WALL / 2 + 0.1), uk + sgn * 0.22, zb - 0.02), (0.2, 0.03, 0.03), "metal")
            prop("planter_box_01", (c[0], c[1], zb), 0.25, rot)
            prop("fern_02", (c[0], c[1], zb + 0.2), 0.12, rot)
            prop("periwinkle_plant", (c[0] + (0.12 if r["axis"] == "y" else 0), c[1] + (0.12 if r["axis"] == "x" else 0), zb + 0.1), 0.15, rot)

SHRUB_H = 1.7

def garden_pond(cx, cy, rx=1.7, ry=1.2, seed=5):
    """A natural garden pond: a low earth bank around an irregular, kidney-shaped pool, real boulders
    (Poly Haven), lily pads with flowers, ferns and grasses. No straight edges."""
    rng = random.Random(seed)
    N = 18
    def ring(scale, jit_seed, z):
        r2 = random.Random(jit_seed)
        pts = []
        for i in range(N):
            a = i / N * math.tau
            k = 1.0 + 0.18 * math.sin(2 * a + 0.7) + 0.1 * math.sin(3 * a + 1.9) + r2.uniform(-0.04, 0.04) * 0
            pts.append(Vector((cx + math.cos(a) * rx * k * scale, cy + math.sin(a) * ry * k * scale, z)))
        return pts
    outer = ring(1.55, 1, 0.0)
    crest = ring(1.28, 1, 0.26)
    inner = ring(1.0, 1, 0.14)
    bottom = ring(0.92, 1, 0.02)
    def band(a, b, mat, solid=S):
        for i in range(N):
            j = (i + 1) % N
            solid.quad(a[i], a[j], b[j], b[i], mat)
    band(outer, crest, "soil")        # grassy bank
    band(crest, inner, "soil")        # slopes into the water
    band(inner, bottom, "soil")
    S.bm.faces.new([S.bm.verts.new(p) for p in reversed(bottom)]).material_index = S._mi("soil")
    # water surface
    ws = [D.bm.verts.new(Vector((p.x, p.y, 0.125))) for p in ring(1.0, 1, 0)]
    D.bm.faces.new(ws).material_index = D._mi("water")
    # boulders around the rim (real rock models)
    rocks = [("rock_moss_set_02--rock08", 0.5), ("rock_moss_set_02--rock09", 0.55), ("rock_moss_set_02--rock12", 0.6),
             ("rock_moss_set_02--rock10", 0.62), ("rock_moss_set_02--rock13", 0.7), ("rock_moss_set_02--rock11", 0.7)]
    for i, (kind, h) in enumerate(rocks):
        a = i / len(rocks) * math.tau + 0.4
        k = 1.0 + 0.18 * math.sin(2 * a + 0.7) + 0.1 * math.sin(3 * a + 1.9)
        prop(kind, (cx + math.cos(a) * rx * k * 1.12, cy + math.sin(a) * ry * k * 1.12, 0.08), h, rng.uniform(0, math.tau))
    # lily pads: flat round leaves with a notch, plus pink lotus flowers
    for i in range(9):
        a = rng.uniform(0, math.tau)
        d = rng.uniform(0.0, 0.72)
        px_, py_ = cx + math.cos(a) * rx * d, cy + math.sin(a) * ry * d
        r = rng.uniform(0.14, 0.26)
        rot = rng.uniform(0, math.tau)
        centre = Vector((px_, py_, 0.135))
        segs = 14
        notch = 0.35
        pts = []
        for k in range(segs + 1):
            t = rot + notch + (math.tau - 2 * notch) * k / segs
            pts.append(Vector((px_ + math.cos(t) * r, py_ + math.sin(t) * r, 0.135 + 0.01 * math.sin(k))))
        for k in range(segs):
            D.tri(centre, pts[k], pts[k + 1], "lily")
    for i in range(3):
        a = rng.uniform(0, math.tau); d = rng.uniform(0.1, 0.6)
        fx, fy = cx + math.cos(a) * rx * d, cy + math.sin(a) * ry * d
        for p in range(8):
            ang = p / 8 * math.tau
            D.cyl((fx + math.cos(ang) * 0.06, fy + math.sin(ang) * 0.06, 0.2), 0.045, 0.14, "petal", 5, r2=0.005)
        D.cyl((fx, fy, 0.17), 0.04, 0.05, "pollen", 6)
    # ferns and tall grasses planted in the bank
    for i in range(9):
        a = rng.uniform(0, math.tau)
        k = 1.0 + 0.18 * math.sin(2 * a + 0.7) + 0.1 * math.sin(3 * a + 1.9)
        d = rng.uniform(1.25, 1.5)
        pos = (cx + math.cos(a) * rx * k * d, cy + math.sin(a) * ry * k * d, 0.05)
        if i % 3 == 0:
            prop("fern_02", pos, 0.45, rng.uniform(0, math.tau))
        else:
            prop("periwinkle_plant", pos, 0.3, rng.uniform(0, math.tau))

def sloped_roof(cx, cy, z_top, low_side="n", drop=0.1):
    """Roof slab cell whose top slopes toward `low_side` (for drainage)."""
    x0, x1, y0, y1 = cx - CELL / 2, cx + CELL / 2, cy - CELL / 2, cy + CELL / 2
    hi = z_top
    lo = z_top - drop
    def top_z(x, y):
        if low_side == "n":
            return lo + (hi - lo) * (1 - (y - y0) / CELL) if False else hi - drop * (y - y0) / CELL
        if low_side == "s":
            return hi - drop * (y1 - y) / CELL
        if low_side == "e":
            return hi - drop * (x - x0) / CELL
        return hi - drop * (x1 - x) / CELL
    vb = [S.bm.verts.new(p) for p in ((x0, y0, z_top - SLAB), (x1, y0, z_top - SLAB), (x1, y1, z_top - SLAB), (x0, y1, z_top - SLAB))]
    vt = [S.bm.verts.new((x, y, top_z(x, y))) for (x, y) in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
    mi = S._mi("concrete")
    faces = [S.bm.faces.new(vb[::-1]), S.bm.faces.new(vt)]
    for i in range(4):
        faces.append(S.bm.faces.new((vb[i], vb[(i + 1) % 4], vt[(i + 1) % 4], vt[i])))
    for f in faces:
        f.material_index = mi

def solar_fan_set(cx, cy, z, panels=3):
    """A row of tilted solar panels wired through a conduit to a battery box and a vent fan."""
    for i in range(panels):
        x = cx - 1.2 + i * 1.25
        D.box((x, cy - 0.7, z + 0.55), (1.15, 0.9, 0.05), "solar", rx=math.radians(-25))
        D.box((x, cy - 0.7, z + 0.55), (1.2, 0.95, 0.03), "metal", rx=math.radians(-25))
        D.box((x - 0.45, cy - 0.35, z + 0.25), (0.05, 0.05, 0.5), "metal")
        D.box((x + 0.45, cy - 0.35, z + 0.25), (0.05, 0.05, 0.5), "metal")
        D.box((x - 0.45, cy - 1.0, z + 0.12), (0.05, 0.05, 0.25), "metal")
        D.box((x + 0.45, cy - 1.0, z + 0.12), (0.05, 0.05, 0.25), "metal")
        D.tube((x, cy - 0.2, z + 0.35), (x, cy + 0.15, z + 0.05), 0.02, "metal", 5)
    # collector conduit along the ground
    D.tube((cx - 1.2, cy + 0.15, z + 0.05), (cx + 1.3, cy + 0.15, z + 0.05), 0.03, "metal", 6)
    D.box((cx + 1.7, cy + 0.15, z + 0.3), (0.5, 0.4, 0.6), "white")          # battery / controller
    D.tube((cx + 1.3, cy + 0.15, z + 0.05), (cx + 1.5, cy + 0.15, z + 0.2), 0.03, "metal", 6)
    D.tube((cx + 1.7, cy + 0.15, z + 0.6), (cx + 1.7, cy + 0.9, z + 0.6), 0.03, "metal", 6)
    # fan on a short stack
    fx, fy = cx + 1.7, cy + 1.2
    D.cyl((fx, fy, z + 0.3), 0.18, 0.6, "metal", 10)
    D.cyl((fx, fy, z + 0.68), 0.38, 0.14, "white", 14)
    for k in range(4):
        a = k * math.pi / 2 + 0.4
        D.box((fx + math.cos(a) * 0.18, fy + math.sin(a) * 0.18, z + 0.77), (0.34, 0.07, 0.015), "metal", rz=a)
    D.tube((fx, fy - 0.3, z + 0.35), (fx, cy + 0.9, z + 0.6), 0.025, "metal", 5)

def greenhouse(cx, cy, z, w=3.2, d=2.4, h=2.1, door_side="s"):
    """Glass greenhouse with a plinth, frame, gable roof, a real door gap, benches and pots."""
    S.box((cx, cy, z + 0.2), (w, d, 0.4), "concrete_dark")
    gh = h - 0.4
    zb = z + 0.4
    x0, x1, y0, y1 = cx - w / 2, cx + w / 2, cy - d / 2, cy + d / 2
    def pane(a, b, door=False):
        L = math.hypot(b[0] - a[0], b[1] - a[1])
        mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        ang = math.atan2(b[1] - a[1], b[0] - a[0])
        if not door:
            S.box((mid[0], mid[1], zb + gh / 2), (L, 0.04, gh), "glass", rz=ang)
        else:
            gw = 0.9
            seg = (L - gw) / 2
            ux, uy = (b[0] - a[0]) / L, (b[1] - a[1]) / L
            for sgn in (-1, 1):
                cxm = mid[0] + ux * sgn * (gw / 2 + seg / 2)
                cym = mid[1] + uy * sgn * (gw / 2 + seg / 2)
                S.box((cxm, cym, zb + gh / 2), (seg, 0.04, gh), "glass", rz=ang)
            S.box((mid[0], mid[1], zb + gh - 0.2), (gw, 0.06, 0.4), "metal", rz=ang)
    pane((x0, y0), (x1, y0), door_side == "s")
    pane((x0, y1), (x1, y1), door_side == "n")
    pane((x0, y0), (x0, y1), door_side == "w")
    pane((x1, y0), (x1, y1), door_side == "e")
    for (px, py) in ((x0, y0), (x1, y0), (x0, y1), (x1, y1)):
        S.box((px, py, zb + gh / 2), (0.07, 0.07, gh), "metal")
    # gable roof
    ridge = zb + gh + 0.55
    S.box((cx, cy - d / 4, zb + gh + 0.27), (w + 0.1, d / 2 + 0.1, 0.04), "glass", rx=math.atan2(0.55, d / 2))
    S.box((cx, cy + d / 4, zb + gh + 0.27), (w + 0.1, d / 2 + 0.1, 0.04), "glass", rx=-math.atan2(0.55, d / 2))
    S.box((cx, cy, ridge), (w + 0.1, 0.07, 0.07), "metal")
    # benches and pots
    for off in (-0.55, 0.55):
        D.box((cx, cy + off, zb + 0.45), (w - 0.6, 0.5, 0.05), "wood")
        D.box((cx, cy + off, zb + 0.22), (w - 0.7, 0.4, 0.04), "wood")
        n = 3
        for i in range(n):
            pot(cx - (w - 1.2) / 2 + i * (w - 1.2) / (n - 1), cy + off, zb + 0.47, 0.15, 0.22)
    # small vent fan on the ridge end wired to a solar cell
    D.box((cx, cy, ridge + 0.1), (0.5, 0.4, 0.04), "solar", rx=math.radians(-15))

# --------------------------------------------------------------------------
# Dome pod
# --------------------------------------------------------------------------
def dome_pod(cx, cy, z, radius=1.8, drum_h=2.3, door_dir=(0, 1)):
    """Round room with a door gap on `door_dir` and a shell dome. Floor slab is added by the caller."""
    gap = math.radians(24)
    th0 = math.atan2(door_dir[1], door_dir[0]) + gap
    sweep = math.tau - 2 * gap
    wall_t = 0.28
    def ring(bm_builder, z0, z1, th_start, th_sweep, steps, mat):
        bm = bm_builder.bm
        prof = []
        for (rr, zz) in ((radius, z0), (radius, z1), (radius - wall_t, z1), (radius - wall_t, z0)):
            prof.append(bm.verts.new((cx + rr * math.cos(th_start), cy + rr * math.sin(th_start), zz)))
        edges = [bm.edges.new((prof[i], prof[(i + 1) % 4])) for i in range(4)]
        r = bmesh.ops.spin(bm, geom=prof + edges, cent=(cx, cy, 0), axis=(0, 0, 1), angle=th_sweep, steps=steps, use_merge=False, use_duplicate=False)
        for e in r["geom_last"]:
            if isinstance(e, bmesh.types.BMFace):
                e.material_index = bm_builder._mi(mat)
        # end caps
        return
    ring(S, z, z + drum_h, th0, sweep, 24, "concrete")
    # flared cove at the base of the drum so it grows out of the floor slab (not across the door gap)
    cove_w = 0.22
    cprof = []
    bmc = S.bm
    for i in range(7):
        a = i / 6 * math.pi / 2
        cprof.append((radius + cove_w * (1 - math.sin(a)), z + 0.55 * (1 - math.cos(a))))
    pts = [bmc.verts.new((cx + rr * math.cos(th0), cy + rr * math.sin(th0), zz)) for rr, zz in cprof]
    pts += [bmc.verts.new((cx + (radius - 0.1) * math.cos(th0), cy + (radius - 0.1) * math.sin(th0), z + 0.55)),
            bmc.verts.new((cx + (radius - 0.1) * math.cos(th0), cy + (radius - 0.1) * math.sin(th0), z))]
    ced = [bmc.edges.new((pts[i], pts[(i + 1) % len(pts)])) for i in range(len(pts))]
    rc = bmesh.ops.spin(bmc, geom=pts + ced, cent=(cx, cy, 0), axis=(0, 0, 1), angle=sweep, steps=24, use_merge=False, use_duplicate=False)
    for e in rc["geom_last"]:
        if isinstance(e, bmesh.types.BMFace):
            e.material_index = S._mi("concrete")
    # lintel over the door
    ring(S, z + 2.3, z + drum_h, th0 - 2 * gap, 2 * gap, 4, "concrete") if drum_h > 2.3 else None
    # dome shell as a spun profile
    bm = S.bm
    steps = 8
    outer = []
    for i in range(steps + 1):
        a = i / steps * math.pi / 2
        outer.append((radius + 0.1) * math.cos(a)),
    prof = []
    R = radius + 0.03
    top = z + drum_h
    for i in range(steps + 1):
        a = i / steps * (math.pi / 2)
        prof.append(bm.verts.new((cx + R * math.cos(a), cy, top + R * 0.7 * math.sin(a))))
    r_in = R - 0.18
    for i in range(steps, -1, -1):
        a = i / steps * (math.pi / 2)
        prof.append(bm.verts.new((cx + r_in * math.cos(a), cy, top + r_in * 0.7 * math.sin(a) - 0.02)))
    edges = [bm.edges.new((prof[i], prof[(i + 1) % len(prof)])) for i in range(len(prof))]
    r = bmesh.ops.spin(bm, geom=prof + edges, cent=(cx, cy, 0), axis=(0, 0, 1), angle=math.tau, steps=24, use_merge=True)
    for e in r["geom_last"]:
        if isinstance(e, bmesh.types.BMFace):
            e.material_index = S._mi("concrete")
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    # rounded eave ring wrapping the drum/dome seam, so the two read as one piece
    ring_prof = []
    for i in range(10):
        a = i / 10 * math.tau
        ring_prof.append(bm.verts.new((cx + (R + 0.07 + 0.13 * math.cos(a)), cy, top - 0.02 + 0.13 * math.sin(a))))
    red = [bm.edges.new((ring_prof[i], ring_prof[(i + 1) % 10])) for i in range(10)]
    rr_ = bmesh.ops.spin(bm, geom=ring_prof + red, cent=(cx, cy, 0), axis=(0, 0, 1), angle=math.tau, steps=24, use_merge=True)
    for e in rr_["geom_last"]:
        if isinstance(e, bmesh.types.BMFace):
            e.material_index = S._mi("concrete")
    # oculus glass and a small finial
    S.box((cx, cy, top + R * 0.7 - 0.02), (0.7, 0.7, 0.06), "glass")
    # a round window band in the drum (opposite the door)
    S.box((cx - door_dir[0] * (radius - 0.14), cy - door_dir[1] * (radius - 0.14), z + 1.4), (0.9 if door_dir[0] == 0 else 0.04, 0.04 if door_dir[0] == 0 else 0.9, 0.8), "glass")

# --------------------------------------------------------------------------
# Skywalk socket and bridge pieces
# --------------------------------------------------------------------------
def skywalk_stub(x, y, z, direction, name):
    """Cantilevered landing outside a skywalk door: deck, rails on both sides, a bolted flange
    that a skywalk bridge piece fits onto. Registers a socket marker for the engine."""
    dx, dy = direction
    L = 1.2
    cx, cy = x + dx * (WALL / 2 + L / 2), y + dy * (WALL / 2 + L / 2)
    w = 2.2
    if dx != 0:
        S.box((cx, cy, z - 0.15), (L, w, 0.3), "metal")
        S.box((cx + dx * (L / 2), cy, z + 1.2), (0.12, 2.6, 2.6), "metal")
        for sgn in (-1, 1):
            rail_line((cx - dx * L / 2, cy + sgn * w / 2), (cx + dx * L / 2, cy + sgn * w / 2), z)
            S.box((cx, cy + sgn * 0.8, z - 0.7), (L - 0.2, 0.12, 0.7), "metal", rx=0.0)
    else:
        S.box((cx, cy, z - 0.15), (w, L, 0.3), "metal")
        S.box((cx, cy + dy * (L / 2), z + 1.2), (2.6, 0.12, 2.6), "metal")
        for sgn in (-1, 1):
            rail_line((cx + sgn * w / 2, cy - dy * L / 2), (cx + sgn * w / 2, cy + dy * L / 2), z)
            S.box((cx + sgn * 0.8, cy, z - 0.7), (0.12, L - 0.2, 0.7), "metal")
    SOCKETS.append((name, (x + dx * (WALL / 2 + L), y + dy * (WALL / 2 + L), z), direction))

def skywalk_piece(length, name):
    """A straight skywalk bridge: deck, roof canopy, glass guard rails, flange at both ends."""
    n = int(length / 4)
    # runs along +y from origin
    S.box((0, length / 2, -0.15), (2.2, length, 0.3), "concrete")
    for sgn in (-1, 1):
        rail_line((sgn * 1.1, 0.0), (sgn * 1.1, length), 0.0)
        S.box((sgn * 1.05, length / 2, -0.55), (0.16, length, 0.5), "concrete_dark")
    # canopy ribs and a light roof
    for i in range(n * 2 + 1):
        yy = i * length / (n * 2)
        S.box((0, yy, 2.55), (2.5, 0.12, 0.1), "metal")
        for sgn in (-1, 1):
            S.box((sgn * 1.2, yy, 1.6), (0.07, 0.07, 2.1), "metal")
    S.box((0, length / 2, 2.65), (2.6, length, 0.06), "solar", rx=0.0)
    # end flanges
    for yy in (0.0, length):
        S.box((0, yy, 1.2), (2.6, 0.12, 2.6), "metal")
    # underside truss and a lantern each segment
    for i in range(n):
        D.box((0, i * 4 + 2, 2.3), (0.3, 0.3, 0.12), "glow")

# --------------------------------------------------------------------------
# Interior furniture
# --------------------------------------------------------------------------
LIGHTS = []
OPEN = {}   # (floor, i, j, side) -> list of (u0, u1, v0) openings, filled while the walls are laid out

def reg(f, i, j, side, holes):
    OPEN.setdefault((f, i, j, side), []).extend((h["u0"], h["u1"], h["v0"]) for h in holes)

def face(dx, dy):
    """Yaw that points a model's front (+Z in Godot) along the Blender direction (dx, dy)."""
    return math.atan2(-dx, dy)

def prop_f(model, pos, h, yaw):
    """prop() for models whose front is -Z in their own frame."""
    prop(model, pos, h, yaw + math.pi)

# model sizes (x, y, z in the model's own frame); fronts: Sofa/day bed/chair +Z, arm chair -X
DIMS = {
    "Sofa_01": (1.571, 0.797, 0.658), "modern_arm_chair_01": (0.820, 1.023, 0.987),
    "vintage_day_bed": (1.973, 1.127, 0.855), "painted_wooden_chair_01": (0.432, 0.956, 0.540),
    "WoodenTable_01": (1.800, 0.549, 0.657), "dining_table": (2.256, 0.877, 1.390),
    "modern_coffee_table_01": (0.6, 0.39, 1.202), "side_table_01": (0.55, 0.551, 0.45),
}
NORMAL = {"n": (0, 1), "s": (0, -1), "e": (1, 0), "w": (-1, 0)}

def fp(model, h):
    sx, sy, sz = DIMS[model]
    k = h / sy
    return sx * k, sz * k

class Room:
    """Places furniture inside one 4x4 room without blocking doors, and with every piece
    standing against a wall or facing the thing it is used with."""
    LIM = 1.85

    def __init__(self, f, i, j):
        self.f, self.i, self.j = f, i, j
        self.cx, self.cy = cc(i, j)
        self.z = f * H
        self.rects = []
        for side, (nx, ny) in NORMAL.items():
            for (u0, u1, v0) in OPEN.get((f, i, j, side), []):
                if v0 > 0.5:
                    continue
                depth = 1.0 if v0 < 0.1 else 0.45
                self.rects.append(self.wall_rect(side, (u0 + u1) / 2, (u1 - u0) + 0.5, depth, edge=True))

    def wall_rect(self, side, u, w, d, edge=False, gap=0.03):
        nx, ny = NORMAL[side]
        c = self.LIM - d / 2 - (0.0 if edge else gap)
        if side in ("n", "s"):
            x, y, ex, ey = u, ny * c, w, d
        else:
            x, y, ex, ey = nx * c, u, d, w
        return (x - ex / 2, x + ex / 2, y - ey / 2, y + ey / 2)

    def free(self, r, margin=0.05):
        if r[0] < -self.LIM or r[1] > self.LIM or r[2] < -self.LIM or r[3] > self.LIM:
            return False
        for q in self.rects:
            if r[0] < q[1] + margin and r[1] > q[0] - margin and r[2] < q[3] + margin and r[3] > q[2] - margin:
                return False
        return True

    def put(self, model, h, r, yaw, up=0.0):
        self.rects.append(r)
        x, y = self.cx + (r[0] + r[1]) / 2, self.cy + (r[2] + r[3]) / 2
        prop(model, (x, y, self.z + up), h, yaw)
        return x, y

    def on_wall(self, model, h, sides, us, depth_axis="z", yaw_fix=None):
        """Back against a wall, front toward the room. Returns (side, u, rect) or None."""
        w0, d0 = fp(model, h)
        if model == "modern_arm_chair_01":
            w, d = d0, w0
        else:
            w, d = w0, d0
        for side in sides:
            nx, ny = NORMAL[side]
            for u in us:
                r = self.wall_rect(side, u, w, d)
                if self.free(r):
                    if model == "modern_arm_chair_01":
                        yaw = math.atan2(-ny, -nx)
                    else:
                        yaw = face(-nx, -ny) + math.pi
                    self.put(model, h, r, yaw)
                    return side, u, r, w, d
        return None

def room_furnish(f, i, j, kind, sides=("w", "s", "e", "n")):
    R = Room(f, i, j)
    us = (-1.0, 1.0, 0.0, -0.6, 0.6)
    others = [sd for sd in ("n", "s", "e", "w")]
    if kind == "lounge":
        got = R.on_wall("Sofa_01", 0.8, sides, us)
        if got:
            side, u, r, w, d = got
            nx, ny = NORMAL[side]
            ctd = fp("modern_coffee_table_01", 0.4)
            tab = R.wall_rect(side, u, ctd[1], ctd[0])
            dx, dy = -nx * (d + 0.4), -ny * (d + 0.4)
            tab = (tab[0] + dx, tab[1] + dx, tab[2] + dy, tab[3] + dy)
            if R.free(tab):
                R.put("modern_coffee_table_01", 0.4, tab, face(-nx, -ny) + math.pi / 2)
        perp = [sd for sd in others if got is None or sd != got[0]]
        R.on_wall("modern_arm_chair_01", 0.85, perp, (-1.0, 1.0, 0.0))
    elif kind == "bed":
        got = R.on_wall("vintage_day_bed", 0.85, sides, us)
        if got:
            side, u, r, w, d = got
            for du in (w / 2 + 0.4, -(w / 2 + 0.4)):
                st = R.wall_rect(side, u + du, 0.5, 0.45)
                if R.free(st):
                    x, y = R.put("side_table_01", 0.5, st, face(*[-v for v in NORMAL[side]]))
                    prop("desk_lamp_arm_01", (x, y, R.z + 0.5), 0.4, face(*[-v for v in NORMAL[side]]))
                    break
    elif kind == "kitchen":
        # table against a wall (long side), chairs on the open side facing it
        got = R.on_wall("dining_table", 0.72, ("n", "s", "w", "e"), (0.0, -0.4, 0.4, -0.8, 0.8))
        if got:
            side, u, r, w, d = got
            nx, ny = NORMAL[side]
            cw, cd = fp("painted_wooden_chair_01", 0.9)
            for du in (-0.5, 0.5):
                c = R.wall_rect(side, u + du, cw, cd)
                dx, dy = -nx * (d + 0.0), -ny * (d + 0.0)
                c = (c[0] + dx, c[1] + dx, c[2] + dy, c[3] + dy)
                if R.free(c, margin=0.0):
                    R.put("painted_wooden_chair_01", 0.9, c, face(nx, ny) + math.pi)   # faces the table (toward the wall)
            x, y = R.cx + (r[0] + r[1]) / 2, R.cy + (r[2] + r[3]) / 2
            prop("brass_pot_01", (x, y, R.z + 0.72), 0.2, 0.0)
    elif kind == "study":
        got = R.on_wall("WoodenTable_01", 0.6, sides, us)
        if got:
            side, u, r, w, d = got
            nx, ny = NORMAL[side]
            cw, cd = fp("painted_wooden_chair_01", 0.9)
            ch = R.wall_rect(side, u, cw, cd)
            ch = (ch[0] - nx * (d + 0.05), ch[1] - nx * (d + 0.05), ch[2] - ny * (d + 0.05), ch[3] - ny * (d + 0.05))
            if R.free(ch):
                R.put("painted_wooden_chair_01", 0.9, ch, face(nx, ny) + math.pi)   # faces the desk (toward the wall)
            prop("desk_lamp_arm_01", (R.cx + (r[0] + r[1]) / 2 + (0.5 if side in ("n", "s") else 0) * 0, R.cy + (r[2] + r[3]) / 2, R.z + 0.6), 0.4, face(-nx, -ny))
    # a pot in a free corner
    for (sx, sy) in ((1, 1), (-1, -1), (1, -1), (-1, 1)):
        x0, x1 = (1.35, 1.85) if sx > 0 else (-1.85, -1.35)
        y0, y1 = (1.35, 1.85) if sy > 0 else (-1.85, -1.35)
        if R.free((x0, x1, y0, y1)):
            R.put("planter_pot_clay", 0.45, (x0, x1, y0, y1), 0.0)
            break
    D.cyl((R.cx, R.cy, R.z + H - SLAB - 0.05), 0.25, 0.08, "glow", 12)
    LIGHTS.append((R.cx, R.cy, R.z + H - SLAB - 0.3))

# --------------------------------------------------------------------------
# Assembly: one layered building
# --------------------------------------------------------------------------
BEVEL_W = 0.08
FLOORS = {
    0: {(0, 0), (1, 0), (2, 0), (0, 1), (1, 1), (2, 1)},
    1: {(0, 0), (1, 0), (0, 1), (1, 1)},
    2: {(0, 0), (0, 1)},
}
POD = (1, 0)   # a dome room at floor 2, built on top of cell (1,0)

def cc(i, j):
    return ((i - 1) * CELL, (j - 0.5) * CELL)

# exterior openings that differ from the default pair of windows: (floor, i, j, side) -> holes
def exterior_override():
    return {
        (0, 0, 1, "n"): [door(0.0, 1.3, 2.3)],
        (0, 2, 0, "e"): [win(0.0, 2.6, 0.3, 2.5)],
        (0, 2, 1, "e"): [win(0.0, 2.6, 0.3, 2.5)],
        (1, 1, 0, "e"): [bdoor(0.0)],
        (1, 0, 1, "n"): [bdoor(0.0)],
        (1, 0, 0, "w"): [win(-1.0, 1.2), win(1.0, 1.2)],
        (2, 0, 1, "w"): [win(-1.0, 1.2), win(1.0, 1.2)],
        (2, 0, 1, "e"): [bdoor(0.0)],
        (2, 0, 0, "e"): [],
    }

# interior partitions: door offset along the wall, or None for a solid wall
PART = {
    (0, (1, 1), (2, 1)): None,
    (0, (1, 0), (1, 1)): -0.25,
    (1, (0, 0), (0, 1)): -0.25,
    (1, (1, 0), (1, 1)): 1.2,
    (1, (0, 0), (1, 0)): None,
    (2, (0, 0), (0, 1)): 1.2,
}

SIDE = {"n": (0, 1, "x", 1), "s": (0, -1, "x", -1), "e": (1, 0, "y", 1), "w": (-1, 0, "y", -1)}

def overhang(cell, cellset, amount=0.12):
    i, j = cell
    return tuple(0.0 if (i + dx, j + dy) in cellset else amount for dx, dy in ((-1, 0), (1, 0), (0, -1), (0, 1)))

def build_layered(rng_seed=3):
    global RNG
    RNG = random.Random(rng_seed)
    new_scene()
    RAMPS.clear(); OPEN.clear(); LIGHTS.clear()
    ov = exterior_override()
    # --- floor slabs -------------------------------------------------------------
    for (i, j) in FLOORS[0]:
        x, y = cc(i, j)
        slab(x, y, 0.0, over=overhang((i, j), FLOORS[0]), top="floor_wood")
        slab(x, y, H, holes=stair_hole() if (i, j) == (1, 1) else (), over=overhang((i, j), FLOORS[0]),
             top=("floor_wood" if (i, j) in FLOORS[1] else None), bottom="ceiling")
    for (i, j) in FLOORS[1]:
        x, y = cc(i, j)
        slab(x, y, 2 * H, holes=stair_hole(True) if (i, j) == (0, 0) else (), over=overhang((i, j), FLOORS[1]),
             top=("floor_wood" if ((i, j) in FLOORS[2] or (i, j) == POD) else None), bottom="ceiling")
    for (i, j) in FLOORS[2]:
        x, y = cc(i, j)
        sloped_roof(x, y, 3 * H, "w", 0.12)
    # --- stairs ----------------------------------------------------------------
    stair(*cc(1, 1), 0.0, mirror=False)
    stair_rails(*cc(1, 1), H, False)
    stair(*cc(0, 0), H, mirror=True)
    stair_rails(*cc(0, 0), 2 * H, True)
    # --- walls --------------------------------------------------------------------
    for f, cells in FLOORS.items():
        z0 = f * H
        hgt = H - SLAB
        for (i, j) in sorted(cells):
            x, y = cc(i, j)
            for side, (dx, dy, axis, outv) in SIDE.items():
                ni, nj = i + dx, j + dy
                wx, wy = x + dx * CELL / 2, y + dy * CELL / 2
                if (ni, nj) in cells:
                    if side in ("n", "e"):
                        key = (f, (i, j), (ni, nj))
                        u = PART.get(key, 0.0)
                        holes = [door(u)] if u is not None else []
                        reg(f, i, j, side, holes)
                        reg(f, ni, nj, {"n": "s", "s": "n", "e": "w", "w": "e"}[side], holes)
                        wall(wx, wy, axis, z0, hgt, holes, outv, exterior=False, door_leaf=False)
                    continue
                if f == 2 and (ni, nj) == POD:
                    holes = []
                else:
                    holes = ov.get((f, i, j, side))
                    if holes is None:
                        holes = [win(-1.0, 1.2), win(1.0, 1.2)]
                reg(f, i, j, side, holes)
                wall(wx, wy, axis, z0, hgt, holes, outv, exterior=True)
    # --- pod (dome room) on floor 2 over cell (1,0), door opening north to the terrace ---------
    px, py = cc(*POD)
    dome_pod(px, py, 2 * H, 1.88, 2.3, (0, 1))
    # pod interior
    pot(px - 0.9, py - 0.6, 2 * H, 0.3, 0.5)
    D.cyl((px, py, 2 * H + 0.2), 0.6, 0.4, "wood", 16)

    # --- balconies (each with a door in its wall and railing all round) ----------------------
    # one balcony per room: only the bedroom of cell (0,1) opens onto it
    balcony(-4.0, 2.0, H, "n", 2.6, 1.5)
    # --- skywalk sockets -----------------------------------------------------------------------
    # Optional skywalk snap points: invisible markers only, nothing built on the walls.
    # Each sits on the outer wall face at floor level and points outward.
    for nm, x, y, zz, d in (
        ("SOCKET_F1_west", -6.0, -2.0, H, (-1, 0)), ("SOCKET_F2_west", -6.0, 2.0, 2 * H, (-1, 0)),
        ("SOCKET_F1_north", -4.0, 4.0, H, (0, 1)), ("SOCKET_F0_south", -4.0, -4.0, 0.0, (0, -1)),
        ("SOCKET_F1_east_terrace", 6.0, 0.0, H, (1, 0)), ("SOCKET_F3_roof_west", -6.0, 0.0, 3 * H, (-1, 0)),
    ):
        SOCKETS.append((nm, (x + d[0] * WALL / 2, y + d[1] * WALL / 2, zz), d))

    # --- terraces (open roofs) -----------------------------------------------------------------
    # east terrace (floor 1 level) over cells (2,0),(2,1)
    rail_rect(2.0, -4.0, 6.0, 4.0, H, skip=("w",))
    greenhouse(4.2, 2.8, H, 3.2, 2.2, 2.1, "s")
    planter_bed(5.6, -2.0, H, 0.5, 2.4, 0.45)
    planter_bed(4.0, -3.6, H, 3.0, 0.5, 0.45)
    solar_fan_set(3.6, 0.1, H, panels=2)   # kept out of the lane in front of the terrace door (y -2.75..-1.25)
    pot(2.5, -3.2, H, 0.22, 0.35)
    # terrace over (1,1) at floor 2 level (north of the dome pod)
    rail_rect(-2.0, 0.0, 2.0, 4.0, 2 * H, skip=("w", "s"))
    greenhouse(1.0, 3.1, 2 * H, 2.0, 1.5, 2.0, "s")
    planter_bed(-1.05, 3.65, 2 * H, 1.7, 0.5, 0.45)
    pot(-1.5, 1.2, 2 * H); pot(-0.8, 0.6, 2 * H, 0.22, 0.35)
    # drain grate and downspout from this terrace down to the east terrace
    D.box((1.0, 0.9, 2 * H + 0.01), (0.5, 0.3, 0.02), "metal")
    downspout(2.25, 0.9, 2 * H - 0.1, H + 1.5, 1, 0)
    barrel(2.59, 0.9, H, 0.36, 1.05, (0, -1))
    gutter(2.25, 0.1, 2.25, 1.7, 2 * H - 0.1)
    # --- main roof (floor 3 level): gutter on the low (west) edge + downspout, solar + fans ----------
    gutter(-6.25, -4.0, -6.25, 4.0, 3 * H - 0.14)
    downspout(-6.25, 3.85, 3 * H - 0.14, 1.5, -1, 0)
    barrel(-6.59, 3.85, 0.0, 0.45, 1.05, (0, -1))
    # east terrace roof water: gutter on its east edge, one downspout into a barrel, one into a rain pool
    gutter(6.25, -3.9, 6.25, 3.9, H - 0.1)
    downspout(6.25, -3.6, H - 0.1, 1.5, 1, 0)
    barrel(6.59, -3.6, 0.0, 0.45, 1.05, (0, -1))
    downspout(6.25, 3.4, H - 0.1, 1.0, 1, 0)
    garden_pond(8.7, 3.2, 1.5, 1.05)
    solar_fan_set(-4.0, -2.4, 3 * H - 0.12, panels=3)
    greenhouse(-3.8, 2.4, 3 * H - 0.12, 3.2, 2.2, 2.0, "s")
    for k in range(3):
        pot(-5.4 + k * 0.5, 0.6, 3 * H - 0.12, 0.2, 0.3)
    # roof parapet edge (low lip) and a roof hatch
    S.box((-1.9, 0.0, 3 * H + 0.3), (0.12, 8.0, 0.6), "concrete_dark")
    # --- vines (climbing from planters / hanging from rails) --------------------------------------
    vlist = [
        (-6.12, -3.9, 0.15, -1, 0, 8.5, 1), (-6.12, -0.1, 0.15, -1, 0, 6.0, 1), (-6.12, 3.2, 0.15, -1, 0, 9.0, 1),
        (-3.0, -4.12, 0.15, 0, -1, 9.0, 1), (-5.5, -4.12, 0.15, 0, -1, 6.0, 1), (0.8, -4.12, 0.15, 0, -1, 3.0, 1),
        (-0.4, 4.12, 0.15, 0, 1, 2.8, 1), (-5.9, 4.12, 0.15, 0, 1, 5.0, 1), (-2.9, 4.12, H + 0.45, 0, 1, 5.5, 1),
        (6.12, 3.2, H + 0.0, 1, 0, 4.0, -1), (6.12, -2.5, H + 0.0, 1, 0, 3.0, -1),
        (6.12, 0.0, 0.15, 1, 0, 2.9, 1), (3.5, 4.12, H + 0.0, 0, 1, 2.0, -1), (1.6, -4.12, H + 0.4, 0, -1, 2.5, -1),
        (-2.2, 4.12, 2 * H + 0.0, 0, 1, 3.0, -1), (-4.6, 4.12, H + 1.1, 0, 1, 2.0, -1),
        (-3.2, 4.8, H + 0.4, 0, 1, 2.2, -1), (-5.0, 4.8, H + 0.4, 0, 1, 2.2, -1),
    ]
    for v in vlist:
        vine(*v[:6], grow=v[6])
    # entrance: awning and lamps
    ex, ey = cc(0, 1)
    D.box((ex, ey + CELL / 2 + 0.7, 2.75), (2.4, 1.4, 0.06), "fabric", rx=math.radians(-12))
    D.box((ex + 1.0, ey + CELL / 2 + 0.2, 2.2), (0.12, 0.12, 0.25), "glow")
    D.box((ex - 1.0, ey + CELL / 2 + 0.2, 2.2), (0.12, 0.12, 0.25), "glow")
    pot(ex + 1.5, ey + CELL / 2 + 0.5, 0.0, 0.3, 0.5)
    pot(ex - 1.5, ey + CELL / 2 + 0.5, 0.0, 0.3, 0.5)
    window_planters(2)
    # --- interiors ----------------------------------------------------------------------------------
    OPEN_ROOMS = [
        (0, 0, 1, "lounge", ("w", "n", "s", "e")), (0, 0, 0, "kitchen", ()), (0, 1, 0, "study", ("s", "w", "e")),
        (0, 2, 0, "lounge", ("e", "s", "n", "w")), (0, 2, 1, "bed", ("n", "e", "s", "w")),
        (1, 0, 1, "bed", ("w", "n", "s", "e")), (1, 1, 0, "lounge", ("s", "w", "e", "n")),
        (2, 0, 1, "study", ("w", "n", "s", "e")),
    ]
    for (f_, i_, j_, k_, sd_) in OPEN_ROOMS:
        room_furnish(f_, i_, j_, k_, sd_)

def finish(name="layered_a", bevel=True):
    root = bpy.data.objects.new(name, None)
    bpy.context.collection.objects.link(root)
    root.rotation_euler = (0, 0, math.pi)
    so = S.build("structure-col")
    do = D.build("detail")
    for o in (so, do):
        o.parent = root
    for o in (so, do):
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
    # soften hard corners (wall/roof/slab edges) on the main structure
    if bevel:
        bev = so.modifiers.new("soften", "BEVEL")
        bev.width = BEVEL_W
        bev.segments = 3
        bev.limit_method = "ANGLE"
        bev.angle_limit = math.radians(40)
    build_ramps(root)
    for idx, (kind, pos, hgt, rot) in enumerate(PROPS):
        e = bpy.data.objects.new("PROP__%s__%d" % (kind, idx), None)
        bpy.context.collection.objects.link(e)
        e.location = pos
        e.scale = (hgt, hgt, hgt)
        e.rotation_euler = (0, 0, RNG.uniform(0, math.tau) if rot is None else rot)
        e.parent = root
    for idx, pos in enumerate(LIGHTS):
        e = bpy.data.objects.new("LIGHT__%d" % idx, None)
        bpy.context.collection.objects.link(e)
        e.location = pos
        e.parent = root
    for idx, (model, part, pos, rotz, flip, sc) in enumerate(KITS):
        e = bpy.data.objects.new("KIT__%s__%s__%d" % (model, part, idx), None)
        bpy.context.collection.objects.link(e)
        e.location = pos
        e.scale = sc
        e.rotation_euler = (0, math.pi if flip else 0, rotz)
        e.parent = root
    for (nm, pos, dr) in SOCKETS:
        e = bpy.data.objects.new(nm, None)
        bpy.context.collection.objects.link(e)
        e.location = pos
        e.rotation_euler = (0, 0, math.atan2(dr[1], dr[0]))
        e.parent = root
    return root

def export_all(path):
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
    print("wrote", path)

if __name__ == "__main__":
    build_layered()
    finish("layered_a")
    export_all(os.path.join(OUT, "layered_a.glb"))
