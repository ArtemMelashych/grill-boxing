"""Blender 5, run with blender -b --factory-startup -P art/pickle/build.py.
Editable lobes in pickle.blend, two joined, vertex-coloured meshes in hair.glb.
The fitting coordinates use the game's +Y up, +Z facing convention.
"""
from pathlib import Path
from math import sin, cos, pi, tau, radians, exp, sqrt, atan2
import bpy
import bmesh
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = Path(__file__).resolve().parent
bpy.ops.object.select_all(action="SELECT")
bpy.ops.object.delete(use_global=False)
bpy.context.preferences.filepaths.save_version = 0


def smooth(x):
    x = max(0, min(1, x))
    return x*x*(3-2*x)


def bell(x):
    return exp(-x*x)


def spline(path, t):
    x = t * (len(path)-1)
    i = min(int(x), len(path)-2)
    f = x-i
    return [b + .5*f*(c-a + f*(2*a-5*b+4*c-d + f*(3*(b-c)+d-a)))
            for a,b,c,d in zip(path[max(0,i-1)], path[i], path[i+1], path[min(i+2,len(path)-1)])]


def surface(name, rings, width, sample):
    vertices, shades, faces = [], [], []
    for i in range(rings):
        for j in range(width):
            p, c = sample(i, tau*j/width)
            vertices.append((p[0], -p[2], p[1]))
            shades.append(c if isinstance(c, tuple) else (c,c,c))
            if i:
                a = (i-1)*width+j
                b = (i-1)*width+(j+1)%width
                faces.append((a,b,b+width,a+width))
    faces.extend([tuple(reversed(range(width))), tuple(range((rings-1)*width,rings*width))])
    data = bpy.data.meshes.new(name)
    data.from_pydata(vertices, [], faces)
    bm = bmesh.new()
    bm.from_mesh(data)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(data)
    bm.free()
    data.update()
    data.polygons.foreach_set("use_smooth", [True]*len(data.polygons))
    colors = data.color_attributes.new(name="Shade",type="FLOAT_COLOR",domain="POINT")
    for value, rgb in zip(colors.data, shades):
        value.color = (*rgb,1)
    obj = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(obj)
    return obj


# The lower edge runs around the temple, ear arch and nape. Roll the edge
# under, and continue the surface inside so the wig is hollow in flight.
rim = [(0,.56),(37,.59),(51,.51),(57,.32),(62,.18),(65,-.29),
       (67,-.39),(73,-.425),(77,-.38),(81,-.14),(87,-.065),(95,-.04),
       (101,-.075),(107,-.22),(111,-.67),(117,-.79),(135,-.91),(180,-.975)]


def edge(deg):
    for (x,a),(y,b) in zip(rim,rim[1:]):
        if deg <= y:
            t = (deg-x)/(y-x)
            return a+(b-a)*(.68*smooth(t)+.32*t)
    return rim[-1][1]


def cap(i, a):
    angle = abs(atan2(sin(a),cos(a)))
    lo = edge(angle*180/pi)
    # A shallow broad dome above the nearly cylindrical temples.
    if i < 15:
        lat = (15-i)/15 * 1.52
        h = .46+.29*sin(lat)
        r = .917*cos(lat)**.78
        shade = .08
    elif i < 21:
        h = .46+(lo+.092-.46)*(i-15)/5
        r, shade = .917, .10
    elif i < 28:
        theta = pi*(i-20)/7
        r = 1.013-.096*cos(theta)
        h = lo+.092-.09*sin(theta)
        shade = .11+.53*smooth((i-21)/6)
    elif i < 39:
        t = (i-27)/11
        h = lo+.092+(.605-lo-.092)*t
        r = 1.109+.046*sin(t*pi*.73)
        shade = .64+.23*t
    else:
        lat = (i-38)/19*1.548
        h = .605+.75*sin(lat)
        r = 1.145*cos(lat)**.91
        shade = .87+.08*sin(lat)
    x,z = sin(a)*r,cos(a)*r
    if i>=24:
        # Comb to a part just right of centre, then fan down the back.
        crown = smooth((h-.23)/1.13)
        sweep = (1-cos(lat))**1.52 if i>=39 else 0
        x += .71*sweep
        z += .25*sweep
        phase = a+.112*sin(h*2.6+1.45*sin(a))+.38*crown*sin(a-.83)
        # A long side part, rather than a radial whorl at the crown.
        phase += .30*sin(pi*crown)*sin(a-1.09)*smooth((h-.1)/.9)
        wave = phase*12+1.23*sin(phase*3)
        f = smooth((i-24)/6)*smooth((57-i)/8)
        groove = (.5+.5*cos(wave))**4
        fine = (.5+.5*cos(wave*2+.4))**3
        part = bell((x-.706+.08*(z-.5))/.086)*smooth((z+.72)*1.3)*crown
        relief = f*(.013-.043*groove-.014*fine)-.076*part
        n = Vector((x,max(0,h-.51)*2.8,z)).normalized()
        x += n.x*relief
        h += n.y*relief
        z += n.z*relief
        shade *= 1-f*(.27*groove+.092*fine)-.35*part
    rscale=1-.066*smooth((-h-.18)/.74)
    return (x*rscale,h,z*rscale),shade


