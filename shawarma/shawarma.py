# Shawarma fighter: body model.
# Run: blender --background --python shawarma.py -- <out_dir>
# Writes shawarma.glb (body + filling) and preview renders.
#
# Same footprint as the sausage (radius .45, about 1.9 m to the top of the wrap) so the
# shared face kit (eyes, brows, nose, mouth, bruises, cuts) sits on the lavash exactly
# where it sits on the sausage. Front of the face is -Y in Blender (+Z in Godot).
# Colours are vertex colours and plain material colours, so the glb needs no textures.
import bpy, bmesh, sys, os, math, random
from mathutils import Vector, noise

OUT = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv else os.path.dirname(__file__)
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene
random.seed(4)

R = .45          # lavash radius, as the sausage
TOP = 1.86       # rim of the wrap
root = bpy.data.objects.new("Shawarma", None)
scene.collection.objects.link(root)
filling_root = bpy.data.objects.new("Filling", None)  # springs as a whole in the game
scene.collection.objects.link(filling_root)
filling_root.parent = root
filling_root.location = (0, 0, TOP - .05)  # rim height at the sides

def material(name, color, rough=.6, coat=0.0, vertex=False, sss=0.0, spec=.5):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    p = nt.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Roughness"].default_value = rough
    p.inputs["Coat Weight"].default_value = coat
    p.inputs["Specular IOR Level"].default_value = spec
    if sss:
        p.inputs["Subsurface Weight"].default_value = sss
        p.inputs["Subsurface Radius"].default_value = (1, .5, .25)
        p.inputs["Subsurface Scale"].default_value = .03
    if vertex:
        attr = nt.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        nt.links.new(attr.outputs["Color"], p.inputs["Base Color"])
    return m

TEX = os.path.join(os.path.dirname(os.path.abspath(__file__)) if '__file__' in dir() else OUT, 'tex')

def textured(name, file, rough=.6, coat=0.0):
    # Colour from a picture cut out of Artem's texture atlas (tex/atlas.jpg).
    m = material(name, (1, 1, 1), rough, coat)
    nt = m.node_tree
    img = nt.nodes.new('ShaderNodeTexImage')
    img.image = bpy.data.images.load(os.path.join(TEX, file))
    nt.links.new(img.outputs['Color'], nt.nodes['Principled BSDF'].inputs['Base Color'])
    return m

# Lavash photo texture; the vertex colours (grill bars, fold shadow) multiply it in the game.
def grill_lavash():
    # Burn grill-bar stripes into the lavash photo, in toasted patches. Done on the picture,
    # not in vertex colours, so the body mesh can stay light.
    import numpy as np
    img = bpy.data.images.load(os.path.join(TEX, 'lavash.png'))
    w, h = img.size
    px = np.array(img.pixels[:], dtype=np.float32).reshape(h, w, 4)
    u = (np.arange(w) + .5) / w
    v = (np.arange(h) + .5) / h
    U, V = np.meshgrid(u, v)
    z = V * 2.1
    stripes = np.maximum(0, np.sin(z * 34 - U * math.tau * 3)) ** 8
    patch = np.clip((np.sin(U * math.tau + 1.3) * .6 + np.sin(z * 2.3 + np.cos(U * math.tau) * 2) * .6 + .1) * 2.2, 0, 1)
    burn = (stripes * patch)[..., None]
    px[..., :3] = px[..., :3] * (1 - burn * .62) * (1 - burn * .25 * np.array([0, .3, .6]))
    out = bpy.data.images.new('lavash_grill', w, h)
    out.pixels = px.ravel().tolist()
    out.filepath_raw = os.path.join(TEX, 'lavash_grill.png')
    out.file_format = 'PNG'
    out.save()

