"""Rendert Münzen und Würfel für die Technologie-Symbole, das Vorschaubild und die Auftragskiste.

blender -b --factory-startup -P coins.py -- gamble luck coin thumb      Ausgabe nach GFX_RAW
Die Münze folgt dem Vanilla-Symbol: Rand, vertieftes Feld, erhabenes Zahnrad mit Loch.
Danach macht tools/make_icons.py daraus die Dateien der Mod.
"""
import bpy, bmesh, math, os, sys
from mathutils import Vector

OUT = os.environ.get("GFX_RAW") or os.path.join(os.getcwd(), "raw")


def reset(px):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.render.engine = 'CYCLES'
    gpu = os.environ.get('GFX_GPU')
    if gpu:
        c = bpy.context.preferences.addons['cycles'].preferences
        c.compute_device_type = gpu; c.get_devices()
        for d in c.devices: d.use = d.type == gpu
        s.cycles.device = 'GPU'
    s.cycles.samples = 160
    s.cycles.use_denoising = True
    s.render.film_transparent = True
    s.view_settings.view_transform = 'Standard'
    s.render.image_settings.color_mode = 'RGBA'
    s.render.resolution_x = s.render.resolution_y = px
    w = bpy.data.worlds.new("w"); s.world = w; w.use_nodes = True
    n = w.node_tree.nodes; l = w.node_tree.links
    bg = n.get('Background') or n.new('ShaderNodeBackground')
    out = n.get('World Output') or n.new('ShaderNodeOutputWorld')
    l.new(bg.outputs[0], out.inputs[0])
    # oben warm hell, unten dunkel: Metall braucht etwas zum Spiegeln
    tc = n.new('ShaderNodeTexCoord'); sep = n.new('ShaderNodeSeparateXYZ'); ramp = n.new('ShaderNodeValToRGB')
    l.new(tc.outputs['Generated'], sep.inputs[0]); l.new(sep.outputs[2], ramp.inputs[0]); l.new(ramp.outputs[0], bg.inputs[0])
    e = ramp.color_ramp.elements
    e[0].position, e[0].color = 0.35, (0.16, 0.12, 0.09, 1)
    e[1].position, e[1].color = 0.95, (0.95, 0.88, 0.78, 1)
    bg.inputs[1].default_value = 0.75
    for d, p, c, a in (((0.7, 0.55, -0.9), 3.6, (1, .95, .86), 4), ((-0.9, -0.5, -0.45), 1.1, (.75, .85, 1), 12), ((0.15, 0.95, -0.35), 1.3, (1, .93, .8), 25)):
        li = bpy.data.lights.new("s", 'SUN'); li.energy = p; li.color = c; li.angle = math.radians(a)
        o = bpy.data.objects.new("s", li); bpy.context.collection.objects.link(o)
        o.rotation_euler = Vector(d).to_track_quat('-Z', 'Y').to_euler()
    return s


def camera(s, size, center=(0, 0, 0), elev=48):
    c = bpy.data.cameras.new("c"); c.type = 'ORTHO'; c.ortho_scale = size
    o = bpy.data.objects.new("c", c); bpy.context.collection.objects.link(o)
    e = math.radians(elev)
    o.location = Vector(center) + Vector((0, -math.cos(e), math.sin(e))) * 30
    o.rotation_euler = (math.pi / 2 - e, 0, 0)
    s.camera = o


def material(name, color, metallic, rough, dark, bump=0.15, scale=9):
    m = bpy.data.materials.get(name)
    if m: return m
    m = bpy.data.materials.new(name); m.use_nodes = True
    n, l = m.node_tree.nodes, m.node_tree.links
    b = next(x for x in n if x.type == 'BSDF_PRINCIPLED')
    b.inputs['Metallic'].default_value = metallic
    noise = n.new('ShaderNodeTexNoise'); noise.inputs['Scale'].default_value = scale; noise.inputs['Detail'].default_value = 8
    tc = n.new('ShaderNodeTexCoord'); l.new(tc.outputs['Object'], noise.inputs['Vector'])
    ao = n.new('ShaderNodeAmbientOcclusion'); ao.inputs['Distance'].default_value = 0.2
    # Schmutz in den Vertiefungen, abgegriffen auf den Kanten
    grime = n.new('ShaderNodeMath'); grime.operation = 'MULTIPLY_ADD'
    l.new(noise.outputs[0], grime.inputs[0]); grime.inputs[1].default_value = 0.7; l.new(ao.outputs[1], grime.inputs[2])
    rmp = n.new('ShaderNodeValToRGB'); l.new(grime.outputs[0], rmp.inputs[0])
    rmp.color_ramp.elements[0].position = 0.82; rmp.color_ramp.elements[0].color = (*dark, 1)
    rmp.color_ramp.elements[1].position = 1.06; rmp.color_ramp.elements[1].color = (*color, 1)
    l.new(rmp.outputs[0], b.inputs['Base Color'])
    mr = n.new('ShaderNodeMapRange'); l.new(noise.outputs[0], mr.inputs[0])
    mr.inputs[1].default_value = .3; mr.inputs[2].default_value = .7; mr.inputs[3].default_value = rough - .08; mr.inputs[4].default_value = rough + .14
    l.new(mr.outputs[0], b.inputs['Roughness'])
    bp = n.new('ShaderNodeBump'); bp.inputs['Strength'].default_value = bump; bp.inputs['Distance'].default_value = 0.02
    l.new(noise.outputs[0], bp.inputs['Height']); l.new(bp.outputs[0], b.inputs['Normal'])
    return m