# Loft each lock along its own flowing spine. Columns after the centre
# specify height, depth and the backwards roll of the upper leading edge.
def lock(name, path, outward, count, width, flutes, strength):
    def sample(i,theta):
        t = i/(count-1)
        x,y,z,ry,rz,roll = spline(path,t)
        outward_axis = Vector(outward)
        tangent = (Vector(spline(path,min(1,t+.002))[:3])-Vector(spline(path,max(0,t-.002))[:3])).normalized()
        up = tangent.cross(outward_axis).normalized()
        if up.y < 0: up *= -1
        face = outward_axis - tangent*outward_axis.dot(tangent)
        face.normalize()
        v = up*cos(roll)-face*sin(roll)
        w = face*cos(roll)+up*sin(roll)
        a = theta*flutes+.67*sin(t*4.2)+.55*cos(theta*3)
        groove = (.5+.5*cos(a))**3
        accent = (.5+.5*cos(2*a+.58))**4
        radial = 1-strength*(groove+.24*accent)
        p = Vector((x,y,z))+radial*(v*ry*sin(theta)+w*rz*cos(theta))
        shade = (.88+.10*sin(theta))*(1-.29*groove-.103*accent)
        return p,shade
    return surface(name,count,width,sample)


hair = [surface("Crown and nape",58,144,cap)]
hair.append(lock("Swept fringe",[
    (-.91,.46,.39,.015,.018,.05),
    (-.973,.58,.67,.195,.211,.08),
    (-.914,.706,.947,.273,.252,.15),
    (-.715,.73,1.115,.33,.298,.25),
    (-.420,.686,1.20,.362,.329,.41),
    (-.065,.678,1.202,.347,.317,.45),
    (.29,.728,1.13,.316,.305,.45),
    (.57,.762,1.02,.291,.253,.4),
    (.735,.735,.796,.215,.169,.18),
    (.753,.73,.573,.018,.015,0)
],(0,0,1),44,52,7,.073))
hair.append(lock("Raised wave",[
    (-.638,1.245,1.061,.012,.014,.12),
    (-.568,1.155,1.179,.129,.125,.26),
    (-.45,1.016,1.29,.214,.192,.45),
    (-.271,.901,1.334,.267,.218,.55),
    (-.003,.841,1.307,.275,.238,.65),
    (.299,.823,1.204,.253,.225,.61),
    (.541,.835,1.04,.214,.198,.53),
    (.706,.827,.851,.167,.153,.4),
    (.738,.776,.622,.008,.01,.3)
],(0,0,1),36,44,6,.067))
hair.append(lock("Roll over crown",[
    (-.93,.638,.35,.055,.04,.5),
    (-.818,.789,.67,.205,.28,.6),
    (-.581,.914,.84,.261,.271,.6),
    (-.293,1.003,.914,.292,.29,.73),
    (.052,1.046,.939,.281,.26,.83),
    (.371,1.021,.858,.25,.25,.93),
    (.611,.955,.748,.209,.19,.98),
    (.718,.769,.727,.018,.016,1.1)
],(0,0,1),36,44,6,.067))
for side in [-1,1]:
    def mirrored(path):
        return [(x*side,y,z,a,b,c) for x,y,z,a,b,c in path]
    hair.append(lock("Temple sweep "+str(side),mirrored([
        (.655,.755,.63,.009,.012,.2),
        (.826,.611,.663,.187,.18,.25),
        (.972,.437,.561,.247,.194,.25),
        (1.027,.294,.311,.256,.175,.18),
        (1.021,.239,.034,.231,.166,.13),
        (.953,.122,-.27,.187,.173,.0),
        (.843,-.056,-.603,.087,.108,.0),
        (.674,-.289,-.756,.01,.012,.0)
    ]),(side,0,0),30,36,6,.082))
    hair.append(lock("Combed side "+str(side),mirrored([
        (.625,.806,.561,.012,.014,.2),
        (.844,.735,.515,.199,.197,.52),
        (.953,.656,.328,.264,.216,.47),
        (1.019,.546,.046,.255,.178,.44),
        (.94,.389,-.273,.224,.183,.3),
        (.835,.172,-.558,.181,.157,.23),
        (.738,-.13,-.744,.078,.074,.23),
        (.623,-.318,-.837,.01,.012,.23)
    ]),(side,0,0),26,34,5,.075))


