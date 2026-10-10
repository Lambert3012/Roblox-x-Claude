# Rift Rush hero-prop kit: smooth, beveled stylized meshes (sell portal, rift gate, pick, gem, coin orbit).
# Every object name ends with a material tag (_Gold, _Gold2, _Stone, _Stone2, _Crystal, _Gem, _Glow,
# _Wood, _Grip, _Dark, _Tunnel1.._Tunnel7, _Accent); Studio colors them by tag (tools/world/LoadKits.luau).
# Headless:  blender -b --factory-startup --python tools/blender/rift_kit.py [-- AssetName ...]
import math
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "exports")
sys.path.insert(0, r"C:\Projekte\ModelArchive\tools")
from export_for_roblox import export  # noqa: E402


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def active():
    return bpy.context.active_object


def smooth(o, bevel=0.0, segments=3, subdiv=0, angle=None):
    if bevel > 0:
        b = o.modifiers.new("Bevel", "BEVEL")
        b.width = bevel
        b.segments = segments
        b.limit_method = "ANGLE"
    if subdiv > 0:
        s = o.modifiers.new("Sub", "SUBSURF")
        s.levels = subdiv
        s.render_levels = subdiv
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def tag(o, name):
    o.name = name
    o.data.name = name
    return o


def cyl(r, depth, loc, rot=(0, 0, 0), verts=48, r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc, rotation=rot, vertices=verts)
    else:
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot, vertices=verts)
    return active()


def torus(R, r, loc, rot=(0, 0, 0), seg=72, mseg=18):
    bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=loc, rotation=rot, major_segments=seg, minor_segments=mseg)
    return active()


def sphere(r, loc, scale=(1, 1, 1), seg=32):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=seg // 2)
    o = active()
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    return o


def gem(r, loc, rot=(0, 0, 0), stretch=1.4):
    bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=0, depth=r * stretch, location=(loc[0], loc[1], loc[2] + r * stretch / 2), rotation=rot, vertices=6)
    a = active()
    bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=0, depth=r * stretch * 0.8, location=(loc[0], loc[1], loc[2] - r * stretch * 0.4), rotation=(rot[0] + math.pi, rot[1], rot[2]), vertices=6)
    b = active()
    join([a, b])
    return a