GOLD = lambda: material("gold", (1.0, .66, .20), 1.0, .36, (.24, .09, .014))
BONE = lambda: material("bone", (.80, .74, .62), 0.0, .42, (.34, .25, .15), .10, 5)
PIP = lambda: material("pip", (.028, .024, .022), 0.0, .45, (.01, .01, .01))


def obj(name, bm, mat, bevel=0.0, seg=3):
    me = bpy.data.meshes.new(name); bm.to_mesh(me); bm.free()
    o = bpy.data.objects.new(name, me); bpy.context.collection.objects.link(o)
    me.materials.append(mat)
    if bevel:
        b = o.modifiers.new("b", 'BEVEL'); b.width = bevel; b.segments = seg; b.limit_method = 'ANGLE'
    for p in me.polygons: p.use_smooth = True
    a = o.modifiers.new("w", 'WEIGHTED_NORMAL'); a.keep_sharp = True
    return o


def prism(points_outer, points_inner, z0, z1):
    """Ring aus zwei gleich langen Umrissen, hochgezogen von z0 nach z1."""
    bm = bmesh.new(); n = len(points_outer)
    v = [[bm.verts.new((x, y, z)) for x, y in pts] for pts, z in ((points_outer, z0), (points_outer, z1), (points_inner, z1), (points_inner, z0))]
    for i in range(n):
        j = (i + 1) % n
        for a, b in ((0, 1), (1, 2), (2, 3), (3, 0)):
            bm.faces.new((v[a][i], v[a][j], v[b][j], v[b][i]))
    return bm


def circle(r, n=192): return [(r * math.cos(2 * math.pi * i / n), r * math.sin(2 * math.pi * i / n)) for i in range(n)]


def gear(r0, r1, teeth=8, n=192):
    pts = []
    for i in range(n):
        a = 2 * math.pi * i / n
        w = max(-1, min(1, 2.2 * math.cos(a * teeth)))
        r = (r0 + r1) / 2 + (r1 - r0) / 2 * w
        pts.append((r * math.cos(a), r * math.sin(a)))
    return pts


def coin(loc=(0, 0, 0), rot=(0, 0, 0), r=1.0):
    e = bpy.data.objects.new("coin", None); bpy.context.collection.objects.link(e)
    bm = bmesh.new(); bmesh.ops.create_cone(bm, cap_ends=True, segments=192, radius1=.97, radius2=.97, depth=.11)
    parts = [obj("disc", bm, GOLD())]
    parts.append(obj("rim", prism(circle(1.0), circle(.86), -.125, .125), GOLD(), .025))
    parts.append(obj("gear", prism(gear(.50, .68), circle(.23), -.13, .135), GOLD(), .022))
    for p in parts: p.parent = e
    e.location = loc; e.rotation_euler = [math.radians(x) for x in rot]; e.scale = (r, r, r)
    return e


def die(loc, rot, w=1.0):
    e = bpy.data.objects.new("die", None); bpy.context.collection.objects.link(e)
    bm = bmesh.new(); bmesh.ops.create_cube(bm, size=1.0)
    o = obj("cube", bm, BONE(), .12, 6); o.parent = e
    g = .25
    faces = {(0, 0, 1): [(-g, -g), (g, g), (0, 0), (-g, g), (g, -g)], (0, -1, 0): [(-g, g), (0, 0), (g, -g)], (1, 0, 0): [(-g, -g), (g, g), (-g, g), (g, -g)],
             (-1, 0, 0): [(-g, 0), (g, 0)]}
    for nrm, pips in faces.items():
        q = Vector(nrm).to_track_quat('Z', 'Y')
        for x, y in pips:
            bm = bmesh.new(); bmesh.ops.create_uvsphere(bm, u_segments=32, v_segments=16, radius=.092)
            p = obj("pip", bm, PIP()); p.scale = (1, 1, .12)
            p.rotation_mode = 'QUATERNION'; p.rotation_quaternion = q
            p.location = q @ Vector((x, y, .5)); p.parent = e
    e.location = loc; e.rotation_euler = [math.radians(x) for x in rot]; e.scale = (w, w, w)
    return e


def pile():
    for i, (x, y, a) in enumerate(((0, 0, 0), (.05, -.03, 20), (-.04, .03, 47), (.03, .04, 9), (0, -.02, 33))):
        coin((-.62 + x, .35 + y, .125 + i * .255), (0, 0, a))
    coin((.98, .62, .125), (0, 0, 15))
    coin((.92, .55, .40), (5, -7, 40))
    coin((-.42, -1.02, .34), (17, 7, -14), .95)
    die((.78, -.62, .52), (0, 0, 24), 1.02)


def render(s, name):
    s.render.filepath = os.path.join(OUT, name + ".png"); bpy.ops.render.render(write_still=True)


for job in sys.argv[sys.argv.index("--") + 1:]:
    if job == "gamble":
        s = reset(1024); pile(); camera(s, 3.95, (0.12, 0, .36)); render(s, job)
    elif job == "coin":
        s = reset(512); coin(rot=(0, 0, 11)); camera(s, 2.15); render(s, job)
    elif job == "emblem":                                  # fast von vorn, für die Kiste
        s = reset(512); coin(rot=(0, 0, 11)); camera(s, 2.1, elev=78); render(s, job)
