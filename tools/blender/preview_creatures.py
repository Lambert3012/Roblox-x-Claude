# Renders all creature FBX exports into one contact sheet (quick shape/color check).
# blender -b --factory-startup --python tools/blender/preview_creatures.py -- out.png
import math
import os
import sys

import bpy

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".."))
SRC = os.path.join(ROOT, "assets", "exports", "creatures")
OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.join(ROOT, "creatures_preview.png")

# rough palette per tag (Studio uses CreatureVisual.PALETTE; this is just for the preview)
COL = {
    "Body": (0.55, 0.55, 0.6), "Body2": (0.4, 0.4, 0.45), "EyeW": (1, 1, 1), "Pupil": (0.02, 0.02, 0.05),
    "Shine": (1, 1, 1), "Iris": (0.1, 0.6, 1), "Crystal": (0.4, 1, 0.8), "Glow": (1, 0.8, 0.2), "Moss": (0.3, 0.7, 0.2),
    "Wing": (0.6, 0.9, 1), "Wing2": (1, 0.5, 0.1), "Mouth": (0.3, 0.05, 0.1), "Blush": (1, 0.5, 0.6),
}


def mat(name, c):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*c, 1)
    b.inputs["Roughness"].default_value = 0.4
    return m


bpy.ops.wm.read_factory_settings(use_empty=True)
sc = bpy.context.scene
for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
    try:
        sc.render.engine = eng
        break
    except TypeError:
        pass
sc.render.resolution_x, sc.render.resolution_y = 1600, 800
sc.render.film_transparent = False
w = bpy.data.worlds.new("W")
w.use_nodes = True
bg = next(n for n in w.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs[0].default_value = (0.85, 0.82, 0.75, 1)
sc.world = w
files = sorted(f for f in os.listdir(SRC) if f.endswith(".fbx"))
for i, f in enumerate(files):
    before = set(bpy.data.objects)
    bpy.ops.import_scene.fbx(filepath=os.path.join(SRC, f))
    new = [o for o in bpy.data.objects if o not in before and o.type == "MESH"]
    col, row = i % 8, i // 8
    for o in new:
        tag = o.name.split("_")[-1].split(".")[0]
        c = COL.get(tag, ((hash(tag) % 7) / 7, (hash(tag) % 5) / 5, (hash(tag) % 3) / 3))
        o.data.materials.clear()
        o.data.materials.append(mat(tag, c))
        o.location.x += (col - 3.5) * 5
        o.location.z += (0.5 - row) * 5.5 - 1
for o in bpy.data.objects:
    if o.type == "MESH":
        o.select_set(False)
cam = bpy.data.objects.new("C", bpy.data.cameras.new("C"))
cam.data.type = "ORTHO"
cam.data.ortho_scale = 42
sc.collection.objects.link(cam)
cam.location = (-14, -38, 10)
cam.rotation_euler = (math.radians(78), 0, math.radians(-20))
sc.camera = cam
sun = bpy.data.objects.new("S", bpy.data.lights.new("S", "SUN"))
sun.data.energy = 4
sun.rotation_euler = (math.radians(50), math.radians(20), math.radians(-30))
sc.collection.objects.link(sun)
sc.render.filepath = OUT
bpy.ops.render.render(write_still=True)
print("[preview]", OUT)
