"""Joe's key: a brass head with a sculpted face, a loop with a hole, and a toothed shaft.

Run inside Blender. Builds a scene named JoeKey (other scenes are left alone). Front faces -Y, up is +Z, the head
centre is the origin. The face moves by moving whole pieces (lids, brows, lips, mouth), so no shape keys are needed.
"""

import math

import bmesh
import bpy
from mathutils import Vector

scene = bpy.data.scenes.get("JoeKey") or bpy.data.scenes.new("JoeKey")
bpy.context.window.scene = scene
for ob in list(scene.collection.objects):
    bpy.data.objects.remove(ob, do_unlink=True)

HEAD_W, HEAD_H = 1.0, 1.08
FACE = 1.2  # size of the features within the head


def material(name, rgb, metallic, rough):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = (*rgb, 1)
    b.inputs["Metallic"].default_value = metallic
    b.inputs["Roughness"].default_value = rough
    return m


GOLD = material("KeyGold", (0.55, 0.31, 0.055), 1.0, 0.34)
LIP = material("KeyLip", (0.40, 0.19, 0.045), 1.0, 0.30)
SHADE = material("KeyShade", (0.20, 0.10, 0.02), 1.0, 0.45)
VOID = material("KeyMouth", (0.012, 0.004, 0.002), 0.0, 0.9)


def finish(name, bm, mat, smooth=True):
    name = "Key_" + name
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = smooth
    ob = bpy.data.objects.new(name, me)
    scene.collection.objects.link(ob)
    return ob


def bump(x, z, cx, cz, sx, sz, h):
    return h * math.exp(-(((x - cx) / sx) ** 2 + ((z - cz) / sz) ** 2))


def face_depth(x, z):
    """How far the front of the head stands out at (x, z)."""
    r2 = (x / HEAD_W) ** 2 + (z / HEAD_H) ** 2
    d = 0.1 + 0.2 * max(0.0, 1 - r2) ** 0.5
    x, z = x / FACE, z / FACE
    for s in (-1, 1):
        d += bump(x, z, s * 0.34, 0.36, 0.27, 0.085, 0.085)  # brow ridge
        d += bump(x, z, s * 0.34, 0.17, 0.2, 0.12, -0.085)  # eye socket
        d += bump(x, z, s * 0.35, 0.0, 0.15, 0.045, 0.035)  # bag under the eye
        d += bump(x, z, s * 0.34, 0.16, 0.13, 0.075, 0.075)  # eyeball
        d += bump(x, z, s * 0.52, -0.12, 0.24, 0.2, 0.06)  # cheek
        d += bump(x, z, s * 0.155, -0.15, 0.085, 0.07, 0.11)  # nostril wing
        d += bump(x, z, s * 0.3, -0.34, 0.07, 0.17, -0.035)  # laugh line
    d += bump(x, z, 0, 0.14, 0.085, 0.2, 0.075)  # nose bridge
    d += bump(x, z, 0, -0.1, 0.14, 0.1, 0.18)  # nose tip
    d += bump(x, z, 0, -0.43, 0.34, 0.14, 0.05)  # muzzle
    d += bump(x, z, 0, -0.74, 0.26, 0.12, 0.085)  # chin
    # slight imperfections so it does not read as machined
    d += 0.006 * math.sin(x * 13 + z * 7) * math.sin(z * 17 - x * 5)
    # raised rim round the face (measured on the whole head, not the features)
    d += 0.05 * math.exp(-(((math.sqrt(r2) - 0.92) / 0.045) ** 2))
    return d


