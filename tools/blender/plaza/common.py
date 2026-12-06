import bpy, math

def hexc(h):
    h = h.lstrip("#")
    return tuple((int(h[i:i+2], 16) / 255) ** 2.2 for i in (0, 2, 4))

def N(nt, t, **kw):
    n = nt.nodes.new(t)
    for k, v in kw.items():
        setattr(n, k, v)
    return n

def brick_mat(name, c1="#B86A51", c2="#A25843", mortar="#E9E0CE", scale=0.32, bump_strength=0.8):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.9
    coord = N(nt, "ShaderNodeTexCoord")
    br = N(nt, "ShaderNodeTexBrick")
    br.offset = 0.5
    br.inputs["Color1"].default_value = (*hexc(c1), 1)
    br.inputs["Color2"].default_value = (*hexc(c2), 1)
    br.inputs["Mortar"].default_value = (*hexc(mortar), 1)
    br.inputs["Scale"].default_value = scale
    br.inputs["Mortar Size"].default_value = 0.025
    br.inputs["Brick Width"].default_value = 0.5
    br.inputs["Row Height"].default_value = 0.25
    mp = N(nt, "ShaderNodeMapping")
    mp.inputs["Rotation"].default_value = (math.pi / 2, 0, 0)
    nt.links.new(coord.outputs["Object"], mp.inputs["Vector"])
    nt.links.new(mp.outputs["Vector"], br.inputs["Vector"])
    # second brick pattern gives each brick its own random value, mapped to five shades
    br2 = N(nt, "ShaderNodeTexBrick")
    br2.offset = 0.5
    br2.inputs["Color1"].default_value = (0, 0, 0, 1)
    br2.inputs["Color2"].default_value = (1, 1, 1, 1)
    br2.inputs["Mortar"].default_value = (0, 0, 0, 1)
    br2.inputs["Scale"].default_value = scale
    br2.inputs["Mortar Size"].default_value = 0.025
    br2.inputs["Brick Width"].default_value = 0.5
    br2.inputs["Row Height"].default_value = 0.25
    nt.links.new(mp.outputs["Vector"], br2.inputs["Vector"])
    shade = N(nt, "ShaderNodeValToRGB")
    shade.color_ramp.interpolation = "CONSTANT"
    shade.color_ramp.elements[0].position = 0.0
    shade.color_ramp.elements[0].color = (*hexc("#9C4A38"), 1)
    for pos, col in ((0.2, "#B25A44"), (0.4, "#C46A50"), (0.6, "#D17B5E"), (0.8, "#BF8466")):
        e = shade.color_ramp.elements.new(pos)
        e.color = (*hexc(col), 1)
    nt.links.new(br2.outputs["Color"], shade.inputs["Fac"])
    mortar_mix = N(nt, "ShaderNodeMix", data_type="RGBA", blend_type="MIX")
    mortar_mix.inputs[7].default_value = (*hexc(mortar), 1)
    nt.links.new(br.outputs["Fac"], mortar_mix.inputs[0])
    nt.links.new(shade.outputs["Color"], mortar_mix.inputs[6])
    noise = N(nt, "ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 0.5
    noise.inputs["Detail"].default_value = 8
    nt.links.new(coord.outputs["Object"], noise.inputs["Vector"])
    ramp = N(nt, "ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.3
    ramp.color_ramp.elements[0].color = (0.9, 0.88, 0.86, 1)
    ramp.color_ramp.elements[1].position = 0.7
    ramp.color_ramp.elements[1].color = (1, 1, 1, 1)
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    mix = N(nt, "ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY")
    mix.inputs[0].default_value = 1.0
    nt.links.new(mortar_mix.outputs[2], mix.inputs[6])
    nt.links.new(ramp.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], b.inputs["Base Color"])
    bump = N(nt, "ShaderNodeBump")
    bump.inputs["Strength"].default_value = bump_strength
    bump.inputs["Distance"].default_value = 0.2
    nt.links.new(br.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m

def stone_mat(name, base, scale=1.0, rough=0.9):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = rough
    coord = N(nt, "ShaderNodeTexCoord")
    noise = N(nt, "ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 0.8 * scale
    noise.inputs["Detail"].default_value = 10
    nt.links.new(coord.outputs["Object"], noise.inputs["Vector"])
    ramp = N(nt, "ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.35
    ramp.color_ramp.elements[0].color = (0.86, 0.84, 0.80, 1)
    ramp.color_ramp.elements[1].position = 0.7
    ramp.color_ramp.elements[1].color = (1, 1, 1, 1)
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    mix = N(nt, "ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY")
    mix.inputs[0].default_value = 1.0
    mix.inputs[6].default_value = (*hexc(base), 1)
    nt.links.new(ramp.outputs["Color"], mix.inputs[7])
    nt.links.new(mix.outputs[2], b.inputs["Base Color"])
    n3 = N(nt, "ShaderNodeTexNoise")
    n3.inputs["Scale"].default_value = 5.0 * scale
    n3.inputs["Detail"].default_value = 12
    nt.links.new(coord.outputs["Object"], n3.inputs["Vector"])
    bump = N(nt, "ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.2
    nt.links.new(n3.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m

def plain_mat(name, color, rough=0.5, alpha=1.0):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*hexc(color), 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Alpha"].default_value = alpha
    return m

def setup_render(path, cam_loc, target, res=(1500, 1000), lens=40, sun=3.8):
    from mathutils import Vector
    bpy.ops.object.light_add(type="SUN", location=(40, -60, 120))
    s = bpy.context.active_object
    s.data.energy = sun
    s.data.color = (1.0, 0.95, 0.86)
    s.rotation_euler = (math.radians(52), 0, math.radians(28))
    bpy.context.scene.world = bpy.data.worlds.new("Sky")
    bpy.context.scene.world.use_nodes = True
    bpy.context.scene.world.node_tree.nodes["Background"].inputs[0].default_value = (*hexc("#BFE3FF"), 1)
    bpy.ops.object.camera_add(location=cam_loc)
    cam = bpy.context.active_object
    bpy.context.scene.camera = cam
    cam.rotation_euler = (Vector(target) - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam.data.lens = lens
    sc = bpy.context.scene
    for eng in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            pass
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.filepath = path
    sc.view_settings.view_transform = "Standard"
    bpy.ops.render.render(write_still=True)
