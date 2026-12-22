"""Blender -b --factory-startup -P art/bandana.py. Body coordinates in metres."""
from pathlib import Path
from math import sin, cos, pi
import bpy
from mathutils import Vector

mobile = Path(__file__).resolve().parents[1] / "mobile"
source = mobile / "build" / "bandana"
source.mkdir(parents=True, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
verts, faces, uvs = [], [], []
# Blender +Y becomes Godot -Z at the back of the fighter.
knot = Vector((0, .5, 1.52))


def grid(nx, ny, surface):
    for j in range(ny+1):
        for i in range(nx+1):
            xyz, u, v = surface(i/nx, j/ny)
            n = len(verts)
            verts.append(xyz)
            uvs.append((u, 1-v))
            if i and j:
                faces.append((n-nx-2, n-1, n, n-nx-1))


def finish(name, pivot=Vector()):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata([Vector(p)-pivot for p in verts], [], faces)
    mesh.update()
    uv = mesh.uv_layers.new(name="Scarf")
    for loop in mesh.loops:
        uv.data[loop.index].uv = uvs[loop.vertex_index]
    for poly in mesh.polygons:
        poly.use_smooth = True
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = pivot
    verts.clear()
    faces.clear()
    uvs.clear()


# Tucked hems, a gathered brow, fabric stretched over the crown around the stalk.
profile = [(.428,1.410,1),(.468,1.394,1),(.483,1.406,.96),
           (.484,1.434,.86),(.476,1.452,.8),(.485,1.49,.65),
           (.475,1.55,.43),(.461,1.575,.32),(.467,1.624,.13),
           (.45,1.65,.02),(.425,1.66,0),(.402,1.70,-.14),
           (.355,1.748,-.4),(.302,1.777,-.62),(.238,1.806,-.85),(.173,1.799,-1)]


def scarf(u, t):
    r, z, v = profile[round(t*(len(profile)-1))]
    a = 2*pi*u
    gather = (.5+.5*cos(a))**4
    z += (.012*sin(2*a+.5)+.013*sin(a)+.045*gather*(v-.5))*min(1,t*8+0.65)*(1-t**4)
    r += .005*sin(4*a+7*t)+.012*gather*sin(13*a+t*7)
    return (r*sin(a), r*cos(a), z), 6*u+.5, v


grid(72,len(profile)-1,scarf)


def tie(u,t):
    a=2*pi*u
    b=pi*(t-.5)
    r=cos(b)*(.126+.012*cos(4*a+b))
    return knot+Vector((r*sin(a),r*cos(a),.106*sin(b)+.033*sin(a)*cos(b))), u*2, t


grid(24,12,tie)
finish("Kerchief")
for side in [-1,1]:
    def tail(u,t):
        w=(u-.5)*(.095+.102*sin(pi*t*.8))
        f=t-(.5-abs(u-.5))*.17*t**6
        x=side*f*(.20 if side>0 else .30)+w*(.74 if side>0 else .5)
        y=f*(.36 if side>0 else .43)+.028*sin(6*t+side)+side*.38*w
        z=f*(-.38 if side>0 else .02)+.054*sin(5*t)+w*.84+.017*sin(7*u+4*t)
        return knot+Vector((x,y,z)),1.44*f+.26,u
    grid(8,19,tail)
finish("Ties",knot)
bpy.context.preferences.filepaths.save_version=0
bpy.ops.wm.save_as_mainfile(filepath=str(source/"Bandana.blend"))
bpy.ops.export_scene.gltf(filepath=str(mobile/"bandana.glb"),export_format='GLB',export_animations=False)