grill_lavash()
LAVASH = textured('lavash', 'lavash_grill.png', .72)
LETTUCE_LIGHT = LETTUCE = material("lettuce", (.45, .74, .2), .45, coat=.3, sss=.25)
TOMATO = material("tomato", (.86, .10, .06), .3, coat=.6, sss=.3)
TOMATO_CORE = material("tomato_core", (.98, .45, .30), .35, coat=.4)
CUCUMBER = material("cucumber", (.20, .42, .10), .35, coat=.4)
CUCUMBER_CORE = material("cucumber_core", (.80, .90, .62), .4, coat=.3)
MEAT = material("meat", (.48, .22, .09), .55, vertex=True)
ONION = material("onion", (.62, .22, .48), .35, coat=.5, sss=.2)
SAUCE = material("sauce", (.98, .97, .92), .18, coat=.8)

def link(o, parent):
    for c in o.users_collection:
        c.objects.unlink(o)
    scene.collection.objects.link(o)
    o.parent = parent
    return o

def smooth(o):
    for p in o.data.polygons:
        p.use_smooth = True
    # The exporter writes the active colour layer: make sure it is ours, not a blank one.
    ca = o.data.color_attributes
    if "Col" in ca:
        ca.active_color = ca["Col"]
        ca.render_color_index = ca.find("Col")

# --- lavash ---------------------------------------------------------------------
# Rolled flatbread, top cut on a slant (higher at the back), a fold of the lavash
# running diagonally past the face, short grill-bar stripes in patches, blistered spots.
SEG, RINGS = 120, 64
FRONT_TOP, BACK_TOP = 1.86, 2.10

def rim_height(a):
    # a = 0 at the front; the cut rises toward the back
    return FRONT_TOP + (BACK_TOP - FRONT_TOP) * (1 - math.cos(a)) / 2

def fold_angle(z):
    # As in Artem's render: the edge of the outer layer leaves the rim at the centre and
    # curves down past the left of the face (viewer's left) to the foil. The face sits on it.
    t = min(1, max(0, (z - 1.0) / (FRONT_TOP - 1.0)))
    return -.75 + .8 * t * t

def fold_side(a, z):
    # >0 on the outer layer (the face side), soft across 4 cm.
    d = (a - fold_angle(z)) * R
    return d

def lavash_color(p, a):
    z = p.z
    base = Vector((1, 1, 1))
    # Grill bars: short parallel diagonal stripes, only inside a few toasted patches.
    stripes = max(0, math.sin((z * 1.0 - a * .18) * 34.0)) ** 10
    patch = max(0, noise.noise(Vector((math.sin(a) * 1.3, math.cos(a) * 1.3, z * 1.6))) + .05) * 2.4
    grill = min(1, stripes * min(1, patch))
    blister = max(0, noise.noise(Vector((p.x * 8, p.y * 8, z * 8))) - .22) * 2.0
    speck = max(0, noise.noise(Vector((p.x * 30, p.y * 30, z * 30))) - .42) * 2.4
    c = base
    # shadow line under the fold edge
    d = fold_side(a, z)
    # Shadow cast by the outer layer onto the one beneath, along its edge.
    if d < .004 and 1.0 < z < FRONT_TOP + .05:
        c = c.lerp(Vector((.28, .19, .12)), max(0, 1 - abs(d + .018) / .038) * .95)
    # drier, lighter rim
    edge = max(0, (z - rim_height(a) + .08) / .08)

    return (*c, 1)

bm = bmesh.new()
col_layer = bm.loops.layers.color.new("Col")
rows = []
for j in range(RINGS + 1):
    t = j / RINGS
    row = []
    for i in range(SEG):
        a = (i / SEG) * math.tau
        if a > math.pi:
            a -= math.tau
        top = rim_height(a)
        z = t * top
        shape = math.sin(min(1, z / .09) * math.pi / 2) ** .6
        flare = 1 + .05 * max(0, (z - top + .12) / .12) ** 2
        x, y = math.sin(a), -math.cos(a)
        bump = .010 * noise.noise(Vector((x * 2.2, y * 2.2, z * 2.5))) + .004 * math.sin(a * 9 + z * 4)
        # Outer layer of the fold sits proud by ~1.5 cm, with a rounded edge.
        d = fold_side(a, z)
        # The outer layer stands proud with a rolled lip at its edge, thinning out round the back.
        ramp = min(1, max(0, (d + .002) / .03)) * min(1, max(0, (2.8 * R - d) / R))
        lip = .022 * math.exp(-((d - .025) / .02) ** 2) if d > -.01 else 0.0
        fold = .07 * ramp + lip if 1.0 < z < top + .02 else 0.0
        r = (R + bump + fold) * shape * flare
        row.append((bm.verts.new((x * r, y * r, z)), a))
    rows.append(row)
