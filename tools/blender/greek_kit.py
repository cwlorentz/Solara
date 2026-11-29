"""Builds the soft, whitewashed Greek-style building kit with Blender (bpy) and
exports each piece as a .glb into assets/models/greek/.

Run:  python greek_kit.py <output_dir>
(needs `pip install bpy`).  Units: 1 unit = 1 metre.  Front of every piece faces +Y in
Blender, which becomes +Z in Godot (glTF export converts the axes).
"""
import bpy, bmesh, math, sys, os, random
from mathutils import Vector

OUT = sys.argv[1] if len(sys.argv) > 1 else "."

def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)

def mat(name, color, rough=0.9, emit=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    if emit:
        b.inputs["Emission Color"].default_value = (*emit, 1)
        b.inputs["Emission Strength"].default_value = 3.0
    return m

M = {}
def make_mats():
    M["plaster"] = mat("plaster", (0.8, 0.76, 0.68))
    M["plaster2"] = mat("plaster_warm", (0.78, 0.66, 0.5))
    M["blue"] = mat("blue_paint", (0.12, 0.38, 0.72))
    M["terra"] = mat("terracotta", (0.72, 0.34, 0.2))
    M["wood"] = mat("wood", (0.4, 0.26, 0.16))
    M["glass"] = mat("glass", (0.2, 0.3, 0.4), 0.2)
    M["stone"] = mat("stone", (0.78, 0.74, 0.66))
    M["leaf"] = mat("leaf", (0.25, 0.55, 0.2))
    M["panel"] = mat("solar", (0.06, 0.12, 0.3), 0.3)
    M["glow"] = mat("night_glow", (1.0, 0.8, 0.45), 0.5, emit=(1.0, 0.7, 0.3))

def link(o, name, material):
    o.name = name
    o.data.materials.clear()
    o.data.materials.append(material)
    return o

def cube(size, loc, name="cube", material=None):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return link(o, name, material or M["plaster"])

def cyl(radius, depth, loc, rot=(0, 0, 0), verts=32, name="cyl", material=None):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=verts, location=loc, rotation=rot)
    return link(bpy.context.object, name, material or M["plaster"])

def sphere(radius, loc, scale=(1, 1, 1), name="sphere", material=None, segs=32):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=loc, segments=segs, ring_count=segs // 2)
    o = bpy.context.object
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return link(o, name, material or M["plaster"])

def bevel(o, width, segs=6):
    m = o.modifiers.new("bevel", "BEVEL")
    m.width = width
    m.segments = segs
    m.limit_method = "NONE"
    m.profile = 0.7
    with bpy.context.temp_override(object=o, active_object=o):
        bpy.ops.object.modifier_apply(modifier="bevel")
    return o

def smooth(o, levels=2):
    m = o.modifiers.new("sub", "SUBSURF")
    m.levels = levels
    m.render_levels = levels
    with bpy.context.temp_override(object=o, active_object=o):
        bpy.ops.object.modifier_apply(modifier="sub")
    bpy.ops.object.shade_smooth()
    return o

def boolean(o, cutter, op="DIFFERENCE", keep=False):
    m = o.modifiers.new("bool", "BOOLEAN")
    m.object = cutter
    m.operation = op
    m.solver = "EXACT"
    with bpy.context.temp_override(object=o, active_object=o):
        bpy.ops.object.modifier_apply(modifier="bool")
    if not keep:
        bpy.data.objects.remove(cutter, do_unlink=True)
    return o

def join(objs, name):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    return o

def shade(o, auto=True):
    for p in o.data.polygons:
        p.use_smooth = True
    return o

def arch_cutter(w, h, depth, loc):
    """A doorway/window shaped hole: rectangle with a half-round top, cutting along Y."""
    r = w / 2
    box = cube((w, depth, h - r), (loc[0], loc[1], loc[2] + (h - r) / 2), "cut_box")
    top = cyl(r, depth, (loc[0], loc[1], loc[2] + h - r), rot=(math.radians(90), 0, 0), verts=24, name="cut_top")
    return join([box, top], "arch_cut")

def arch_frame(w, h, loc, thick=0.12, depth=0.16, material=None):
    """Raised painted frame around an arched opening (placed on the +Y face)."""
    outer = arch_cutter(w + thick * 2, h + thick, depth, (loc[0], loc[1], loc[2] - thick * 0.0))
    inner = arch_cutter(w, h, depth * 3, (loc[0], loc[1], loc[2]))
    boolean(outer, inner)
    outer.data.materials.clear()
    outer.data.materials.append(material or M["blue"])
    return outer

def door(w, h, loc):
    d = arch_cutter(w * 0.96, h * 0.97, 0.1, loc)
    d.data.materials.clear()
    d.data.materials.append(M["blue"])
    return d

def face_godot_forward(o):
    """glTF turns Blender +Y into Godot -Z. Spin the piece so its front faces Godot +Z."""
    o.rotation_euler = (0, 0, math.pi)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.object.transform_apply(rotation=True)

def export(objs, fname):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    path = os.path.join(OUT, fname)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True, export_yup=True)
    print("wrote", path)

