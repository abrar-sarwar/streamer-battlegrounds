import bpy, bmesh, math, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from common import *

OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "assets", "plaza", "buildings", "door_bay"))
bpy.ops.wm.read_factory_settings(use_empty=True)

BRICK = brick_mat("Brick", "#C26A50", "#B25C45", "#F1E8D4", scale=0.16, bump_strength=0.45)
WHITE = stone_mat("WhiteStone", "#ECE6D6", scale=0.5, rough=0.8)
CREAM = stone_mat("CreamStone", "#E2D3B0", scale=0.5, rough=0.8)
FLOORM = stone_mat("FloorTile", "#E3D8C0", scale=0.15)
ROOF = plain_mat("RoofTile", "#A5563F", rough=0.8)
IRON = plain_mat("Iron", "#4A4540", rough=0.5)
GROUND = plain_mat("Grass", "#7FB05E", rough=0.9)
GLASS = plain_mat("Glass", "#BFE6F2", rough=0.05, alpha=0.18)
ROOM = plain_mat("Room", "#F3E3BF", rough=0.9)
ROOM.node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (*hexc("#F3E3BF"), 1)
ROOM.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 0.6
LAMP = plain_mat("Lamp", "#FFD27A", rough=0.4)
LAMP.node_tree.nodes["Principled BSDF"].inputs["Emission Color"].default_value = (*hexc("#FFD27A"), 1)
LAMP.node_tree.nodes["Principled BSDF"].inputs["Emission Strength"].default_value = 2.5

BAY_W, SPRING, R = 30.0, 19.2, 13.0
CROWN = SPRING + R
FACE_Y, SLAB_T, BACK_Y, TOP = -2.0, 4.0, 14.0, 63.0
bay_objs = []

def box(name, size, loc, m, bevel=0.0, rot=(0, 0, 0)):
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
    bay_objs.append(o)
    return o

