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


def asset_pick2():
    g = {"Pick_Wood": [], "Pick_Grip": [], "Pick_Gold": [], "Pick_Crystal": [], "Pick_Gem": [], "Pick_Dark": []}
    # handle: slightly tapered, gently curved
    g["Pick_Wood"].append(tube([Vector((0, 0, 0)), Vector((0.08, 0, 2.0)), Vector((0, 0, 4.1))], [0.2, 0.19, 0.17], "Handle"))
    # leather wrap: a spiral of small tori around the lower handle
    for k in range(9):
        g["Pick_Grip"].append(smooth(torus(0.23, 0.065, (0.01 * k, 0, 0.35 + k * 0.17), rot=(0.3, 0, k * 0.4), seg=24, mseg=8)))
    # pommel: gold cap + gem
    g["Pick_Gold"].append(smooth(cyl(0.3, 0.3, (0, 0, -0.05), verts=24), bevel=0.08))
    g["Pick_Gem"].append(gem(0.2, (0, 0, -0.35), rot=(math.pi, 0, 0), stretch=1.8))
    # head mount: gold block with side spikes and a socket
    g["Pick_Gold"].append(box((0.95, 0.75, 0.9), (0, 0, 4.05), bevel=0.18))
    g["Pick_Dark"].append(box((0.6, 0.8, 0.95), (0, 0, 4.05), bevel=0.12))
    for side in (-1, 1):
        g["Pick_Gold"].append(smooth(cyl(0.16, 0.6, (0, side * 0.5, 4.05), rot=(math.pi / 2, 0, 0), verts=12, r2=0.02)))
    # twin crystal blades: chains of faceted crystals curving down to sharp tips
    for side in (-1, 1):
        prev = Vector((side * 0.45, 0, 4.15))
        for k in range(4):
            t = (k + 1) / 4
            p = Vector((side * (0.45 + 1.9 * t), 0, 4.15 + math.sin(t * math.pi) * 0.45 - t * t * 0.9))
            d = (p - prev)
            r = 0.34 * (1 - t * 0.7)
            bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r * 0.55, depth=d.length * 1.15, location=(prev + p) / 2, vertices=6)
            seg = active()
            seg.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
            sb = seg.modifiers.new("Bevel", "BEVEL")
            sb.width = r * 0.15
            sb.segments = 2
            g["Pick_Crystal"].append(seg)
            prev = p
        tip_dir = Vector((side * 0.6, 0, -0.8)).normalized()
        bpy.ops.mesh.primitive_cone_add(radius1=0.12, radius2=0.0, depth=0.7, location=prev + tip_dir * 0.3, vertices=6)
        tip = active()
        tip.rotation_euler = tip_dir.to_track_quat("Z", "Y").to_euler()
        g["Pick_Crystal"].append(tip)
    # glowing core gem on the front of the mount
    g["Pick_Gem"].append(gem(0.28, (0, -0.5, 4.0), rot=(math.pi / 2, 0, 0), stretch=1.6))
    finalize(g)
    save("RiftPick")


def asset_gem():
    g = {"Gem_Crystal": [gem(1.0, (0, 0, 0), stretch=1.5)]}
    finalize(g)
    save("Gem")


def box(size, loc, rot=(0, 0, 0), bevel=0.12):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    o = active()
    o.scale = size
    bpy.ops.object.transform_apply(scale=True)
    return smooth(o, bevel=bevel, segments=3)


def dome(r, loc, thickness=0.12):
    import bmesh as _bm

    bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=48, ring_count=24)
    d = active()
    bm = _bm.new()
    bm.from_mesh(d.data)
    _bm.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.01], context="VERTS")
    bm.to_mesh(d.data)
    bm.free()
    sol = d.modifiers.new("Thick", "SOLIDIFY")
    sol.thickness = thickness
    return smooth(d)


def star_plate(r_out, r_in, z, thickness):
    import bmesh as _bm

    bm = _bm.new()
    pts = []
    for i in range(8):
        a = math.pi / 2 + i * math.pi / 4
        r = r_out if i % 2 == 0 else r_in
        pts.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r, z)))
    bm.faces.new(pts)
    me = bpy.data.meshes.new("Star")
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new("Star", me)
    bpy.context.collection.objects.link(o)
    sol = o.modifiers.new("Thick", "SOLIDIFY")
    sol.thickness = thickness
    return smooth(o, bevel=0.04)


