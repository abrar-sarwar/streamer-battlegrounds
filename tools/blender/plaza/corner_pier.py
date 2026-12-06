import bpy, bmesh, math, os, sys, re
from mathutils import Matrix, Vector
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *

OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "assets", "plaza", "buildings", "corner_pier"))
bpy.ops.wm.read_factory_settings(use_empty=True)

# ---- bring in the approved arcade bay so the corner can be judged against it ----
with bpy.data.libraries.load(os.path.join(OUT, "..", "arcade_bay", "arcade_bay_v6.blend")) as (src, dst):
    dst.objects = src.objects
    dst.materials = src.materials
for o in dst.objects:
    if o is not None:
        bpy.context.collection.objects.link(o)
bay = [o for o in bpy.context.collection.objects if not re.search(r"\.\d{3}$", o.name) and o.name != "PreviewGround" and o.type == "MESH"]
for o in list(bpy.context.collection.objects):
    if o not in bay and o.type == "MESH":
        bpy.data.objects.remove(o, do_unlink=True)
for o in list(bpy.context.collection.objects):
    if o.type in ("LIGHT", "CAMERA"):
        bpy.data.objects.remove(o, do_unlink=True)

M = bpy.data.materials
BRICK, WHITE, CREAM, GLASS, IRON, ROOF, ROOM, LAMP = (M[n] for n in ("Brick", "WhiteStone", "CreamStone", "Glass", "Iron", "RoofTile", "Room", "Lamp"))
GROUND = plain_mat("Grass", "#7FB05E", rough=0.9)

SPRING, R = 19.2, 13.0
CROWN = SPRING + R
FACE_Y, TOP = -2.0, 63.0
pier = []

def rz(deg):
    return Matrix.Rotation(math.radians(deg), 4, "Z")

def box(name, size, loc, m, bevel=0.0, rot=(0, 0, 0), store=pier):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    o.rotation_euler = rot
    o.data.materials.append(m)
    if bevel:
        md = o.modifiers.new("bev", "BEVEL")
        md.width = bevel
        md.segments = 2
    bpy.ops.object.shade_flat()
    store.append(o)
    return o

def cyl(name, r, h, loc, m, sides=16, rot=(0, 0, 0), store=pier):
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=r, depth=h, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(m)
    bpy.ops.object.shade_flat()
    store.append(o)
    return o

