"""blender -b Nurse.blend -P build.py -- /path/to/Nurse-Wind.blend
Bake the display model and its Blender motion into one mobile skinned surface.
"""
import bpy as b, bmesh, json, struct, sys
from pathlib import Path
from mathutils import Matrix, Vector as V
from math import exp
import numpy as np

out = Path(__file__).resolve().parents[2]/'mobile'/'nurse.glb'
motion = sys.argv[sys.argv.index('--')+1]
# Blender -Y forward to Godot -Z forward.
C = Matrix(((-1,0,0),(0,0,1),(0,1,0)))
scale = .315
points, normals, colors, joints, weights, triangles = [],[],[],[],[],[]
heels = [V((-.853,.035,0)),V((.853,-.183,0))]
leg_rest = {}
def bind(i,w=0):
    return [i,i+1 if w else 0,0,0],[1-w,w,0,0]

def mix_joint(i,w):
    return [0,i,0,0],[1-w,w,0,0]

def tangent_motion(src,dst,i):
    a=max(i-1,0); z=min(i+1,4)
    rot=(src[z]-src[a]).rotation_difference(dst[z]-dst[a])
    return Matrix.Translation(dst[i])@rot.to_matrix().to_4x4()@Matrix.Translation(-src[i])

def paint(o,mat,p):
    x,y,z=p
    col=mat.diffuse_color[:3]
    if o.name.startswith('Belt'):return (.76,.013,.024)
    if o.name.startswith('Pressed steel'):return (.43,.53,.65)
    if o.name.startswith('Bratwurst') and y<0:
        t=.69*exp(-((abs(x)-.666)/.218)**2-((z-4.8)/.24)**2)
        return tuple(v*(1-t)+h*t for v,h in zip(col,(.95,.18,.18)))
    return col

# Strip individual hair fibres, micro-stitches and close-up syringe printing.
budget={'Bratwurst':1220,'Sclera':410,'Pupil':112,'Upper lid':220,'Lower lid':150,
        'Cupid bow':220,'Lower lip':220,'Winged front':350,'Zip dress':680,
        'Braid':710,'Curl':74,'Pressed steel':520,'Leg':200,'Arm':220,
        'High top':295,'Sole':136,'Puff sleeve':190,'Mitten':200,'Tongue':86,
        'Lacing':26,'Eyelet':16,'Lash':32,'Ribbon':64,'Bow knot':88,'Brow':100}