def asset_extractor():
    g = {"Ext_Stone": [], "Ext_Stone2": [], "Ext_Gold": [], "Ext_Dark": [], "Ext_Glass": []}
    g["Ext_Stone"].append(smooth(cyl(4.4, 0.9, (0, 0, 0.45)), bevel=0.3))
    g["Ext_Stone2"].append(smooth(cyl(3.6, 0.6, (0, 0, 1.2)), bevel=0.2))
    g["Ext_Gold"].append(smooth(torus(4.35, 0.16, (0, 0, 0.9))))
    for i in range(3):
        a = i / 3 * math.pi * 2 + math.pi / 6
        pts = [Vector((math.cos(a) * 3.3, math.sin(a) * 3.3, 1.4)), Vector((math.cos(a) * 3.6, math.sin(a) * 3.6, 4.5)), Vector((math.cos(a) * 1.2, math.sin(a) * 1.2, 7.4))]
        g["Ext_Dark"].append(tube(pts, [0.42, 0.34, 0.3], "Leg"))
        g["Ext_Gold"].append(smooth(sphere(0.5, (math.cos(a) * 3.3, math.sin(a) * 3.3, 1.5))))
    g["Ext_Gold"].append(smooth(cyl(1.5, 0.8, (0, 0, 7.6), verts=32), bevel=0.2))
    g["Ext_Dark"].append(smooth(sphere(1.0, (0, 0, 8.3), scale=(1, 1, 0.7))))
    g["Ext_Glass"].append(smooth(cyl(1.1, 2.6, (2.6, -2.2, 2.8), verts=32), bevel=0.3))
    g["Ext_Gold"].append(smooth(torus(1.12, 0.12, (2.6, -2.2, 1.55), seg=32, mseg=8)))
    g["Ext_Gold"].append(smooth(torus(1.12, 0.12, (2.6, -2.2, 4.05), seg=32, mseg=8)))
    finalize(g)
    save("Extractor")


def asset_drill():
    g = {"Drill_Crystal": []}
    for i in range(3):
        bpy.ops.mesh.primitive_cone_add(radius1=0.9, radius2=0.0, depth=4.6, location=(0, 0, 2.3), rotation=(0, 0, i * 2.094), vertices=3)
        o = active()
        sm = o.modifiers.new("Twist", "SIMPLE_DEFORM")
        sm.deform_method = "TWIST"
        sm.angle = math.radians(220)
        g["Drill_Crystal"].append(smooth(o, subdiv=1))
    finalize(g)
    save("ExtractorDrill")


def asset_construction():
    g = {"Site_Wood": [], "Site_Wood2": [], "Site_Gold": [], "Site_Stone": []}
    g["Site_Stone"].append(smooth(cyl(4.2, 0.6, (0, 0, 0.3)), bevel=0.25))
    for x in (-2.6, 2.6):
        for y in (-2.6, 2.6):
            g["Site_Wood"].append(box((0.5, 0.5, 5.2), (x, y, 3.2), bevel=0.1))
    for z in (2.0, 5.5):
        for y in (-2.6, 2.6):
            g["Site_Wood2"].append(box((5.8, 0.38, 0.38), (0, y, z), bevel=0.08))
        for x in (-2.6, 2.6):
            g["Site_Wood2"].append(box((0.38, 5.8, 0.38), (x, 0, z), bevel=0.08))
    g["Site_Wood2"].append(box((0.3, 0.3, 7.2), (0, -2.6, 3.8), rot=(0, 0.72, 0), bevel=0.06))
    g["Site_Wood"].append(box((0.35, 0.35, 3.2), (0, -4.0, 1.9), bevel=0.08))
    g["Site_Wood2"].append(box((3.4, 0.3, 1.8), (0, -4.15, 3.6), bevel=0.15))
    g["Site_Gold"].append(box((3.6, 0.22, 0.2), (0, -4.3, 4.45), bevel=0.06))
    g["Site_Gold"].append(box((3.6, 0.22, 0.2), (0, -4.3, 2.75), bevel=0.06))
    finalize(g)
    save("ConstructionSite")


def asset_incubator():
    g = {"Inc_Stone": [], "Inc_Stone2": [], "Inc_Gold": [], "Inc_Glass": [], "Inc_Glow": []}
    g["Inc_Stone"].append(smooth(cyl(4.6, 1.0, (0, 0, 0.5)), bevel=0.35))
    g["Inc_Stone2"].append(smooth(cyl(3.8, 0.7, (0, 0, 1.35)), bevel=0.25))
    g["Inc_Glow"].append(smooth(torus(3.7, 0.14, (0, 0, 1.72), seg=64, mseg=8)))
    g["Inc_Gold"].append(smooth(torus(1.6, 0.42, (0, 0, 2.0), seg=48, mseg=14)))
    g["Inc_Glass"].append(dome(3.4, (0, 0, 1.7)))
    for rot in (0, math.pi / 2):
        g["Inc_Gold"].append(smooth(torus(3.55, 0.16, (0, 0, 1.7), rot=(math.pi / 2, 0, rot), seg=64, mseg=10)))
    g["Inc_Gold"].append(smooth(sphere(0.55, (0, 0, 5.25))))
    finalize(g)
    save("Incubator")