def join(objs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    return objs[0]


def apply_all(o):
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    for m in list(o.modifiers):
        try:
            bpy.ops.object.modifier_apply(modifier=m.name)
        except RuntimeError:
            pass


def tube(points, radii, name, seg=12):
    """Smooth tapered tube along a poly-bezier path (used for horns, handles)."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = 1.0
    cu.bevel_resolution = 6
    cu.resolution_u = seg
    cu.use_fill_caps = True
    sp = cu.splines.new("BEZIER")
    sp.bezier_points.add(len(points) - 1)
    for i, (p, r) in enumerate(zip(points, radii)):
        bp = sp.bezier_points[i]
        bp.co = p
        bp.handle_left_type = "AUTO"
        bp.handle_right_type = "AUTO"
        bp.radius = r
    o = bpy.data.objects.new(name, cu)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.ops.object.convert(target="MESH")
    o = active()
    for p in o.data.polygons:
        p.use_smooth = True
    return o


def finalize(groups):
    """groups: {tag: [objects]} -> one joined, modifier-applied object per tag."""
    out = []
    for name, objs in groups.items():
        objs = [o for o in objs if o]
        if not objs:
            continue
        for o in objs:
            apply_all(o)
        j = join(objs) if len(objs) > 1 else objs[0]
        for p in j.data.polygons:
            p.use_smooth = True
        tag(j, name)
        out.append(j)
    return out


def save(asset):
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in bpy.context.scene.objects:
        if o.type == "MESH":
            o.select_set(True)
    res = export(os.path.join(OUT, asset + ".fbx"))
    print("[kit]", asset, res)


# ----------------------------------------------------------------------------- assets

def asset_sell_portal():
    g = {"Portal_Stone": [], "Portal_Stone2": [], "Portal_Gold": [], "Portal_Gold2": [], "Portal_Gem": []}
    # stepped round base
    g["Portal_Stone"].append(smooth(cyl(7.6, 0.9, (0, 0, 0.45)), bevel=0.3))
    g["Portal_Stone2"].append(smooth(cyl(6.4, 0.7, (0, 0, 1.25)), bevel=0.25))
    g["Portal_Gold"].append(smooth(torus(7.55, 0.2, (0, 0, 0.9))))
    g["Portal_Gold"].append(smooth(torus(6.35, 0.16, (0, 0, 1.6))))
    cz = 8.3
    # main ring + inner rim
    g["Portal_Gold"].append(smooth(torus(5.0, 0.85, (0, 0, cz), rot=(math.pi / 2, 0, 0), seg=96, mseg=24)))
    g["Portal_Gold2"].append(smooth(torus(4.15, 0.28, (0, -0.15, cz), rot=(math.pi / 2, 0, 0), seg=96)))
    g["Portal_Gold2"].append(smooth(torus(5.85, 0.22, (0, 0.1, cz), rot=(math.pi / 2, 0, 0), seg=96)))
    # coin studs on the ring front
    for i in range(12):
        a = i / 12 * math.pi * 2
        x, z = math.cos(a) * 5.0, cz + math.sin(a) * 5.0
        g["Portal_Gold2"].append(smooth(cyl(0.42, 0.3, (x, -0.85, z), rot=(math.pi / 2, 0, 0), verts=24), bevel=0.08))
    # gems at the diagonals
    for a in (45, 135, 225, 315):
        r = math.radians(a)
        g["Portal_Gem"].append(gem(0.55, (math.cos(r) * 5.0, -0.9, cz + math.sin(r) * 5.0 - 0.35), rot=(math.pi / 2, 0, 0)))
    # curved side supports from base to ring
    for side in (-1, 1):
        pts = [Vector((side * 5.2, 0, 1.5)), Vector((side * 6.6, 0, 4.0)), Vector((side * 5.9, 0, 7.2))]
        g["Portal_Stone2"].append(tube(pts, [1.0, 0.85, 0.7], "Sup"))
        g["Portal_Gold"].append(smooth(sphere(0.75, (side * 6.0, 0, 1.6))))
    # crest: big coin with star on top, flanked by wings of gold
    g["Portal_Gold"].append(smooth(cyl(1.55, 0.55, (0, 0, cz + 6.6), rot=(math.pi / 2, 0, 0), verts=48), bevel=0.15))
    g["Portal_Gold2"].append(smooth(torus(1.35, 0.12, (0, -0.3, cz + 6.6), rot=(math.pi / 2, 0, 0))))
    for side in (-1, 1):
        pts = [Vector((side * 1.3, 0, cz + 6.3)), Vector((side * 2.8, 0, cz + 7.1)), Vector((side * 3.9, 0, cz + 6.2))]
        g["Portal_Gold"].append(tube(pts, [0.45, 0.4, 0.12], "Wing"))
    g["Portal_Gem"].append(gem(0.55, (0, -0.45, cz + 6.3), rot=(math.pi / 2, 0, 0)))
    finalize(g)
    save("SellPortal")


def asset_coin_orbit():
    g = {"Orbit_Gold": [], "Orbit_Gold2": []}
    g["Orbit_Gold2"].append(smooth(torus(6.9, 0.08, (0, 0, 0), rot=(math.pi / 2, 0, 0), seg=96, mseg=8)))
    for i in range(8):
        a = i / 8 * math.pi * 2
        g["Orbit_Gold"].append(smooth(cyl(0.55, 0.16, (math.cos(a) * 6.9, 0, math.sin(a) * 6.9), rot=(math.pi / 2, 0, 0), verts=24), bevel=0.05))
    finalize(g)
    save("CoinOrbit")


def asset_rift_gate():
    g = {"Gate_Stone": [], "Gate_Stone2": [], "Gate_Horn": [], "Gate_Gold": [], "Gate_Crystal": [], "Gate_Glow": []}
    for k in range(7):
        g[f"Gate_Tunnel{k + 1}"] = []
    R = 7.0
    # dais
    g["Gate_Stone"].append(smooth(cyl(R * 1.75, 0.8, (0, 0, 0.4), verts=64), bevel=0.3))
    g["Gate_Stone2"].append(smooth(cyl(R * 1.45, 0.8, (0, 0, 1.15), verts=64), bevel=0.3))
    g["Gate_Stone"].append(smooth(cyl(R * 1.2, 0.7, (0, 0, 1.85), verts=64), bevel=0.25))
    g["Gate_Glow"].append(smooth(torus(R * 1.33, 0.12, (0, 0, 1.58), seg=96, mseg=8)))
    cz = R + 2.6
    # crescent horns
    for side in (-1, 1):
        pts = [Vector((side * (R + 3.4), 0, 1.6)), Vector((side * (R + 7.4), 0, cz)), Vector((side * (R + 3.2), 0, cz + R + 1.6)), Vector((-side * 1.6, 0, 2 * R + 7.2))]
        g["Gate_Horn"].append(tube(pts, [1.9, 1.5, 0.95, 0.12], "Horn", seg=18))
        for t, (x, z) in enumerate([(R + 6.0, cz - 3.2), (R + 6.3, cz + 2.0), (R + 3.6, cz + R - 0.2)]):
            g["Gate_Gold"].append(smooth(torus(1.55 - t * 0.28, 0.24, (side * x, 0, z), rot=(0, math.radians(90 - side * (20 + t * 30)), 0), seg=32, mseg=10)))
            g["Gate_Crystal"].append(gem(0.5 - t * 0.06, (side * (x + 1.7), 0, z + 0.4), rot=(0, side * math.radians(-60 + t * 25), 0), stretch=2.6))
        # brazier
        bx, by = side * (R + 6.6), -R * 0.6
        g["Gate_Stone2"].append(smooth(cyl(0.95, 4.2, (bx, by, 2.1), verts=32, r2=0.75), bevel=0.15))
        g["Gate_Gold"].append(smooth(cyl(1.5, 0.7, (bx, by, 4.5), verts=32, r2=1.9), bevel=0.15))
    # tunnel rings receding into the portal (+y is "behind")
    for k in range(7):
        rr = R * (1.02 - k * 0.075)
        g[f"Gate_Tunnel{k + 1}"].append(smooth(torus(rr, 0.42, (0, k * 0.85, cz), rot=(math.pi / 2, 0, 0), seg=80, mseg=12)))
    finalize(g)
    save("RiftGate")


def asset_pick():
    g = {"Pick_Wood": [], "Pick_Grip": [], "Pick_Gold": [], "Pick_Crystal": [], "Pick_Gem": []}
    # gently curved handle along +Z (tool grip at the bottom)
    g["Pick_Wood"].append(tube([Vector((0, 0, 0)), Vector((0.06, 0, 1.6)), Vector((0, 0, 3.2))], [0.17, 0.16, 0.15], "Handle"))
    for k in range(5):
        g["Pick_Grip"].append(smooth(torus(0.2, 0.06, (0, 0, 0.25 + k * 0.17), rot=(0.25, 0, 0), seg=24, mseg=8)))
    g["Pick_Gold"].append(smooth(sphere(0.24, (0, 0, -0.05))))
    # head collar
    g["Pick_Gold"].append(smooth(cyl(0.3, 0.55, (0, 0, 3.15), verts=24), bevel=0.06))
    # curved double pick head (crystal), tapering to points
    pts = [Vector((-1.75, 0, 2.75)), Vector((-0.9, 0, 3.3)), Vector((0, 0, 3.45)), Vector((0.9, 0, 3.3)), Vector((1.75, 0, 2.75))]
    g["Pick_Crystal"].append(tube(pts, [0.04, 0.24, 0.32, 0.24, 0.04], "Head", seg=14))
    g["Pick_Gem"].append(smooth(sphere(0.26, (0, -0.3, 3.4))))
    g["Pick_Gold"].append(smooth(torus(0.3, 0.06, (0, -0.28, 3.4), rot=(math.pi / 2, 0, 0), seg=24, mseg=8)))
    finalize(g)
    save("RiftPick")


def asset_gem():
    g = {"Gem_Crystal": [gem(1.0, (0, 0, 0), stretch=1.5)]}
    finalize(g)
    save("Gem")


ASSETS = {
    "SellPortal": asset_sell_portal,
    "CoinOrbit": asset_coin_orbit,
    "RiftGate": asset_rift_gate,
    "RiftPick": asset_pick,
    "Gem": asset_gem,
}

if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    for name, fn in ASSETS.items():
        if argv and name not in argv:
            continue
        reset()
        fn()