bottom = bm.verts.new((0, 0, 0))
for j in range(RINGS):
    for i in range(SEG):
        bm.faces.new((rows[j][i][0], rows[j][(i + 1) % SEG][0], rows[j + 1][(i + 1) % SEG][0], rows[j + 1][i][0]))
for i in range(SEG):
    bm.faces.new((bottom, rows[0][(i + 1) % SEG][0], rows[0][i][0]))
angle_of = {v: a for row in rows for v, a in row}
grid = {v: (i, j) for j, row in enumerate(rows) for i, (v, a) in enumerate(row)}
uv_layer = bm.loops.layers.uv.new('UVMap')
WRAP = 2  # the texture holds two panels; it goes round the body twice
for f in bm.faces:
    cols = [grid[v][0] for v in f.verts if v in grid]
    seam = cols and max(cols) - min(cols) > 1
    for loop in f.loops:
        loop[col_layer] = lavash_color(loop.vert.co, angle_of.get(loop.vert, 0.0))
        if loop.vert in grid:
            i, j = grid[loop.vert]
            if seam and i == 0:
                i = SEG
            loop[uv_layer].uv = (WRAP * i / SEG, loop.vert.co.z / BACK_TOP)
        else:
            loop[uv_layer].uv = (WRAP * .5, 0)
# Inner wall at the rim so the lavash has thickness where the filling shows.
mesh = bpy.data.meshes.new("Lavash")
bm.to_mesh(mesh)
bm.free()
lavash = bpy.data.objects.new("Lavash", mesh)
lavash.data.materials.append(LAVASH)
smooth(lavash)
link(lavash, root)


# --- foil wrapper ---------------------------------------------------------------------
# Crinkled foil round the bottom, jagged top edge, lowest at the front (below the mouth).
# No metal: the game has no reflections to light metal, it would render dark.
FOIL = material("foil", (.80, .82, .86), .28, coat=.6, spec=1.0)
bm = bmesh.new()
fs, fr = 72, 16
frows = []
for j in range(fr + 1):
    t = j / fr
    row = []
    for i in range(fs):
        a = i / fs * math.tau
        top = 1.0 + .14 * (1 - math.cos(a)) / 2 + .035 * math.sin(a * 11) + .02 * noise.noise(Vector((a * 3, 0, 1)))
        z = .80 + (top - .80) * t
        crinkle = .01 * noise.noise(Vector((math.sin(a) * 4, math.cos(a) * 4, z * 9))) + .004 * math.sin(a * 23 + z * 30)
        r = R + .022 + crinkle + .01 * t
        row.append(bm.verts.new((math.sin(a) * r, -math.cos(a) * r, z)))
    frows.append(row)
for j in range(fr):
    for i in range(fs):
        bm.faces.new((frows[j][i], frows[j][(i + 1) % fs], frows[j + 1][(i + 1) % fs], frows[j + 1][i]))
me = bpy.data.meshes.new("Foil")
bm.to_mesh(me)
bm.free()
foil = bpy.data.objects.new("Foil", me)
foil.data.materials.append(FOIL)
link(foil, root)
smooth(foil)

# --- sticking plaster on the forehead --------------------------------------------------------
PLASTER = SAUCE
for k, ang in enumerate((35, -35)):
    a = .42  # radians round the head, toward the character's left
    c = Vector((math.sin(a) * (R + .03), -math.cos(a) * (R + .03), 1.70))
    bpy.ops.mesh.primitive_cube_add(size=1, location=c)
    o = bpy.context.object
    o.name = "Plaster%d" % k
    o.scale = (.2, .012, .055)
    o.rotation_euler = (0, math.radians(ang), a)
    o.data.materials.append(PLASTER)
    bev = o.modifiers.new("bevel", 'BEVEL')
    bev.width, bev.segments = .015, 2
    link(o, root)

