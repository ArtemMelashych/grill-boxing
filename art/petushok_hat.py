"""Blender 5.3, background factory startup: blender -b -t 4 -P art/petushok_hat.py.
Generate the shop asset and a packed editable copy in the ignored build folder.
Metres, front -Y, Z up. The fringe has its own pivot below the binding knot.
"""
from pathlib import Path
from math import sin, cos, pi, tau, exp, sqrt
from mathutils import Vector
import bpy
import numpy as np

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / 'mobile' / 'build' / 'petushok'
OUT.mkdir(exist_ok=True, parents=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
blue, red, ivory = [47,86,158], [199,42,56], [255,246,225]
# Knit chart. Each colour change belongs to one whole yarn loop.
chart = np.full((32,100,3),blue,dtype=float)
for row,stop,col in [(1,4,red),(4,5,ivory),(14,15,ivory),(15,18,red),
                     (18,21,ivory),(21,24,red),(24,25,ivory)]:
    chart[row:stop] = col
letters = [
    ['01111','10000','10000','10000','10000','10000','01111'],
    ['11111','10001','10001','10001','10001','10001','10001'],
    ['01110','10001','10001','10001','10001','10001','01110'],
    ['11110','10001','10001','11110','10000','10000','10000'],
    ['11111','00100','00100','00100','00100','00100','00100']]
snow = ['000101000','010010010','001010100','100111001','011101110',
        '100111001','001010100','010010010','000101000']
def knit(pattern,x,y):
    for j,line in enumerate(reversed(pattern)):
        for i,k in enumerate(line):
            if k=='1': chart[y+j,(x+i)%100]=ivory
for i,letter in enumerate(letters): knit(letter,35+i*6,6)
for i in [-28,-17,-6,6,17,28]:
    knit(snow,i-4,5)
    if i != 28: knit(['1'],i+6,9)

# Bake the two twisted legs of each stockinette stitch. Filtering and mipmaps
# are done once by Godot, without any procedural shading in the mobile renderer.
def yarn(w,h,nx,ny,cuff):
    y,x=np.mgrid[:h,:w].astype(np.float32)
    u=(x+.5)*nx/w
    v=(y+.5)*ny/h
    a=u%1-.5
    v+=.48-.94*abs(a)
    k=v%1
    t=abs(a)
    d=(t-.23-.18*(k-.5))/.25
    light=np.sqrt(np.clip(1.-d*d,0.,1.))
    shade=(.56+.515*light+.12*d)*(.82+.18*np.sin(np.pi*k)**.42)
    twist=2*np.pi*(d*2.7+.83*k*np.sign(a))
    shade+=.041*np.sin(twist)+.028*np.cos(twist*2.26+2.2*k)
    shade+=.032*np.sin(u*48+v*7)*np.sin(u*8-v*27)
    if cuff:
        shade*=.98+.09*np.cos(2*np.pi*a)
        col=np.array([45,80,150],float)
    else:
        col=chart[np.clip(v.astype(int),0,31),u.astype(int)%100]
        shade*=.84+.16*np.clip((y/h-.03)*12,0,1)
    return np.clip(col*shade[:,:,None]/255,0,1)

def material(name,rgb=None):
    mat=bpy.data.materials.new(name)
    mat.use_nodes=True
    shader=mat.node_tree.nodes.get('Principled BSDF')
    shader.inputs['Roughness'].default_value=.92
    if rgb:
        shader.inputs['Base Color'].default_value=tuple((np.array(rgb)/255)**2.2)+(1.,)
    else:
        pixels=np.ones((1024,2048,4),dtype=np.float32)
        pixels[:768,:,:3]=yarn(2048,768,100,32,False)
        pixels[768:,:,:3]=yarn(2048,256,38,7,True)
        im=bpy.data.images.new('Petushok_Wool',2048,1024,alpha=False)
        im.pixels.foreach_set(pixels.ravel())
        im.pack()
        tex=mat.node_tree.nodes.new('ShaderNodeTexImage')
        tex.image=im
        mat.node_tree.links.new(tex.outputs['Color'],shader.inputs['Base Color'])
    return mat
knitted=material('Jacquard')
cord=material('Twisted wool',[46,80,146])

class Surface:
    def __init__(self):
        self.v=[]; self.faces=[]; self.uv=[]
    def loft(self,rows,vs=None,flip=False):
        n=len(rows[0]); start=len(self.v)
        for row in rows:self.v.extend(row)
        for k in range(len(rows)-1):
            for i in range(n):
                j=(i+1)%n; a=start+k*n
                f=(a+i,a+j,a+j+n,a+i+n)
                self.faces.append(f[::-1] if flip else f)
                if vs:
                    q=[(i/n,vs[k]),((i+1)/n,vs[k]),((i+1)/n,vs[k+1]),(i/n,vs[k+1])]
                    self.uv.extend(q[::-1] if flip else q)
    def finish(self,name,mat,origin=(0,0,0)):
        me=bpy.data.meshes.new(name)
        me.from_pydata(self.v,[],self.faces);me.update()
        if self.uv:
            layer=me.uv_layers.new(name='Wales')
            layer.data.foreach_set('uv',np.asarray(self.uv,np.float32).ravel())
        me.polygons.foreach_set('use_smooth',np.ones(len(self.faces),bool))
        ob=bpy.data.objects.new(name,me)
        bpy.context.scene.collection.objects.link(ob)
        ob.location=origin
        me.materials.append(mat)
        return ob

def angles(n):
    return [tau*i/n-pi for i in range(n)]

# Cross-sections from the turned welt to the pinched ridge. Top rows
# grow towards the back, with a second curve inside the fold at the nape.
profile=[
# row   half width   depth   back   height  rise towards back
(0, .118,.118, .000,.066,.000),
(3, .123,.121, .000,.085,.000),
(6, .124,.121, .000,.105,.001),
(10,.121,.121, .001,.132,.003),
(14,.114,.117, .003,.157,.005),
(18,.102,.111, .007,.179,.008),
(21,.094,.110, .010,.196,.010),
(23,.092,.112, .010,.208,.012),
(25,.084,.115, .009,.222,.015),
(27,.066,.114, .008,.235,.018),
(29,.046,.110, .008,.249,.020),
(31,.033,.100, .009,.262,.020),
(32,.024,.094, .010,.268,.019),
(33,.014,.089, .010,.271,.019),
(34,.003,.085, .011,.272,.019)]
def section(t):
    i=next((k for k in range(len(profile)-1) if t<=profile[k+1][0]),len(profile)-2)
    a,b,c,d=[np.array(profile[max(0,min(len(profile)-1,k))]) for k in [i-1,i,i+1,i+2]]
    h=c[0]-b[0];u=(t-b[0])/h
    return (b+(c-b)*u*u*(3-2*u)+h*u*(1-u)*((1-u)*(c-a)/(c[0]-a[0])-u*(d-b)/(d[0]-b[0])))[1:]
def crown(t,angle):
    rx,ry,cy,z,rise=section(t)
    h=cos(angle)
    pinch=exp(-((t-21)/3.3)**2)
    r=1-.034*pinch*cos(4*angle+.4)+.007*sin(6*angle+.28*t)+.004*cos(11*angle-.13*t)
    return (rx*r*sin(angle),cy-ry*r*h,z-rise*h+.009*pinch*(h*h-.43)+.0016*sin(3*angle+.08*t))
body=Surface()
rows=[[crown(t,a) for a in angles(100)] for t in range(35)]
body.loft(rows+[[(0,.011,.273)]*100],[min(.746,t*.75/32) for t in range(35)]+[.746])
body.finish('Hat_Body',knitted)

# Folded double cuff. Raised ribs actually displace the silhouette. Narrow,
# shadowed grooves separate them and the bottom edge rolls back inside.
welt=Surface()
profile_cuff=[(.112,.072),(.111,.036),(.111,.012),(.114,.004),(.121,.000),
 (.128,.002),(.133,.008),(.135,.021),(.134,.037),(.135,.056),
 (.135,.067),(.133,.074),(.128,.078),(.122,.0785),(.116,.073)]
rows=[]
for j,(r,z) in enumerate(profile_cuff):
    line=[]
    for a in angles(38*8):
        rib=cos(38*a+.23*sin(z*78+a*3))
        relief=.0038*(rib-.22*cos(76*a))*min(1,(r-.110)/.016)
        rr=r+relief+.00065*cos(4*a+z*28)
        line.append((rr*sin(a),-rr*cos(a),z+.0016*cos(3*a)-.0011*cos(a)))
    rows.append(line)
welt.loft(rows,[.754+.242*abs(z/.079) for r,z in profile_cuff])
welt.finish('Hat_Cuff',knitted)

# Three plies twist around the crown and hang clear of the back of the cap.
def tube(mesh,points,radii,n=7):
    points=list(map(Vector,points))
    x=Vector((1,0,0))
    rows=[]
    for i,pt in enumerate(points):
        tangent=(points[min(i+1,len(points)-1)]-points[max(i-1,0)]).normalized()
        x=(x-tangent*x.dot(tangent)).normalized()
        y=tangent.cross(x)
        rows.append([pt+(x*cos(a)+y*sin(a))*radii[i] for a in angles(n)])
    mesh.loft(rows)
def bezier(a,b,c,d,n):
    return [Vector(a)*(1-t)**3+Vector(b)*(3*t*(1-t)**2)+Vector(c)*(3*t*t*(1-t))+Vector(d)*t**3 for t in (i/n for i in range(n))]
knot_at=Vector((0,.149,.190))
path=bezier((0,-.091,.251),(0,-.068,.267),(0,-.010,.277),(0,.035,.285),45)
path+=bezier(path[-1]+(path[-1]-path[-2]),(0,.092,.297),(0,.136,.303),(0,.143,.248),40)
path+=bezier(path[-1]+(path[-1]-path[-2]),(0,.146,.227),(0,.148,.207),knot_at,19)+[knot_at]
braid=Surface()
for i in range(3):
    cable=[]
    for j,p in enumerate(path):
        tan=(path[min(j+1,len(path)-1)]-path[max(j-1,0)]).normalized()
        a=tau*(j/13+i/3)
        cable.append(p+Vector((1,0,0))*.0057*sin(a)+tan.cross(Vector((1,0,0)))*.0046*cos(2*a))
    tube(braid,cable,[.0053]*len(path),7)
braid.finish('Hat_Cord',cord)
knot=Surface()
def bundle(mesh,profile,n,ridges):
    mesh.loft([[(r*(1+.055*cos(a*ridges+z*79))*sin(a),-r*(1+.055*cos(a*ridges+z*79))*cos(a),z)
                for a in angles(n)] for r,z in profile])
bundle(knot,[(.003,-.021),(.012,-.018),(.016,-.013),(.017,-.004),(.014,.003),(.007,.009),(.001,.010)],48,12)
for j in range(3):
    z=-.019+j*.0017
    bundle(knot,[(.014,z-.001),(.015,z),(.014,z+.0015)],32,8)
knot.finish('Hat_Tassel',cord,knot_at)
fringe=Surface()
bundle(fringe,[(.0001,-.052),(.025,-.051),(.022,-.033),(.015,-.008),(.010,.001)],36,12)
for i,a in enumerate(angles(21)):
    p=[]
    for j in range(7):
        t=j/6
        r=.009+.018*t**.75+.002*cos(i*2.35)*t
        theta=a+.10*sin(pi*t+.7*i)
        p.append((r*sin(theta),-r*cos(theta)+.006*t*t,-t*(.055+.0035*sin(5*i))))
    tube(fringe,p,[.0029,.0037,.0042,.0047,.0049,.0047,.0002],6)
fringe.finish('Hat_Tassel_Strands',cord,(0,0,-.018))
# Compress the knitted fabric above the welt more than the brim. The knot
# and fringe keep their thickness and move with the cord endpoint.
def fitted(z):
    return .88*z-.14*max(0,z-.075)-.15*max(0,z-.185)
for name in ['Hat_Body','Hat_Cuff','Hat_Cord']:
    for v in bpy.data.objects[name].data.vertices:
        v.co.z=fitted(v.co.z)
bpy.data.objects['Hat_Tassel'].location.z=fitted(knot_at.z)
# The file uses local joint offsets. Parent here for the Blender preview as well.
bpy.data.objects['Hat_Tassel_Strands'].parent=bpy.data.objects['Hat_Tassel']
bpy.ops.object.select_all(action='SELECT')
bpy.ops.export_scene.gltf(filepath=str(ROOT/'mobile'/'hat_knit.glb'),export_format='GLB',
                          use_selection=True,export_yup=True,export_animations=False)
bpy.ops.wm.save_as_mainfile(filepath=str(OUT/'Sport.blend'))