def cyl(name, r, h, loc, m, sides=16, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=r, depth=h, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.data.materials.append(m)
    bpy.ops.object.shade_flat()
    bay_objs.append(o)
    return o

def lathe(name, profile, m, loc, sides=12):
    bm = bmesh.new()
    rings = []
    for (r, z) in profile:
        rings.append([bm.verts.new((math.cos(2 * math.pi * k / sides) * r, math.sin(2 * math.pi * k / sides) * r, z)) for k in range(sides)])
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
    bay_objs.append(o)
    return o

def prism(name, pts, width, loc, m):
    bm = bmesh.new()
    vs = [bm.verts.new((0, y, z)) for (y, z) in pts]
    f = bm.faces.new(vs)
    res = bmesh.ops.extrude_face_region(bm, geom=[f])
    vv = [v for v in res["geom"] if isinstance(v, bmesh.types.BMVert)]
    bmesh.ops.translate(bm, verts=vv, vec=(width, 0, 0))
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
    md = o.modifiers.new("bev", "BEVEL")
    md.width = 0.3
    bay_objs.append(o)
    return o

def arch_wedges(prefix, cx, cz, r_in, r_a, r_b, r_key, n, y_front, depth, mats):
    gap = 0.012
    for i in range(n):
        a0 = math.pi * i / n + gap
        a1 = math.pi * (i + 1) / n - gap
        r2 = r_key if i == n // 2 else (r_a if i % 2 == 0 else r_b)
        bm = bmesh.new()
        pts = []
        for yy in (y_front, y_front + depth):
            ring = []
            for (ang, rr) in ((a0, r_in), (a1, r_in), (a1, r2), (a0, r2)):
                ring.append(bm.verts.new((cx + math.cos(ang) * rr, yy, cz + math.sin(ang) * rr)))
            pts.append(ring)
        f, bk = pts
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
        md.width = 0.3
        md.segments = 2
        bay_objs.append(o)

def cut(target, cutter):
    md = target.modifiers.new("cut", "BOOLEAN")
    md.operation = "DIFFERENCE"
    md.object = cutter
    md.solver = "EXACT"
    bpy.context.view_layer.objects.active = target
    bpy.ops.object.modifier_apply(modifier="cut")
    if cutter in bay_objs:
        bay_objs.remove(cutter)
    bpy.data.objects.remove(cutter, do_unlink=True)

def cut_window(target, x, zc, w, h, y):
    b = box("cutB", (w, 10, h), (x, y, zc), WHITE)
    c = cyl("cutC", w / 2, 10, (x, y, zc + h / 2), WHITE, sides=14, rot=(math.pi / 2, 0, 0))
    cut(target, b)
    cut(target, c)

# ---------- facade slab: big arch plus upper windows cut through ----------
slab = box("Facade", (BAY_W, SLAB_T, TOP), (0, FACE_Y + SLAB_T / 2, TOP / 2), BRICK)
cut(slab, box("c1", (2 * R, SLAB_T + 4, SPRING + 1), (0, FACE_Y + SLAB_T / 2, (SPRING - 1) / 2), WHITE))
cut(slab, cyl("c2", R, SLAB_T + 4, (0, FACE_Y + SLAB_T / 2, SPRING), WHITE, sides=24, rot=(math.pi / 2, 0, 0)))
UP_Z = 45.0
for sx in (-7.5, 7.5):
    cut_window(slab, sx, UP_Z, 5.0, 11.0, FACE_Y + SLAB_T / 2)

# ---------- chunky arch stones that touch each other ----------
arch_wedges("ArchStone", 0, SPRING, R, R + 2.9, R + 2.3, R + 3.8, 11, FACE_Y - 1.6, 2.0, (WHITE, CREAM))

# ---------- chunky column with lantern ----------
col_x = -BAY_W / 2
lathe("ColumnShaft", [(4.2, 0), (4.2, 1.8), (3.4, 2.4), (3.1, 3.0), (3.0, 10), (2.8, SPRING - 2.2)], WHITE, (col_x, FACE_Y - 0.8, 0), sides=10)
lathe("ColumnCapital", [(2.8, SPRING - 2.2), (3.8, SPRING - 1.8), (4.3, SPRING - 0.9), (4.3, SPRING - 0.2), (0, SPRING - 0.2)], WHITE, (col_x, FACE_Y - 0.8, 0), sides=10)
box("ColumnAbacus", (8.6, 8.6, 1.6), (col_x, FACE_Y - 0.8, SPRING + 0.6), CREAM, bevel=0.5)
box("LanternBase", (2.2, 2.2, 0.6), (col_x, FACE_Y - 0.8 - 4.2, 11.2), IRON, bevel=0.15)
box("LanternGlow", (1.7, 1.7, 2.4), (col_x, FACE_Y - 0.8 - 4.2, 12.7), LAMP, bevel=0.2)
box("LanternCap", (2.4, 2.4, 0.7), (col_x, FACE_Y - 0.8 - 4.2, 14.3), IRON, bevel=0.15)
box("LanternArm", (0.7, 2.6, 0.7), (col_x, FACE_Y - 0.8 - 3.2, 14.6), IRON)

# ---------- walkway: ceiling, back wall with clear windows and a room behind ----------
box("WalkCeiling", (BAY_W, BACK_Y - (FACE_Y + SLAB_T), 2.2), (0, (FACE_Y + SLAB_T + BACK_Y) / 2, CROWN + 1.1), CREAM)
back = box("BackWall", (BAY_W, 2.0, CROWN + 2.2), (0, BACK_Y + 1.0, (CROWN + 2.2) / 2), BRICK)
cut_window(back, 0, 8.0, 10.0, 16.0, BACK_Y + 1.0)
box("BackRoom", (BAY_W, 0.6, CROWN + 2.2), (0, BACK_Y + 9.0, (CROWN + 2.2) / 2), ROOM)
box("WalkFloor", (BAY_W, BACK_Y - FACE_Y + 2, 0.6), (0, (FACE_Y + BACK_Y) / 2, 0.3), FLOORM)
WOOD = stone_mat("Wood", "#7A5238", scale=1.2, rough=0.7)
WOOD2 = stone_mat("WoodPanel", "#8C6444", scale=1.2, rough=0.7)
wy = BACK_Y - 0.2
for sx in (-1, 1):
    box(f"DoorLeaf_{sx}", (4.8, 0.9, 15.4), (sx * 2.45, BACK_Y + 0.6, 8.3), WOOD, bevel=0.25)
    box(f"DoorPanelLow_{sx}", (3.2, 0.4, 5.2), (sx * 2.45, BACK_Y + 0.0, 4.6), WOOD2, bevel=0.2)
    box(f"DoorPanelHigh_{sx}", (3.2, 0.4, 5.2), (sx * 2.45, BACK_Y + 0.0, 11.4), WOOD2, bevel=0.2)
    box(f"DoorHandle_{sx}", (0.6, 0.7, 1.6), (sx * 0.9, BACK_Y - 0.3, 8.4), IRON, bevel=0.1)
box("DoorSeam", (0.4, 0.5, 15.4), (0, BACK_Y + 0.1, 8.3), IRON)
box("DoorGlass", (9.6, 0.3, 0.3), (0, BACK_Y + 1.0, 16.2), GLASS)
cyl("DoorTransom", 4.8, 0.3, (0, BACK_Y + 1.0, 16.0), GLASS, sides=16, rot=(math.pi / 2, 0, 0))
box("TransomBar", (0.5, 0.5, 4.8), (0, BACK_Y + 0.7, 18.4), WHITE)
box("DoorFrameL", (1.4, 1.3, 17.4), (-5.7, wy, 8.9), WHITE, bevel=0.3)
box("DoorFrameR", (1.4, 1.3, 17.4), (5.7, wy, 8.9), WHITE, bevel=0.3)
arch_wedges("DoorArch", 0, 16.0, 5.0, 7.7, 7.1, 8.5, 7, wy - 0.7, 1.5, (WHITE, CREAM))
box("DoorStepLow", (15.0, 3.2, 0.6), (0, BACK_Y - 1.6, 0.9), CREAM, bevel=0.2)
box("DoorStepHigh", (12.0, 1.6, 0.6), (0, BACK_Y - 0.8, 1.5), WHITE, bevel=0.2)

# ---------- upper floor: string course, window frames, mullions, interior room ----------
box("StringCourse", (BAY_W, 2.4, 2.8), (0, FACE_Y - 0.6, CROWN + 5.0), WHITE, bevel=0.45)
box("StringBrickBand", (BAY_W, 2.0, 1.2), (0, FACE_Y - 0.4, CROWN + 3.2), CREAM, bevel=0.3)
for sx in (-7.5, 7.5):
    zc = UP_Z
    box(f"UFrameL_{sx}", (1.6, 1.6, 11.2), (sx - 3.4, FACE_Y - 0.4, zc - 5.5 + 5.6), WHITE, bevel=0.35)
    box(f"UFrameR_{sx}", (1.6, 1.6, 11.2), (sx + 3.4, FACE_Y - 0.4, zc - 5.5 + 5.6), WHITE, bevel=0.35)
    arch_wedges(f"UArch_{sx}", sx, zc + 5.5, 2.5, 4.4, 3.9, 4.9, 5, FACE_Y - 1.2, 1.8, (WHITE, CREAM))
    box(f"UGlass_{sx}", (5.0, 0.3, 11.0), (sx, FACE_Y + 0.6, zc - 0.0), GLASS)
    cyl(f"UGlassTop_{sx}", 2.5, 0.3, (sx, FACE_Y + 0.6, zc + 5.5), GLASS, sides=14, rot=(math.pi / 2, 0, 0))
    box(f"UBar_{sx}", (0.6, 0.6, 16.0), (sx, FACE_Y + 0.2, zc + 2.5), WHITE)
    box(f"UBarH_{sx}", (5.0, 0.6, 0.6), (sx, FACE_Y + 0.2, zc + 0.5), WHITE)
    box(f"USill_{sx}", (8.8, 3.0, 1.4), (sx, FACE_Y - 1.2, zc - 5.9), WHITE, bevel=0.35)
box("UpperRoomBack", (BAY_W, 0.6, TOP - (CROWN + 2.2)), (0, BACK_Y + 0.5, (TOP + CROWN + 2.2) / 2), ROOM)
box("UpperRoomCeiling", (BAY_W, BACK_Y - FACE_Y - SLAB_T, 1.6), (0, (FACE_Y + SLAB_T + BACK_Y) / 2, TOP - 0.8), ROOM)

# quoins: alternating blocks on the left edge of the upper floor
for i in range(7):
    w = 4.6 if i % 2 == 0 else 3.2
    box(f"Quoin_{i}", (w, 1.6, 3.2), (-BAY_W / 2 + w / 2, FACE_Y - 0.3, 38.0 + i * 3.6), WHITE if i % 2 else CREAM, bevel=0.35)

# ---------- cornice, brackets, tiled roof ----------
box("Cornice", (BAY_W, 7.0, 3.0), (0, FACE_Y - 1.7, TOP + 1.5), WHITE, bevel=0.5)
for i in range(6):
    box(f"Bracket_{i}", (2.2, 3.6, 2.2), (-12.5 + i * 5.0, FACE_Y - 1.5, TOP - 0.9), CREAM, bevel=0.3)
prism("RoofTiles", [(-4.6, TOP + 3.0), (BACK_Y + 2, TOP + 3.0), (BACK_Y + 2, TOP + 11.0), (3.0, TOP + 11.0), (-4.6, TOP + 5.0)], BAY_W, (-BAY_W / 2, 0, 0), ROOF)
for i in range(4):
    zz = TOP + 4.6 + i * 1.7
    yy = -4.7 + i * 1.6
    box(f"RoofRidge_{i}", (BAY_W, 0.8, 0.7), (0, yy - 0.3, zz), plain_mat(f"Rr{i}", "#8F4A35"), bevel=0.2)

# ---------- preview: three bays plus a closing column ----------
src = list(bay_objs)
for k in (1,):
    for o in src:
        d = o.copy()
        d.data = o.data.copy()
        d.location.x += k * BAY_W
        bpy.context.collection.objects.link(d)
for o in src:
    if o.name.startswith("Column") or o.name.startswith("Lantern"):
        d = o.copy()
        d.data = o.data.copy()
        d.location.x += 2 * BAY_W
        bpy.context.collection.objects.link(d)

bpy.ops.mesh.primitive_plane_add(size=400, location=(0, 0, -0.05))
g = bpy.context.active_object
g.name = "PreviewGround"
g.data.materials.append(GROUND)
setup_render(os.path.join(OUT, "door_bay_v1.png"), (75, -120, 50), (15, 0, 30))

bpy.ops.object.select_all(action="DESELECT")
for o in src:
    o.select_set(True)
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "door_bay_v1.fbx"), use_selection=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "door_bay_v1.blend"))
print("DONE")
