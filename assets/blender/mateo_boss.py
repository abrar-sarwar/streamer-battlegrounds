"""Boss Mateo O. Algo: head and astronaut torso, built in code and exported as Luau mesh data.

Run headless:  blender -b --factory-startup --python assets/blender/mateo_boss.py -- <render_dir>

Writes src/client/Fx/Lib/MateoMesh{Head,Torso}.luau (vertices, vertex colours, triangles) so the game can build the model
with EditableMesh and no uploaded asset, and renders review images into <render_dir>.
Blender space: face toward -y, up +z. Roblox space: (-x, z, y), a proper rotation, so winding is kept.
"""

import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector, noise

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "..", "..", "src", "client", "Fx", "Lib", "MateoMeshHead.luau")
RENDER_DIR = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else "/tmp"

bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

SKIN = (186, 128, 96)
SKIN_SHADE = (150, 96, 72)
SKIN_ROSY = (190, 112, 90)
LIP = (170, 98, 90)
LIP_LINE = (112, 60, 56)
BROW = (72, 48, 38)
EYE_WHITE = (214, 202, 192)
IRIS = (48, 28, 18)
SUIT = (226, 224, 218)
SUIT_SHADE = (170, 170, 168)
METAL = (150, 154, 162)
DARK = (46, 48, 56)
RED = (176, 40, 44)
BLUE = (28, 60, 140)
WHITE = (238, 238, 238)


