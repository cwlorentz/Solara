"""Coastal solarpunk building kit: soft rounded white buildings with deep balconies,
glazing bands, planters, sun-shade sails and awnings. Exports .glb files.

Run: python coastal_kit.py <output_dir>      (needs `pip install bpy`)
Front of each piece faces +Z in Godot. Origin is the middle of the base.
"""
import bpy, bmesh, math, sys, os, random
from greek_kit import *   # helpers: reset, mat, cube, cyl, sphere, bevel, boolean, join, link, export ...

OUT = sys.argv[1] if len(sys.argv) > 1 else "."
import greek_kit
greek_kit.OUT = OUT

def make_mats2():
    make_mats()
    M["white"] = mat("white_render", (0.82, 0.8, 0.76), 0.85)
    M["sand"] = mat("sand_render", (0.8, 0.7, 0.54), 0.9)
    M["teal"] = mat("teal_accent", (0.1, 0.5, 0.52), 0.6)
    M["glass2"] = mat("glass_band", (0.18, 0.38, 0.5), 0.15)
    M["fabric"] = mat("awning_orange", (0.9, 0.5, 0.15), 0.9)
    M["fabric2"] = mat("awning_blue", (0.15, 0.5, 0.8), 0.9)
    M["metal"] = mat("metal", (0.55, 0.58, 0.6), 0.4)
    M["deck"] = mat("deck_wood", (0.62, 0.48, 0.32), 0.8)

def rrect_points(w, d, r, seg=6):
    r = min(r, w / 2 - 0.01, d / 2 - 0.01)
    pts = []
    for cx, cy, a0 in ((w/2 - r, d/2 - r, 0), (-w/2 + r, d/2 - r, 90), (-w/2 + r, -d/2 + r, 180), (w/2 - r, -d/2 + r, 270)):
        for i in range(seg + 1):
            a = math.radians(a0 + 90 * i / seg)
            pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts

def prism(w, d, h, r, z0=0.0, material=None, name="prism", cx=0.0, cy=0.0, taper=1.0):
    """Rounded-rectangle block from z0 to z0+h. taper<1 narrows the top."""
    me = bpy.data.meshes.new(name)
    bm = bmesh.new()
    pts = rrect_points(w, d, r)
    bot = [bm.verts.new((x + cx, y + cy, z0)) for x, y in pts]
    top = [bm.verts.new((x * taper + cx, y * taper + cy, z0 + h)) for x, y in pts]
    bm.faces.new(bot[::-1])
    bm.faces.new(top)
    n = len(pts)
    for i in range(n):
        bm.faces.new((bot[i], bot[(i + 1) % n], top[(i + 1) % n], top[i]))
    bm.normal_update()
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.data.materials.append(material or M["white"])
    for p in o.data.polygons:
        p.use_smooth = True
    return o

def rail_loop(w, d, r, z, height=1.0, material=None):
    """A thin top rail + glass panel following a rounded outline (balcony guard)."""
    outer = prism(w, d, 0.07, r, z + height, M["metal"], "rail_top")
    inner = prism(w - 0.12, d - 0.12, 0.2, r, z + height - 0.05, M["metal"], "rail_cut")
    boolean(outer, inner)
    glass = prism(w - 0.04, d - 0.04, height - 0.05, r, z + 0.02, M["glass2"], "rail_glass")
    inner2 = prism(w - 0.1, d - 0.1, height + 0.2, r, z - 0.05, M["metal"], "rail_cut2")
    boolean(glass, inner2)
    return [outer, glass]

def planters(w, d, z, rng, count=7, scale=0.35):
    out = []
    for i in range(count):
        a = rng.random() * math.tau
        x = math.cos(a) * (w / 2 - 0.35)
        y = math.sin(a) * (d / 2 - 0.35)
        out.append(sphere(scale * rng.uniform(0.7, 1.3), (x, y, z + 0.3), (1.2, 1.2, 0.8), "shrub", M["leaf"], 10))
    return out

def awning(width, depth, loc, mat_key="fabric", tilt=22):
    """Curved shop awning: a quarter-round shell sloping down from the wall."""
    bpy.ops.mesh.primitive_cylinder_add(radius=depth, depth=width, vertices=24, location=loc, rotation=(0, math.radians(90), 0))
    c = bpy.context.object
    c.scale = (1, 0.55, 1)
    bpy.ops.object.transform_apply(scale=True)
    cut = cube((width + 1, depth * 3, depth * 3), (loc[0], loc[1] - depth * 1.5 - 0.0, loc[2] - 0.0), "cut")
    boolean(c, cut)
    cut2 = cube((width + 1, depth * 3, depth * 3), (loc[0], loc[1], loc[2] - depth * 1.5), "cut2")
    boolean(c, cut2)
    link(c, "awning", M[mat_key])
    c.rotation_euler = (math.radians(tilt), 0, 0)
    return c