def asset_upgrade_station():
    g = {"Upg_Stone": [], "Upg_Wood": [], "Upg_Dark": [], "Upg_Gold": []}
    g["Upg_Stone"].append(smooth(cyl(3.4, 0.8, (0, 0, 0.4)), bevel=0.3))
    g["Upg_Wood"].append(box((6.2, 3.0, 0.5), (0, 0, 3.0), bevel=0.2))
    for x in (-2.5, 2.5):
        for y in (-1.1, 1.1):
            g["Upg_Wood"].append(box((0.45, 0.45, 2.4), (x, y, 1.7), bevel=0.1))
    g["Upg_Dark"].append(box((1.4, 0.9, 0.5), (-1.3, 0, 3.5), bevel=0.15))
    g["Upg_Dark"].append(box((2.4, 1.0, 0.5), (-1.3, 0, 4.0), bevel=0.2))
    g["Upg_Dark"].append(smooth(cyl(0.45, 1.4, (-0.05, 0, 4.0), rot=(0, math.pi / 2, 0), verts=24, r2=0.05)))
    for i in range(8):
        a = i / 8 * math.pi * 2
        g["Upg_Gold"].append(box((0.4, 0.4, 0.3), (1.5 + math.cos(a) * 0.95, 0.1 + math.sin(a) * 0.95, 3.42), rot=(0, 0, a), bevel=0.05))
    g["Upg_Gold"].append(smooth(cyl(0.9, 0.3, (1.5, 0.1, 3.42), verts=16), bevel=0.05))
    pts = [Vector((-2.8, 1.4, 3.2)), Vector((0, 1.4, 6.6)), Vector((2.8, 1.4, 3.2))]
    g["Upg_Gold"].append(tube(pts, [0.22, 0.22, 0.22], "Arch"))
    finalize(g)
    save("UpgradeStation")


def asset_beacon():
    g = {"Bea_Stone": [], "Bea_Stone2": [], "Bea_Gold": []}
    g["Bea_Stone"].append(smooth(cyl(2.2, 0.8, (0, 0, 0.4)), bevel=0.25))
    g["Bea_Stone2"].append(smooth(cyl(1.0, 9.0, (0, 0, 5.2), verts=32, r2=0.65), bevel=0.2))
    for z in (2.4, 6.0, 9.4):
        g["Bea_Gold"].append(smooth(torus(1.0 - (z - 2.4) * 0.045, 0.16, (0, 0, z), seg=40, mseg=10)))
    for i in range(4):
        a = i / 4 * math.pi * 2
        pts = [Vector((math.cos(a) * 0.6, math.sin(a) * 0.6, 9.6)), Vector((math.cos(a) * 1.3, math.sin(a) * 1.3, 10.6)), Vector((math.cos(a) * 0.7, math.sin(a) * 0.7, 11.8))]
        g["Bea_Gold"].append(tube(pts, [0.16, 0.14, 0.05], "Prong"))
    finalize(g)
    save("Beacon")


def asset_pedestal():
    g = {"Ped_Stone": [], "Ped_Gold": [], "Ped_Accent": []}
    g["Ped_Stone"].append(smooth(cyl(2.4, 0.6, (0, 0, 0.3)), bevel=0.2))
    g["Ped_Stone"].append(smooth(cyl(1.6, 1.4, (0, 0, 1.2), r2=1.9), bevel=0.15))
    g["Ped_Gold"].append(smooth(torus(1.95, 0.12, (0, 0, 1.9), seg=48, mseg=8)))
    g["Ped_Accent"].append(smooth(cyl(1.75, 0.35, (0, 0, 2.05)), bevel=0.15))
    finalize(g)
    save("Pedestal")