# --- filling -------------------------------------------------------------------------
# Parented to Filling (origin at the rim) so the game can bob and swing it like hair;
# pieces also fly out of it when he takes a clean hit.
from mathutils import Quaternion

def obj_from_bm(name, bm_, mat, parent):
    me = bpy.data.meshes.new(name)
    bm_.to_mesh(me)
    bm_.free()
    o = bpy.data.objects.new(name, me)
    o.data.materials.append(mat)
    smooth(o)
    scene.collection.objects.link(o)
    o.parent = parent
    return o

def place(o, a, rad, up, tilt, spin):
    # Position round the slanted rim: a = angle from the front, rad = fraction of R,
    # up = height above the rim at that angle; leans outward by tilt radians.
    out = Vector((math.sin(a), -math.cos(a), 0))
    o.location = out * (R * rad) + Vector((0, 0, rim_height(a) - (TOP - .05) + up))
    axis = Vector((0, 0, 1)).cross(out)
    o.rotation_mode = 'QUATERNION'
    o.rotation_quaternion = Quaternion(axis.normalized(), tilt) @ Quaternion((0, 0, 1), spin)

def leaf(size):
    bm_ = bmesh.new()
    n, rings = 30, 5
    centre = bm_.verts.new((0, 0, 0))
    rings_v = []
    for r in range(1, rings + 1):
        t = r / rings
        ring = []
        for i in range(n):
            a = i / n * math.tau
            rad = size * t * (1 + .15 * math.sin(a * 3 + 1))
            frill = .07 * size * t ** 2 * math.sin(a * 19) + .05 * size * t ** 3 * math.sin(a * 8)
            ring.append(bm_.verts.new((math.cos(a) * rad, math.sin(a) * rad * .65, size * .4 * t * t + frill)))
        rings_v.append(ring)
    for i in range(n):
        bm_.faces.new((centre, rings_v[0][i], rings_v[0][(i + 1) % n]))
    for r in range(rings - 1):
        for i in range(n):
            bm_.faces.new((rings_v[r][i], rings_v[r + 1][i], rings_v[r + 1][(i + 1) % n], rings_v[r][(i + 1) % n]))
    bmesh.ops.solidify(bm_, geom=bm_.faces[:], thickness=.012)
    return bm_

# Food from Artem's cut-out pictures (tex/food_src, packed into tex/food_atlas.png: 3x2 cells
# of lettuce, meat, tomato / cabbage, cucumber, sauce). One material for all of it; the game
# clips the clear pixels so every leaf and shred keeps its real outline.
FOOD = textured('food', 'food_atlas.png', .5, coat=.3)
FOOD.use_backface_culling = False
CELL = {'lettuce': (0, 0), 'meat': (1, 0), 'tomato': (2, 0), 'cabbage': (0, 1), 'cucumber': (1, 1), 'sauce': (2, 1)}
random.seed(11)

def atlas_uv(cell, fu, fv):
    # fu, fv: position inside the picture, 0..1 from its top-left corner.
    cx, cy = CELL[cell]
    return ((cx + fu) / 3, 1 - (cy + fv) / 2)

def project_uv(me, cell, box, ax_u, ax_v, flip_v=True):
    # Planar projection of the mesh onto box = (u0, v0, u1, v1) of a picture.
    if not me.uv_layers:
        me.uv_layers.new(name='UVMap')
    uvl = me.uv_layers[0].data
    us = [v.co[ax_u] for v in me.vertices]
    vs = [v.co[ax_v] for v in me.vertices]
    a0, a1, b0, b1 = min(us), max(us), min(vs), max(vs)
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            pu = (co[ax_u] - a0) / max(1e-6, a1 - a0)
            pv = (co[ax_v] - b0) / max(1e-6, b1 - b0)
            if flip_v:
                pv = 1 - pv
            uvl[li].uv = atlas_uv(cell, box[0] + pu * (box[2] - box[0]), box[1] + pv * (box[3] - box[1]))