def solar_sail(w, d, loc, rng):
    """Curved sun-shade roof with solar cells, on slim posts."""
    parts = []
    sail = prism(w, d, 0.12, d * 0.45, loc[2], M["panel"], "sail", loc[0], loc[1])
    sail.rotation_euler = (math.radians(-8), 0, math.radians(rng.uniform(-6, 6)))
    parts.append(sail)
    for sx in (-1, 1):
        for sy in (-1, 1):
            parts.append(cyl(0.08, loc[2] - 0.05, (loc[0] + sx * (w / 2 - 0.5), loc[1] + sy * (d / 2 - 0.5), (loc[2] - 0.05) / 2), verts=10, name="post", material=M["metal"]))
    return parts

def window_panel(loc, w, h, rot_z, depth=0.12):
    """A framed glass window standing proud of the wall. loc = centre on the wall surface."""
    frame = prism(w + 0.22, depth * 0.6, h + 0.22, 0.12, 0.0, M["metal"], "wframe")
    frame.rotation_euler = (math.radians(90), 0, 0)
    glass = prism(w, depth, h, 0.1, 0.0, M["glass2"], "wglass")
    glass.rotation_euler = (math.radians(90), 0, 0)
    out = []
    for o, off in ((frame, 0.0), (glass, depth * 0.35)):
        o.location = (0, off, 0)
        out.append(o)
    # Bake into one object placed on the wall, facing out along +Y rotated by rot_z.
    ob = join(out, "window")
    ob.location = (loc[0], loc[1], loc[2])
    ob.rotation_euler = (0, 0, rot_z)
    return ob