def lerp(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def gauss(x, z, cx, cz, sx, sz):
    return math.exp(-(((x - cx) / sx) ** 2 + ((z - cz) / sz) ** 2))


def spline(table, z):
    """Piecewise Catmull-Rom through (z, value) pairs."""
    if z <= table[0][0]:
        return table[0][1]
    if z >= table[-1][0]:
        return table[-1][1]
    for i in range(len(table) - 1):
        z0, v0 = table[i]
        z1, v1 = table[i + 1]
        if z0 <= z <= z1:
            p = table[max(i - 1, 0)][1]
            n = table[min(i + 2, len(table) - 1)][1]
            t = (z - z0) / (z1 - z0)
            return 0.5 * (
                2 * v0
                + (v1 - p) * t
                + (2 * p - 5 * v0 + 4 * v1 - n) * t * t
                + (3 * v0 - p - 3 * v1 + n) * t * t * t
            )
    return table[-1][1]


# half width, front depth and back depth of the head+neck by height: a narrow dome over enormous jowls
WIDTH = [(-1.12, 0.78), (-0.9, 1.03), (-0.62, 1.16), (-0.3, 1.13), (0.05, 0.99), (0.4, 0.88), (0.72, 0.78),
         (0.98, 0.58), (1.14, 0.3), (1.19, 0.0)]
FRONT = [(-1.12, 0.55), (-0.9, 0.78), (-0.62, 0.92), (-0.3, 0.9), (0.05, 0.8), (0.4, 0.77), (0.72, 0.68),
         (0.98, 0.5), (1.14, 0.27), (1.19, 0.0)]
BACK = [(-1.12, 0.62), (-0.9, 0.84), (-0.62, 0.9), (-0.3, 0.93), (0.05, 0.9), (0.4, 0.9), (0.72, 0.8),
        (0.98, 0.58), (1.14, 0.3), (1.19, 0.0)]

RINGS, SEGS = 64, 76
EYE_X, EYE_Z = 0.285, 0.30


def head_point(i, j):
    z = -1.12 + (1.19 + 1.12) * (i / RINGS)
    a = j / SEGS * math.tau
    ca, sa = math.cos(a), math.sin(a)  # sa < 0 is the front
    w = spline(WIDTH, z)
    d = spline(FRONT, z) if sa < 0 else spline(BACK, z)
    e = 0.86  # slightly boxy cross-section
    x = w * math.copysign(abs(ca) ** e, ca)
    y = d * math.copysign(abs(sa) ** e, sa)
    if sa < 0:
        front = min(1.0, -sa * 1.6)
        out = 0.0
        for s in (-1, 1):
            out += 0.075 * gauss(x, z, s * 0.29, 0.455, 0.23, 0.085)  # heavy brow
            out -= 0.15 * gauss(x, z, s * EYE_X, EYE_Z, 0.17, 0.085)  # sunken eyes
            out += 0.05 * gauss(x, z, s * EYE_X, EYE_Z - 0.13, 0.17, 0.05)  # bags
            out += 0.12 * gauss(x, z, s * 0.52, 0.02, 0.27, 0.2)  # cheeks
            out += 0.14 * gauss(x, z, s * 0.135, 0.045, 0.09, 0.07)  # nostril wings
            out -= 0.07 * gauss(x, z, s * 0.105, -0.02, 0.045, 0.028)  # nostrils
            out -= 0.05 * gauss(x, z, s * (0.30 + (0.04 - z) * 0.55), z, 0.05, 0.18) * gauss(0, z, 0, -0.13, 1, 0.2)
        out += 0.07 * gauss(x, z, 0, 0.25, 0.085, 0.19)  # flat nose bridge
        out += 0.22 * gauss(x, z, 0, 0.085, 0.14, 0.095)  # nose tip
        out += 0.1 * gauss(x, z, 0, -0.34, 0.52, 0.26)  # muzzle under the lips
        out += 0.07 * gauss(x, z, 0, -0.66, 0.32, 0.1)  # chin
        # creases: under the chin, then a second roll
        out -= 0.055 * gauss(0, z, 0, -0.8 + 0.2 * (x / 1.1) ** 2, 1, 0.055) * gauss(x, 0, 0, 0, 0.72, 1)
        out += 0.04 * gauss(0, z, 0, -0.92 + 0.2 * (x / 1.1) ** 2, 1, 0.07) * gauss(x, 0, 0, 0, 0.7, 1)
        y -= out * front
    y -= 0.0
    # neck rolls wrap right round to the back
    roll = 1 + 0.022 * math.sin(z * 15.0) * max(0.0, min(1.0, (-0.45 - z) * 4))
    return Vector((x * roll, y * roll, z))


def head_colour(p):
    x, y, z = p
    c = SKIN
    n = noise.noise(p * 7.0)
    c = lerp(c, SKIN_ROSY, 0.35 * n + 0.2 * (gauss(x, z, 0.5, 0.02, 0.24, 0.18) + gauss(x, z, -0.5, 0.02, 0.24, 0.18)))
    if y < 0:
        shade = 0.0
        for s in (-1, 1):
            shade += 0.8 * gauss(x, z, s * EYE_X, EYE_Z + 0.02, 0.17, 0.08)
            shade += 1.0 * gauss(x, z, s * 0.105, -0.015, 0.045, 0.026)
        shade += 0.55 * gauss(0, z, 0, -0.8 + 0.2 * (x / 1.1) ** 2, 1, 0.045) * gauss(x, 0, 0, 0, 0.75, 1)
        shade += 0.35 * gauss(0, z, 0, -0.98 + 0.2 * (x / 1.1) ** 2, 1, 0.03) * gauss(x, 0, 0, 0, 0.7, 1)
        c = lerp(c, SKIN_SHADE, min(1.0, shade))
        c = lerp(c, SKIN_SHADE, 0.45 * gauss(x, z, 0, -0.5, 0.45, 0.05))  # the shadow the lower lip throws
        c = lerp(c, (112, 92, 82), 0.18 * gauss(x, z, 0, -0.6, 0.35, 0.14))  # stubble
    return c


parts = []  # (verts, colours, tris)


def add_mesh(group, verts, colours, tris):
    parts.append((group, verts, colours, tris))


def outward_fix(verts, tris, centre):
    fixed = []
    for a, b, c in tris:
        n = (verts[b] - verts[a]).cross(verts[c] - verts[a])
        mid = (verts[a] + verts[b] + verts[c]) / 3
        if n.dot(mid - centre) < 0:
            b, c = c, b
        fixed.append((a, b, c))
    return fixed


def grid_mesh(group, rows, cols, point, colour, wrap=True, centre=None, cap_top=False, cap_bottom=False):
    verts, colours, tris = [], [], []
    width = cols if wrap else cols + 1
    for i in range(rows + 1):
        for j in range(width):
            p = point(i, j)
            verts.append(p)
            colours.append(colour(p, i, j))
    for i in range(rows):
        for j in range(cols):
            a = i * width + j
            b = i * width + (j + 1) % width if wrap else a + 1
            c, d = a + width, b + width
            tris.append((a, b, d))
            tris.append((a, d, c))
    for cap, row in ((cap_bottom, 0), (cap_top, rows)):
        if cap:
            mid = sum((verts[row * width + j] for j in range(width)), Vector()) / width
            verts.append(mid)
            colours.append(colour(mid, row, 0))
            for j in range(cols):
                tris.append((len(verts) - 1, row * width + j, row * width + (j + 1) % width))
    ctr = centre or (sum(verts, Vector()) / len(verts))
    add_mesh(group, verts, colours, outward_fix(verts, tris, ctr))


def ellipsoid(group, centre, radii, colour, rows=10, cols=14, tilt=0.0):
    c, s = math.cos(tilt), math.sin(tilt)

    def point(i, j):
        v = -math.pi / 2 + math.pi * i / rows
        u = math.tau * j / cols
        x = radii[0] * math.cos(v) * math.cos(u)
        y = radii[1] * math.cos(v) * math.sin(u)
        z = radii[2] * math.sin(v)
        return Vector(centre) + Vector((x * c - z * s, y, x * s + z * c))

    grid_mesh(group, rows, cols, point, lambda p, i, j: colour(p) if callable(colour) else colour,
              centre=Vector(centre))


def tube(group, path, radius, colour, sides=14):
    """path: list of Vector; radius(t) -> (across, depth)."""
    n = len(path)

    def point(i, j):
        t = (path[min(i + 1, n - 1)] - path[max(i - 1, 0)]).normalized()
        side = t.cross(Vector((0, 1, 0))).normalized()
        up = side.cross(t).normalized()
        ru, rd = radius(i / (n - 1))
        a = math.tau * j / sides
        return path[i] + side * (math.cos(a) * ru) + up * (math.sin(a) * rd)

    verts, colours, tris = [], [], []
    for i in range(n):
        for j in range(sides):
            p = point(i, j)
            verts.append(p)
            colours.append(colour(i / (n - 1), j / sides))
    for i in range(n - 1):
        for j in range(sides):
            a = i * sides + j
            b = i * sides + (j + 1) % sides
            tri_pair = ((a, b, b + sides), (a, b + sides, a + sides))
            for t3 in tri_pair:
                mid = sum((verts[k] for k in t3), Vector()) / 3
                axis = (path[i] + path[i + 1]) / 2
                nrm = (verts[t3[1]] - verts[t3[0]]).cross(verts[t3[2]] - verts[t3[0]])
                tris.append(t3 if nrm.dot(mid - axis) >= 0 else (t3[0], t3[2], t3[1]))
    add_mesh(group, verts, colours, tris)


# ───────────── head ─────────────
grid_mesh("Head", RINGS, SEGS, head_point, lambda p, i, j: head_colour(p), centre=Vector((0, 0, 0)),
          cap_top=True, cap_bottom=True)


def surface_y(x, z):
    """Front surface depth of the head at (x, z)."""
    i = round((z + 1.12) / 2.31 * RINGS)
    best = None
    for j in range(SEGS):
        p = head_point(max(0, min(RINGS, i)), j)
        if p.y < 0 and (best is None or abs(p.x - x) < abs(best.x - x)):
            best = p
    return best.y


def nose_blob(x, z, rx, ry, rz, lift, colour):
    ellipsoid("Head", (x, surface_y(x, z) + ry - lift, z), (rx, ry, rz), colour, 12, 16)


nose_blob(0, 0.2, 0.08, 0.1, 0.17, 0.035, SKIN)
nose_blob(0, 0.065, 0.13, 0.15, 0.1, 0.1, lerp(SKIN, SKIN_ROSY, 0.5))
for s in (-1, 1):
    nose_blob(s * 0.135, 0.035, 0.085, 0.11, 0.065, 0.075, SKIN)
    ellipsoid("Head", (s * 0.082, surface_y(s * 0.082, -0.01) - 0.05, -0.006), (0.043, 0.03, 0.017), (92, 48, 42), 6, 10)

# lips: very thick and wide; the upper lip arches up in the middle, the lower one hangs and pushes forward
def lip_path(z_of, y_off, half, count=21):
    out = []
    for k in range(count):
        u = -1 + 2 * k / (count - 1)
        x = u * half
        out.append(Vector((x, surface_y(x * 0.93, z_of(u)) - y_off * (1 - u * u) - 0.015, z_of(u))))
    return out


def upper_z(u):
    return -0.215 + 0.075 * math.exp(-(((abs(u) - 0.3) / 0.3) ** 2)) - 0.1 * u * u


def lower_z(u):
    return -0.40 + 0.075 * u * u * u * u


def lip_colour(t, a):
    return lerp(LIP, SKIN_ROSY, abs(t - 0.5) * 1.7 - 0.25)


tube("Head", lip_path(upper_z, 0.1, 0.55), lambda t: (0.022 + 0.082 * math.sin(math.pi * t) ** 0.55,) * 2,
     lip_colour)
tube("Jaw", lip_path(lower_z, 0.14, 0.50), lambda t: (0.025 + 0.12 * math.sin(math.pi * t) ** 0.6,) * 2,
     lip_colour)
tube("Head", lip_path(lambda u: -0.295 + 0.01 * u * u - 0.02 * (u ** 4), 0.14, 0.52),
     lambda t: (0.01 + 0.016 * math.sin(math.pi * t),) * 2, lambda t, a: LIP_LINE, sides=8)
# the crease above the upper lip (the big outline in the photo)
tube("Head", lip_path(lambda u: upper_z(u) + 0.115 - 0.035 * u * u, 0.035, 0.52),
     lambda t: (0.006 + 0.008 * math.sin(math.pi * t),) * 2, lambda t, a: SKIN_SHADE, sides=8)

for s in (-1, 1):
    ey = surface_y(s * EYE_X, EYE_Z)
    ellipsoid("Head", (s * EYE_X, ey + 0.035, EYE_Z), (0.112, 0.058, 0.055), EYE_WHITE)
    ellipsoid("Head", (s * (EYE_X - 0.008), ey - 0.018, EYE_Z - 0.004), (0.043, 0.012, 0.043), IRIS, 8, 12)
    ellipsoid("Head", (s * (EYE_X - 0.022), ey - 0.03, EYE_Z + 0.008), (0.008, 0.005, 0.008), WHITE, 6, 8)
    # lids: heavy upper lid, thin lower
    for dz, rr, col in ((0.05, 0.03, SKIN), (-0.054, 0.018, SKIN)):
        path = [Vector((s * (EYE_X + 0.125 * u), surface_y(s * (EYE_X + 0.1 * u), EYE_Z) - 0.03 + 0.035 * u * u,
                        EYE_Z + dz * (1 - 0.8 * u * u))) for u in [-1 + k / 5 for k in range(11)]]
        tube("Head", path, lambda t, rr=rr: (rr * (0.3 + 0.7 * math.sin(math.pi * t)),) * 2,
             lambda t, a, col=col: col, sides=8)
    # thin brows
    path = [Vector((s * (0.12 + 0.34 * k / 10), surface_y(s * (0.12 + 0.34 * k / 10), 0.45) - 0.004,
                    0.435 + 0.022 * math.sin(math.pi * min(1, k / 10 * 1.15)))) for k in range(11)]
    tube("Head", path, lambda t: (0.016 * (1 - 0.5 * t), 0.008), lambda t, a: BROW, sides=6)
    # ears: small, pressed into the fat
    ex = spline(WIDTH, 0.2)
    ellipsoid("Head", (s * (ex + 0.015), 0.06, 0.2), (0.075, 0.12, 0.2), SKIN, 10, 14, tilt=s * -0.12)
    ellipsoid("Head", (s * (ex + 0.065), 0.02, 0.2), (0.035, 0.055, 0.11), SKIN_SHADE, 8, 10, tilt=s * -0.12)

# ───────────── torso (origin at the neck ring centre) ─────────────
T_WIDTH = [(-2.55, 1.25), (-2.1, 1.65), (-1.5, 1.85), (-0.9, 1.75), (-0.45, 1.55), (-0.15, 1.2), (0.0, 0.98)]
T_DEPTH = [(-2.55, 0.9), (-2.1, 1.3), (-1.5, 1.5), (-0.9, 1.25), (-0.45, 1.05), (-0.15, 0.98), (0.0, 0.92)]


def torso_point(i, j):
    z = -2.55 + 2.55 * i / 30
    a = j / 48 * math.tau
    ca, sa = math.cos(a), math.sin(a)
    w, d = spline(T_WIDTH, z), spline(T_DEPTH, z)
    wrinkle = 1 + 0.008 * math.sin(z * 17 + 3 * math.sin(a * 3)) + 0.006 * noise.noise(Vector((ca, sa, z)) * 3.3)
    return Vector((w * math.copysign(abs(ca) ** 0.8, ca) * wrinkle,
                   d * math.copysign(abs(sa) ** 0.8, sa) * wrinkle, z))


def torso_colour(p, i, j):
    x, y, z = p
    c = lerp(SUIT, SUIT_SHADE, max(0.0, noise.noise(p * 2.4)) * 0.9 + max(0.0, (-1.9 - z)) * 0.6)
    if abs(z + 1.95) < 0.09:
        c = METAL  # waist ring
    if y < 0 and abs(x) < 0.035 and z < -0.35:
        c = SUIT_SHADE  # front zip
    return c


grid_mesh("Torso", 30, 48, torso_point, torso_colour, cap_bottom=True, cap_top=True, centre=Vector((0, 0, -1.3)))


def ring(group, z, rx, ry, thick, colour, count=56, centre_y=0.0):
    path = [Vector((rx * math.cos(math.tau * k / count), centre_y + ry * math.sin(math.tau * k / count), z))
            for k in range(count + 1)]
    verts, colours, tris = [], [], []
    sides = 10
    for i, p in enumerate(path):
        outward = Vector((p.x / (rx * rx), (p.y - centre_y) / (ry * ry), 0)).normalized()
        for j in range(sides):
            a = math.tau * j / sides
            verts.append(p + outward * (math.cos(a) * thick) + Vector((0, 0, math.sin(a) * thick)))
            colours.append(colour)
    for i in range(count):
        for j in range(sides):
            a = i * sides + j
            b = i * sides + (j + 1) % sides
            for t3 in ((a, b, b + sides), (a, b + sides, a + sides)):
                nrm = (verts[t3[1]] - verts[t3[0]]).cross(verts[t3[2]] - verts[t3[0]])
                mid = sum((verts[k] for k in t3), Vector()) / 3
                tris.append(t3 if nrm.dot(mid - (path[i] + path[i + 1]) / 2) >= 0 else (t3[0], t3[2], t3[1]))
    add_mesh(group, verts, colours, tris)


ring("Torso", 0.0, 1.1, 0.99, 0.11, METAL)
ring("Torso", -0.13, 1.17, 1.06, 0.055, DARK)
ring("Torso", -0.24, 1.27, 1.14, 0.09, SUIT)


def front_y(x, z):
    d, w = spline(T_DEPTH, z), spline(T_WIDTH, z)
    c = min(0.999, abs(x / w) ** (1 / 0.8))
    return -d * (1 - c * c) ** 0.4


def patch(cx, cz, w, h, colour_at, nx=14, nz=12, lift=0.045, round_=False):
    def point(i, j):
        u, v = j / nx * 2 - 1, i / nz * 2 - 1
        if round_:
            u, v = u * math.sqrt(1 - v * v / 2), v * math.sqrt(1 - u * u / 2)
        x, z = cx + u * w / 2, cz + v * h / 2
        return Vector((x, front_y(x, z) - lift, z))

    grid_mesh("Patch", nz, nx, point, lambda p, i, j: colour_at(j / nx, i / nz), wrap=False,
              centre=Vector((cx, 1.0, cz)))


def mission_patch(u, v):
    # a parody mission badge (no real agency logo): blue disc, white orbit, red swoosh
    x, y = u * 2 - 1, v * 2 - 1
    if abs(y - 0.35 * x - 0.12 * math.sin(x * 3)) < 0.13:
        return RED
    if abs(math.hypot((x + y) * 0.7, (x - y) * 1.9) - 0.8) < 0.12:
        return WHITE
    return BLUE


def flag(u, v):
    if u < 0.45 and v > 0.45:
        return WHITE if (int(u * 24) + int(v * 22)) % 4 == 0 else BLUE
    return RED if int(v * 7) % 2 == 0 else WHITE


patch(0.0, -0.9, 0.6, 0.6, mission_patch, 20, 20, round_=True)
patch(-0.95, -0.62, 0.55, 0.36, flag, 24, 14)
patch(0.55, -1.55, 0.7, 0.42, lambda u, v: METAL if 0.1 < u < 0.9 and 0.15 < v < 0.85 else DARK, 10, 8)
for k, col in enumerate((RED, BLUE, (220, 180, 60))):
    ellipsoid("Torso", (0.35 + k * 0.2, front_y(0.35 + k * 0.2, -1.55) - 0.08, -1.55), (0.055, 0.045, 0.055), col,
              6, 8)
# hoses from the chest box to the back pack, and the pack itself
for s in (-1, 1):
    pts = [Vector((s * (0.9 - 0.12 * k / 12 + 0.5 * math.sin(math.pi * k / 12)),
                   front_y(s * 0.9, -1.55) - 0.1 + 2.0 * (k / 12) ** 2, -1.55 + 0.65 * math.sin(math.pi * k / 24)))
           for k in range(13)]
    tube("Torso", pts, lambda t: (0.085, 0.085), lambda t, a: RED if s < 0 else BLUE, sides=8)


def pack_point(i, j):
    z = -1.9 + 1.9 * i / 8
    a = j / 24 * math.tau
    ca, sa = math.cos(a), math.sin(a)
    k = 1 - 0.25 * (abs(i / 8 * 2 - 1) ** 6)
    return Vector((1.15 * k * math.copysign(abs(ca) ** 0.35, ca), 1.45 + 0.55 * k * math.copysign(abs(sa) ** 0.35, sa), z))


grid_mesh("Torso", 8, 24, pack_point, lambda p, i, j: SUIT_SHADE if i in (2, 6) else SUIT, cap_bottom=True,
          cap_top=True, centre=Vector((0, 1.45, -0.95)))


# ───────────── export + review renders ─────────────
def merged(group):
    verts, colours, tris = [], [], []
    for g, v, c, t in parts:
        if g != group:
            continue
        base = len(verts)
        verts += v
        colours += c
        tris += [(a + base, b + base, d + base) for a, b, d in t]
    return verts, colours, tris


BUDGET = {"Head": 7000, "Torso": 3600, "Jaw": 100000}
MESH_DIR = os.path.dirname(OUT)


def chunk(values):
    return "\n".join(",".join(str(n) for n in values[i:i + 32]) + "," for i in range(0, len(values), 32))


for group in ("Head", "Jaw", "Torso"):
    verts, colours, tris = merged(group)
    mesh = bpy.data.meshes.new(group)
    mesh.from_pydata([tuple(v) for v in verts], [], tris)
    attr = mesh.color_attributes.new("Col", "BYTE_COLOR", "POINT")
    for i, c in enumerate(colours):
        attr.data[i].color_srgb = (c[0] / 255, c[1] / 255, c[2] / 255, 1)
    ob = bpy.data.objects.new(group, mesh)
    scene.collection.objects.link(ob)
    mod = ob.modifiers.new("dec", "DECIMATE")
    mod.ratio = min(1.0, BUDGET[group] / len(tris))
    mod.use_collapse_triangulate = True
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=mod.name)
    if group == "Torso":
        # badges are appended after decimation so their stripes and shapes stay crisp
        pv, pc, pt = merged("Patch")
        old = ob.data
        base_v = [tuple(v.co) for v in old.vertices]
        old.calc_loop_triangles()
        base_t = [tuple(t.vertices) for t in old.loop_triangles]
        base_c = [tuple(k * 255 for k in d.color_srgb[:3]) for d in old.color_attributes["Col"].data]
        new = bpy.data.meshes.new("TorsoFull")
        n = len(base_v)
        new.from_pydata(base_v + [tuple(v) for v in pv], [], base_t + [(a + n, b + n, c + n) for a, b, c in pt])
        full = new.color_attributes.new("Col", "BYTE_COLOR", "POINT")
        for i, c in enumerate(base_c + pc):
            full.data[i].color_srgb = (c[0] / 255, c[1] / 255, c[2] / 255, 1)
        ob.data = new
    mesh = ob.data
    mesh.calc_loop_triangles()
    attr = mesh.color_attributes["Col"]
    palette, index, cidx, nums, flat = [], {}, [], [], []
    for i, v in enumerate(mesh.vertices):
        c = attr.data[i].color_srgb
        key = tuple(int(round(max(0, min(1, k)) * 255 / 6) * 6) for k in c[:3])
        if key not in index:
            index[key] = len(palette) + 1
            palette.append(key)
        cidx.append(index[key])
        nums += [round(-v.co.x * 1000), round(v.co.z * 1000), round(v.co.y * 1000)]
    for t in mesh.loop_triangles:
        flat += list(t.vertices)
    text = "\n".join([
        "--!strict",
        "-- GENERATED by assets/blender/mateo_boss.py. Do not edit by hand.",
        "-- Palette (rgb), Verts (x, y, z in 1/1000 units), Colours (palette index per vertex), Tris (0-based).",
        "-- Strings rather than table constructors: a Luau table literal has a hard cap on constant entries.",
        "return {",
        "\tPalette = {" + ",".join("{%d,%d,%d}" % p for p in palette) + "},",
        "\tVerts = [[\n" + chunk(nums) + "]],",
        "\tColours = [[\n" + chunk(cidx) + "]],",
        "\tTris = [[\n" + chunk(flat) + "]],",
        "}",
    ]) + "\n"
    path = os.path.join(MESH_DIR, f"MateoMesh{group}.luau")
    with open(path, "w") as f:
        f.write(text)
    print(f"{group}: {len(mesh.vertices)} verts, {len(mesh.loop_triangles)} tris, {len(text)} chars")
    for poly in mesh.polygons:
        poly.use_smooth = True
    mat = bpy.data.materials.new(group)
    mat.use_nodes = True
    bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    bsdf.inputs["Roughness"].default_value = 0.65
    node = mat.node_tree.nodes.new("ShaderNodeVertexColor")
    node.layer_name = "Col"
    mat.node_tree.links.new(node.outputs["Color"], bsdf.inputs["Base Color"])
    mesh.materials.clear()
    mesh.materials.append(mat)
    if group == "Torso":
        ob.location.z = -1.12