def asset_spawn():
    g = {"Spawn_Stone": [], "Spawn_Stone2": [], "Spawn_Accent": [], "Spawn_Gold": []}
    g["Spawn_Stone2"].append(smooth(cyl(9.0, 0.5, (0, 0, 0.25), verts=72), bevel=0.2))
    g["Spawn_Accent"].append(smooth(cyl(7.4, 0.55, (0, 0, 0.32), verts=72), bevel=0.15))
    g["Spawn_Stone"].append(smooth(cyl(5.8, 0.6, (0, 0, 0.36), verts=72), bevel=0.15))
    g["Spawn_Gold"].append(smooth(torus(5.9, 0.12, (0, 0, 0.66), seg=96, mseg=8)))
    g["Spawn_Gold"].append(star_plate(4.6, 1.3, 0.62, 0.16))
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        x, y = math.cos(a) * 8.0, math.sin(a) * 8.0
        g["Spawn_Stone"].append(smooth(cyl(0.45, 2.6, (x, y, 1.6), verts=24, r2=0.35), bevel=0.1))
        g["Spawn_Gold"].append(smooth(torus(0.42, 0.1, (x, y, 2.9), seg=24, mseg=8)))
    finalize(g)
    save("SpawnPlaza")


def asset_lamp():
    g = {"Lamp_Wood": [], "Lamp_Dark": [], "Lamp_Glass": [], "Lamp_Stone": []}
    g["Lamp_Stone"].append(smooth(cyl(0.7, 0.5, (0, 0, 0.25), verts=24), bevel=0.12))
    g["Lamp_Wood"].append(tube([Vector((0, 0, 0.3)), Vector((0.1, 0, 4.0)), Vector((0, 0, 7.4))], [0.26, 0.24, 0.22], "Post"))
    g["Lamp_Dark"].append(tube([Vector((0, 0, 7.2)), Vector((0.9, 0, 8.0)), Vector((2.0, 0, 7.6))], [0.1, 0.1, 0.08], "Arm"))
    g["Lamp_Dark"].append(smooth(cyl(0.65, 0.35, (2.0, 0, 7.0), verts=6, r2=0.2), bevel=0.05))
    g["Lamp_Glass"].append(smooth(cyl(0.48, 1.0, (2.0, 0, 6.3), verts=6), bevel=0.05))
    g["Lamp_Dark"].append(smooth(cyl(0.55, 0.18, (2.0, 0, 5.75), verts=6), bevel=0.04))
    finalize(g)
    save("Lamp")


def crystal_spire(r, h, loc, tilt=(0, 0)):
    """Hexagonal crystal with a faceted pointed tip, leaning by tilt (radians around X, Y)."""
    bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=h, location=(0, 0, h / 2), vertices=6)
    body = active()
    bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=0, depth=r * 1.8, location=(0, 0, h + r * 0.9), vertices=6)
    tip = active()
    o = join([body, tip])
    bpy.ops.object.select_all(action="DESELECT")
    o.select_set(True)
    bpy.context.view_layer.objects.active = o
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.remove_doubles(threshold=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")
    # pivot at the base so leaning rotates around the foot, not the middle
    bpy.context.scene.cursor.location = (0, 0, 0)
    bpy.ops.object.origin_set(type="ORIGIN_CURSOR")
    o.rotation_euler = (tilt[0], tilt[1], 0)
    o.location = loc
    bv = o.modifiers.new("Bevel", "BEVEL")
    bv.width = r * 0.12
    bv.segments = 2
    bv.limit_method = "ANGLE"
    return o


def asset_crystal(name, big):
    import random

    rnd = random.Random(11 if big else 5)
    g = {"Cry_Crystal": [], "Cry_Core": [], "Cry_Rock": []}
    s = 1.7 if big else 1.0
    # rock base: squashed lumpy stones
    for i in range(4 if big else 3):
        a = i / (4 if big else 3) * math.pi * 2 + rnd.uniform(-0.4, 0.4)
        r = rnd.uniform(1.0, 1.5) * s
        st = sphere(r, (math.cos(a) * 1.0 * s, math.sin(a) * 1.0 * s, r * 0.15), scale=(1.2, 1.0, 0.55), seg=16)
        st.rotation_euler = (rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), a)
        g["Cry_Rock"].append(smooth(st, subdiv=1))
    # main spire + leaning side spires
    g["Cry_Crystal"].append(crystal_spire(0.75 * s, 4.2 * s, (0, 0, 0.4 * s), (rnd.uniform(-0.08, 0.08), rnd.uniform(-0.08, 0.08))))
    n = 6 if big else 4
    for i in range(n):
        a = i / n * math.pi * 2 + rnd.uniform(-0.3, 0.3)
        lean = rnd.uniform(0.35, 0.65)
        loc = (math.cos(a) * 0.9 * s, math.sin(a) * 0.9 * s, 0.3 * s)
        o = crystal_spire(rnd.uniform(0.38, 0.5) * s, rnd.uniform(1.8, 3.0) * s, loc)
        o.rotation_euler = (0, lean, a)
        g["Cry_Crystal"].append(o)
    # inner glow core inside the main spire
    g["Cry_Core"].append(crystal_spire(0.32 * s, 3.4 * s, (0, 0, 0.6 * s)))
    finalize(g)
    save(name)


