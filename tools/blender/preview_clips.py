"""Headless Blender preview of the procedural R15 clips (assets/animations/clips.json).

Builds a blocky R15 rig out of joint empties (FK only, Roblox axes converted to Blender),
poses it at sampled keyframes, renders side + front views with Workbench and writes one
contact sheet PNG per clip. Lets us SEE animations without Studio.

  blender --background --python tools/blender/preview_clips.py -- clips.json outdir [Clip ...]
"""
import json
import math
import sys

import bpy
import numpy as np
from mathutils import Euler, Matrix, Quaternion, Vector

argv = sys.argv[sys.argv.index("--") + 1 :]
CLIPS_JSON, OUT_DIR = argv[0], argv[1]
ONLY = set(argv[2:])

# Roblox (x right, y up, z back) -> Blender (x right, y forward, z up)
P = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))


def bv(v):
    return Vector((v[0], -v[2], v[1]))


# name: (parent, pivot(rob), mesh center(rob), size(rob), color)
R = (0.9, 0.25, 0.25, 1)
L = (0.25, 0.45, 0.95, 1)
T = (0.7, 0.7, 0.72, 1)
H = (0.95, 0.8, 0.6, 1)
PARTS = {
    "LowerTorso": (None, (0, 2.2, 0), (0, 2.2, 0), (2, 0.4, 1), T),
    "UpperTorso": ("LowerTorso", (0, 2.4, 0), (0, 3.2, 0), (2, 1.6, 1), T),
    "Head": ("UpperTorso", (0, 4.0, 0), (0, 4.55, 0), (1.2, 1.1, 1.2), H),
    "RightUpperArm": ("UpperTorso", (1.5, 3.6, 0), (1.5, 3.0, 0), (1, 1.2, 1), R),
    "RightLowerArm": ("RightUpperArm", (1.5, 2.4, 0), (1.5, 1.9, 0), (1, 1.0, 1), R),
    "RightHand": ("RightLowerArm", (1.5, 1.4, 0), (1.5, 1.2, 0), (1, 0.4, 1), R),
    "LeftUpperArm": ("UpperTorso", (-1.5, 3.6, 0), (-1.5, 3.0, 0), (1, 1.2, 1), L),
    "LeftLowerArm": ("LeftUpperArm", (-1.5, 2.4, 0), (-1.5, 1.9, 0), (1, 1.0, 1), L),
    "LeftHand": ("LeftLowerArm", (-1.5, 1.4, 0), (-1.5, 1.2, 0), (1, 0.4, 1), L),
    "RightUpperLeg": ("LowerTorso", (0.5, 2.0, 0), (0.5, 1.5, 0), (1, 0.95, 1), R),
    "RightLowerLeg": ("RightUpperLeg", (0.5, 1.05, 0), (0.5, 0.7, 0), (1, 0.75, 1), R),
    "RightFoot": ("RightLowerLeg", (0.5, 0.3, 0), (0.5, 0.15, 0), (1, 0.3, 1.4), R),
    "LeftUpperLeg": ("LowerTorso", (-0.5, 2.0, 0), (-0.5, 1.5, 0), (1, 0.95, 1), L),
    "LeftLowerLeg": ("LeftUpperLeg", (-0.5, 1.05, 0), (-0.5, 0.7, 0), (1, 0.75, 1), L),
    "LeftFoot": ("LeftLowerLeg", (-0.5, 0.3, 0), (-0.5, 0.15, 0), (1, 0.3, 1.4), L),
}
ORDER = list(PARTS)

bpy.ops.wm.read_factory_settings(use_empty=True)
joints = {}
for name in ORDER:
    parent, pivot, center, size, color = PARTS[name]
    e = bpy.data.objects.new("J_" + name, None)
    bpy.context.scene.collection.objects.link(e)
    if parent:
        e.parent = joints[parent]
    joints[name] = e
    mesh = bpy.data.meshes.new(name)
    bpy.ops.object.select_all(action="DESELECT")
    import bmesh

    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.to_mesh(mesh)
    bm.free()
    o = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(o)
    o.parent = e
    o.scale = (size[0], size[2], size[1])
    o.location = bv(center) - bv(pivot)
    o.color = color

REST = {}
for name in ORDER:
    parent, pivot = PARTS[name][0], PARTS[name][1]
    off = bv(pivot) - (bv(PARTS[parent][1]) if parent else Vector((0, 0, 0)))
    REST[name] = Matrix.Translation(off)