def collect(o,idx):
    name=o.name.split('.')[0]
    if name in ('Filament','Silk','Dose','Graduation','Inner lining','Toe piping'):return
    if name=='Leg':
        pp=[p.co.copy() for p in o.data.splines[0].bezier_points]
        leg_rest[int(pp[0].x>0)]=pp
    if o.type=='CURVE':
        o.data.bevel_resolution=1
        o.data.resolution_u=min(o.data.resolution_u,4)
    for m in o.modifiers:
        if m.type=='SUBSURF':m.levels=min(1,m.levels)
        if m.type=='BEVEL':m.segments=1
    dg=b.context.evaluated_depsgraph_get()
    source=o.evaluated_get(dg)
    me=source.to_mesh()
    bm=bmesh.new();bm.from_mesh(me);source.to_mesh_clear()
    bm.transform(o.matrix_world)
    bmesh.ops.remove_doubles(bm,verts=bm.verts[:],dist=.0002)
    bmesh.ops.triangulate(bm,faces=bm.faces[:])
    bmesh.ops.recalc_face_normals(bm,faces=bm.faces[:])
    mesh=b.data.meshes.new('Low');bm.to_mesh(mesh);bm.free()
    temp=b.data.objects.new('Part',mesh)
    b.context.scene.collection.objects.link(temp)
    dec=temp.modifiers.new('Reduce','DECIMATE')
    dec.ratio=min(1.,budget.get(name,88)/max(1,len(mesh.polygons)))
    dg=b.context.evaluated_depsgraph_get()
    reduced=temp.evaluated_get(dg)
    data=reduced.to_mesh()
    offset=len(points)
    side=int(data.vertices[0].co.x>0)
    for v in data.vertices:
        p=v.co
        points.append(tuple((C@p)*scale))
        normals.append(tuple(C@v.normal))
        colors.append(paint(o,o.data.materials[0],p))
        joint=bind(0)
        # Animated locally in Godot so the eyes can track the count and the
        # wrists can keep the loaded tray level independently of the torso.
        if idx==1:joint=mix_joint(41,max(0.,min(1.,(p.z-3.78)/.54)))
        if idx in (2,3,4):joint=bind(41)
        if name in ('Upper lid','Lash','Wing eyeliner'):joint=bind(43+side)
        if name in ('Pupil','Spark'):joint=bind(45+side)
        if name=='Brow':joint=bind(47+side)
        if name=='Lower lip':joint=bind(49)
        if idx in (9,10) or (idx==6 and name in ('Mitten','Thumb over lip','Rib knit')):
            joint=bind(42)
        if idx==6 and name=='Arm':
            joint=mix_joint(42,max(0.,min(1.,(-p.y-.34)/1.13)))
        if idx==7:
            if name=='Leg':
                r=leg_rest[side]
                t=next((k for k in range(4) if p.z<r[k+1].z),3)
                w=max(0,min(1,(p.z-r[t].z)/(r[t+1].z-r[t].z)))
                joint=bind(3+5*side+t,w)
            else:joint=bind(1+side)
        if idx==8:
            val=10 if name in ('Ribbon','Bow knot','Bow tail') else min(12.999,max(0,(5.63-p.z)/.1987))
            joint=bind(13+14*side+int(val),val-int(val))
        joints.append(joint[0]);weights.append(joint[1])
    data.calc_loop_triangles()
    triangles.extend([[i+offset for i in tri.vertices] for tri in data.loop_triangles])
    reduced.to_mesh_clear();b.data.objects.remove(temp,do_unlink=True);b.data.meshes.remove(mesh)
for group in sorted(b.data.collections,key=lambda g:g.name):
    if not group.name[:2].isdigit():continue
    index=int(group.name[:2])
    if not 1<=index<=10:continue
    for ob in list(group.objects):collect(ob,index)
    print(group.name,len(triangles),flush=True)

# Keep the embroidered crosses legible when the nurse is only 150 pixels tall.
def patch(x,y,z,w,h,color,slope=0):
    offset=len(points)
    for u,v in ((-1,-1),(1,-1),(1,1),(-1,1)):
        points.append(tuple((C@V((x+u*w,y+u*w*slope,z+v*h)))*scale))
        normals.append(tuple(C@V((slope,-1,0)).normalized()))
        colors.append(color);joints.append(bind(41 if z>6 else 0)[0]);weights.append(bind(0)[1])
    triangles.extend([[offset,offset+1,offset+2],[offset+2,offset+3,offset]])
for w,h in ((.198,.070),(.070,.198)):patch(0,-.965,6.795,w,h,(.85,.009,.021))
patch(.52,-.934,3.32,.154,.152,(.75,.016,.018),.52)
for w,h in ((.11,.037),(.037,.11)):patch(.52,-.945,3.32,w,h,(1,1,1),.52)

b.ops.wm.open_mainfile(filepath=motion)
objects=b.data.objects
rig=objects['Braid dynamics']
body=objects['Upper body']
legs=sorted([o for o in objects if o.name.startswith('Leg')],key=lambda o:o.data.splines[0].bezier_points[0].co.x)
def sample(f):
    b.context.scene.frame_set(f)
    base=objects['Orbit path'].matrix_world.inverted()
    mats=[base@body.matrix_world]
    for i,shoe in enumerate(['Boot','Boot.001']):
        mats.append(base@objects[shoe].matrix_world@Matrix.Translation(-heels[i]))
    for i,o in enumerate(legs):
        dst=[base@o.matrix_world@p.co for p in o.data.splines[0].bezier_points]
        mats.extend(tangent_motion(leg_rest[i],dst,j) for j in range(5))
    for side in 'LR':
        for j in range(14):
            bone=rig.pose.bones[side+'_%02d'%j]
            mats.append(mats[0]@bone.matrix@bone.bone.matrix_local.inverted())
    return [(tuple((C@m.translation)*scale),tuple((C@m.to_3x3()@C.transposed()).to_quaternion())) for m in mats]