def cut_height(x, y):
    # Height of the slanted cut at a point inside the wrap, relative to the Filling origin.
    return (FRONT_TOP + BACK_TOP) / 2 + (y / R) * (BACK_TOP - FRONT_TOP) / 2 - (TOP - .05)

def scatter(o, r, a, up, rot):
    p = Vector((math.cos(a) * r, math.sin(a) * r, 0))
    o.location = p + Vector((0, 0, cut_height(p.x, p.y) + up))
    o.rotation_mode = 'XYZ'
    o.rotation_euler = rot

def new_obj(name, bm_, mat=None):
    me = bpy.data.meshes.new(name)
    bm_.to_mesh(me)
    bm_.free()
    o = bpy.data.objects.new(name, me)
    o.data.materials.append(mat or FOOD)
    scene.collection.objects.link(o)
    smooth(o)
    link(o, filling_root)
    return o

def card(name, cell, box, w, h, cup=.0, frill=.0, nx=8, ny=10):
    # A bent sheet showing one picture: base at y=0, growing along +y, facing +z.
    bm_ = bmesh.new()
    uvl = bm_.loops.layers.uv.new('UVMap')
    grid = []
    seed = random.uniform(0, 99)
    for j in range(ny + 1):
        row = []
        for i in range(nx + 1):
            u, v = i / nx, j / ny
            x = (u - .5) * w
            y = v * h
            z = cup * (u - .5) ** 2 * w * 4 * v + frill * math.sin(u * 17 + seed) * v * v * h + .25 * h * v * v * random.uniform(.6, 1)
            row.append(bm_.verts.new((x, y, z)))
        grid.append(row)
    for j in range(ny):
        for i in range(nx):
            f = bm_.faces.new((grid[j][i], grid[j][i + 1], grid[j + 1][i + 1], grid[j + 1][i]))
            for loop, (ii, jj) in zip(f.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))):
                fu = box[0] + ii / nx * (box[2] - box[0])
                fv = box[3] - jj / ny * (box[3] - box[1])  # stem at the bottom of the picture
                loop[uvl].uv = atlas_uv(cell, fu, fv)
    return new_obj(name, bm_)

def lettuce(name, size):
    return card(name, 'lettuce', (.13, .11, .84, .89), size * .9, size, cup=.35, frill=.05)

def meat_chunk(name):
    # A thick lumpy slice of doner wearing the meat photo on both broad faces.
    bpy.ops.mesh.primitive_cube_add(size=1)
    o = bpy.context.object
    o.name = name
    o.scale = (random.uniform(.26, .38), random.uniform(.07, .1), random.uniform(.15, .22))
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    sub = o.modifiers.new("s", 'SUBSURF')
    sub.levels = 2
    bpy.ops.object.modifier_apply(modifier="s")
    seed = Vector((random.uniform(0, 50), random.uniform(0, 50), 0))
    curl = random.uniform(-5, 10)
    for v in o.data.vertices:
        c = v.co
        c += v.normal * .02 * noise.noise(c * 9 + seed)
        c.y += .02 * curl * c.x * c.x
    project_uv(o.data, 'meat', (.2, .33, .8, .68), 0, 2)
    o.data.materials.append(FOOD)
    smooth(o)
    link(o, filling_root)
    return o

def disc(name, cell, centre, radius, r, depth):
    # A slice: both cut faces show the round picture, the rim takes its skin colour at the edge.
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=r, depth=depth)
    o = bpy.context.object
    o.name = name
    me = o.data
    uvl = me.uv_layers[0].data
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            k = radius * (1 if abs(poly.normal.z) > .9 else 1.0)
            uvl[li].uv = atlas_uv(cell, centre[0] + co.x / r * k, centre[1] - co.y / r * k)
    me.materials.append(FOOD)
    smooth(o)
    link(o, filling_root)
    return o