def facade_windows(cx, cy, w, d, z0, h, rng, louver=False):
    parts = []
    sill = z0 + h * 0.25
    wh = h * 0.5
    for rot, length, nx, ny, span in ((0.0, w, 0, 1, w), (math.pi, w, 0, -1, w), (-math.pi / 2, d, 1, 0, d), (math.pi / 2, d, -1, 0, d)):
        n = max(1, int((length - 1.6) // 2.4))
        for i in range(n):
            t = (i + 0.5) / n - 0.5
            along = t * (length - 1.4)
            if nx == 0:
                x, y = cx + along, cy + ny * (d / 2)
            else:
                x, y = cx + nx * (w / 2), cy + along
            ww = 1.5 if (i + int(rng.random() * 3)) % 3 else 2.0
            parts.append(window_panel((x, y, sill + wh / 2), ww, wh, rot if nx == 0 else rot))
            if louver:
                lv = prism(ww + 0.4, 0.55, 0.06, 0.02, 0.0, M["white"], "louver")
                lv.location = (0, 0, 0)
                lv.rotation_euler = (math.radians(-12), 0, 0)
                holder = join([lv], "louver_j")
                holder.location = (x + (0 if nx == 0 else nx * 0.25), y + (ny * 0.25 if nx == 0 else 0), sill + wh + 0.12)
                holder.rotation_euler = (0, 0, rot)
                parts.append(holder)
    return parts

def tower(seed=1, w=10.0, d=8.0, floors=4, floor_h=3.3, r=1.2, name="tower", shift=1.0):
    rng = random.Random(seed)
    parts = []
    z = 0.0
    cx, cy = 0.0, 0.0
    cw, cd = w, d
    for f in range(floors):
        mat_body = M["white"] if f % 3 != 1 else M["sand"]
        body = prism(cw, cd, floor_h - 0.35, r, z, mat_body, "storey", cx, cy)
        bevel(body, 0.16, 3)
        parts.append(body)
        parts += facade_windows(cx, cy, cw, cd, z, floor_h - 0.35, rng, louver=(f % 2 == 1))
        # Cantilevered balcony on the front with glass guard and planters.
        if f > 0 and rng.random() < 0.8:
            bw = cw * rng.uniform(0.45, 0.8)
            bx = cx + rng.uniform(-0.2, 0.2) * cw
            slab = prism(bw, 2.0, 0.3, 0.5, z - 0.15, M["white"], "balcony", bx, cy + cd / 2 + 0.7)
            bevel(slab, 0.08, 2)
            parts.append(slab)
            parts += rail_loop(bw - 0.1, 2.0 - 0.1, 0.5, z + 0.15, 0.95)[0:0]
            g = prism(bw - 0.1, 0.08, 0.9, 0.05, z + 0.15, M["glass2"], "guard", bx, cy + cd / 2 + 1.65)
            parts.append(g)
            for k in range(3):
                parts.append(sphere(0.3, (bx - bw * 0.3 + k * bw * 0.3, cy + cd / 2 + 1.5, z + 0.5), (1.3, 1, 0.8), "shrub", M["leaf"], 10))
        z += floor_h - 0.35
        # Floor slab line between storeys.
        parts.append(prism(cw + 0.5, cd + 0.5, 0.35, r + 0.25, z, M["white"], "band", cx, cy))
        z += 0.35
        # Stagger the next storey for an irregular, stacked massing.
        if f < floors - 1:
            cx += rng.uniform(-shift, shift)
            cy += rng.uniform(-shift * 0.5, shift * 0.5)
            cw = max(5.0, cw - rng.uniform(0.0, 1.2))
            cd = max(4.5, cd - rng.uniform(0.0, 0.8))
    # Roof: deep overhang, solar sail, rooftop garden.
    parts.append(prism(cw + 1.2, cd + 1.2, 0.3, r + 0.5, z, M["white"], "roof", cx, cy))
    parts += solar_sail(cw * 0.7, cd * 0.6, (cx, cy, z + 3.0), rng)
    for k in range(5):
        parts.append(sphere(0.5, (cx + rng.uniform(-cw / 2, cw / 2), cy + rng.uniform(-cd / 2, cd / 2), z + 0.5), (1.2, 1.2, 0.9), "shrub", M["leaf"], 10))
    # Ground-floor awning over the entrance.
    parts.append(awning(3.6, 1.4, (0, d / 2 + 0.2, 2.8), "fabric" if seed % 2 else "fabric2"))
    o = join(parts, name)
    bpy.ops.object.shade_auto_smooth(angle=math.radians(35))
    face_godot_forward(o)
    return o

def pavilion(seed=1, w=8.0, d=5.0, name="pavilion"):
    """Single-storey shop/cafe with a big curved roof and an open front."""
    rng = random.Random(seed)
    parts = []
    parts.append(prism(w, d, 3.0, 1.8, 0.0, M["white"], "shop"))
    parts.append(prism(w - 0.2, d - 0.2, 1.6, 1.6, 0.8, M["glass2"], "shop_glass", taper=1.0))
    roof = prism(w + 1.6, d + 1.6, 0.35, 2.4, 3.0, M["sand"], "roof")
    parts.append(roof)
    parts += solar_sail(w * 0.8, d * 0.7, (0, 0, 4.2), rng)
    for i in range(3):
        parts.append(awning(w / 3.4, 1.4, (-w / 3 + i * w / 3, d / 2 + 0.1, 2.6), ["fabric", "fabric2", "fabric"][i]))
    parts += planters(w + 1, d + 1, 3.3, rng, 5)
    o = join(parts, name)
    for p in o.data.polygons:
        p.use_smooth = True
    face_godot_forward(o)
    return o

def palm(seed=1, height=6.5, name="palm"):
    rng = random.Random(seed)
    parts = []
    trunk = cyl(0.22, height, (0, 0, height / 2), verts=10, name="trunk", material=M["wood"])
    trunk.scale = (1, 1, 1)
    parts.append(trunk)
    for i in range(9):
        a = i / 9 * math.tau
        leaf = cube((0.35, 3.2, 0.06), (math.cos(a) * 1.4, math.sin(a) * 1.4, height + 0.1), "frond", M["leaf"])
        leaf.rotation_euler = (math.radians(rng.uniform(-35, -15)), 0, a - math.pi / 2)
        bpy.context.view_layer.objects.active = leaf
        leaf.location = (math.cos(a) * 1.5, math.sin(a) * 1.5, height - 0.25)
        parts.append(leaf)
    o = join(parts, name)
    for p in o.data.polygons:
        p.use_smooth = True
    return o

if __name__ == "__main__":
    jobs = [
        ("coast_tower_a", lambda: tower(1, 10, 8, 4, name="coast_tower_a")),
        ("coast_tower_b", lambda: tower(2, 12, 9, 6, name="coast_tower_b")),
        ("coast_tower_c", lambda: tower(3, 9, 9, 3, r=2.5, name="coast_tower_c")),
        ("coast_pavilion", lambda: pavilion(1, name="coast_pavilion")),
        ("coast_palm", lambda: palm(1, name="coast_palm")),
    ]
    for fname, fn in jobs:
        reset(); make_mats2()
        o = fn()
        export([o], fname + ".glb")