blob=bytearray()
views=[];accessors=[]
def add(values,kind='VEC3',dtype='f',bounds=False):
    arr=np.array(values,dtype='<'+dtype)
    raw=arr.tobytes()
    views.append(dict(buffer=0,byteOffset=len(blob),byteLength=len(raw)))
    blob.extend(raw);blob.extend(bytes(-len(blob)%4))
    entry=dict(bufferView=len(views)-1,componentType={'f':5126,'H':5123,'I':5125}[dtype],count=len(arr),type=kind)
    if bounds:entry.update(min=arr.min(0).reshape(-1).tolist(),max=arr.max(0).reshape(-1).tolist())
    accessors.append(entry)
    return len(accessors)-1
# Match the colour response of the Compatibility renderer at ringside.
attrs=dict(POSITION=add(points,bounds=True),NORMAL=add(normals),COLOR_0=add(np.power(colors,.62)),
           JOINTS_0=add(joints,'VEC4','H'),WEIGHTS_0=add(weights,'VEC4'))
prim=dict(attributes=attrs,indices=add(np.ravel(triangles),'SCALAR','I'),material=0)
nodes=[dict(name='Runner',mesh=0,skin=0),dict(name='Rig',children=list(range(2,43)))]
nodes.extend(dict(name='Joint%02d'%i) for i in range(41))
nodes[2]['children']=[43,44]
nodes.append(dict(name='Head',children=list(range(45,52))))
nodes.extend(dict(name=name) for name in ('Tray','LidL','LidR','GazeL','GazeR','BrowL','BrowR','Jaw'))
animations=[]
def clip(name,frames,time):
    samplers=[];channels=[]
    times=add(np.linspace(0,time,len(frames)),'SCALAR',bounds=True)
    for j in range(41):
        q=[]
        for frame in frames:
            w,x,y,z=frame[j][1]
            v=np.array((x,y,z,w))
            q.append(-v if q and np.dot(v,q[-1])<0 else v)
        for path,data in [('translation',add([f[j][0] for f in frames])),('rotation',add(q,'VEC4'))]:
            channels.append(dict(sampler=len(samplers),target=dict(node=j+2,path=path)))
            samplers.append(dict(input=times,output=data))
    animations.append(dict(name=name,channels=channels,samplers=samplers))
stand=sample(1)
clip('Stand_loop',[stand,stand],1.)
run=[sample(f) for f in range(168,185)]
clip('Run_loop',run+run[:1],.567)
skin=dict(skeleton=1,joints=list(range(2,len(nodes))),inverseBindMatrices=add([np.eye(4).ravel()]*(len(nodes)-2),'MAT4'))
g=dict(asset=dict(version='2.0'),scene=0,scenes=[dict(nodes=[0,1])],nodes=nodes,meshes=[dict(primitives=[prim])],
       materials=[dict(doubleSided=True,pbrMetallicRoughness=dict(metallicFactor=0,roughnessFactor=.56))],
       skins=[skin],animations=animations,accessors=accessors,bufferViews=views,buffers=[dict(byteLength=len(blob))])
js=json.dumps(g,separators=(',',':')).encode()
js+=b' '*(-len(js)%4)
out.write_bytes(struct.pack('<4sIII4s',b'glTF',2,28+len(js)+len(blob),len(js),b'JSON')+js+struct.pack('<I4s',len(blob),b'BIN\0')+blob)
print(out,len(points),len(triangles))