def cabbage(name, size):
    # Two crossed cards of shredded cabbage: reads as a tangle from any side.
    a = card(name, 'cabbage', (.18, .2, .8, .82), size, size, frill=.03, nx=4, ny=4)
    b = card(name + 'x', 'cabbage', (.18, .2, .8, .82), size, size, frill=.03, nx=4, ny=4)
    b.parent = a
    b.rotation_euler = (0, math.pi / 2, 0)
    return a

def sauce_blob(name, s):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=10, radius=1)
    o = bpy.context.object
    o.name = name
    me = o.data
    for v in me.vertices:
        v.co.z = max(v.co.z, -.2) * .35
        v.co.x *= s
        v.co.y *= s
        v.co.z *= s
    uvl = me.uv_layers[0].data
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uvl[li].uv = atlas_uv('sauce', .5 + co.x / s * .33, .5 - co.y / s * .33)
    me.materials.append(FOOD)
    smooth(o)
    link(o, filling_root)
    return o

CABBAGE = material("cabbage", (.36, .07, .30), .4, coat=.3)
KETCHUP = TOMATO  # same red: one draw call fewer

# A bed of lettuce under the pieces, so no gap shows the inside of the wrap.
bm = bmesh.new()
uv = bm.loops.layers.uv.new('UVMap')
ring = []
for k in range(40):
    a = k / 40 * math.tau
    ring.append(bm.verts.new((math.cos(a) * R * .97, math.sin(a) * R * .97, 0)))
f = bm.faces.new(ring)
for loop in f.loops:
    p = loop.vert.co / (R * .97)
    loop[uv].uv = atlas_uv('lettuce', .48 + p.x * .16, .55 - p.y * .2)
bed = new_obj('SaladBed', bm)
bed.location = (0, 0, (FRONT_TOP + BACK_TOP) / 2 - (TOP - .05) - .02)
bed.rotation_euler = (math.atan2(BACK_TOP - FRONT_TOP, 2 * R), 0, 0)

def splay(o, a, rad, up, tilt, spin):
    # Stand a card at the rim: base inside, leaning out over the edge by tilt.
    out = Vector((math.sin(a), -math.cos(a), 0))
    q = out * R * rad
    o.location = q + Vector((0, 0, cut_height(q.x, q.y) + up))
    o.rotation_mode = 'QUATERNION'
    face_out = Quaternion((0, 0, 1), a + math.pi) @ Quaternion((1, 0, 0), math.pi / 2)
    o.rotation_quaternion = Quaternion(Vector((0, 0, 1)).cross(out).normalized(), tilt) @ face_out @ Quaternion((0, 1, 0), spin)

# Laid out like Artem's render: a ring of curly lettuce round the edge, leaning out over
# the lip, and a heap of big doner slices and tomato rounds lying on top, sauce in dollops.
angles = [k / 16 * math.tau + random.uniform(-.12, .12) for k in range(16)]
for k, a in enumerate(angles):
    o = lettuce("Lettuce%d" % k, random.uniform(.22, .28))
    splay(o, a, random.uniform(.78, .88), random.uniform(-.1, -.05), random.uniform(1.0, 1.25), random.uniform(-.3, .3))
o = lettuce("LettuceIn0", .2)  # also the loose bit that flies off on hits
splay(o, .5, .5, -.05, .4, 0)
# Big doner slices lying in a heap: one on the crown, the rest round it.
spots = [(0, 0, .27), (R * .22, 2.0, .24), (R * .22, 5.0, .24)] + [(R * random.uniform(.4, .6), k / 9 * math.tau + random.uniform(-.2, .2), random.uniform(.12, .2)) for k in range(9)]
for k, (r, a, up) in enumerate(spots):
    o = meat_chunk("Meat%d" % k)
    o.scale = (1.45, 1.6, 1.45)
    scatter(o, r, a, up, (math.pi / 2 + random.uniform(-.55, .55), random.uniform(-.45, .45), random.uniform(0, math.tau)))