def asset_rift_ring():
    # the huge vertical ring above the hub altar (spins as one model on clients)
    g = {"Ring_Horn": [], "Ring_Gold": [], "Ring_Glow": []}
    g["Ring_Horn"].append(smooth(torus(15.0, 1.7, (0, 0, 0), rot=(math.pi / 2, 0, 0), seg=128, mseg=24)))
    g["Ring_Gold"].append(smooth(torus(13.2, 0.35, (0, -0.4, 0), rot=(math.pi / 2, 0, 0), seg=128, mseg=10)))
    g["Ring_Gold"].append(smooth(torus(16.8, 0.3, (0, 0.3, 0), rot=(math.pi / 2, 0, 0), seg=128, mseg=10)))
    for i in range(8):
        a = i / 8 * math.pi * 2
        x, z = math.cos(a) * 15.0, math.sin(a) * 15.0
        g["Ring_Glow"].append(gem(0.9, (x, -1.7, z - 0.6), rot=(math.pi / 2, 0, 0), stretch=1.5))
        g["Ring_Gold"].append(smooth(torus(1.0, 0.18, (x, -1.65, z), rot=(math.pi / 2, 0, 0), seg=32, mseg=8)))
    finalize(g)
    save("RiftRing")


def asset_altar():
    g = {"Alt_Stone": [], "Alt_Stone2": [], "Alt_Gold": [], "Alt_Accent": []}
    g["Alt_Stone"].append(smooth(cyl(9.0, 1.2, (0, 0, 0.6), verts=72), bevel=0.35))
    g["Alt_Stone2"].append(smooth(cyl(6.6, 1.2, (0, 0, 1.8), verts=72), bevel=0.35))
    g["Alt_Accent"].append(smooth(cyl(4.2, 1.0, (0, 0, 2.9), verts=64), bevel=0.3))
    g["Alt_Gold"].append(smooth(torus(6.6, 0.18, (0, 0, 2.4), seg=96, mseg=8)))
    g["Alt_Gold"].append(smooth(torus(4.2, 0.18, (0, 0, 3.4), seg=96, mseg=8)))
    finalize(g)
    save("Altar")


def asset_obelisk():
    g = {"Obe_Horn": [], "Obe_Gold": [], "Obe_Stone": []}
    g["Obe_Stone"].append(smooth(cyl(1.9, 0.8, (0, 0, 0.4), verts=6), bevel=0.25))
    g["Obe_Horn"].append(smooth(cyl(1.3, 9.0, (0, 0, 5.2), verts=6, r2=0.8), bevel=0.25))
    for z in (2.0, 8.5):
        g["Obe_Gold"].append(smooth(cyl(1.35 - z * 0.05, 0.35, (0, 0, z), verts=6), bevel=0.08))
    for i in range(3):
        a = i / 3 * math.pi * 2
        pts = [Vector((math.cos(a) * 0.7, math.sin(a) * 0.7, 9.4)), Vector((math.cos(a) * 1.4, math.sin(a) * 1.4, 10.4)), Vector((math.cos(a) * 0.6, math.sin(a) * 0.6, 11.6))]
        g["Obe_Gold"].append(tube(pts, [0.16, 0.13, 0.05], "Prong"))
    finalize(g)
    save("Obelisk")


def asset_gate_arch():
    # rounded stone arch that frames bridge entrances; banners are added in Studio
    g = {"Arch_Stone": [], "Arch_Stone2": [], "Arch_Gold": []}
    for side in (-1, 1):
        g["Arch_Stone2"].append(smooth(cyl(1.6, 0.8, (side * 7.0, 0, 0.4), verts=24), bevel=0.2))
        g["Arch_Stone"].append(smooth(cyl(1.15, 8.6, (side * 7.0, 0, 4.8), verts=24, r2=1.0), bevel=0.2))
        g["Arch_Gold"].append(smooth(torus(1.12, 0.14, (side * 7.0, 0, 8.9), seg=32, mseg=8)))
    pts = [Vector((-7.0, 0, 9.0)), Vector((0, 0, 13.4)), Vector((7.0, 0, 9.0))]
    g["Arch_Stone"].append(tube(pts, [1.0, 1.2, 1.0], "Arch", seg=20))
    pts2 = [Vector((-6.2, -0.9, 9.3)), Vector((0, -0.95, 13.1)), Vector((6.2, -0.9, 9.3))]
    g["Arch_Gold"].append(tube(pts2, [0.16, 0.16, 0.16], "Trim", seg=20))
    g["Arch_Gold"].append(gem(0.6, (0, -1.0, 12.9), rot=(math.pi / 2, 0, 0)))
    finalize(g)
    save("GateArch")