def cone(name, r1, r2, h, loc, m, sides, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=r1, radius2=r2, depth=h, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(m)
    bpy.ops.object.shade_flat()
    pier.append(o)
    return o

def lathe(name, profile, m, loc, sides=8, rotz=0.0):
    bm = bmesh.new()
    rings = []
    for (r, z) in profile:
        rings.append([bm.verts.new((math.cos(2 * math.pi * k / sides + rotz) * r, math.sin(2 * math.pi * k / sides + rotz) * r, z)) for k in range(sides)])
    for i in range(len(rings) - 1):
        for k in range(sides):
            try:
                bm.faces.new((rings[i][k], rings[i][(k + 1) % sides], rings[i + 1][(k + 1) % sides], rings[i + 1][k]))
            except ValueError:
                pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    o.location = loc
    o.data.materials.append(m)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    bpy.ops.object.shade_flat()
    pier.append(o)
    return o

def cut(target, cutter, store=None):
    store = pier if store is None else store
    md = target.modifiers.new("cut", "BOOLEAN")
    md.operation = "DIFFERENCE"
    md.object = cutter
    md.solver = "EXACT"
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.modifier_apply(modifier="cut")
    if cutter in store:
        store.remove(cutter)
    bpy.data.objects.remove(cutter, do_unlink=True)

def wedges(prefix, cx, cz, r_in, r_a, r_b, r_key, n, yf, depth, mats, store):
    gap = 0.012
    for i in range(n):
        a0 = math.pi * i / n + gap
        a1 = math.pi * (i + 1) / n - gap
        r2 = r_key if i == n // 2 else (r_a if i % 2 == 0 else r_b)
        bm = bmesh.new()
        rings = []
        for yy in (yf, yf + depth):
            rings.append([bm.verts.new((cx + math.cos(ang) * rr, yy, cz + math.sin(ang) * rr)) for (ang, rr) in ((a0, r_in), (a1, r_in), (a1, r2), (a0, r2))])
        f, bk = rings
        bm.faces.new(f)
        bm.faces.new(list(reversed(bk)))
        for k in range(4):
            bm.faces.new((f[k], f[(k + 1) % 4], bk[(k + 1) % 4], bk[k]))
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        me = bpy.data.meshes.new(f"{prefix}_{i}")
        bm.to_mesh(me)
        bm.free()
        o = bpy.data.objects.new(f"{prefix}_{i}", me)
        bpy.context.collection.objects.link(o)
        o.data.materials.append(mats[i % 2])
        bpy.context.view_layer.objects.active = o
        o.select_set(True)
        bpy.ops.object.shade_flat()
        md = o.modifiers.new("bev", "BEVEL")
        md.width = 0.25
        md.segments = 2
        store.append(o)

# ---------- ground floor pier: eight sided, chunky ----------
CY = FACE_Y - 0.8
lathe("PierShaft", [(6.8, 0), (6.8, 2.0), (5.8, 2.8), (5.5, 3.6), (5.4, 12), (5.0, SPRING - 2.4)], WHITE, (0, CY, 0), sides=8, rotz=math.radians(22.5))
lathe("PierCapital", [(5.0, SPRING - 2.4), (6.6, SPRING - 1.9), (7.6, SPRING - 0.9), (7.6, SPRING - 0.2), (0, SPRING - 0.2)], WHITE, (0, CY, 0), sides=8, rotz=math.radians(22.5))
cyl("PierAbacus", 9.4, 1.6, (0, CY, SPRING + 0.6), CREAM, sides=8, rot=(0, 0, math.radians(22.5)))
for k in range(8):
    a = math.radians(k * 45)
    for dz, nm in ((12.7, "LanternGlow"),):
        pass
# lanterns on the two plaza-facing faces only
for k, ang in enumerate((-90 - 22.5, -90 + 22.5)):
    pass

# ---------- upper floor: eight brick panels with clear arched windows ----------
A = 9.2                      # distance from centre to the middle of each flat face
SIDE = 2 * A * math.tan(math.radians(22.5))
ZB = SPRING + 1.4
H = TOP - ZB
UPZ = 45.0
panel_set = []
panel = box("Panel", (SIDE + 0.5, 2.4, H), (0, -(A + 1.2) , ZB + H / 2), BRICK, store=panel_set)
wb = box("cB", (3.8, 12, 9.0), (0, -(A + 1.2), UPZ), WHITE, store=panel_set)
wc = cyl("cC", 1.9, 12, (0, -(A + 1.2), UPZ + 4.5), WHITE, sides=14, rot=(math.pi / 2, 0, 0), store=panel_set)
cut(panel, wb, panel_set)
cut(panel, wc, panel_set)
fy = -(A + 1.2) - 1.3
box("FrameL", (1.1, 1.4, 9.4), (-2.6, fy + 0.7, UPZ + 0.2), WHITE, bevel=0.25, store=panel_set)
box("FrameR", (1.1, 1.4, 9.4), (2.6, fy + 0.7, UPZ + 0.2), WHITE, bevel=0.25, store=panel_set)
wedges("PanelArch", 0, UPZ + 4.5, 1.9, 3.6, 3.2, 4.0, 5, fy - 0.2, 1.4, (WHITE, CREAM), panel_set)
box("PanelGlass", (3.8, 0.3, 9.0), (0, -(A + 1.2) + 0.8, UPZ), GLASS, store=panel_set)
cyl("PanelGlassTop", 1.9, 0.3, (0, -(A + 1.2) + 0.8, UPZ + 4.5), GLASS, sides=14, rot=(math.pi / 2, 0, 0), store=panel_set)
box("PanelBar", (0.5, 0.5, 13.5), (0, -(A + 1.2) + 0.5, UPZ + 2.2), WHITE, store=panel_set)
box("PanelBarH", (3.8, 0.5, 0.5), (0, -(A + 1.2) + 0.5, UPZ + 0.8), WHITE, store=panel_set)
box("PanelSill", (6.2, 2.4, 1.2), (0, fy + 0.4, UPZ - 4.9), WHITE, bevel=0.3, store=panel_set)
for i in range(7):
    w = 2.8 if i % 2 == 0 else 2.0
    box(f"PanelQuoin_{i}", (w, 1.4, 3.2), (-SIDE / 2 + w / 2 - 0.1, fy + 1.3, 38.5 + i * 3.6), WHITE if i % 2 else CREAM, bevel=0.3, store=panel_set)

for k in range(8):
    for o in panel_set:
        d = o.copy()
        d.data = o.data.copy()
        bpy.context.collection.objects.link(d)
        d.matrix_world = rz(k * 45) @ o.matrix_world
        pier.append(d)
for o in panel_set:
    bpy.data.objects.remove(o, do_unlink=True)

# warm room inside so the clear windows show something
cyl("InnerRoom", A - 0.4, H - 1, (0, 0, ZB + H / 2), ROOM, sides=8, rot=(0, 0, math.radians(22.5)))

# ---------- rings and roof ----------
cyl("StringRing", 10.7, 2.8, (0, 0, CROWN + 5.0), WHITE, sides=8, rot=(0, 0, math.radians(22.5)))
cyl("CorniceRing", 12.4, 3.0, (0, 0, TOP + 1.5), WHITE, sides=8, rot=(0, 0, math.radians(22.5)))
for k in range(8):
    a = math.radians(k * 45 + 22.5)
    r = 11.4
    box(f"Bracket_{k}", (2.2, 2.2, 2.2), (math.cos(a) * 0 + 0, 0, 0), CREAM)  # placeholder removed below
for o in [o for o in pier if o.name.startswith("Bracket_")]:
    pier.remove(o); bpy.data.objects.remove(o, do_unlink=True)
for k in range(8):
    a = math.radians(k * 45 - 90)
    box(f"CornerBracket_{k}", (3.0, 2.2, 2.2), (math.cos(a) * 11.2, math.sin(a) * 11.2, TOP - 0.6), CREAM, bevel=0.3, rot=(0, 0, a + math.pi / 2))
cone("RoofCone", 13.2, 1.0, 13.0, (0, 0, TOP + 3.0 + 6.5), ROOF, 8, rot=(0, 0, math.radians(22.5)))
cone("RoofBase", 13.4, 13.0, 1.2, (0, 0, TOP + 3.6), ROOF, 8, rot=(0, 0, math.radians(22.5)))
bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=1.6, location=(0, 0, TOP + 17.0))
fin = bpy.context.active_object; fin.name = "Finial"; fin.data.materials.append(WHITE); bpy.ops.object.shade_flat(); pier.append(fin)