# Dried peduncle. Longitudinal fibres, flared calyx, and a pale broken end.
stalk = [(0,.572,0,.167),(0,.627,0,.178),(.003,.655,0,.119),
         (.018,.691,-.008,.09),(.026,.765,-.018,.068),
         (.008,.854,-.013,.058),(-.044,.923,.012,.051),
         (-.115,.96,.027,.046),(-.18,.961,.02,.039),
         (-.209,.948,.012,.036),(-.211,.946,.01,.004)]


def peduncle(i,a):
    t = i/30
    x,y,z,r = spline(stalk,t)
    tangent = Vector(spline(stalk,min(1,t+.006))[:3])-Vector(spline(stalk,max(0,t-.006))[:3])
    tangent.normalize()
    u = tangent.cross(Vector((0,0,1))).normalized()
    v = u.cross(tangent)
    ridge = cos(7*a-2*t)
    r *= 1+.17*ridge+.057*cos(11*a+t*8)
    pos = Vector((x,y,z)) + r*(u*cos(a)+v*sin(a))
    light = (.76+.23*ridge+.09*cos(a*3+2*t))*(.46+.64*smooth(t*2.7))
    c = (.48,.231,.053) if i<28 else (.86,.586,.225)
    return pos,tuple(light*channel for channel in c)


stem = [surface("Dry twisted stem",31,26,peduncle)]
for k in range(6):
    def leaflet(i,a):
        t = i/8
        az = k*tau/6+.19*t
        length = .069+(.153+.041*sin(13*k))*t
        y = .66-.063*t+.024*sin(t*4.8+.4*k)+.009*sin(a)
        w = .049*(1-t*.98)*cos(a)
        return (length*sin(az)+w*cos(az),y,length*cos(az)-w*sin(az)),(.239,.127,.021)
    stem.append(surface("Sepal "+str(k+1),9,7,leaflet))


def bake(parts):
    coords, faces = [], []
    for ob in parts:
        offset = len(coords)
        coords.extend(v.co for v in ob.data.vertices)
        faces.extend([k+offset for k in p.vertices] for p in ob.data.polygons)
    tree = BVHTree.FromPolygons(coords,faces)
    rays = 24
    for ob in parts:
        colour = ob.data.color_attributes["Shade"].data
        for vert in ob.data.vertices:
            n = vert.normal
            p = vert.co+n*.005
            u = n.orthogonal().normalized()
            v = n.cross(u)
            occ = 0
            for k in range(rays):
                r = (k+.5)/rays
                ray = (u*sin(k*2.39996)+v*cos(k*2.39996))*sqrt(r)+n*sqrt(1-r)
                d = tree.ray_cast(p,ray,.4)[3]
                if d is not None:
                    occ += 1-d/.4
            val = colour[vert.index].color[0]*(1-.93*occ/rays)
            colour[vert.index].color = (val,val,val,1)


def unify(parts):
    # Fuse the overlapping masses like a single moulded piece, retaining
    # the hand-shaped waves. Use an isotropic grid only for the final skin.
    for ob in parts:
        ob.select_set(True)
    active = parts[0]
    bpy.context.view_layer.objects.active = active
    bpy.ops.object.join()
    active.data.remesh_voxel_size = .018
    active.data.use_remesh_preserve_volume = True
    bpy.ops.object.voxel_remesh()
    mod = active.modifiers.new("Polish", "SMOOTH")
    mod.factor = .9
    mod.iterations = 14
    bpy.ops.object.modifier_apply(modifier=mod.name)
    active.data.polygons.foreach_set("use_smooth",[True]*len(active.data.polygons))
    bpy.ops.object.select_all(action="DESELECT")
    return [active]