def asset_fence():
    # one 6-stud fence segment with rounded posts and rails
    g = {"Fence_Wood": [], "Fence_Wood2": []}
    for x in (-3.0, 3.0):
        g["Fence_Wood"].append(smooth(cyl(0.32, 3.2, (x, 0, 1.6), verts=12), bevel=0.08))
        g["Fence_Wood2"].append(smooth(sphere(0.38, (x, 0, 3.25), seg=16)))
    for z in (1.2, 2.4):
        g["Fence_Wood2"].append(smooth(cyl(0.16, 6.0, (0, 0, z), rot=(0, math.pi / 2, 0), verts=10), bevel=0.04))
    finalize(g)
    save("Fence")


def asset_signboard():
    g = {"Sign_Wood": [], "Sign_Wood2": [], "Sign_Gold": [], "Sign_Accent": []}
    for x in (-8.5, 8.5):
        g["Sign_Wood"].append(smooth(cyl(0.6, 13.0, (x, 0, 6.5), verts=16), bevel=0.15))
        g["Sign_Gold"].append(smooth(sphere(0.75, (x, 0, 13.2))))
    g["Sign_Wood2"].append(box((18.0, 1.0, 9.4), (0, 0, 9.4), bevel=0.45))
    g["Sign_Accent"].append(box((16.4, 0.3, 7.8), (0, -0.5, 9.4), bevel=0.3))
    finalize(g)
    save("Signboard")


def asset_stall():
    g = {"Stall_Wood": [], "Stall_Wood2": [], "Stall_Accent": [], "Stall_Accent2": [], "Stall_Gold": []}
    w, d = 16.0, 12.0
    for x in (-w / 2, w / 2):
        for y in (-d / 2, d / 2):
            g["Stall_Wood"].append(smooth(cyl(0.38, 9.0, (x, y, 4.5), verts=12), bevel=0.08))
    # awning: stripes running front-to-back, sloping down towards the front (-Y), rounded edge
    stripes = 8
    for k in range(stripes):
        x0 = -w / 2 + (k + 0.5) * w / stripes
        stripe = box((w / stripes + 0.02, d + 3.0, 0.3), (x0, 0, 9.8), rot=(math.radians(-12), 0, 0), bevel=0.12)
        g["Stall_Accent" if k % 2 == 0 else "Stall_Accent2"].append(stripe)
        # scalloped front valance
        sc = sphere(w / stripes * 0.5, (x0, -(d / 2 + 1.55), 9.8 - math.tan(math.radians(12)) * (d / 2 + 1.5) - 0.45), scale=(1, 0.25, 0.75), seg=16)
        g["Stall_Accent" if k % 2 == 0 else "Stall_Accent2"].append(smooth(sc))
    g["Stall_Wood"].append(box((w + 0.6, 0.5, 0.5), (0, -d / 2, 8.85), bevel=0.12))
    g["Stall_Wood"].append(box((w + 0.6, 0.5, 0.5), (0, d / 2, 11.3), bevel=0.12))
    g["Stall_Wood2"].append(box((w - 1, 2.6, 3.0), (0, d / 2 - 1.4, 1.5), bevel=0.25))
    g["Stall_Wood"].append(box((w - 0.4, 3.0, 0.4), (0, d / 2 - 1.4, 3.1), bevel=0.15))
    g["Stall_Gold"].append(smooth(torus(0.6, 0.1, (0, -d / 2 - 0.6, 8.3), rot=(math.pi / 2, 0, 0), seg=24, mseg=8)))
    finalize(g)
    save("Stall")