# ---------------------------------------------------------------------------
def house(seed=1, w=5.5, d=4.5, h=3.6, roof="dome", floors=1, name="house"):
    rng = random.Random(seed)
    parts = []
    # Soft body: a heavily bevelled block with thick, slightly leaning walls.
    body = cube((w, d, h), (0, 0, h / 2), "body", M["plaster"] if seed % 2 else M["plaster2"])
    bevel(body, 0.35, 8)
    parts.append(body)
    if floors == 2:
        h2 = h * 0.8
        upper = cube((w * 0.78, d * 0.82, h2), (-w * 0.08, -d * 0.04, h + h2 / 2 - 0.2), "upper", M["plaster"])
        bevel(upper, 0.3, 8)
        parts.append(upper)
    if floors == 2:
        # Outside stair climbing the side wall to the upper door, with a rounded wall.
        n = 9
        for i in range(n):
            st = cube((1.0, 0.7, 0.42 * (i + 1)), (w / 2 + 0.5, -d / 2 + 0.35 + i * 0.4, 0.21 * (i + 1)), "stair", M["plaster"])
            bevel(st, 0.07, 3)
            parts.append(st)
        landing = cube((1.4, 1.2, 0.3), (w / 2 + 0.6, -d / 2 + 0.35 + n * 0.4 + 0.3, 0.42 * n - 0.15), "landing", M["plaster"])
        bevel(landing, 0.1, 3)
        parts.append(landing)
    # Door and windows cut into the +Y face, framed in blue.
    front_y = d / 2
    cuts = []
    dw, dh = 1.05, 2.2
    dx = -w * 0.22
    cuts.append(arch_cutter(dw, dh, 1.2, (dx, front_y, 0.0)))
    for wx in (w * 0.18, w * 0.38):
        cuts.append(arch_cutter(0.75, 1.1, 1.2, (wx, front_y, 1.35)))
    for c in cuts:
        boolean(body, c)
    parts.append(door(dw, dh, (dx, front_y - 0.1, 0.0)))
    for wx in (w * 0.18, w * 0.38):
        parts.append(arch_frame(0.75, 1.1, (wx, front_y + 0.02, 1.35)))
        gl = arch_cutter(0.72, 1.08, 0.05, (wx, front_y - 0.12, 1.35))
        gl.data.materials.clear()
        gl.data.materials.append(M["glass"])
        parts.append(gl)
    parts.append(arch_frame(dw, dh, (dx, front_y + 0.02, 0.0), 0.14))
    # Roof.
    top = h
    if roof == "dome":
        r = min(w, d) * 0.5
        dome = sphere(r * 0.95, (0, 0, top - 0.1), (1, 1, 0.75), "dome", M["blue"])
        parts.append(dome)
        rim = cyl(r * 0.98, 0.25, (0, 0, top), verts=40, name="rim", material=M["plaster"])
        bevel(rim, 0.06, 3)
        parts.append(rim)
    elif roof == "vault":
        v = cyl(d * 0.5, w, (0, 0, top - 0.1), rot=(0, math.radians(90), 0), verts=32, name="vault", material=M["terra"])
        v.scale = (0.45, 1, 1)
        bpy.ops.object.transform_apply(scale=True)
        parts.append(v)
    else:
        slab = cube((w + 0.3, d + 0.3, 0.3), (0, 0, top + 0.1), "slab", M["plaster"])
        bevel(slab, 0.1, 4)
        parts.append(slab)
        for px in (-w * 0.2, w * 0.2):
            p = cube((w * 0.32, 1.5, 0.06), (px, 0, top + 0.6), "panel", M["panel"])
            p.rotation_euler = (math.radians(-20), 0, 0)
            parts.append(p)
    # Chimney / water tank and a planter by the door.
    ch = cyl(0.35, 1.0, (w * 0.3, -d * 0.25, top + 0.6), verts=16, name="chimney")
    parts.append(ch)
    pl = cube((1.2, 0.5, 0.45), (w * 0.05, front_y + 0.35, 0.25), "planter", M["stone"])
    bevel(pl, 0.08, 3)
    parts.append(pl)
    bush = sphere(0.45, (w * 0.05, front_y + 0.35, 0.65), (1.4, 0.8, 0.8), "bush", M["leaf"], 12)
    parts.append(bush)
    # Awning-free: a small step at the door.
    step = cube((1.6, 0.7, 0.2), (dx, front_y + 0.35, 0.1), "step", M["stone"])
    bevel(step, 0.05, 3)
    parts.append(step)
    o = join(parts, name)
    shade(o)
    face_godot_forward(o)
    return o

if __name__ == "__main__":
    for fname, kw in [
        ("house_dome", dict(seed=1, roof="dome")),
        ("house_vault", dict(seed=2, roof="vault", w=6.0, d=4.5, floors=2)),
        ("house_flat", dict(seed=3, roof="flat", w=5.0, d=5.0, h=3.2)),
    ]:
        reset(); make_mats()
        o = house(name=fname, **kw)
        export([o], fname + ".glb")