def head():
    bm = bmesh.new()
    rings, segs = 56, 112

    def disc(front):
        sign = -1 if front else 1
        centre = bm.verts.new((0, sign * (face_depth(0, 0) if front else 0.24), 0))
        grid = []
        for i in range(1, rings + 1):
            r = i / rings
            row = []
            for j in range(segs):
                a = j / segs * math.tau
                x, z = math.cos(a) * r * HEAD_W, math.sin(a) * r * HEAD_H
                depth = face_depth(x, z) if front else 0.1 + 0.14 * max(0.0, 1 - r * r) ** 0.5
                if i == rings:
                    depth = 0.09
                row.append(bm.verts.new((x, sign * depth, z)))
            grid.append(row)
        for j in range(segs):
            bm.faces.new((centre, grid[0][j], grid[0][(j + 1) % segs]))
        for a, b in zip(grid, grid[1:]):
            for j in range(segs):
                bm.faces.new((a[j], b[j], b[(j + 1) % segs], a[(j + 1) % segs]))
        return grid[-1]

    f, k = disc(True), disc(False)
    for j in range(segs):
        bm.faces.new((f[j], k[j], k[(j + 1) % segs], f[(j + 1) % segs]))
    return finish("Head", bm, GOLD)


def tube(name, points, radii, mat, sides=14):
    """A smooth tapered tube along a path (used for lips, brows, lids and the loop)."""
    bm = bmesh.new()
    rows = []
    n = len(points)
    for i, p in enumerate(points):
        t = (points[min(i + 1, n - 1)] - points[max(i - 1, 0)]).normalized()
        side = t.cross(Vector((0, 1, 0))).normalized()
        up = side.cross(t).normalized()
        rows.append(
            [
                bm.verts.new(p + side * math.cos(a) * radii[i] + up * math.sin(a) * radii[i])
                for a in (s / sides * math.tau for s in range(sides))
            ]
        )
    for a, b in zip(rows, rows[1:]):
        for j in range(sides):
            bm.faces.new((a[j], a[(j + 1) % sides], b[(j + 1) % sides], b[j]))
    bm.faces.new(rows[0])
    bm.faces.new(list(reversed(rows[-1])))
    return finish(name, bm, mat)


def on_face(x, z, lift):
    return Vector((x, -(face_depth(x, z) + lift), z))


def curve(name, x0, x1, zf, rf, lift, mat, n=28):
    pts, radii = [], []
    for i in range(n + 1):
        u = i / n
        x = x0 + (x1 - x0) * u
        pts.append(on_face(x * FACE, zf(u) * FACE, lift))
        radii.append(rf(u) * FACE)
    return tube(name, pts, radii, mat)


head()

for side, label in ((-1, "L"), (1, "R")):
    cx = side * 0.34
    # brow: a soft ridge, heavier toward the nose
    curve(f"Brow{label}", cx - 0.21, cx + 0.21, lambda u: 0.36 + 0.035 * math.sin(u * math.pi),
          lambda u: 0.012 + 0.026 * math.sin(u * math.pi) ** 0.7, -0.004, SHADE)
    # heavy upper lid: a thick fold drooping over the eye
    curve(f"Lid{label}", cx - 0.19, cx + 0.19, lambda u: 0.17 + 0.025 * math.sin(u * math.pi),
          lambda u: 0.014 + 0.07 * math.sin(u * math.pi) ** 0.6, -0.008, GOLD)
    # the line of the nearly shut eye
    curve(f"Eye{label}", cx - 0.15, cx + 0.15, lambda u: 0.112 - 0.012 * math.sin(u * math.pi),
          lambda u: 0.004 + 0.016 * math.sin(u * math.pi) ** 0.6, 0.002, VOID)

# mouth: the lips are separate so they can part; the dark of the mouth sits between them
curve("LipUpper", -0.3, 0.3,
      lambda u: -0.385 + 0.045 * math.sin(u * math.pi) - 0.022 * math.exp(-(((u - 0.5) / 0.09) ** 2)),
      lambda u: 0.012 + 0.058 * math.sin(u * math.pi) ** 0.7, 0.014, LIP)
curve("LipLower", -0.28, 0.28, lambda u: -0.435 - 0.075 * math.sin(u * math.pi),
      lambda u: 0.012 + 0.07 * math.sin(u * math.pi) ** 0.7, 0.014, LIP)

