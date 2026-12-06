import bpy, math, random, os
from mathutils import Vector

OUT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "..", "assets", "plaza", "fountain"))
bpy.ops.wm.read_factory_settings(use_empty=True)
random.seed(11)

def hexc(h):
    h = h.lstrip("#")
    return tuple((int(h[i:i+2], 16) / 255) ** 2.2 for i in (0, 2, 4))

def N(nt, t, **kw):
    n = nt.nodes.new(t)
    for k, v in kw.items():
        setattr(n, k, v)
    return n

def stone_mat(name, base, moss=True, scale=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.92
    coord = N(nt, "ShaderNodeTexCoord")
    noise = N(nt, "ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 0.9 * scale
    noise.inputs["Detail"].default_value = 10
    noise.inputs["Roughness"].default_value = 0.6
    nt.links.new(coord.outputs["Object"], noise.inputs["Vector"])
    ramp = N(nt, "ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.35
    ramp.color_ramp.elements[0].color = (0.86, 0.84, 0.80, 1)
    ramp.color_ramp.elements[1].position = 0.7
    ramp.color_ramp.elements[1].color = (1, 1, 1, 1)
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    mix1 = N(nt, "ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY")
    mix1.inputs[0].default_value = 1.0
    mix1.inputs[6].default_value = (*hexc(base), 1)
    nt.links.new(ramp.outputs["Color"], mix1.inputs[7])
    last = mix1.outputs[2]
    if moss:
        geo = N(nt, "ShaderNodeNewGeometry")
        sep = N(nt, "ShaderNodeSeparateXYZ")
        nt.links.new(geo.outputs["Position"], sep.inputs["Vector"])
        mr = N(nt, "ShaderNodeMapRange")
        mr.inputs["From Min"].default_value = 1.5
        mr.inputs["From Max"].default_value = 6.0
        mr.inputs["To Min"].default_value = 1.0
        mr.inputs["To Max"].default_value = 0.0
        nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
        n2 = N(nt, "ShaderNodeTexNoise")
        n2.inputs["Scale"].default_value = 0.5
        n2.inputs["Detail"].default_value = 6
        nt.links.new(geo.outputs["Position"], n2.inputs["Vector"])
        r2 = N(nt, "ShaderNodeValToRGB")
        r2.color_ramp.elements[0].position = 0.45
        r2.color_ramp.elements[1].position = 0.62
        nt.links.new(n2.outputs["Fac"], r2.inputs["Fac"])
        mul = N(nt, "ShaderNodeMath", operation="MULTIPLY")
        nt.links.new(mr.outputs["Result"], mul.inputs[0])
        nt.links.new(r2.outputs["Color"], mul.inputs[1])
        mix2 = N(nt, "ShaderNodeMix", data_type="RGBA", blend_type="MIX")
        nt.links.new(mul.outputs["Value"], mix2.inputs[0])
        nt.links.new(last, mix2.inputs[6])
        mix2.inputs[7].default_value = (*hexc("#86AD5C"), 1)
        last = mix2.outputs[2]
    nt.links.new(last, b.inputs["Base Color"])
    # rough surface bump
    n3 = N(nt, "ShaderNodeTexNoise")
    n3.inputs["Scale"].default_value = 6.0 * scale
    n3.inputs["Detail"].default_value = 12
    nt.links.new(coord.outputs["Object"], n3.inputs["Vector"])
    vor = N(nt, "ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE")
    vor.inputs["Scale"].default_value = 2.2 * scale
    nt.links.new(coord.outputs["Object"], vor.inputs["Vector"])
    bm = N(nt, "ShaderNodeMath", operation="ADD")
    nt.links.new(n3.outputs["Fac"], bm.inputs[0])
    nt.links.new(vor.outputs["Distance"], bm.inputs[1])
    bump = N(nt, "ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.6
    bump.inputs["Distance"].default_value = 0.3
    nt.links.new(bm.outputs["Value"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m

def water_mat(name, stretch=(1, 1, 1), alpha=0.82):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.06
    b.inputs["Alpha"].default_value = alpha
    coord = N(nt, "ShaderNodeTexCoord")
    mp = N(nt, "ShaderNodeMapping")
    mp.inputs["Scale"].default_value = stretch
    nt.links.new(coord.outputs["Object"], mp.inputs["Vector"])
    wave = N(nt, "ShaderNodeTexWave", wave_type="BANDS")
    wave.inputs["Scale"].default_value = 0.6
    wave.inputs["Distortion"].default_value = 7.0
    wave.inputs["Detail"].default_value = 3.0
    nt.links.new(mp.outputs["Vector"], wave.inputs["Vector"])
    ramp = N(nt, "ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.25
    ramp.color_ramp.elements[0].color = (*hexc("#4D8FA8"), 1)
    ramp.color_ramp.elements[1].position = 0.8
    ramp.color_ramp.elements[1].color = (*hexc("#A9DCE8"), 1)
    nt.links.new(wave.outputs["Color"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    bump = N(nt, "ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.5
    bump.inputs["Distance"].default_value = 0.4
    nt.links.new(wave.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m

def pool_mat(name, alpha=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.08
    b.inputs["Alpha"].default_value = alpha
    coord = N(nt, "ShaderNodeTexCoord")
    v1 = N(nt, "ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE")
    v1.inputs["Scale"].default_value = 0.42
    nt.links.new(coord.outputs["Object"], v1.inputs["Vector"])
    v2 = N(nt, "ShaderNodeTexVoronoi", feature="DISTANCE_TO_EDGE")
    v2.inputs["Scale"].default_value = 0.7
    v2.inputs["Randomness"].default_value = 1.0
    off = N(nt, "ShaderNodeVectorMath", operation="ADD")
    off.inputs[1].default_value = (5.3, 2.1, 0.0)
    nt.links.new(coord.outputs["Object"], off.inputs[0])
    nt.links.new(off.outputs["Vector"], v2.inputs["Vector"])
    r1 = N(nt, "ShaderNodeValToRGB")
    r1.color_ramp.elements[0].position = 0.0
    r1.color_ramp.elements[0].color = (1, 1, 1, 1)
    r1.color_ramp.elements[1].position = 0.12
    r1.color_ramp.elements[1].color = (0, 0, 0, 1)
    r2 = N(nt, "ShaderNodeValToRGB")
    r2.color_ramp.elements[0].position = 0.0
    r2.color_ramp.elements[0].color = (0.7, 0.7, 0.7, 1)
    r2.color_ramp.elements[1].position = 0.1
    r2.color_ramp.elements[1].color = (0, 0, 0, 1)
    nt.links.new(v1.outputs["Distance"], r1.inputs["Fac"])
    nt.links.new(v2.outputs["Distance"], r2.inputs["Fac"])
    add = N(nt, "ShaderNodeMixRGB", blend_type="ADD")
    add.inputs[0].default_value = 1.0
    nt.links.new(r1.outputs["Color"], add.inputs[1])
    nt.links.new(r2.outputs["Color"], add.inputs[2])
    mix = N(nt, "ShaderNodeMixRGB", blend_type="MIX")
    mix.inputs[1].default_value = (*hexc("#45B8D6"), 1)
    mix.inputs[2].default_value = (*hexc("#E6FBFF"), 1)
    nt.links.new(add.outputs["Color"], mix.inputs[0])
    nt.links.new(mix.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Emission Strength"].default_value = 0.35
    nt.links.new(mix.outputs["Color"], b.inputs["Emission Color"])
    return m

STONES = [stone_mat(f"Stone{i}", c) for i, c in enumerate(["#EADFC8", "#E0D1B2", "#F1E8D4", "#DCC9A6", "#E7D6B6"])]
CAP = stone_mat("CapStone", "#D2BF9A", moss=False)
BASEROCK = stone_mat("BaseStone", "#DCCDAE", moss=False)
WATER = pool_mat("Water", 0.9)
FALL = water_mat("WaterFall", (2.5, 2.5, 0.25), 0.75)
WATER_D = pool_mat("WaterDeep", 1.0)
GRASS = bpy.data.materials.new("Grass")
GRASS.use_nodes = True
GRASS.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*hexc("#7FB05E"), 1)

def finish(o, m, bevel=0.0):
    o.data.materials.append(m)
    if bevel:
        md = o.modifiers.new("b", "BEVEL")
        md.width = bevel
        md.segments = 1
    bpy.ops.object.shade_flat()

def box(name, size, loc, m, rot_z=0.0, bevel=0.2):
    bpy.ops.mesh.primitive_cube_add(location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = (size[0] / 2, size[1] / 2, size[2] / 2)
    o.rotation_euler[2] = rot_z
    bpy.ops.object.transform_apply(scale=True)
    finish(o, m, bevel)
    return o

def disc(name, r, h, z, m, sides=24, r2=None):
    if r2 is None:
        bpy.ops.mesh.primitive_cylinder_add(vertices=sides, radius=r, depth=h, location=(0, 0, z + h / 2))
    else:
        bpy.ops.mesh.primitive_cone_add(vertices=sides, radius1=r, radius2=r2, depth=h, location=(0, 0, z + h / 2))
    o = bpy.context.active_object
    o.name = name
    finish(o, m)
    return o

def brick_ring(prefix, radius, z0, layers, h, count, depth, gap=0.25):
    circ = 2 * math.pi * radius
    for L in range(layers):
        w = [random.uniform(0.65, 1.45) for _ in range(count)]
        tot = sum(w)
        lens = [circ * x / tot for x in w]
        a = random.uniform(0, 6.28)
        for i, ln in enumerate(lens):
            mid = a + (ln / 2) / radius
            a += ln / radius
            hh = h * random.uniform(0.88, 1.0)
            dd = depth * random.uniform(0.85, 1.2)
            rj = radius + random.uniform(-0.35, 0.35)
            zj = random.uniform(-0.12, 0.12)
            box(f"{prefix}_{L}_{i}", (ln - gap, dd, hh - gap),
                (math.cos(mid) * rj, math.sin(mid) * rj, z0 + L * h + h / 2 + zj),
                random.choice(STONES), rot_z=mid + math.pi / 2 + random.uniform(-0.04, 0.04), bevel=0.45)

def sheets(prefix, n, radius, z_top, z_bot, width, thick=0.7):
    h = z_top - z_bot
    for i in range(n):
        a = i * 2 * math.pi / n
        box(f"{prefix}_{i}", (width, thick, h), (math.cos(a) * radius, math.sin(a) * radius, z_bot + h / 2), FALL, rot_z=a + math.pi / 2, bevel=0.08)

import bmesh

def lathe(name, profile, m, sides=36, scallop=0.0, lobes=12, z_off=0.0):
    bm = bmesh.new()
    rings = []
    rmax = max(p[0] for p in profile) or 1
    for (r, z) in profile:
        ring = []
        for k in range(sides):
            t = 2 * math.pi * k / sides
            f = 1 + scallop * math.cos(lobes * t) * (r / rmax) ** 3
            ring.append(bm.verts.new((math.cos(t) * r * f, math.sin(t) * r * f, z + z_off)))
        rings.append(ring)
    for i in range(len(rings) - 1):
        for k in range(sides):
            a, b = rings[i][k], rings[i][(k + 1) % sides]
            c, d = rings[i + 1][(k + 1) % sides], rings[i + 1][k]
            try:
                bm.faces.new((a, b, c, d))
            except ValueError:
                pass
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.001)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    o = bpy.data.objects.new(name, me)
    bpy.context.collection.objects.link(o)
    bpy.context.view_layer.objects.active = o
    o.select_set(True)
    o.data.materials.append(m)
    bpy.ops.object.shade_flat()
    return o

# ---------- steps (narrower than before) ----------
disc("StepOuter", 28.5, 0.8, 0, BASEROCK, 36)
disc("StepInner", 26.0, 0.8, 0.8, STONES[1], 36)

# ---------- chunky uneven brick basin ----------
brick_ring("Wall", 22, 1.6, 4, 3.3, 20, 4.2)
for i in range(20):
    a = i * 2 * math.pi / 20
    arc = 2 * math.pi * 22 / 20
    box(f"Cap_{i}", (arc - 0.12, 5.4, 1.4), (math.cos(a) * 22, math.sin(a) * 22, 14.8 + 0.7), CAP, rot_z=a + math.pi / 2)
disc("BasinFloor", 20.5, 0.6, 1.6, WATER_D, 36)
disc("Water", 20.6, 0.3, 12.8, WATER, 36)

# ---------- plinth, baluster columns, scalloped bowls ----------
lathe("Plinth", [(9.5, 1.8), (9.5, 4.2), (7.6, 5.4), (6.6, 6.2), (6.6, 14.6), (7.4, 15.0), (0, 15.0)], STONES[0], sides=24)
lathe("BowlLower", [(0, 14.6), (5, 15.0), (9.5, 16.4), (13.0, 18.8), (14.6, 21.2), (15.0, 22.0), (13.8, 22.0), (13.0, 20.9), (0, 20.9)], STONES[2], sides=48, scallop=0.07, lobes=12)
disc("BowlLowerWater", 12.6, 0.25, 20.9, WATER, 36)
lathe("Baluster1", [(2.6, 20.6), (3.6, 21.8), (2.2, 23.6), (1.7, 25.6), (2.7, 27.0), (3.9, 28.2), (2.7, 29.6), (1.9, 30.8), (2.2, 31.4), (0, 31.4)], STONES[0], sides=16)
lathe("BowlMid", [(0, 30.8), (3.4, 31.2), (6.8, 32.4), (9.0, 34.2), (10.0, 35.8), (10.3, 36.4), (9.2, 36.4), (8.6, 35.4), (0, 35.4)], STONES[2], sides=40, scallop=0.07, lobes=10)
disc("BowlMidWater", 8.2, 0.25, 35.4, WATER, 30)
lathe("Baluster2", [(1.8, 35.2), (2.6, 36.2), (1.5, 38.0), (1.2, 40.0), (2.0, 41.0), (2.8, 41.8), (1.8, 43.0), (1.5, 43.6), (0, 43.6)], STONES[0], sides=14)
lathe("BowlTop", [(0, 43.0), (2.4, 43.3), (4.6, 44.2), (5.9, 45.6), (6.5, 46.8), (5.6, 46.8), (5.0, 46.0), (0, 46.0)], STONES[2], sides=32, scallop=0.07, lobes=8)
disc("BowlTopWater", 4.6, 0.25, 46.0, WATER, 24)

# round top: neck, orb, small ball
lathe("OrbNeck", [(1.0, 46.0), (1.8, 47.0), (1.0, 48.4), (0, 48.4)], STONES[3], sides=12)
bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=11, radius=3.9, location=(0, 0, 52.0))
orb = bpy.context.active_object
orb.name = "Orb"
finish(orb, STONES[4])
bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=8, radius=1.1, location=(0, 0, 56.6))
tip = bpy.context.active_object
tip.name = "OrbTip"
finish(tip, STONES[0])

# thin falling streams
def streams(prefix, n, radius, z_top, z_bot, width, off=0.0):
    h = z_top - z_bot
    for i in range(n):
        a = off + i * 2 * math.pi / n
        box(f"{prefix}_{i}", (width, 0.5, h), (math.cos(a) * radius, math.sin(a) * radius, z_bot + h / 2), FALL, rot_z=a + math.pi / 2, bevel=0.06)

streams("FallTop", 8, 6.6, 46.0, 35.5, 1.1)
streams("FallMid", 10, 10.4, 35.4, 21.0, 1.3, off=0.15)
streams("FallLow", 12, 15.2, 20.9, 12.9, 1.5)

# lion head style spouts on the outside of the wall pouring onto the steps
for i in range(8):
    a = i * math.pi / 4 + math.pi / 8
    x, y = math.cos(a), math.sin(a)
    box(f"SpoutMask_{i}", (3.4, 2.6, 3.4), (x * 24.6, y * 24.6, 9.2), STONES[1], rot_z=a + math.pi / 2, bevel=0.5)
    box(f"SpoutNose_{i}", (1.2, 1.6, 1.2), (x * 26.2, y * 26.2, 8.8), STONES[3], rot_z=a + math.pi / 2, bevel=0.3)
    box(f"SpoutWater_{i}", (0.9, 0.5, 7.2), (x * 26.4, y * 26.4, 5.0), FALL, rot_z=a + math.pi / 2, bevel=0.06)

# ---------- preview scene ----------
bpy.ops.mesh.primitive_plane_add(size=300, location=(0, 0, -0.02))
g = bpy.context.active_object
g.name = "PreviewGround"
g.data.materials.append(GRASS)

bpy.ops.object.light_add(type="SUN", location=(20, -20, 80))
s = bpy.context.active_object
s.data.energy = 3.9
s.data.color = (1.0, 0.95, 0.86)
s.rotation_euler = (math.radians(52), 0, math.radians(32))

bpy.context.scene.world = bpy.data.worlds.new("Sky")
bpy.context.scene.world.use_nodes = True
bg = bpy.context.scene.world.node_tree.nodes["Background"]
bg.inputs[0].default_value = (*hexc("#BFE3FF"), 1)

bpy.ops.object.camera_add(location=(78, -78, 50))
cam = bpy.context.active_object
bpy.context.scene.camera = cam
cam.rotation_euler = (Vector((0, 0, 27)) - cam.location).to_track_quat("-Z", "Y").to_euler()
cam.data.lens = 36

sc = bpy.context.scene
for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
    try:
        sc.render.engine = eng
        break
    except TypeError:
        pass
sc.render.resolution_x, sc.render.resolution_y = 1400, 1000
sc.render.filepath = os.path.join(OUT, "fountain_v7.png")
sc.view_settings.view_transform = "Standard"
bpy.ops.render.render(write_still=True)

bpy.ops.object.select_all(action="DESELECT")
for o in bpy.data.objects:
    if o.type == "MESH" and o.name != "PreviewGround":
        o.select_set(True)
bpy.ops.export_scene.fbx(filepath=os.path.join(OUT, "fountain_v7.fbx"), use_selection=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "fountain_v7.blend"))
print("DONE")