for parts, name, tint in [(hair,"Butter yellow",(1,.604,.01,1)),(stem,"Dry ochre",(1,1,1,1))]:
    mat = bpy.data.materials.new(name)
    mat.diffuse_color = tint
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    ao = nodes.new("ShaderNodeVertexColor")
    ao.layer_name = "Shade"
    ao.location = (-600,230)
    mix = nodes.new("ShaderNodeMixRGB")
    mix.blend_type = "MULTIPLY"
    mix.inputs[0].default_value = 1
    mix.inputs[1].default_value = tint
    mix.location = (-390,230)
    mat.node_tree.links.new(ao.outputs[0],mix.inputs[2])
    mat.node_tree.links.new(mix.outputs[0], nodes["Principled BSDF"].inputs["Base Color"])
    for ob in parts:
        ob.data.materials.append(mat)
        ob.select_set(True)
        ob.hide_set(parts is stem)
for area in bpy.context.screen.areas:
    if area.type == 'VIEW_3D':
        area.spaces.active.region_3d.view_distance = 4.8
        area.spaces.active.region_3d.view_rotation = (0.798,0.574,0.11,0.145)
        area.spaces.active.shading.color_type = "MATERIAL"
        area.spaces.active.overlay.show_overlays = False
bpy.ops.object.select_all(action="DESELECT")
# Keep the separately editable locks alongside the welded game version.
source = bpy.data.collections.new("Source - individual locks and calyx")
bpy.context.scene.collection.children.link(source)
for ob in hair+stem:
    copy = ob.copy()
    copy.data = ob.data.copy()
    source.objects.link(copy)
source.hide_viewport = True
source.hide_render = True

def pigment(parts):
    # Keep the striations following the original lofts after remeshing.
    points, faces, shades = [], [], []
    for ob in parts:
        first = len(points)
        points.extend(v.co.copy() for v in ob.data.vertices)
        faces.extend([j+first for j in p.vertices] for p in ob.data.polygons)
        shades.extend(c.color[0] for c in ob.data.color_attributes["Shade"].data)
    tree = BVHTree.FromPolygons(points,faces)
    def sample(p):
        face = faces[tree.find_nearest(p)[2]]
        weights = [1/((p-points[j]).length_squared+.00006) for j in face]
        return sum(shades[j]*w for j,w in zip(face,weights))/sum(weights)
    return sample


paint = pigment(hair)
hair = unify(hair)
for parts, name, budget in [(hair,"Hair",15800),(stem,"Stem",1140)]:
    bpy.ops.object.select_all(action="DESELECT")
    for ob in parts:
        ob.hide_set(False)
        ob.select_set(True)
    active = parts[0]
    bpy.context.view_layer.objects.active = active
    if len(parts)>1:
        bpy.ops.object.join()
    active.name = name
    mod = active.modifiers.new("Mobile budget", "DECIMATE")
    mod.ratio = min(1,budget/sum(len(p.vertices)-2 for p in active.data.polygons))
    mod.use_collapse_triangulate = True
    bpy.ops.object.modifier_apply(modifier=mod.name)
    if name=="Hair":
        data = active.data
        for attr in list(data.color_attributes):
            data.color_attributes.remove(attr)
        colors = data.color_attributes.new(name="Shade",type="FLOAT_COLOR",domain="POINT")
        shade = [paint(v.co) for v in data.vertices]
        neighbors = [[] for _ in shade]
        for edge in data.edges:
            i,j = edge.vertices
            neighbors[i].append(j)
            neighbors[j].append(i)
        for _ in range(2):
            shade = [(2*shade[i]+sum(shade[j] for j in adjacent))/(2+len(adjacent))
                     for i,adjacent in enumerate(neighbors)]
        for v in data.vertices:
            s = .29+.106*smooth(v.co.z+.25)+.61*shade[v.index]+.032*v.normal.z
            colors.data[v.index].color = (s,s,s,1)
        bake([active])
        land = min(v.co.z*cos(.5)+v.co.y*sin(.5) for v in data.vertices)
        print("Rest height",-.48*land)
    print(name,len(active.data.polygons),"triangles")
bpy.ops.object.select_all(action="SELECT")
bpy.ops.export_scene.gltf(filepath=str(HERE.parents[1]/"mobile"/"hair.glb"),
    use_selection=True,export_normals=True,export_texcoords=False,export_materials="NONE",
    export_vertex_color="ACTIVE",export_all_vertex_colors=False)
bpy.ops.object.select_all(action="DESELECT")
bpy.data.objects["Stem"].hide_set(True)
bpy.context.view_layer.objects.active = bpy.data.objects["Hair"]
bpy.ops.wm.save_as_mainfile(filepath=str(HERE/"pickle.blend"),compress=True)