# Big tomato rounds tucked between the meat, tipped up.
for k in range(4):
    a = k / 4 * math.tau + .4 + random.uniform(-.3, .3)
    o = disc("Tomato%d" % k, 'tomato', (.49, .5), .41, random.uniform(.15, .18), .04)
    scatter(o, R * random.uniform(.5, .65), a, random.uniform(.13, .2),
            (random.uniform(.5, .9) * random.choice((-1, 1)), random.uniform(-.4, .4), random.uniform(0, math.tau)))
# Shreds of red cabbage between the lettuce at the edge.
for k in range(9):
    o = cabbage("Cabbage%d" % k, random.uniform(.11, .15))
    splay(o, k / 9 * math.tau + .3, random.uniform(.7, .82), random.uniform(-.06, 0), random.uniform(.7, 1.1), random.uniform(-1, 1))

# --- sauces ------------------------------------------------------------------------------
def blob(name, loc, scale, mat, parent):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.scale = scale
    o.data.materials.append(mat)
    smooth(o)
    link(o, parent)
    return o

def drizzle(name, mat, n, width):
    # A squiggle of sauce wandering over the heap.
    bpy.ops.curve.primitive_bezier_curve_add()
    cv = bpy.context.object
    sp = cv.data.splines[0]
    sp.bezier_points.add(n - 2)
    for i, bp in enumerate(sp.bezier_points):
        a = random.uniform(0, math.tau)
        r = R * random.uniform(.1, .6)
        q = Vector((math.cos(a) * r, math.sin(a) * r, 0))
        bp.co = q + Vector((0, 0, cut_height(q.x, q.y) + .3 * (1 - r / (R * .85)) + .13))
        bp.handle_left_type = bp.handle_right_type = 'AUTO'
        bp.radius = random.uniform(.6, 1.3)
    cv.data.bevel_depth = width
    cv.data.bevel_resolution = 2
    cv.data.use_fill_caps = True
    bpy.context.view_layer.objects.active = cv
    bpy.ops.object.convert(target='MESH')
    o = bpy.context.object
    o.name = name
    o.data.materials.append(mat)
    smooth(o)
    link(o, filling_root)

for k, (r, a, up) in enumerate(((.05, 1.0, .33), (R * .45, 3.6, .24))):
    o = sauce_blob("Garlic%d" % k, .1 - .02 * k)
    scatter(o, r, a, up, (0, 0, random.uniform(0, 6)))

def drip(name, a, length, mat):
    out = Vector((math.sin(a), -math.cos(a), 0))
    top = rim_height(a)
    start = out * (R * 1.06) + Vector((0, 0, top + .015))
    end = out * (R + .02) + Vector((0, 0, top - length))
    bpy.ops.curve.primitive_bezier_curve_add()
    cv = bpy.context.object
    p0, p1 = cv.data.splines[0].bezier_points
    p0.co, p1.co = start, end
    p0.handle_right = start + Vector((0, 0, -.04)) + out * .02
    p0.handle_left = start - (p0.handle_right - start)
    p1.handle_left = end + Vector((0, 0, length * .4))
    p1.handle_right = end - (p1.handle_left - end)
    p0.radius, p1.radius = 1.0, .75
    cv.data.bevel_depth = .02
    cv.data.bevel_resolution = 3
    cv.data.use_fill_caps = True
    bpy.context.view_layer.objects.active = cv
    bpy.ops.object.convert(target='MESH')
    d = bpy.context.object
    d.name = name
    d.data.materials.append(mat)
    smooth(d)
    link(d, root)
    blob(name + "End", end + Vector((0, 0, -.01)), (.03, .03, .038), mat, root)

drip("GarlicDrip0", 1.7, .1, SAUCE)
drip("GarlicDrip1", 2.4, .14, SAUCE)
drip("KetchupDrip", -1.9, .16, KETCHUP)
TOP = 1.86