def asset_tree(name, seed, leaf_blobs, height):
    import random

    rnd = random.Random(seed)
    g = {"Tree_Bark": [], "Tree_Leaf": [], "Tree_Leaf2": []}
    # twisted trunk with a gentle S-curve
    top = Vector((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), height))
    trunk = [Vector((0, 0, -0.3)), Vector((0.3, -0.2, height * 0.35)), Vector((-0.3, 0.2, height * 0.7)), top]
    g["Tree_Bark"].append(tube(trunk, [1.0, 0.75, 0.6, 0.45], "Trunk"))
    # roots
    for i in range(5):
        a = i / 5 * math.pi * 2 + rnd.uniform(-0.3, 0.3)
        g["Tree_Bark"].append(tube([Vector((0, 0, 0.9)), Vector((math.cos(a) * 1.1, math.sin(a) * 1.1, 0.3)), Vector((math.cos(a) * 1.9, math.sin(a) * 1.9, -0.2))], [0.45, 0.32, 0.12], "Root"))
    # branches
    for i in range(3):
        a = i / 3 * math.pi * 2 + rnd.uniform(-0.4, 0.4)
        base = trunk[2].lerp(top, 0.3)
        end = base + Vector((math.cos(a) * 2.4, math.sin(a) * 2.4, 1.6))
        g["Tree_Bark"].append(tube([base, base.lerp(end, 0.5) + Vector((0, 0, 0.4)), end], [0.32, 0.22, 0.12], "Branch"))
    # puffy canopy: two metaball clouds (main + lighter top highlight)
    for tagname, lift, shrink in (("Tree_Leaf", 0.0, 1.0), ("Tree_Leaf2", 0.75, 0.72)):
        mb = bpy.data.metaballs.new(tagname)
        mb.resolution = 0.35
        mb.threshold = 0.6
        obj = bpy.data.objects.new(tagname, mb)
        bpy.context.collection.objects.link(obj)
        rr = random.Random(seed * 7 + int(lift * 10))
        for i in range(leaf_blobs):
            a = rr.uniform(0, math.pi * 2)
            r = rr.uniform(0, 2.6) * shrink
            e = mb.elements.new()
            e.co = (top.x + math.cos(a) * r, top.y + math.sin(a) * r, top.z + 1.3 + rr.uniform(-0.8, 1.6) + lift)
            e.radius = rr.uniform(1.7, 2.4) * shrink
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.select_all(action="DESELECT")
        obj.select_set(True)
        bpy.ops.object.convert(target="MESH")
        o = active()
        dec = o.modifiers.new("Dec", "DECIMATE")
        dec.ratio = 0.5
        g[tagname].append(smooth(o))
    finalize(g)
    save(name)


def asset_rock(name, seed, scale):
    import random

    rnd = random.Random(seed)
    g = {"Rock_Rock": [], "Rock_Moss": []}
    mb = bpy.data.metaballs.new("R")
    mb.resolution = 0.3
    mb.threshold = 0.6
    obj = bpy.data.objects.new("R", mb)
    bpy.context.collection.objects.link(obj)
    for i in range(5):
        e = mb.elements.new()
        e.co = (rnd.uniform(-1.2, 1.2) * scale, rnd.uniform(-0.8, 0.8) * scale, rnd.uniform(0.2, 0.9) * scale)
        e.radius = rnd.uniform(1.4, 2.0) * scale
        e.type = "ELLIPSOID"
        e.size_x, e.size_y, e.size_z = 1.3, 1.0, 0.75
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    o = active()
    for v in o.data.vertices:
        if v.co.z < 0:
            v.co.z *= 0.2
    disp = o.modifiers.new("D", "DISPLACE")
    tex = bpy.data.textures.new("N", "CLOUDS")
    tex.noise_scale = 0.9 * scale
    disp.texture = tex
    disp.strength = 0.35 * scale
    dec = o.modifiers.new("Dec", "DECIMATE")
    dec.ratio = 0.35
    g["Rock_Rock"].append(smooth(o))
    # moss cap on top
    moss = sphere(1.25 * scale, (0.1 * scale, 0, 1.55 * scale), scale=(1.15, 0.95, 0.35), seg=24)
    g["Rock_Moss"].append(smooth(moss))
    finalize(g)
    save(name)


def asset_egg():
    g = {"Egg_Accent": [], "Egg_Gold": [], "Egg_Crystal": []}
    body = sphere(1.0, (0, 0, 1.25), scale=(0.95, 0.95, 1.25), seg=48)
    # slightly narrower top for a real egg silhouette
    for v in body.data.vertices:
        if v.co.z > 0:
            f = 1 - 0.16 * (v.co.z / 1.25)
            v.co.x *= f
            v.co.y *= f
    g["Egg_Accent"].append(smooth(body))
    g["Egg_Gold"].append(smooth(torus(0.97, 0.09, (0, 0, 1.05), seg=64, mseg=10)))
    for i in range(3):
        a = i / 3 * math.pi * 2
        g["Egg_Crystal"].append(gem(0.16, (math.cos(a) * 0.38, math.sin(a) * 0.38, 2.42), rot=(math.cos(a) * 0.5, math.sin(a) * 0.5, 0), stretch=2.4))
    g["Egg_Crystal"].append(gem(0.2, (0, 0, 2.55), stretch=2.6))
    finalize(g)
    save("EggMesh")