def rob_rot(rx, ry, rz):
    # CFrame.Angles(rx, ry, rz) == Rx * Ry * Rz
    m = Euler((math.radians(rx), 0, 0)).to_matrix() @ Euler((0, math.radians(ry), 0)).to_matrix()
    m = m @ Euler((0, 0, math.radians(rz))).to_matrix()
    return m


def pose_for(frame_pose, part):
    s = frame_pose.get(part)
    if not s:
        return Vector((0, 0, 0)), Quaternion()
    q = (P @ rob_rot(*s[:3]) @ P.transposed()).to_quaternion()
    return bv(s[3:6]), q


def apply(clip, t):
    fr = clip["frames"]
    a, b = fr[0], fr[-1]
    for i in range(len(fr) - 1):
        if fr[i]["t"] <= t <= fr[i + 1]["t"]:
            a, b = fr[i], fr[i + 1]
            break
    span = max(b["t"] - a["t"], 1e-6)
    k = min(1, max(0, (t - a["t"]) / span))
    k = k * k * (3 - 2 * k)
    for name in ORDER:
        pa, qa = pose_for(a["pose"], name)
        pb, qb = pose_for(b["pose"], name)
        loc = pa.lerp(pb, k)
        q = qa.slerp(qb, k)
        joints[name].matrix_basis = REST[name] @ Matrix.Translation(loc) @ q.to_matrix().to_4x4()


# scene
sc = bpy.context.scene
sc.render.engine = "BLENDER_WORKBENCH"
sc.display.shading.light = "FLAT"
sc.display.shading.color_type = "OBJECT"
sc.display.shading.show_object_outline = True
sc.render.resolution_x, sc.render.resolution_y = 220, 300
sc.render.image_settings.file_format = "PNG"
sc.world = bpy.data.worlds.new("w")
sc.world.color = (0.82, 0.86, 0.9)
sc.view_settings.view_transform = "Standard"
cam_data = bpy.data.cameras.new("cam")
cam_data.type = "ORTHO"
cam_data.ortho_scale = 8.5
cam = bpy.data.objects.new("cam", cam_data)
sc.collection.objects.link(cam)
sc.camera = cam
# ground slab
g = bpy.data.meshes.new("g")
bm = bmesh.new()
bmesh.ops.create_cube(bm, size=1.0)
bm.to_mesh(g)
bm.free()
ground = bpy.data.objects.new("ground", g)
sc.collection.objects.link(ground)
ground.scale = (20, 20, 0.1)
ground.location = (0, 0, -0.05)
ground.color = (0.5, 0.55, 0.5, 1)


def view(side):
    focus = Vector((0, 0, 2.4))
    if side:
        cam.location = focus + Vector((14, 0, 0))
    else:
        cam.location = focus + Vector((0, 14, 0))
    d = focus - cam.location
    cam.rotation_euler = d.to_track_quat("-Z", "Y").to_euler()


def render(path):
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    img = bpy.data.images.load(path)
    w, h = img.size
    arr = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    bpy.data.images.remove(img)
    return arr


clips = json.load(open(CLIPS_JSON))
for cname, clip in sorted(clips.items()):
    if ONLY and cname not in ONLY:
        continue
    times = sorted({f["t"] for f in clip["frames"]})
    if len(times) > 7:  # keep sheets readable: evenly pick, always keep marker frames
        keep = {f["t"] for f in clip["frames"] if f.get("marker")}
        step = (len(times) - 1) / 6
        keep |= {times[round(i * step)] for i in range(7)}
        times = sorted(keep)
    rows = []
    for side in (True, False):
        view(side)
        cells = []
        for i, t in enumerate(times):
            apply(clip, t)
            bpy.context.view_layer.update()
            cells.append(render(f"{OUT_DIR}/_tmp.png"))
        rows.append(np.concatenate(cells, axis=1))
    sheet = np.concatenate(rows, axis=0)
    out = bpy.data.images.new("sheet", sheet.shape[1], sheet.shape[0], alpha=True)
    out.pixels = sheet.flatten().tolist()
    out.filepath_raw = f"{OUT_DIR}/{cname}.png"
    out.file_format = "PNG"
    out.save()
    bpy.data.images.remove(out)
    print("SHEET", cname, [round(t, 2) for t in times])