cam = bpy.data.cameras.new("cam")
cam.lens = 85
camera = bpy.data.objects.new("cam", cam)
scene.collection.objects.link(camera)
scene.camera = camera
for loc, energy, size in (((-3, -4, 3), 260, 3), ((4, -3, 1), 90, 4), ((0, 4, 3), 160, 2)):
    light = bpy.data.lights.new("l", "AREA")
    light.energy, light.size = energy, size
    ob = bpy.data.objects.new("l", light)
    ob.location = loc
    ob.rotation_euler = (-Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    scene.collection.objects.link(ob)
world = bpy.data.worlds.new("w")
scene.world = world
world.use_nodes = True
bg = next(n for n in world.node_tree.nodes if n.type == "BACKGROUND")
bg.inputs["Color"].default_value = (0.22, 0.22, 0.24, 1)
scene.view_settings.view_transform = "Standard"
scene.render.resolution_x = scene.render.resolution_y = 700


def shot(name, target, direction, dist):
    d = Vector(direction).normalized()
    camera.location = Vector(target) + d * dist
    camera.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    scene.render.filepath = os.path.join(RENDER_DIR, name + ".png")
    bpy.ops.render.render(write_still=True)


shot("mateo_front", (0, 0, 0.0), (0, -1, 0.02), 7.2)
shot("mateo_threequarter", (0, 0, -0.1), (0.65, -1, 0.1), 7.6)
shot("mateo_body", (0, 0, -1.2), (0.2, -1, 0.1), 13)
