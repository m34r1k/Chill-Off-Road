"""Writes a car out as a .glb next to its .blend, which tools/build_car.gd reads:

    blender --background art/suv.blend --python art/export_car.py

Run this after changing the model by hand in Blender, then build the car again.
Objects keep their names (Body, Hood, Glass, DoorGlass, HeadlightL, HeadlightR,
TailLights), and materials are matched to the game's by name.
"""
import os

import bpy

PARTS = ["Body", "Hood", "Glass", "DoorGlass", "HeadlightL", "HeadlightR", "TailLights"]
missing = [name for name in PARTS if name not in bpy.data.objects]
if missing:
    raise SystemExit("Not in this file: " + ", ".join(missing))
for obj in bpy.data.objects:
    obj.select_set(obj.name in PARTS)
path = os.path.splitext(bpy.data.filepath)[0] + ".glb"
bpy.ops.export_scene.gltf(filepath=path, use_selection=True, export_apply=True, export_animations=False, export_texcoords=False)
print("Saved", path)