def asset_cloud(name, seed, width, towers):
    """Cumulus cloud from metaballs: wide flat base, rounded towers on top, bottom sliced flat."""
    import random

    rnd = random.Random(seed)
    mb = bpy.data.metaballs.new(name)
    mb.resolution = 0.55
    mb.render_resolution = 0.55
    mb.threshold = 0.6
    obj = bpy.data.objects.new(name, mb)
    bpy.context.collection.objects.link(obj)
    # base layer: many flattened balls along an ellipse
    for i in range(int(width * 1.6)):
        x = rnd.uniform(-width / 2, width / 2)
        y = rnd.uniform(-width * 0.22, width * 0.22) * (1 - abs(x) / (width * 0.6))
        e = mb.elements.new()
        e.co = (x, y, rnd.uniform(0.2, 0.8))
        e.radius = rnd.uniform(1.6, 2.4)
        e.type = "ELLIPSOID"
        e.size_x, e.size_y, e.size_z = 1.4, 1.1, 0.55
    # towers: stacked puffs rising from the base, biggest in the middle
    for t in range(towers):
        cx = rnd.uniform(-width * 0.32, width * 0.32)
        cy = rnd.uniform(-width * 0.1, width * 0.1)
        h = rnd.uniform(1.0, 1.7) * (1.2 - abs(cx) / width)
        for k in range(rnd.randint(2, 4)):
            for j in range(3):
                e = mb.elements.new()
                e.co = (cx + rnd.uniform(-1.6, 1.6), cy + rnd.uniform(-1.0, 1.0), 1.0 + k * h * 0.6)
                e.radius = max(1.1, rnd.uniform(1.9, 2.7) - k * 0.3)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.convert(target="MESH")
    o = active()
    # flatten everything below z=0.15 into the cloud's flat underside
    for v in o.data.vertices:
        if v.co.z < 0.15:
            v.co.z = 0.15 + (v.co.z - 0.15) * 0.08
    dec = o.modifiers.new("Dec", "DECIMATE")
    dec.ratio = 0.45
    apply_all(o)
    for p in o.data.polygons:
        p.use_smooth = True
    tag(o, "Cloud_Cloud")
    save(name)


ASSETS = {
    "TreeA": lambda: asset_tree("TreeA", 1, 14, 5.5),
    "TreeB": lambda: asset_tree("TreeB", 2, 18, 6.5),
    "TreeC": lambda: asset_tree("TreeC", 3, 11, 4.8),
    "RockA": lambda: asset_rock("RockA", 1, 1.0),
    "RockB": lambda: asset_rock("RockB", 2, 0.8),
    "CloudA": lambda: asset_cloud("CloudA", 1, 12, 3),
    "CloudB": lambda: asset_cloud("CloudB", 2, 9, 2),
    "CloudC": lambda: asset_cloud("CloudC", 3, 16, 4),
    "EggMesh": asset_egg,
    "RiftRing": asset_rift_ring,
    "Altar": asset_altar,
    "Obelisk": asset_obelisk,
    "GateArch": asset_gate_arch,
    "Fence": asset_fence,
    "Signboard": asset_signboard,
    "Stall": asset_stall,
    "CrystalSmall": lambda: asset_crystal("CrystalSmall", False),
    "CrystalBig": lambda: asset_crystal("CrystalBig", True),
    "SellPortal": asset_sell_portal,
    "CoinOrbit": asset_coin_orbit,
    "RiftGate": asset_rift_gate,
    "RiftPick": asset_pick2,
    "Gem": asset_gem,
    "Extractor": asset_extractor,
    "ExtractorDrill": asset_drill,
    "ConstructionSite": asset_construction,
    "Incubator": asset_incubator,
    "UpgradeStation": asset_upgrade_station,
    "Beacon": asset_beacon,
    "Pedestal": asset_pedestal,
    "SpawnPlaza": asset_spawn,
    "Lamp": asset_lamp,
}

if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    for name, fn in ASSETS.items():
        if argv and name not in argv:
            continue
        reset()
        fn()
