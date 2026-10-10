# Renders the UI icon set (glossy stylized 3D icons with a soft dark outline) to assets/icons/*.png.
# Headless:  blender -b --factory-startup --python tools/blender/render_icons.py [-- name1 name2 ...]
import math
import os
import sys

import bmesh
import bpy
from mathutils import Euler, Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "icons")
SIZE = 512


def srgb(h):
    h = h.lstrip("#")
    c = [int(h[i : i + 2], 16) / 255 for i in (0, 2, 4)]
    return tuple(((x / 12.92) if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c) + (1.0,)


# ------------------------------------------------------------------ scene
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    sc = bpy.context.scene
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            pass
    sc.render.resolution_x = SIZE
    sc.render.resolution_y = SIZE
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = "PNG"
    sc.render.image_settings.color_mode = "RGBA"
    try:
        sc.view_settings.view_transform = "Standard"
    except TypeError:
        pass
    world = bpy.data.worlds.new("W")
    world.use_nodes = True
    bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = srgb("#c9d6ff")
    bg.inputs[1].default_value = 0.55
    sc.world = world
    try:
        sc.eevee.taa_render_samples = 64
    except AttributeError:
        pass
    return sc


_mats = {}


def mat(name, color, rough=0.35, metal=0.0, emit=0.0, coat=0.6):
    key = (name, color, rough, metal, emit)
    if key in _mats:
        return _mats[key]
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = srgb(color)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    for k in ("Coat Weight", "Clearcoat"):
        if k in b.inputs:
            b.inputs[k].default_value = coat
            break
    if emit > 0:
        for k in ("Emission Color", "Emission"):
            if k in b.inputs and b.inputs[k].type == "RGBA":
                b.inputs[k].default_value = srgb(color)
                break
        if "Emission Strength" in b.inputs:
            b.inputs["Emission Strength"].default_value = emit
    _mats[key] = m
    return m


def outline_mat():
    if "Outline" in bpy.data.materials:
        return bpy.data.materials["Outline"]
    m = bpy.data.materials.new("Outline")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs[0].default_value = srgb("#221a3a")
    nt.links.new(em.outputs[0], out.inputs[0])
    m.use_backface_culling = True
    return m


def finish(obj, material, outline=0.035, smooth=True, bevel=0.0):
    obj.data.materials.clear()
    obj.data.materials.append(material)
    obj.data.materials.append(outline_mat())
    if smooth:
        for p in obj.data.polygons:
            p.use_smooth = True
    if bevel > 0:
        bv = obj.modifiers.new("Bevel", "BEVEL")
        bv.width = bevel
        bv.segments = 3
    sol = obj.modifiers.new("Outline", "SOLIDIFY")
    sol.thickness = -outline
    sol.use_flip_normals = True
    sol.material_offset = 1
    sol.offset = 1
    return obj


def add(op, **kw):
    getattr(bpy.ops.mesh, op)(**kw)
    return bpy.context.active_object


def sphere(r, loc, scale=(1, 1, 1), seg=48):
    o = add("primitive_uv_sphere_add", radius=r, location=loc, segments=seg, ring_count=seg // 2)
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return o


def cyl(r, depth, loc, rot=(0, 0, 0), verts=64):
    o = add("primitive_cylinder_add", radius=r, depth=depth, location=loc, rotation=rot, vertices=verts)
    return o


def cone(r1, r2, depth, loc, rot=(0, 0, 0), verts=6):
    return add("primitive_cone_add", radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot, vertices=verts)


def cube(size, loc, rot=(0, 0, 0)):
    o = add("primitive_cube_add", size=1, location=loc, rotation=rot)
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return o


def torus(R, r, loc, rot=(0, 0, 0)):
    return add("primitive_torus_add", major_radius=R, minor_radius=r, location=loc, rotation=rot, major_segments=64, minor_segments=20)


def star_prism(R, r, depth, loc, rot=(0, 0, 0), points=5):
    bm = bmesh.new()
    top, bot = [], []
    for i in range(points * 2):
        a = math.pi / 2 + i * math.pi / points
        rr = R if i % 2 == 0 else r
        x, y = math.cos(a) * rr, math.sin(a) * rr
        top.append(bm.verts.new((x, y, depth / 2)))
        bot.append(bm.verts.new((x, y, -depth / 2)))
    bm.faces.new(top)
    bm.faces.new(list(reversed(bot)))
    n = len(top)
    for i in range(n):
        bm.faces.new((top[i], bot[i], bot[(i + 1) % n], top[(i + 1) % n]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new("Star")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("Star", me)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.rotation_euler = rot
    return o


# ------------------------------------------------------------------ lights + camera
def stage(target=(0, 0, 0), dist=6.0, elev=18, azim=-30, lens=50):
    t = Vector(target)
    a, e = math.radians(azim), math.radians(elev)
    pos = t + Vector((math.sin(a) * math.cos(e), -math.cos(a) * math.cos(e), math.sin(e))) * dist
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.lens = lens
    cam = bpy.data.objects.new("Cam", cam_data)
    bpy.context.collection.objects.link(cam)
    cam.location = pos
    d = t - pos
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.camera = cam

    def light(kind, energy, loc, color="#ffffff", size=3):
        ld = bpy.data.lights.new(kind + "L", kind)
        ld.energy = energy
        ld.color = srgb(color)[:3]
        if hasattr(ld, "size"):
            ld.size = size
        lo = bpy.data.objects.new(kind + "L", ld)
        bpy.context.collection.objects.link(lo)
        lo.location = loc
        dd = t - Vector(loc)
        lo.rotation_euler = dd.to_track_quat("-Z", "Y").to_euler()

    light("AREA", 900, pos + Vector((-3, -1, 4)), "#fff4e2", 4)  # key
    light("AREA", 600, t + Vector((4, 4, 3)), "#b8d4ff", 3)  # rim
    light("AREA", 250, t + Vector((0, -6, -2)), "#ffd6f0", 5)  # fill from below


def frame_all(margin=0.86):
    objs = [o for o in bpy.context.scene.objects if o.type == "MESH"]
    lo = Vector((1e9, 1e9, 1e9))
    hi = Vector((-1e9, -1e9, -1e9))
    for o in objs:
        for c in o.bound_box:
            w = o.matrix_world @ Vector(c)
            lo = Vector((min(lo.x, w.x), min(lo.y, w.y), min(lo.z, w.z)))
            hi = Vector((max(hi.x, w.x), max(hi.y, w.y), max(hi.z, w.z)))
    center = (lo + hi) / 2
    radius = (hi - lo).length / 2
    return center, radius * margin


def render(name, elev=18, azim=-28):
    center, r = frame_all()
    dist = r / math.tan(math.radians(19.5))
    stage(center, dist, elev, azim)
    os.makedirs(OUT, exist_ok=True)
    bpy.context.scene.render.filepath = os.path.join(OUT, name + ".png")
    bpy.ops.render.render(write_still=True)
    print("[icon]", name)


# ------------------------------------------------------------------ icons
def icon_coin():
    c = cyl(1.0, 0.28, (0, 0, 0), rot=(math.radians(90), 0, 0))
    finish(c, mat("Gold", "#ffc93c", 0.28, 0.35), bevel=0.06)
    rim = torus(0.86, 0.06, (0, -0.15, 0), rot=(math.radians(90), 0, 0))
    finish(rim, mat("GoldDark", "#e09a1c", 0.3, 0.35), outline=0.0)
    s = star_prism(0.55, 0.24, 0.12, (0, -0.16, 0), rot=(math.radians(90), 0, 0))
    finish(s, mat("GoldLight", "#fff0a0", 0.25, 0.2), outline=0.02, smooth=False)
    for o in (c, rim, s):
        o.rotation_euler.z += math.radians(18)
    render("coin", elev=12, azim=-20)


def icon_gem(color="#5ce1ff", name="gem"):
    top = cone(1.0, 0.55, 0.45, (0, 0, 0.22), verts=8)
    bot = cone(1.0, 0.0, 1.1, (0, 0, -0.55), rot=(math.radians(180), 0, 0), verts=8)
    for o in (top, bot):
        finish(o, mat("Gem" + name, color, 0.12, 0.0, emit=0.4), smooth=False)
    render(name, elev=22, azim=-20)


def spotted_mat(name, base, spot, scale=3.2, size=0.42):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Roughness"].default_value = 0.22
    for k in ("Coat Weight", "Clearcoat"):
        if k in b.inputs:
            b.inputs[k].default_value = 1.0
            break
    tc = nt.nodes.new("ShaderNodeTexCoord")
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = scale
    if "Randomness" in vor.inputs:
        vor.inputs["Randomness"].default_value = 0.85
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = size - 0.02
    ramp.color_ramp.elements[0].color = srgb(spot)
    ramp.color_ramp.elements[1].position = size
    ramp.color_ramp.elements[1].color = srgb(base)
    nt.links.new(tc.outputs["Object"], vor.inputs["Vector"])
    nt.links.new(vor.outputs["Distance"], ramp.inputs[0])
    nt.links.new(ramp.outputs[0], b.inputs["Base Color"])
    return m


def icon_egg(base="#9be36e", spot="#fff08a", name="egg"):
    e = sphere(1.0, (0, 0, 0), scale=(0.82, 0.82, 1.05), seg=64)
    finish(e, spotted_mat("Egg" + name, base, spot))
    render(name, elev=12, azim=-12)


def icon_pet():
    body = sphere(1.0, (0, 0, 0), scale=(1.05, 0.95, 0.9))
    finish(body, mat("Stone", "#9aa0b8", 0.5))
    for side in (-1, 1):
        w = sphere(0.3, (side * 0.36, -0.82, 0.18), scale=(1, 0.6, 1.15), seg=32)
        finish(w, mat("EyeW", "#ffffff", 0.2), outline=0.015)
        p = sphere(0.18, (side * 0.36, -0.98, 0.14), scale=(1, 0.5, 1.15), seg=24)
        finish(p, mat("EyeP", "#1e1830", 0.2), outline=0.0)
        h = sphere(0.06, (side * 0.32 + 0.05, -1.06, 0.26), seg=16)
        finish(h, mat("EyeH", "#ffffff", 0.1, emit=2), outline=0.0)
        f = sphere(0.22, (side * 0.45, -0.25, -0.82), scale=(1, 1.2, 0.6), seg=24)
        finish(f, mat("StoneD", "#7c8098", 0.5), outline=0.02)
    for i, (x, rot, h) in enumerate([(0, 0.15, 0.75), (0.22, -0.55, 0.5), (-0.2, 0.6, 0.45)]):
        c = cone(0.16, 0.0, h, (x, 0.05, 0.9 + h / 2), rot=(0, rot, 0), verts=6)
        finish(c, mat("Sprout", "#7dffc8", 0.15, emit=0.5), outline=0.02, smooth=False)
    render("pet", elev=10, azim=-22)


def icon_arrow():
    shaft = cube((0.7, 0.5, 1.2), (0, 0, -0.4))
    head = cone(1.1, 0.0, 1.1, (0, 0, 0.7), verts=4)
    head.rotation_euler = (0, 0, math.radians(45))
    head.scale = (1, 0.45, 1)
    for o in (shaft, head):
        finish(o, mat("Green", "#5ee07a", 0.3), bevel=0.05, smooth=False)
    for p in [(0.9, -0.2, 0.9), (-0.95, -0.2, 0.2), (0.8, -0.2, -0.6)]:
        s = star_prism(0.22, 0.09, 0.06, p, rot=(math.radians(90), 0, 0), points=4)
        finish(s, mat("Spark", "#fff07a", 0.2, emit=1.5), outline=0.015, smooth=False)
    render("upgrade", elev=10, azim=-25)


def icon_bag():
    b = sphere(1.0, (0, 0, -0.1), scale=(1.0, 0.8, 0.95))
    finish(b, mat("Leather", "#c98a52", 0.6))
    neck = cyl(0.42, 0.35, (0, 0, 0.9))
    finish(neck, mat("Leather", "#c98a52", 0.6))
    tie = torus(0.44, 0.08, (0, 0, 0.8))
    finish(tie, mat("Rope", "#6a4428", 0.7), outline=0.015)
    flap = sphere(0.5, (0, 0, 1.12), scale=(1, 1, 0.45))
    finish(flap, mat("LeatherL", "#dba06a", 0.6))
    gem = cone(0.28, 0.0, 0.5, (0.0, -0.82, -0.05), rot=(math.radians(90), 0, 0), verts=6)
    finish(gem, mat("GemB", "#5ce1ff", 0.1, emit=0.6), outline=0.015, smooth=False)
    render("bag", elev=12, azim=-20)


def icon_island():
    top = cyl(1.2, 0.35, (0, 0, 0))
    finish(top, mat("Grass", "#6fd25a", 0.6), bevel=0.08)
    rock = cone(1.15, 0.1, 1.4, (0, 0, -0.85), rot=(math.radians(180), 0, 0), verts=9)
    finish(rock, mat("Rock", "#b98b66", 0.8), smooth=False)
    trunk = cyl(0.12, 0.8, (0.35, 0.1, 0.55), verts=12)
    finish(trunk, mat("Wood", "#8a5a3a", 0.7), outline=0.02)
    for p, s in [((0.35, 0.1, 1.15), 0.5), ((0.65, 0.0, 0.95), 0.35), ((0.08, 0.15, 0.98), 0.36)]:
        lf = sphere(s, p, seg=32)
        finish(lf, mat("Leaf", "#86e06a", 0.5), outline=0.025)
    g = cone(0.18, 0.0, 0.5, (-0.55, -0.3, 0.42), verts=6)
    finish(g, mat("GemP", "#ff8ad8", 0.1, emit=0.8), outline=0.015, smooth=False)
    render("island", elev=20, azim=-30)


def icon_swirl():
    ring = torus(1.0, 0.2, (0, 0, 0), rot=(math.radians(90), 0, 0))
    finish(ring, mat("Purple", "#9a6bff", 0.25, emit=0.3))
    inner = torus(0.62, 0.11, (0, 0, 0), rot=(math.radians(90), 0, math.radians(30)))
    finish(inner, mat("Pink", "#ff86d9", 0.2, emit=0.6), outline=0.02)
    core = sphere(0.32, (0, 0, 0))
    finish(core, mat("Core", "#a8f4ff", 0.1, emit=1.5), outline=0.02)
    for i in range(6):
        a = i / 6 * math.pi * 2
        s = sphere(0.09, (math.cos(a) * 1.35, 0, math.sin(a) * 1.35), seg=16)
        finish(s, mat("Spark2", "#fff07a", 0.2, emit=1.5), outline=0.0)
    render("rebirth", elev=6, azim=-15)


def icon_gear():
    g = cyl(0.85, 0.35, (0, 0, 0), rot=(math.radians(90), 0, 0), verts=48)
    finish(g, mat("Steel", "#c8cde0", 0.35, 0.3), bevel=0.04)
    for i in range(8):
        a = i / 8 * math.pi * 2
        t = cube((0.38, 0.35, 0.4), (math.cos(a) * 0.95, 0, math.sin(a) * 0.95), rot=(0, -a, 0))
        finish(t, mat("Steel", "#c8cde0", 0.35, 0.3), bevel=0.04, smooth=False)
    hole = cyl(0.3, 0.4, (0, -0.02, 0), rot=(math.radians(90), 0, 0))
    finish(hole, mat("SteelD", "#6c7290", 0.4), outline=0.0)
    render("settings", elev=8, azim=-18)


def icon_home():
    base = cube((1.5, 1.2, 1.0), (0, 0, -0.3))
    finish(base, mat("Wall", "#fff1d6", 0.5), bevel=0.04, smooth=False)
    roof = cone(1.25, 0.0, 0.9, (0, 0, 0.62), verts=4)
    roof.rotation_euler = (0, 0, math.radians(45))
    roof.scale = (1.15, 0.95, 1)
    finish(roof, mat("Roof", "#ff6a7a", 0.4), bevel=0.03, smooth=False)
    door = cube((0.4, 0.1, 0.6), (0.2, -0.62, -0.5))
    finish(door, mat("Door", "#8a5a3a", 0.6), outline=0.015, smooth=False)
    win = cube((0.32, 0.1, 0.3), (-0.42, -0.62, -0.2))
    finish(win, mat("Win", "#9ae6ff", 0.1, emit=0.8), outline=0.015, smooth=False)
    render("home", elev=14, azim=-25)


def icon_pick():
    handle = cyl(0.09, 2.2, (0, 0, 0), rot=(0, math.radians(35), 0), verts=16)
    finish(handle, mat("Wood", "#8a5a3a", 0.6), outline=0.025)
    head = cyl(0.14, 1.8, (0.62, 0, 0.88), rot=(0, math.radians(35 + 90), 0), verts=16)
    head.scale = (1, 1.4, 1)
    finish(head, mat("Crys", "#6ee6ff", 0.15, emit=0.6), outline=0.025)
    gem = sphere(0.2, (0.62, 0, 0.88), seg=24)
    finish(gem, mat("Pinkg", "#ff86d9", 0.1, emit=1.2), outline=0.02)
    render("auto", elev=8, azim=-12)


def icon_star():
    s = star_prism(1.0, 0.45, 0.35, (0, 0, 0), rot=(math.radians(90), 0, 0))
    finish(s, mat("StarP", "#a77bff", 0.3), bevel=0.05, smooth=False)
    render("star", elev=8, azim=-14)


def icon_lock():
    body = cube((1.2, 0.6, 1.0), (0, 0, -0.3))
    finish(body, mat("LockG", "#ffc93c", 0.3, 0.3), bevel=0.1, smooth=False)
    shackle = torus(0.42, 0.11, (0, 0, 0.3), rot=(math.radians(90), 0, 0))
    finish(shackle, mat("SteelL", "#c8cde0", 0.3, 0.4))
    hole = cyl(0.12, 0.2, (0, -0.32, -0.25), rot=(math.radians(90), 0, 0), verts=16)
    finish(hole, mat("Hole", "#3a2a1a", 0.6), outline=0.0)
    render("lock", elev=10, azim=-18)


def icon_scroll():
    paper = cube((1.4, 0.08, 1.6), (0, 0, 0))
    finish(paper, mat("Paper", "#fff1d0", 0.6), bevel=0.02, smooth=False)
    for z in (0.85, -0.85):
        r = cyl(0.16, 1.6, (0, 0, z), rot=(0, math.radians(90), 0), verts=24)
        finish(r, mat("Roll", "#e8c88a", 0.5), outline=0.02)
    for i, z in enumerate((0.4, 0.1, -0.2, -0.5)):
        ln = cube((0.9 - (i % 2) * 0.25, 0.1, 0.08), (-0.1, -0.06, z))
        finish(ln, mat("Ink", "#b48a5a", 0.6), outline=0.0, smooth=False)
    render("quest", elev=10, azim=-18)


EGGS = {
    "egg_Starter": ("#fff6e4", "#5cc94a"),
    "egg_Meadow": ("#7fdc4e", "#fff27a"),
    "egg_Crystal": ("#f2f6ff", "#3f9cff"),
    "egg_Void": ("#3a1f78", "#ff4fd8"),
    "egg_Rift": ("#ff6fc6", "#5ff0ff"),
    "egg_RareRift": ("#ffc42e", "#ff4f9a"),
}


def make_egg_icon(name):
    base, spot = EGGS[name]
    return lambda: icon_egg(base, spot, name)


ICONS = {
    "coin": icon_coin,
    "gem": icon_gem,
    "egg": icon_egg,
    "pet": icon_pet,
    "upgrade": icon_arrow,
    "bag": icon_bag,
    "island": icon_island,
    "rebirth": icon_swirl,
    "settings": icon_gear,
    "home": icon_home,
    "auto": icon_pick,
    "star": icon_star,
    "lock": icon_lock,
    "quest": icon_scroll,
}
for _n in EGGS:
    ICONS[_n] = make_egg_icon(_n)

if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    for name, fn in ICONS.items():
        if argv and name not in argv:
            continue
        reset()
        _mats.clear()
        fn()