# mouth cavity: an oval that hugs the face; hidden when shut, scaled open in the game
bm = bmesh.new()
cz = -0.43 * FACE
centre = bm.verts.new(on_face(0, cz, 0.018))
rim = [
    bm.verts.new(on_face(math.cos(a) * 0.22 * FACE, cz + math.sin(a) * 0.035 * FACE, 0.012))
    for a in (i / 32 * math.tau for i in range(32))
]
for i in range(32):
    bm.faces.new((centre, rim[i], rim[(i + 1) % 32]))
finish("Mouth", bm, VOID)

# loop with a hole, on top of the head
ring = [Vector((math.sin(a) * 0.25, 0, HEAD_H + 0.13 + math.cos(a) * 0.23)) for a in (i / 40 * math.tau for i in range(41))]
tube("Loop", ring, [0.095] * 41, GOLD)

# shaft: a flat blade with jagged teeth down one side and a groove
profile = [
    (-0.27, -0.92), (0.25, -0.92), (0.25, -1.22), (0.34, -1.32), (0.2, -1.45), (0.2, -1.62), (0.43, -1.82),
    (0.2, -1.98), (0.2, -2.12), (0.38, -2.3), (0.18, -2.46), (0.31, -2.64), (0.15, -2.8), (0.15, -2.98),
    (-0.04, -3.24), (-0.2, -2.98), (-0.2, -2.2), (-0.27, -2.08), (-0.27, -1.3),
]
bm = bmesh.new()
verts = [bm.verts.new((x, -0.11, z)) for x, z in profile]
face = bm.faces.new(verts)
ext = bmesh.ops.extrude_face_region(bm, geom=[face])
bmesh.ops.translate(bm, verts=[v for v in ext["geom"] if isinstance(v, bmesh.types.BMVert)], vec=(0, 0.22, 0))
bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.035, segments=2, affect="EDGES")
finish("Shaft", bm, GOLD, smooth=False)
for i, x in enumerate((-0.1, 0.07)):
    tube(f"Groove{i}", [Vector((x, -0.108, -1.05)), Vector((x, -0.108, -2.0)), Vector((x, -0.108, -2.85))],
         [0.028, 0.03, 0.008], SHADE, 8)

# camera and lights for the preview render
cam = bpy.data.objects.new("KeyCam", bpy.data.cameras.new("KeyCam"))
cam.location, cam.rotation_euler = (3.0, -15.0, -0.95), (math.radians(90), 0, math.radians(11.3))
cam.data.lens = 90
scene.collection.objects.link(cam)
scene.camera = cam
for i, (loc, power, color) in enumerate(
    (((-3, -4, 2.5), 260, (1, 0.93, 0.82)), ((4, -3, 0), 90, (0.75, 0.82, 1)), ((1, 3, 2), 220, (1, 0.7, 0.4)))
):
    light = bpy.data.lights.new(f"KeyLight{i}", "AREA")
    light.energy, light.color, light.size = power, color, 2.5
    ob = bpy.data.objects.new(light.name, light)
    ob.location = loc
    ob.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(ob)
world = bpy.data.worlds.get("KeyWorld") or bpy.data.worlds.new("KeyWorld")
world.use_nodes = True
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs["Color"].default_value = (0.09, 0.075, 0.07, 1)
scene.world = world

print({o.name: len(o.data.polygons) for o in scene.collection.objects if o.type == "MESH"})

# expressions, as offsets of the pieces (the game applies the same numbers, see JoeKeyFace.luau):
# (lid drop, brow tilt in degrees toward the nose, upper lip rise, lower lip drop, mouth width, mouth height)
POSES = {
    "Neutral": (0.0, 0, 0.0, 0.0, 0.0, 0.0),
    "Singing": (-0.02, -6, 0.03, 0.15, 0.7, 4.0),
    "Screaming": (-0.05, 14, 0.07, 0.27, 0.95, 7.5),
    "Angry": (-0.025, 24, 0.03, 0.05, 1.0, 1.4),
    "Sleeping": (0.055, -8, 0.0, 0.015, 0.4, 0.6),
    "Demonic": (-0.06, 28, 0.06, 0.2, 1.1, 5.0),
}