# ---------- preview: two bays meeting at the corner ----------
V = Vector((0, 0, 0))
cols = ("ColumnShaft", "ColumnCapital", "ColumnAbacus", "Lantern")
left = []
for o in bay:
    if o.name.startswith(cols):
        continue
    d = o.copy(); d.data = o.data.copy()
    bpy.context.collection.objects.link(d)
    d.matrix_world = Matrix.Translation((-15, 0, 0)) @ o.matrix_world
    left.append(d)
# the left bay keeps its own left column
for o in bay:
    if o.name.startswith(cols):
        d = o.copy(); d.data = o.data.copy()
        bpy.context.collection.objects.link(d)
        d.matrix_world = Matrix.Translation((-15, 0, 0)) @ o.matrix_world
for o in bay:
    if o.name.startswith(cols):
        continue
    d = o.copy(); d.data = o.data.copy()
    bpy.context.collection.objects.link(d)
    d.matrix_world = rz(-45) @ Matrix.Translation((15, 0, 0)) @ o.matrix_world
for o in bay:
    bpy.data.objects.remove(o, do_unlink=True)

bpy.ops.mesh.primitive_plane_add(size=500, location=(0, 0, -0.05))
g = bpy.context.active_object; g.name = "PreviewGround"; g.data.materials.append(GROUND)
setup_render(os.path.join(OUT, "corner_pier_v1.png"), (-95, -175, 55), (0, -5, 32), res=(1500, 1000))

bpy.ops.object.select_all(action="DESELECT")
for o in pier:
    if o.name in bpy.data.objects:
        o.select_set(True)
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "corner_pier_v1.fbx"), use_selection=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "corner_pier_v1.blend"))
print("DONE")
