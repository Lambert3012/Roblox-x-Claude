# Smooth stylized creature models matching the Figma concept art (docs/referenzen/creatures_*.png).
# Bodies are metaballs (parts melt into each other), eyes/crystals/wings are separate meshes.
# Each FBX holds meshes named "<Id>_<Tag>"; Studio colors them from CreatureVisual.PALETTE.
# Creature faces -Y in Blender (= -Z in Roblox), feet on z = 0, about 3 units tall.
# Headless:  blender -b --factory-startup --python tools/blender/creature_kit.py [-- Id ...]
import math
import os
import sys

import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "exports", "creatures")
sys.path.insert(0, r"C:\Projekte\ModelArchive\tools")
from export_for_roblox import export  # noqa: E402


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def active():
    return bpy.context.active_object


class Builder:
    def __init__(self, cid):
        self.id = cid
        self.balls = {}  # tag -> list of (co, radius, size, rot)
        self.meshes = {}  # tag -> list of objects

    # metaball blob (melts with other blobs of the same tag)
    def blob(self, tag, co, r, size=(1, 1, 1)):
        # metaballs render noticeably smaller than their radius; 1.45 makes them match the design size
        self.balls.setdefault(tag, []).append((co, r * 1.45, size))

    def add_mesh(self, tag, o):
        for p in o.data.polygons:
            p.use_smooth = True
        self.meshes.setdefault(tag, []).append(o)
        return o

    def sphere(self, tag, co, r, scale=(1, 1, 1), seg=24):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=co, segments=seg, ring_count=seg // 2)
        o = active()
        o.scale = scale
        bpy.ops.object.transform_apply(scale=True)
        return self.add_mesh(tag, o)

    def cone(self, tag, co, r1, r2, depth, direction=(0, 0, 1), verts=12, bevel=0.0):
        bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=depth, location=co, vertices=verts)
        o = active()
        o.rotation_euler = Vector(direction).normalized().to_track_quat("Z", "Y").to_euler()
        if bevel > 0:
            b = o.modifiers.new("B", "BEVEL")
            b.width = bevel
            b.segments = 2
        return self.add_mesh(tag, o)

    def crystal(self, tag, base, direction, r, length):
        d = Vector(direction).normalized()
        body = self.cone(tag, Vector(base) + d * (length * 0.35), r, r * 0.85, length * 0.7, d, verts=6)
        tip = self.cone(tag, Vector(base) + d * (length * 0.85), r * 0.85, 0, length * 0.3, d, verts=6)
        return body, tip

    def tube(self, tag, points, radii, res=10):
        cu = bpy.data.curves.new("T", "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = 1.0
        cu.bevel_resolution = 4
        cu.resolution_u = res
        cu.use_fill_caps = True
        sp = cu.splines.new("BEZIER")
        sp.bezier_points.add(len(points) - 1)
        for i, (p, r) in enumerate(zip(points, radii)):
            bp = sp.bezier_points[i]
            bp.co = p
            bp.handle_left_type = "AUTO"
            bp.handle_right_type = "AUTO"
            bp.radius = r
        o = bpy.data.objects.new("T", cu)
        bpy.context.collection.objects.link(o)
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.select_all(action="DESELECT")
        o.select_set(True)
        bpy.ops.object.convert(target="MESH")
        return self.add_mesh(tag, active())

    def wing(self, tag, root, tip, back, thickness=0.06):
        """Flat rounded wing membrane from three points (root, tip, back)."""
        import bmesh

        bm = bmesh.new()
        pts = []
        root, tip, back = Vector(root), Vector(tip), Vector(back)
        n = 14
        for i in range(n):
            t = i / (n - 1)
            # quadratic arc root -> tip -> back
            p = root.lerp(tip, t).lerp(tip.lerp(back, t), t)
            pts.append(bm.verts.new(p))
        bm.faces.new(pts)
        me = bpy.data.meshes.new("W")
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("W", me)
        bpy.context.collection.objects.link(o)
        s = o.modifiers.new("S", "SOLIDIFY")
        s.thickness = thickness
        sub = o.modifiers.new("Sub", "SUBSURF")
        sub.levels = 1
        return self.add_mesh(tag, o)

    def eyes(self, x, y, z, r, pupil_tag="Pupil", white=True, iris=None, squash=1.15):
        """Big glossy cartoon eyes on the front (-Y) side."""
        for side in (-1, 1):
            c = Vector((side * x, y, z))
            if white:
                self.sphere("EyeW", c, r, (1, 0.6, squash))
            self.sphere(iris or pupil_tag, c + Vector((0, -r * 0.42, -r * 0.05)), r * 0.72, (1, 0.45, squash))
            self.sphere("Pupil", c + Vector((0, -r * 0.62, -r * 0.08)), r * 0.42, (1, 0.35, squash))
            self.sphere("Shine", c + Vector((side * r * 0.22, -r * 0.78, r * 0.32)), r * 0.2, (1, 0.5, 1), seg=12)
            self.sphere("Shine", c + Vector((-side * r * 0.2, -r * 0.76, -r * 0.3)), r * 0.09, (1, 0.5, 1), seg=10)

    def build(self):
        for tag, balls in self.balls.items():
            mb = bpy.data.metaballs.new(tag)
            mb.resolution = 0.06
            mb.render_resolution = 0.06
            mb.threshold = 0.6
            obj = bpy.data.objects.new(tag, mb)
            bpy.context.collection.objects.link(obj)
            for co, r, size in balls:
                e = mb.elements.new()
                e.co = co
                e.radius = r
                if size != (1, 1, 1):
                    e.type = "ELLIPSOID"
                    e.size_x, e.size_y, e.size_z = size
            bpy.ops.object.select_all(action="DESELECT")
            bpy.context.view_layer.objects.active = obj
            obj.select_set(True)
            bpy.ops.object.convert(target="MESH")
            m = active()
            dec = m.modifiers.new("Dec", "DECIMATE")
            dec.ratio = 0.35
            self.add_mesh(tag, m)
        out = []
        for tag, objs in self.meshes.items():
            for o in objs:
                bpy.ops.object.select_all(action="DESELECT")
                bpy.context.view_layer.objects.active = o
                o.select_set(True)
                for mod in list(o.modifiers):
                    try:
                        bpy.ops.object.modifier_apply(modifier=mod.name)
                    except RuntimeError:
                        pass
            bpy.ops.object.select_all(action="DESELECT")
            for o in objs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = objs[0]
            if len(objs) > 1:
                bpy.ops.object.join()
            j = active()
            for p in j.data.polygons:
                p.use_smooth = True
            j.name = f"{self.id}_{tag}"
            j.data.name = j.name
            out.append(j)
        os.makedirs(OUT, exist_ok=True)
        bpy.ops.object.select_all(action="DESELECT")
        for o in bpy.context.scene.objects:
            if o.type == "MESH":
                o.select_set(True)
        res = export(os.path.join(OUT, self.id + ".fbx"))
        print("[creature]", self.id, res)


# ----------------------------------------------------------------------------- creatures


def legs4(b, tag, xs, ys, h, r):
    for x in xs:
        for y in ys:
            b.blob(tag, (x, y, h * 0.5), r, (1, 1, 1.4))


def pebblit():
    b = Builder("Pebblit")
    b.blob("Body", (0, 0, 1.15), 1.25, (1.05, 0.95, 0.9))
    b.blob("Body", (0, 0.2, 0.75), 1.0, (1.1, 1, 0.7))
    for x in (-0.55, 0.55):
        b.blob("Body2", (x, -0.4, 0.18), 0.35, (1.1, 1.3, 0.6))
    b.eyes(0.42, -0.95, 1.25, 0.33)
    b.sphere("Mouth", (0, -1.12, 0.92), 0.12, (1.6, 0.5, 0.8))
    for x in (-0.75, 0.75):
        b.sphere("Blush", (x, -0.98, 0.98), 0.16, (1.2, 0.4, 0.7))
    b.crystal("Crystal", (0, 0, 2.05), (0, 0, 1), 0.22, 0.95)
    b.crystal("Crystal", (0.22, 0.08, 1.98), (0.5, 0, 1), 0.16, 0.6)
    b.crystal("Crystal", (-0.2, 0.05, 1.98), (-0.6, -0.1, 1), 0.15, 0.55)
    b.build()


def mossling():
    b = Builder("Mossling")
    b.blob("Body", (0, 0, 1.5), 1.2, (1.1, 0.9, 1.15))
    b.blob("Body", (0, 0, 0.8), 1.0, (1.05, 0.9, 0.8))
    for x in (-1.15, 1.15):
        b.blob("Body", (x, -0.1, 1.25), 0.55, (0.9, 0.9, 1.4))
        b.blob("Body", (x * 1.05, -0.15, 0.55), 0.5)
    for x in (-0.5, 0.5):
        b.blob("Body", (x, 0, 0.25), 0.5, (1, 1.1, 0.8))
    for i in range(9):
        a = i / 9 * math.pi * 2
        b.blob("Moss", (math.cos(a) * 0.75, math.sin(a) * 0.6, 2.45 + (i % 2) * 0.1), 0.6)
    b.blob("Moss", (0, 0, 2.6), 0.75)
    b.blob("Moss", (-1.1, 0, 1.95), 0.45)
    b.eyes(0.42, -0.95, 1.55, 0.3)
    b.sphere("Mouth", (0, -1.04, 1.12), 0.1, (1.6, 0.5, 0.7))
    b.cone("Stem", (1.25, 0.1, 2.3), 0.09, 0.09, 0.5)
    b.sphere("Cap", (1.25, 0.1, 2.6), 0.35, (1, 1, 0.55))
    for a in (0.5, 2.1, 4.0):
        b.sphere("Spots", (1.25 + math.cos(a) * 0.2, 0.1 + math.sin(a) * 0.2, 2.75), 0.07, seg=10)
    b.build()


def lumipup():
    b = Builder("Lumipup")
    b.blob("Body", (0, 0.35, 0.95), 0.85, (0.9, 1.25, 0.85))
    b.blob("Body", (0, -0.45, 1.75), 0.95, (1.05, 0.95, 0.95))
    b.blob("Body", (0, -1.15, 1.55), 0.42, (1.1, 1, 0.8))
    legs4(b, "Body", (-0.42, 0.42), (-0.25, 0.85), 0.75, 0.3)
    for s in (-1, 1):
        b.blob("Ear", (s * 0.95, -0.35, 1.7), 0.42, (0.6, 0.8, 1.6))
    b.sphere("Nose", (0, -1.55, 1.62), 0.13, (1.2, 0.8, 0.9))
    b.eyes(0.4, -1.1, 1.95, 0.27)
    b.blob("Glow", (0, 1.35, 1.45), 0.38)
    b.blob("Glow", (0, 1.65, 1.85), 0.3)
    b.blob("Body", (0, 1.05, 1.2), 0.25)
    b.build()


def voltkit():
    b = Builder("Voltkit")
    b.blob("Body", (0, 0.3, 0.95), 0.8, (0.85, 1.25, 0.85))
    b.blob("Body", (0, -0.5, 1.75), 0.9)
    legs4(b, "Body", (-0.38, 0.38), (-0.2, 0.85), 0.75, 0.27)
    for s in (-1, 1):
        b.cone("Body", (s * 0.48, -0.45, 2.55), 0.28, 0.0, 0.85, (s * 0.35, 0, 1), verts=12)
        b.cone("Glow", (s * 0.49, -0.52, 2.5), 0.15, 0.0, 0.5, (s * 0.35, 0, 1), verts=12)
    b.eyes(0.36, -1.15, 1.8, 0.28, iris="Iris")
    # lightning stripes
    b.tube("Glow", [Vector((-0.55, -0.9, 2.15)), Vector((-0.2, -1.12, 1.95)), Vector((-0.45, -1.1, 1.7))], [0.07, 0.07, 0.04])
    b.tube("Glow", [Vector((0.5, 0.1, 1.5)), Vector((0.75, 0.4, 1.2)), Vector((0.55, 0.7, 1.0))], [0.08, 0.08, 0.05])
    # zig-zag bolt tail
    pts = [Vector((0, 1.2, 1.1)), Vector((0.35, 1.45, 1.6)), Vector((-0.2, 1.6, 2.0)), Vector((0.3, 1.75, 2.5))]
    b.tube("Glow", pts, [0.14, 0.16, 0.16, 0.08], res=4)
    b.build()


def prismantis():
    b = Builder("Prismantis")
    b.blob("Body", (0, 0.6, 1.0), 0.55, (0.8, 1.6, 0.8))
    b.blob("Body", (0, -0.2, 1.55), 0.45, (0.8, 0.9, 1.2))
    b.blob("Body", (0, -0.55, 2.35), 0.55, (1.1, 0.9, 0.9))
    b.eyes(0.42, -0.85, 2.45, 0.22, iris="Iris", white=False)
    for s in (-1, 1):
        b.tube("Body", [Vector((s * 0.25, -0.45, 1.65)), Vector((s * 0.45, -0.95, 1.7)), Vector((s * 0.35, -1.15, 1.25))], [0.11, 0.1, 0.06])
        b.cone("Crystal", (s * 0.35, -1.2, 1.15), 0.09, 0.0, 0.4, (0, -0.3, -1), verts=6)
        for y in (0.1, 0.7):
            b.tube("Body", [Vector((s * 0.25, y, 1.0)), Vector((s * 0.65, y, 0.7)), Vector((s * 0.75, y + 0.1, 0.0))], [0.07, 0.06, 0.05])
        b.wing("Wing", (s * 0.2, 0.0, 1.65), (s * 0.9, 1.5, 2.1), (s * 0.3, 1.8, 1.2), 0.04)
        b.tube("Body", [Vector((s * 0.15, -0.8, 2.75)), Vector((s * 0.4, -1.0, 3.3)), Vector((s * 0.65, -0.9, 3.55))], [0.03, 0.03, 0.02])
    b.build()


def magmoth():
    b = Builder("Magmoth")
    b.blob("Body", (0, 0.2, 1.7), 0.7, (0.9, 1.3, 0.95))
    b.blob("Body", (0, -0.6, 2.1), 0.6)
    b.blob("Fluff", (0, -0.35, 1.7), 0.55, (1.2, 0.8, 0.8))
    b.eyes(0.3, -1.05, 2.2, 0.24, iris="Iris", white=False)
    for s in (-1, 1):
        b.wing("Wing", (s * 0.35, -0.1, 2.0), (s * 2.0, -0.4, 3.2), (s * 1.7, 0.5, 1.9), 0.06)
        b.wing("Wing2", (s * 0.35, 0.3, 1.6), (s * 1.6, 0.6, 1.1), (s * 0.7, 0.9, 0.7), 0.06)
        b.tube("Fluff", [Vector((s * 0.2, -0.85, 2.55)), Vector((s * 0.45, -1.0, 3.1)), Vector((s * 0.7, -0.9, 3.3))], [0.04, 0.04, 0.03])
        b.sphere("Glow", (s * 0.72, -0.9, 3.33), 0.1, seg=10)
    for i in range(4):
        b.tube("Glow", [Vector((-0.4 + i * 0.25, 0.1, 1.2)), Vector((-0.3 + i * 0.25, 0.45, 1.6)), Vector((-0.35 + i * 0.25, 0.8, 1.9))], [0.03, 0.04, 0.02])
    b.build()


def riftwhale():
    b = Builder("Riftwhale")
    b.blob("Body", (0, 0.1, 1.9), 1.1, (1.0, 1.45, 0.9))
    b.blob("Body", (0, 1.35, 2.05), 0.55, (0.7, 1.2, 0.6))
    b.blob("Belly", (0, -0.15, 1.5), 0.85, (0.95, 1.3, 0.55))
    b.eyes(0.6, -1.25, 2.05, 0.25)
    for s in (-1, 1):
        b.wing("Glow", (s * 0.8, -0.2, 1.6), (s * 1.6, -0.1, 1.1), (s * 1.0, 0.4, 1.25), 0.08)
        b.wing("Glow", (0, 1.9, 2.15), (s * 0.95, 2.45, 2.75), (s * 0.2, 2.2, 2.4), 0.08)
    for (x, y, z) in [(0.3, -0.3, 2.85), (-0.4, 0.2, 2.8), (0.1, 0.8, 2.6), (0.5, 0.4, 2.6), (-0.2, -0.7, 2.6)]:
        b.sphere("Star", (x, y, z), 0.09, seg=10)
    b.build()


def shardling():
    b = Builder("Shardling")
    b.blob("Body", (0, 0.1, 1.15), 1.2, (1.05, 1.1, 0.85))
    b.blob("Body", (0, -0.6, 1.25), 0.85)
    legs4(b, "Body", (-0.65, 0.65), (-0.4, 0.75), 0.6, 0.38)
    b.eyes(0.4, -1.3, 1.4, 0.28)
    b.sphere("Mouth", (0, -1.42, 1.02), 0.1, (1.5, 0.5, 0.7))
    for i, (x, y, dz) in enumerate([(0, 0.1, 0), (0.45, 0.4, -0.2), (-0.45, 0.35, -0.2), (0.25, -0.35, -0.1), (-0.25, 0.85, -0.3), (0.35, 0.95, -0.35)]):
        b.crystal("Crystal", (x, y, 1.9 + dz), (x * 0.6, y * 0.3, 1), 0.22 - i * 0.015, 1.1 - i * 0.08)
    b.build()


def geodillo():
    b = Builder("Geodillo")
    b.blob("Shell", (0, 0.35, 1.2), 1.15, (1.0, 1.25, 0.85))
    b.blob("Body", (0, -0.85, 1.05), 0.65, (0.95, 1.05, 0.85))
    b.blob("Body", (0, -1.4, 0.95), 0.3, (0.8, 1.2, 0.7))
    legs4(b, "Body", (-0.6, 0.6), (-0.45, 1.0), 0.5, 0.3)
    for s in (-1, 1):
        b.blob("Ear", (s * 0.45, -0.75, 1.65), 0.25, (0.6, 0.5, 1.2))
    b.eyes(0.3, -1.3, 1.2, 0.2)
    for i in range(6):
        a = -0.8 + i * 0.32
        b.crystal("Crystal", (math.sin(a) * 0.6, 0.35 + math.cos(a * 2) * 0.3, 1.95), (math.sin(a) * 0.7, 0.2, 1), 0.17, 0.7)
    b.blob("Shell", (0, 1.55, 0.85), 0.35)
    b.build()


def frostkit():
    b = Builder("Frostkit")
    b.blob("Body", (0, 0.3, 0.95), 0.8, (0.9, 1.2, 0.85))
    b.blob("Body", (0, -0.45, 1.85), 0.95)
    b.blob("Body", (0, -1.2, 1.65), 0.32, (1, 1.2, 0.8))
    legs4(b, "Body", (-0.38, 0.38), (-0.2, 0.85), 0.75, 0.27)
    for s in (-1, 1):
        b.crystal("Crystal", (s * 0.5, -0.4, 2.55), (s * 0.4, 0, 1), 0.28, 0.9)
        b.blob("Body", (s * 0.85, -0.45, 1.65), 0.35)
    b.sphere("Nose", (0, -1.52, 1.72), 0.09)
    b.eyes(0.38, -1.15, 1.95, 0.27, iris="Iris")
    b.blob("Tail", (0, 1.25, 1.3), 0.5)
    b.blob("Tail", (0, 1.65, 1.85), 0.45)
    b.crystal("Crystal", (0, 1.8, 2.15), (0, 0.4, 1), 0.2, 0.6)
    b.build()


def aurorix():
    b = Builder("Aurorix")
    pts = [Vector((0, -0.6, 2.6)), Vector((0.5, 0.2, 2.0)), Vector((-0.5, 0.7, 1.5)), Vector((0.4, 1.2, 1.0)), Vector((0, 1.7, 0.6))]
    b.tube("Body", pts, [0.45, 0.42, 0.36, 0.26, 0.1], res=14)
    b.blob("Head", (0, -0.9, 2.85), 0.6, (1.0, 1.15, 0.9))
    b.blob("Head", (0, -1.4, 2.7), 0.35, (1, 1.2, 0.7))
    b.eyes(0.32, -1.25, 3.0, 0.2)
    for s in (-1, 1):
        b.tube("Horn", [Vector((s * 0.25, -0.75, 3.25)), Vector((s * 0.4, -0.5, 3.75)), Vector((s * 0.65, -0.35, 3.95))], [0.08, 0.07, 0.03])
        b.wing("Fin", (s * 0.3, -0.2, 2.4), (s * 1.1, 0.3, 2.9), (s * 0.4, 0.4, 2.1), 0.05)
    for i in range(5):
        t = i / 4
        p = pts[0].lerp(pts[-1], t)
        b.sphere("Glow", (p.x * 0.5, p.y, p.z + 0.4), 0.09, seg=10)
    b.build()


def wispling():
    b = Builder("Wispling")
    b.blob("Body", (0, 0, 2.0), 1.0, (1, 0.95, 1.05))
    b.blob("Body", (0, 0.4, 1.2), 0.65)
    b.blob("Body", (0.2, 0.8, 0.7), 0.42)
    b.blob("Body", (-0.1, 1.2, 0.45), 0.25)
    b.blob("Body", (0, -0.1, 2.85), 0.45, (0.8, 0.8, 1.3))
    b.blob("Core", (0, -0.2, 1.8), 0.45)
    b.eyes(0.35, -0.85, 2.15, 0.26, iris="Iris")
    b.build()


def nullhound():
    b = Builder("Nullhound")
    b.blob("Body", (0, 0.3, 1.05), 0.9, (0.85, 1.35, 0.85))
    b.blob("Body", (0, -0.65, 1.85), 0.85)
    b.blob("Body", (0, -1.35, 1.6), 0.4, (0.9, 1.2, 0.8))
    legs4(b, "Body", (-0.42, 0.42), (-0.2, 1.0), 0.8, 0.3)
    for s in (-1, 1):
        b.cone("Body", (s * 0.5, -0.55, 2.65), 0.3, 0.0, 0.9, (s * 0.3, 0.2, 1))
    b.eyes(0.36, -1.25, 1.95, 0.24, iris="Iris", white=False)
    b.sphere("Tongue", (0.15, -1.6, 1.35), 0.14, (1, 0.6, 1.4))
    for i in range(5):
        b.cone("Glow", (0, -0.4 + i * 0.35, 1.95 - i * 0.12), 0.14, 0.0, 0.5, (0, 0.3, 1), verts=8)
    b.tube("Body", [Vector((0, 1.3, 1.2)), Vector((0.2, 1.7, 1.6)), Vector((0, 1.9, 2.1))], [0.18, 0.14, 0.05])
    b.build()


def eclipsar():
    b = Builder("Eclipsar")
    b.sphere("EyeBall", (0, 0, 2.2), 1.15, seg=32)
    b.sphere("Iris", (0, -0.75, 2.2), 0.72, (1, 0.5, 1), seg=24)
    b.sphere("Pupil", (0, -1.0, 2.2), 0.3, (0.5, 0.3, 1.4), seg=16)
    b.sphere("Shine", (0.3, -1.08, 2.5), 0.15, (1, 0.5, 1), seg=12)
    bpy.ops.mesh.primitive_torus_add(major_radius=1.55, minor_radius=0.09, location=(0, 0, 2.2), rotation=(math.pi / 2 - 0.3, 0.4, 0), major_segments=48, minor_segments=8)
    b.add_mesh("Ring", active())
    bpy.ops.mesh.primitive_torus_add(major_radius=1.3, minor_radius=0.06, location=(0, 0, 2.2), rotation=(math.pi / 2 + 0.5, -0.3, 0), major_segments=48, minor_segments=8)
    b.add_mesh("Ring", active())
    for i in range(5):
        a = (i / 5) * math.pi * 2
        pts = [Vector((math.cos(a) * 0.5, math.sin(a) * 0.5, 1.2)), Vector((math.cos(a) * 0.9, math.sin(a) * 0.9, 0.6)), Vector((math.cos(a + 0.6) * 0.8, math.sin(a + 0.6) * 0.8, 0.15))]
        b.tube("Tentacle", pts, [0.2, 0.13, 0.05])
    b.build()


def voidfang():
    b = Builder("Voidfang")
    b.blob("Body", (0, 0.3, 1.3), 1.0, (0.9, 1.4, 0.9))
    b.blob("Body", (0, -0.75, 2.2), 0.9)
    b.blob("Body", (0, -1.45, 1.95), 0.42, (0.9, 1.2, 0.8))
    b.blob("Mane", (0, -0.4, 2.4), 0.8, (1.2, 0.8, 0.9))
    legs4(b, "Body", (-0.48, 0.48), (-0.2, 1.1), 1.0, 0.33)
    for s in (-1, 1):
        b.cone("Body", (s * 0.5, -0.6, 3.05), 0.28, 0.0, 0.85, (s * 0.25, 0.2, 1))
        b.cone("Glow", (s * 0.2, -1.75, 1.7), 0.06, 0.0, 0.3, (0, -0.2, -1), verts=6)
        b.wing("Wing", (s * 0.4, 0.0, 2.2), (s * 2.0, 0.3, 3.4), (s * 1.6, 1.1, 2.0), 0.06)
    b.eyes(0.4, -1.35, 2.35, 0.24, iris="Iris", white=False)
    for i in range(4):
        b.tube("Glow", [Vector((-0.75, -0.2 + i * 0.4, 1.4)), Vector((-0.9, 0.0 + i * 0.4, 1.0))], [0.04, 0.03])
    b.tube("Body", [Vector((0, 1.4, 1.5)), Vector((0.3, 1.9, 2.0)), Vector((0, 2.2, 2.6))], [0.2, 0.15, 0.06])
    b.build()


def starweaver():
    b = Builder("Starweaver")
    b.blob("Body", (0, 0.4, 1.6), 0.9, (1, 1.2, 0.9))
    b.blob("Body", (0, -0.55, 1.75), 0.65)
    for s in (-1, 1):
        for k in range(3):
            y = -0.4 + k * 0.5
            hip = Vector((s * 0.55, y, 1.6))
            knee = Vector((s * 1.15, y - 0.1, 2.15))
            foot = Vector((s * 1.45, y * 1.3, 0.15))
            b.tube("Leg", [hip, knee, foot], [0.12, 0.1, 0.06])
            b.crystal("Star", foot + Vector((0, 0, -0.05)), (0, 0, 1), 0.12, 0.35)
    b.eyes(0.25, -1.1, 1.95, 0.18, iris="Iris")
    b.eyes(0.48, -1.0, 1.7, 0.12, iris="Iris")
    bpy.ops.mesh.primitive_torus_add(major_radius=0.85, minor_radius=0.07, location=(0, 0.2, 2.95), rotation=(0.35, 0, 0), major_segments=40, minor_segments=8)
    b.add_mesh("Halo", active())
    b.crystal("Star", (0, 0.2, 2.55), (0, 0, 1), 0.2, 0.9)
    b.build()


# ---- exclusives (not in eggs): playtime reward + daily streak reward


def solcub():
    """Sun lion cub: golden body, big double flame mane, sun gem on the forehead, flame tail tip."""
    b = Builder("Solcub")
    b.blob("Body", (0, 0.35, 0.95), 0.85, (0.95, 1.25, 0.85))
    b.blob("Body", (0, -0.5, 1.8), 0.95, (1.05, 0.95, 0.95))
    b.blob("Muzzle", (0, -1.2, 1.55), 0.42, (1.15, 0.9, 0.75))
    legs4(b, "Body", (-0.42, 0.42), (-0.25, 0.85), 0.75, 0.3)
    # flame mane: two rings of flame tufts framing the face (outer = deep orange, inner = glowing)
    for i in range(16):
        a = i / 16 * math.tau
        x, z = math.cos(a), math.sin(a)
        if z < -0.55:
            continue  # nothing under the chin
        b.cone("Mane", (x * 1.0, -0.15, 1.85 + z * 0.95), 0.36, 0.0, 1.05, (x, 0.45, z), verts=10)
        b.cone("Flame", (x * 1.05, -0.32, 1.85 + z * 1.0), 0.2, 0.0, 0.7, (x, 0.2, z), verts=8)
    b.blob("Mane", (0, 0.05, 1.95), 1.0, (1.15, 0.45, 1.1))
    for s in (-1, 1):
        b.blob("Body", (s * 0.72, -0.55, 2.6), 0.24, (1, 0.7, 1))
    b.sphere("Nose", (0, -1.6, 1.68), 0.12, (1.3, 0.8, 0.8))
    b.eyes(0.4, -1.15, 2.0, 0.27, iris="Iris")
    b.crystal("Gem", (0, -1.0, 2.5), (0, -0.55, 1), 0.13, 0.42)
    b.tube("Body", [Vector((0, 1.2, 1.1)), Vector((0, 1.8, 1.5)), Vector((0, 1.9, 2.2))], [0.14, 0.1, 0.07])
    b.cone("Mane", (0, 1.92, 2.35), 0.3, 0.0, 0.75, (0, 0.1, 1), verts=10)
    b.cone("Flame", (0, 1.92, 2.45), 0.18, 0.0, 0.7, (0, 0.1, 1), verts=8)
    b.build()


def riftdrake():
    """Baby rift dragon: teal body, glowing belly + chest crystal, crystal horns, big wings, crystal tail."""
    b = Builder("Riftdrake")
    b.blob("Body", (0, 0.3, 1.25), 0.95, (0.95, 1.35, 0.9))
    b.blob("Body", (0, -0.75, 2.25), 0.88)
    b.blob("Body", (0, -1.45, 2.05), 0.45, (0.95, 1.2, 0.75))
    b.blob("Belly", (0, -0.35, 1.15), 0.8, (0.85, 1.2, 0.85))
    legs4(b, "Body", (-0.5, 0.5), (-0.2, 1.0), 0.95, 0.32)
    for s in (-1, 1):
        b.crystal("Horn", (s * 0.42, -0.55, 2.85), (s * 0.3, 0.45, 1), 0.15, 1.0)
        # two-lobed wing: big upper membrane + lower one, with a finger bone along the leading edge
        b.wing("Wing", (s * 0.45, 0.1, 2.05), (s * 3.4, -0.5, 4.8), (s * 2.5, 1.4, 1.9), 0.09)
        b.wing("Wing", (s * 0.45, 0.4, 1.8), (s * 2.3, 1.2, 1.6), (s * 1.0, 1.3, 1.2), 0.09)
        # the membrane is a quadratic curve that never reaches its control point: the bone ends at
        # the curve's outermost point (0.25 root + 0.5 tip + 0.25 back)
        b.tube("Bone", [Vector((s * 0.45, 0.1, 2.05)), Vector((s * 1.45, -0.1, 3.0)), Vector((s * 2.44, 0.12, 3.39))], [0.11, 0.08, 0.04])
        b.sphere("Nostril", (s * 0.16, -1.85, 2.15), 0.05, seg=10)
    b.crystal("Gem", (0, -1.05, 1.55), (0, -1, 0.3), 0.2, 0.5)
    b.eyes(0.38, -1.42, 2.4, 0.25, iris="Iris")
    for i in range(4):
        b.crystal("Spike", (0, 0.1 + i * 0.4, 2.05 - i * 0.12), (0, 0.4, 1), 0.09 - i * 0.012, 0.42 - i * 0.05)
    b.tube("Body", [Vector((0, 1.3, 1.2)), Vector((0.35, 2.0, 1.1)), Vector((0.1, 2.6, 1.5))], [0.24, 0.15, 0.08])
    b.crystal("Horn", (0.1, 2.6, 1.5), (0, 0.6, 1), 0.16, 0.75)
    b.build()


CREATURES = {
    "Solcub": solcub,
    "Riftdrake": riftdrake,
    "Pebblit": pebblit,
    "Mossling": mossling,
    "Lumipup": lumipup,
    "Voltkit": voltkit,
    "Prismantis": prismantis,
    "Magmoth": magmoth,
    "Riftwhale": riftwhale,
    "Shardling": shardling,
    "Geodillo": geodillo,
    "Frostkit": frostkit,
    "Aurorix": aurorix,
    "Wispling": wispling,
    "Nullhound": nullhound,
    "Eclipsar": eclipsar,
    "Voidfang": voidfang,
    "Starweaver": starweaver,
}

if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    for name, fn in CREATURES.items():
        if argv and name not in argv:
            continue
        reset()
        fn()