# --- merge for the game -------------------------------------------------------------------
# One mesh per group (a draw call per material instead of one per piece): phones care.
def realize(objs):
    # Curves to meshes and modifiers applied, so joining keeps everything.
    out = []
    for o in objs:
        bpy.ops.object.select_all(action='DESELECT')
        o.select_set(True)
        bpy.context.view_layer.objects.active = o
        if o.type in ('MESH', 'CURVE', 'FONT'):
            bpy.ops.object.convert(target='MESH')
            out.append(bpy.context.object)
    return out

def join(objs, name, parent):
    objs = realize(objs)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    o = bpy.context.object
    o.name = name
    mw = o.matrix_world.copy()
    o.parent = parent
    o.matrix_world = mw
    return o

# Loose bits that fly out on hits: copies of a few pieces, hidden until thrown.
crumbs = bpy.data.objects.new('Crumbs', None)
scene.collection.objects.link(crumbs)
crumbs.parent = root
for src in ('Meat0', 'Meat3', 'LettuceIn0', 'Cabbage2'):  # one material each: one draw call
    pieces = [bpy.data.objects[src]] + list(bpy.data.objects[src].children_recursive)
    copies = []
    for p in pieces:
        c = p.copy()
        c.data = p.data.copy()
        scene.collection.objects.link(c)
        c.parent = None
        c.matrix_world = p.matrix_world.copy()
        copies.append(c)
    bit = join(copies, 'Crumb' + src, crumbs)
    # Centre on its own origin, at the root, so the game can place and spin it.
    bpy.ops.object.select_all(action='DESELECT')
    bit.select_set(True)
    bpy.context.view_layer.objects.active = bit
    bpy.ops.object.origin_set(type='ORIGIN_GEOMETRY', center='BOUNDS')
    bit.location = (0, 0, 0)
join([o for o in filling_root.children_recursive], 'FillingMesh', filling_root)
def under(o, anc):
    while o:
        if o is anc:
            return True
        o = o.parent
    return False
join([o for o in root.children_recursive if not under(o, filling_root) and not under(o, crumbs)], 'BodyMesh', root)

# --- export ---------------------------------------------------------------------------------
bpy.ops.object.select_all(action='DESELECT')
for o in [root] + list(root.children_recursive):
    o.select_set(True)
bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "shawarma.glb"), use_selection=True,
                          export_format='GLB', export_vertex_color='ACTIVE', export_apply=True)

# --- preview -------------------------------------------------------------------------------
scene.render.engine = 'BLENDER_EEVEE'
scene.render.resolution_x = scene.render.resolution_y = 900
scene.view_settings.view_transform = 'Standard'
scene.view_settings.exposure = -.6
w = bpy.data.worlds.new("w")
scene.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs[0].default_value = (.5, .52, .58, 1)
w.node_tree.nodes["Background"].inputs[1].default_value = .5
def light(name, loc, energy, size):
    d = bpy.data.lights.new(name, 'AREA')
    d.energy, d.size = energy, size
    o = bpy.data.objects.new(name, d)
    o.location = loc
    o.rotation_euler = (Vector((0, 0, 1.2)) - Vector(loc)).to_track_quat('-Z', 'Y').to_euler()
    scene.collection.objects.link(o)
light("Key", (-2.5, -3.5, 4), 900, 3)
light("Fill", (3, -2.5, 2), 350, 3)
light("Rim", (0, 3.5, 3.5), 600, 2)
cd = bpy.data.cameras.new("cam")
cd.lens = 70
cam = bpy.data.objects.new("cam", cd)
scene.collection.objects.link(cam)
scene.camera = cam
target = Vector((0, 0, 1.2))
for name, az in (("front", 0), ("three_quarter", 35), ("back", 160)):
    a = math.radians(az)
    cam.location = target + Vector((math.sin(a), -math.cos(a), .35)) * 6.5
    cam.rotation_euler = (target - cam.location).to_track_quat('-Z', 'Y').to_euler()
    scene.render.filepath = os.path.join(OUT, "shawarma_" + name + ".png")
    bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(OUT, "shawarma.blend"))
print("DONE")
