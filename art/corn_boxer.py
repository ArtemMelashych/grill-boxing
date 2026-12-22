"""Build with blender -b --factory-startup -P art/corn_boxer.py."""
from pathlib import Path
from math import sin, cos, pi, copysign, exp, sqrt
from random import Random
import bpy
from mathutils import Vector

mobile = Path(__file__).resolve().parents[1] / "mobile"
source = mobile / "build" / "corn"
source.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
rng = Random(21)
rand = rng.uniform
tau = 2*pi
verts, faces, colors = [], [], []


def point(pos, color):
    verts.append(pos)
    colors.append((*color, 1))
    return len(verts)-1


def join(a, b, closed=True):
    for i in range(0 if closed else 1, len(a)):
        faces.append((a[i-1], a[i], b[i], b[i-1]))


def finish(name, rough, origin=(0, 0, 0), double=False):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([Vector(p)-Vector(origin) for p in verts], [], faces)
    mesh.update()
    col = mesh.color_attributes.new(name="Color", type='BYTE_COLOR', domain='POINT')
    for d, c in zip(col.data, colors):
        d.color = c
    for p in mesh.polygons:
        p.use_smooth = True
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = not double
    nodes = mat.node_tree.nodes
    bs = nodes.get("Principled BSDF")
    bs.inputs["Roughness"].default_value = rough
    paint = nodes.new("ShaderNodeVertexColor")
    paint.layer_name = col.name
    paint.location = (-500, 300)
    mat.node_tree.links.new(paint.outputs["Color"], bs.inputs["Base Color"])
    mesh.materials.append(mat)
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = origin
    verts.clear()
    colors.clear()
    faces.clear()


def polar(a, r, h):
    return Vector((r*sin(a), -r*cos(a), h))


def radius(h):
    return (.458 - .025*h - .018*h*h) * sqrt(max(.01, 1-(max(0, h-1.29)/.48)**2))


def signed(x):
    return copysign(abs(x)**.51, x)


# Dark amber in the cracks, then close-set, softly chamfered kernels.
rows, columns = 15, 17
last = []
for j in range(24):
    z = -.16+1.91*j/23
    ring = [point(polar(i*tau/34, radius(z)-.055, z), (.42, .24, .047)) for i in range(34)]
    if last:
        join(last, ring)
    else:
        faces.append(tuple(reversed(ring)))
    last = ring
faces.append(tuple(last))
for j in range(rows):
    for i in range(columns):
        angle = (i+.5+.075*sin(.56*j+i*.45)+.05*sin(.9*j)+rand(-.022,.022))*tau/columns
        z = -.062+j*.125+.009*cos(angle*3+j*.31)+rand(-.004,.004)
        yellow = rand(.415, .49)
        lean = rand(-.007,.007)
        width = pi/columns*rand(.97,1.035)
        height = rand(.06,.065)
        bump = rand(-.005,.005)
        # Cross-section in tangent / vertical plane, inset to crown.
        for n, (s, depth, light) in enumerate(((.86,-.077,.50),(1,-.027,.89),(.88,-.007,1),(.57,.001,1.04))):
            ring=[]
            for l in range(12):
                a=tau*l/12
                u,v=s*signed(cos(a)),s*signed(sin(a))
                h=z+height*v+lean*u
                tip=max(0,(h-1.38)*2)
                color=(.65*light, (yellow+.034*v+.06*tip)*light, (.075+.06*tip+.024*(v+1))*light)
                ring.append(point(polar(angle+width*u, radius(h)+depth+bump, h), color))
            if n:
                join(last,ring)
            last=ring
        faces.append(tuple(last))
finish("Kernels", .59)

# Curled husk blades. Longitudinal ribs are formed in the surface itself.
for idx in range(11):
    a=idx*tau/11
    side=abs(sin(a))
    h=.29+.40*side+.19*(1-cos(a))+rand(-.08,.08)
    slope=rand(.24,.57)*(-1 if idx%2 else 1)
    if idx==0:
        h=.32
    for l in range(13):
        t=l/12
        z=-.08+t*h-.105*t**9
        half=.47*(1-t**1.6)**.82+.003
        ring=[]
        for m in range(13):
            v=m/6-1
            r=radius(z)+.014+.015*(idx%2)+.048*sin(pi*t)+(.09+.07*side)*t**5
            r+=(.026*(1-v*v)+.009*abs(v)**8+.014*(m==6))*(1-t)
            k=.60+.50*t+.13*abs(v)**6+.12*(m%2)+.23*(m==6)
            color=((.105+.12*t*t)*k,(.32+.16*t)*k,.049*k)
            ring.append(point(polar(a+slope*t+half*v,r,z+.047*v*sin(pi*t)),color))
        if l:
            join(last,ring,False)
        last=ring
finish("Husks", .53, double=True)

# A swept crest of curved silk, honey at the roots and copper at the ends.
for i in range(94):
    a=tau*i*.381966
    size=sqrt((i+.5)/94)
    w=rand(.019,.032)*(1-.46*size**3)
    x,y=.225*size*cos(a),.219*size*sin(a)
    out=i>78
    lift=rand(.42,.56)-.16*size**2
    bend=rand(.22,.40)
    phase=rand(0,tau)
    tone=rand(.64,1)
    start=Vector((x,y,1.605))
    p=start+Vector((.45*x-.09,.4*y,lift*.75))
    q=start+Vector((x*.3+bend*.32,.7*y,lift*1.17))
    end=start+Vector((bend+.39*x, y*.7, lift+rand(-.09,.025)))
    if out:
        q=start+Vector((x,.97*y,lift*1.4))
        end=start+Vector((x*.91+.038,y*.84,rand(-.13,.14)))
    normal=Vector((0,1,0))
    for j in range(11):
        t=j/10
        b=1-t
        pos=start*b**3+3*p*t*b*b+3*q*b*t*t+end*t**3
        d=((p-start)*b*b+2*(q-p)*t*b+(end-q)*t*t).normalized()
        axis=normal.cross(d).normalized()
        normal=d.cross(axis)
        radius_f=w*(1-.96*t**2)
        pos+=normal*(.012*sin(8*t+phase)*t)
        ring=[]
        for m in range(5):
            r=m*tau/5
            color=Vector((.77-.31*t*t,.52-.29*t,.128-.062*t))*tone*(.95+.13*sin(r))
            ring.append(point(pos+radius_f*(axis*cos(r)+normal*sin(r)),color))
        if j:
            join(last,ring)
        last=ring
    faces.append(tuple(last))
finish("Silk", .46, (0,0,1.63))
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(source/"Corn.blend"))
bpy.ops.export_scene.gltf(filepath=str(mobile/"corn.glb"),export_format='GLB',export_animations=False)
