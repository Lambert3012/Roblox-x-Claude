# Six distinct pickaxes following docs/referenzen/pickaxes.png (each tier visibly more epic).
# Handle along +Z (grip at z=0), head across X at the top. Mesh tags: Handle, Grip, Metal, Head, Head2,
# Gem, Glow, Wing - Studio colors them per pickaxe (src/shared/Config/PickaxeAssets.luau).
# blender -b --factory-startup --python tools/blender/pickaxe_kit.py [-- Id ...]
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
OUT = os.path.join(ROOT, "assets", "exports", "pickaxes")
sys.path.insert(0, r"C:\Projekte\ModelArchive\tools")
from export_for_roblox import export  # noqa: E402

TOP = 4.0  # handle length


class P:
    def __init__(self, pid):
        self.id = pid
        self.parts = {}

    def add(self, tag, o, smooth=True):
        if smooth:
            for f in o.data.polygons:
                f.use_smooth = True
        self.parts.setdefault(tag, []).append(o)
        return o

    def active(self):
        return bpy.context.active_object

    def mod(self, o, kind, **kw):
        m = o.modifiers.new(kind, kind)
        for k, v in kw.items():
            setattr(m, k, v)
        return o

    def tube(self, tag, pts, radii, res=10, caps=True):
        cu = bpy.data.curves.new("T", "CURVE")
        cu.dimensions = "3D"
        cu.bevel_depth = 1.0
        cu.bevel_resolution = 4
        cu.resolution_u = res
        cu.use_fill_caps = caps
        sp = cu.splines.new("BEZIER")
        sp.bezier_points.add(len(pts) - 1)
        for i, (p, r) in enumerate(zip(pts, radii)):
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
        return self.add(tag, self.active())

    def cyl(self, tag, r, depth, loc, rot=(0, 0, 0), verts=16, r2=None, bevel=0.03):
        if r2 is None:
            bpy.ops.mesh.primitive_cylinder_add(radius=r, depth=depth, location=loc, rotation=rot, vertices=verts)
        else:
            bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=r2, depth=depth, location=loc, rotation=rot, vertices=verts)
        o = self.active()
        if bevel:
            self.mod(o, "BEVEL", width=bevel, segments=2)
        return self.add(tag, o)

    def sphere(self, tag, r, loc, scale=(1, 1, 1), seg=20):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=r, location=loc, segments=seg, ring_count=seg // 2)
        o = self.active()
        o.scale = scale
        bpy.ops.object.transform_apply(scale=True)
        return self.add(tag, o)

    def torus(self, tag, R, r, loc, rot=(0, 0, 0)):
        bpy.ops.mesh.primitive_torus_add(major_radius=R, minor_radius=r, location=loc, rotation=rot, major_segments=32, minor_segments=8)
        return self.add(tag, self.active())

    def gem(self, tag, r, loc, rot=(math.pi / 2, 0, 0), stretch=1.4, verts=6):
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=0, depth=r * stretch, location=(0, 0, r * stretch / 2), vertices=verts)
        a = self.active()
        bpy.ops.mesh.primitive_cone_add(radius1=r, radius2=0, depth=r * stretch * 0.7, location=(0, 0, -r * stretch * 0.35), rotation=(math.pi, 0, 0), vertices=verts)
        b = self.active()
        bpy.ops.object.select_all(action="DESELECT")
        a.select_set(True)
        b.select_set(True)
        bpy.context.view_layer.objects.active = a
        bpy.ops.object.join()
        o = self.active()
        o.rotation_euler = rot
        o.location = loc
        return self.add(tag, o, smooth=False)

    def blade(self, tag, side, length, width, thick, curve, z, tip_drop=0.9, verts=8):
        """Curved tapered pick blade from the head centre out to one side (side=-1/1)."""
        bm = bmesh.new()
        n = verts
        top, bot = [], []
        for i in range(n + 1):
            t = i / n
            x = side * (0.3 + t * length)
            zc = z + math.sin(t * math.pi * 0.8) * curve - t * t * tip_drop
            w = width * 1.5 * (1 - t) ** 0.7 + 0.04
            top.append(bm.verts.new((x, -thick / 2, zc + w / 2)))
            bot.append(bm.verts.new((x, -thick / 2, zc - w / 2)))
        top2 = [bm.verts.new((v.co.x, thick / 2, v.co.z)) for v in top]
        bot2 = [bm.verts.new((v.co.x, thick / 2, v.co.z)) for v in bot]
        for i in range(n):
            for a, b, c, d in ((top[i], top[i + 1], bot[i + 1], bot[i]), (top2[i + 1], top2[i], bot2[i], bot2[i + 1]),
                               (top[i + 1], top[i], top2[i], top2[i + 1]), (bot[i], bot[i + 1], bot2[i + 1], bot2[i])):
                bm.faces.new((a, b, c, d))
        bm.faces.new((top[0], bot[0], bot2[0], top2[0]))
        bm.faces.new((top[-1], top2[-1], bot2[-1], bot[-1]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new("B")
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new("B", me)
        bpy.context.collection.objects.link(o)
        self.mod(o, "BEVEL", width=0.05, segments=2)
        return self.add(tag, o, smooth=False)

    def handle(self, r=0.17, grip=True, grip_tag="Grip"):
        self.tube("Handle", [Vector((0, 0, -0.1)), Vector((0.05, 0, TOP / 2)), Vector((0, 0, TOP))], [r, r * 0.95, r * 0.9])
        if grip:
            for k in range(7):
                self.torus(grip_tag, r + 0.03, 0.06, (0.005 * k, 0, 0.3 + k * 0.17), rot=(0.25, 0, 0))
        self.cyl("Metal", r + 0.08, 0.28, (0, 0, -0.1), verts=16)

    def build(self):
        for tag, objs in self.parts.items():
            for o in objs:
                bpy.ops.object.select_all(action="DESELECT")
                bpy.context.view_layer.objects.active = o
                o.select_set(True)
                for m in list(o.modifiers):
                    try:
                        bpy.ops.object.modifier_apply(modifier=m.name)
                    except RuntimeError:
                        pass
            bpy.ops.object.select_all(action="DESELECT")
            for o in objs:
                o.select_set(True)
            bpy.context.view_layer.objects.active = objs[0]
            if len(objs) > 1:
                bpy.ops.object.join()
            j = self.active()
            j.name = f"Pick_{tag}"
            j.data.name = j.name
        os.makedirs(OUT, exist_ok=True)
        bpy.ops.object.select_all(action="DESELECT")
        for o in bpy.context.scene.objects:
            if o.type == "MESH":
                o.select_set(True)
        print("[pick]", self.id, export(os.path.join(OUT, self.id + ".fbx")))


def rift():
    p = P("Rift")
    p.handle()
    p.cyl("Metal", 0.3, 0.6, (0, 0, TOP), verts=12)
    for s in (-1, 1):
        p.blade("Head", s, 1.7, 0.55, 0.38, 0.25, TOP + 0.05)
    p.gem("Gem", 0.18, (0, -0.32, TOP))
    p.build()


def copper():
    p = P("Copper")
    p.handle(r=0.18)
    p.cyl("Metal", 0.34, 0.75, (0, 0, TOP), verts=8, bevel=0.06)
    for s in (-1, 1):
        p.blade("Head", s, 1.9, 0.65, 0.42, 0.35, TOP + 0.05, tip_drop=1.1)
        for k in range(3):
            p.sphere("Metal", 0.07, (s * (0.55 + k * 0.4), -0.23, TOP + 0.15 + math.sin(k) * 0.05), seg=10)
    p.gem("Gem", 0.22, (0, -0.4, TOP), verts=8)
    for z in (0.2, 1.6):
        p.cyl("Metal", 0.22, 0.12, (0, 0, z), verts=16, bevel=0.02)
    p.build()


def crystal():
    p = P("Crystal")
    p.handle(r=0.17, grip_tag="Grip")
    # silver cross-shaped mount with spikes
    p.cyl("Metal", 0.38, 0.55, (0, 0, TOP), rot=(math.pi / 2, 0, 0), verts=8, bevel=0.06)
    for ang in (0, math.pi / 2, math.pi, -math.pi / 2):
        d = Vector((math.cos(ang), 0, math.sin(ang)))
        p.cyl("Metal", 0.12, 0.45, (d.x * 0.5, 0, TOP + d.z * 0.5), rot=(0, ang + math.pi / 2, 0), verts=6, r2=0.0, bevel=0)
    p.cyl("Metal", 0.12, 0.6, (0, 0, TOP + 0.6), verts=6, r2=0.0, bevel=0)
    # faceted amethyst blades (two layers)
    for s in (-1, 1):
        p.blade("Head", s, 2.0, 0.75, 0.5, 0.3, TOP, tip_drop=1.0, verts=5)
        p.blade("Head2", s, 1.4, 0.4, 0.56, 0.25, TOP + 0.05, tip_drop=0.7, verts=4)
    p.sphere("Glow", 0.24, (0, -0.32, TOP), seg=16)
    p.gem("Gem", 0.16, (0, 0, -0.42), rot=(math.pi, 0, 0), stretch=2.0)
    p.build()


def magma():
    p = P("Magma")
    p.handle(r=0.19)
    p.cyl("Metal", 0.42, 0.7, (0, 0, TOP), rot=(math.pi / 2, 0, 0), verts=12, bevel=0.07)
    for s in (-1, 1):
        p.blade("Head", s, 2.2, 0.85, 0.5, 0.45, TOP + 0.05, tip_drop=1.3)
        # glowing lava cracks: thin tubes along the blade
        pts = [Vector((s * (0.5 + t * 1.6), -0.27, TOP + 0.15 + math.sin(t * 2.5) * 0.15 - t * t * 0.9)) for t in (0, 0.3, 0.6, 0.9)]
        p.tube("Glow", pts, [0.05, 0.05, 0.04, 0.02], res=6)
        p.tube("Glow", [q + Vector((0, 0.54, -0.1)) for q in pts], [0.05, 0.05, 0.04, 0.02], res=6)
        p.cyl("Metal", 0.14, 0.5, (s * 0.32, 0, TOP + 0.55), verts=6, r2=0, bevel=0)
    p.cyl("Metal", 0.14, 0.6, (0, 0, TOP + 0.65), verts=6, r2=0, bevel=0)
    p.sphere("Gem", 0.26, (0, -0.38, TOP), (1, 0.6, 1), seg=16)
    for z in (0.15, 1.3, 2.5):
        p.cyl("Metal", 0.24, 0.14, (0, 0, z), verts=16, bevel=0.02)
    p.build()


def void():
    p = P("Void")
    p.handle(r=0.17)
    p.cyl("Metal", 0.4, 0.55, (0, 0, TOP), rot=(math.pi / 2, 0, 0), verts=10, bevel=0.06)
    # one huge scythe crescent + short back spike
    p.blade("Head", 1, 2.6, 0.95, 0.42, 0.75, TOP + 0.1, tip_drop=2.1, verts=10)
    p.blade("Head", -1, 1.0, 0.6, 0.42, 0.15, TOP + 0.05, tip_drop=0.4, verts=5)
    for k in range(3):
        t = 0.25 + k * 0.25
        p.sphere("Glow", 0.08, (0.4 + t * 2.4, -0.24, TOP + 0.1 + math.sin(t * math.pi * 0.8) * 0.75 - t * t * 2.1), (1, 0.4, 1), seg=10)
    p.torus("Glow", 0.36, 0.05, (0, -0.3, TOP), rot=(math.pi / 2, 0, 0))
    p.sphere("Gem", 0.2, (0, -0.3, TOP), seg=16)
    # floating shards around the head
    for k in range(5):
        a = k / 5 * math.pi * 2
        p.gem("Wing", 0.12, (math.cos(a) * 1.3, math.sin(a) * 0.5, TOP + 0.6 + math.sin(a) * 0.5), rot=(a, a * 2, 0), stretch=2.4)
    p.gem("Gem", 0.16, (0, 0, -0.42), rot=(math.pi, 0, 0), stretch=2.2)
    p.build()


def rainbow():
    p = P("Rainbow")
    p.handle(r=0.17, grip_tag="Grip")
    p.cyl("Metal", 0.42, 0.6, (0, 0, TOP), rot=(math.pi / 2, 0, 0), verts=12, bevel=0.07)
    # rainbow crescent built from 4 stacked colour bands
    for i, tag in enumerate(("Head", "Head2", "Glow", "Wing")):
        if tag == "Wing":
            break
        for s in (-1, 1):
            p.blade(tag, s, 2.1 - i * 0.25, 0.3, 0.44 - i * 0.02, 0.4, TOP + 0.35 - i * 0.28, tip_drop=1.1 - i * 0.1)
    # angel wings at the base of the head
    for s in (-1, 1):
        for k in range(3):
            p.blade("Wing", s, 0.9 - k * 0.15, 0.32, 0.08, 0.5 + k * 0.2, TOP + 0.55 + k * 0.18, tip_drop=-0.3)
    p.gem("Gem", 0.3, (0, -0.36, TOP), stretch=1.6, verts=8)
    p.torus("Metal", 0.42, 0.06, (0, -0.32, TOP), rot=(math.pi / 2, 0, 0))
    p.gem("Gem", 0.18, (0, 0, -0.45), rot=(math.pi, 0, 0), stretch=2.2, verts=8)
    p.build()


PICKS = {"Rift": rift, "Copper": copper, "Crystal": crystal, "Magma": magma, "Void": void, "Rainbow": rainbow}

if __name__ == "__main__":
    argv = sys.argv[sys.argv.index("--") + 1 :] if "--" in sys.argv else []
    for name, fn in PICKS.items():
        if argv and name not in argv:
            continue
        bpy.ops.wm.read_factory_settings(use_empty=True)
        fn()
