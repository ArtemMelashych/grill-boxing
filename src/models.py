import bpy as b, math as m, json, os
from mathutils import Vector
b.ops.wm.read_factory_settings(use_empty=True)
sc=b.context.scene
sc.render.engine="CYCLES"
sc.cycles.samples=24
sc.world=b.data.worlds.new("Studio")
sc.world.color=(.12,.14,.22)
data={}
def mat(name,c):
 a=b.data.materials.new(name);a.diffuse_color=(*c,1);a.use_nodes=True
 p=a.node_tree.nodes.get('Principled BSDF');p.inputs[0].default_value=(*c,1);p.inputs['Roughness'].default_value=.36
 return a
red,blue,cream,ink,amber,green,lime,meat=[mat(k,c) for k,c in [('Red',(.68,.021,.012)),('Blue',(.018,.114,.64)),('Ivory',(.91,.83,.68)),('Ink',(.028,.009,.008)),('Gold',(1,.46,.014)),('Cucumber',(.078,.32,.017)),('Zucchini',(.48,.72,.126)),('Sausage',(.51,.103,.034))]]
def finish(o,name,material,save=False):
 o.name=name;o.data.materials.append(material)
 for p in o.data.polygons:p.use_smooth=True
 if save:
  b.ops.object.select_all(action='DESELECT')
  o.select_set(True);b.context.view_layer.objects.active=o
  b.ops.object.convert(target='MESH')
  g=o.data;g.calc_loop_triangles()
  data[name]=[[round(c,5) for v in g.vertices for c in (v.co.x,v.co.z,-v.co.y)],[k for f in g.loop_triangles for k in f.vertices]]
 return o
def spin(name,profile,material,kind=0):
 v=[];faces=[];n=80
 for j,(y,r) in enumerate(profile):
  for i in range(n):
   a=2*m.pi*i/n
   rr=r
   if kind==1:rr*=1+.017*m.cos(10*a+.8*y)+.006*m.sin(19*a-y*4)
   if kind==2:rr*=1+.032*m.cos(8*a+.27*y)
   if kind==3:rr*=1+.024*m.cos(a*17+y*2)*m.exp(-((y-.104)*19)**2)
   if kind==4:rr*=1+.055*m.cos(a*18+2*m.sin(11*y+a))*(.55+.45*m.cos(y*18))
   v.append((rr*m.sin(a),-rr*m.cos(a)*(1.12 if kind==3 else 1),y))
   if j:
    k=(j-1)*n+i;l=(j-1)*n+(i+1)%n;faces.append((k,l,l+n,k+n))
 mesh=b.data.meshes.new(name);mesh.from_pydata(v,[],faces);mesh.update()
 o=b.data.objects.new(name,mesh);sc.collection.objects.link(o)
 mod=o.modifiers.new('Smooth contours','SUBSURF');mod.levels=1
 return finish(o,name,material,True)
def cube(name,loc,size,c,bevel,save=False):
 b.ops.mesh.primitive_cube_add(location=loc);o=b.context.object;o.dimensions=size
 b.ops.object.transform_apply(location=False,rotation=False,scale=True)
 mod=o.modifiers.new('Soft edges','BEVEL');mod.width=bevel;mod.segments=5
 o.modifiers.new('Normals','WEIGHTED_NORMAL')
 return finish(o,name,c,save)
def ball(loc,scale,c):
 b.ops.mesh.primitive_uv_sphere_add(segments=24,ring_count=14,location=loc)
 o=b.context.object;o.scale=scale;return finish(o,'Detail',c)
def pipe(x,y,z,r,h,c,hor=0):
 b.ops.mesh.primitive_cylinder_add(vertices=48,radius=r,depth=h,location=(x,y,z),rotation=(0,m.pi/2 if hor else 0,0))
 return finish(b.context.object,'Trim',c)
cube('Deck',(0,0,-.076),(9.78,5.55,.15),cream,.052,True)
for x in [-4.66,4.66]:
 for y in [-2.57,2.57]:
  cube('Pad',(x,y,1.09),(.343,.35,1.83),blue if x<0 else red,.073,True)
for i,c in enumerate([red,blue,cream,red]):
 pipe(0,2.57,.36+i*.473,.044,9.3,c,1)
 for x in [-4.66,4.66]:
  o=pipe(x,0,.36+i*.473,.044,5.14,c,1);o.rotation_euler=(m.pi/2,0,0)
for k,(x,c) in enumerate([(-2.2,meat),(0,green),(2.2,lime)]):
 jersey=blue if k!=2 else red
 bottom=[(0,.001),(.008,.33),(.09,.428),(.28,.443),(.6,.448)]
 top=[(1.37,.448),(1.54,.446),(1.69,.399),(1.84,.249),(1.9,.09),(1.91,.001)]
 if k==1:bottom=[(0,.001),(.02,.375),(.18,.393),(.6,.421)];top=[(1.39,.443),(1.62,.419),(1.79,.335),(1.93,.155),(1.94,.001)]
 if k==2:bottom=[(0,.001),(.01,.39),(.15,.514),(.35,.548),(.61,.499)];top=[(1.373,.442),(1.6,.415),(1.72,.361),(1.8,.196),(1.81,.001)]
 spin(['Frank','Pickle','Squash'][k],bottom+[(.84,.448),(1.16,.45)]+top,c,k).location=(x,0,.81)
 pipe(x,0,2.31,.476,.19,jersey)
 pipe(x,0,1.94+.81-(.12 if k==2 else 0),.095,.22,c)
 pipe(x,0,.72,.453,.17,cream)
 ball((x,-.441,1.68),(.18,.045,.086),ink)
 for s in [-1,1]:
  ball((x+s*.161,-.39,1.98),(.15,.092,.146),cream)
  ball((x+s*.136,-.478,1.98),(.055,.023,.084),ink)
  cube('Brow',(x+s*.17,-.47,2.113),(.28,.055,.047),ink,.021).rotation_euler.y=-s*.28
  pipe(x+s*.247,0,.3,.089,.42,c)
  ball((x+s*.247,-.04,.12),(.133,.214,.114),jersey)
  spin('Trunks',[(-.154,.001),(-.153,.24),(-.12,.24),(-.015,.227),(.107,.217),(.152,.221),(.154,.001)],jersey,4).location=(x+s*.211,0,.5)
  ball((x+s*.449,-.19,1.34),(.112,.33,.111),c)
  spin('Mitt',[(-.19,.001),(-.167,.113),(-.126,.164),(-.016,.205),(.082,.199),(.16,.174),(.219,.093),(.224,.001)],jersey,3).location=(x+s*.435,-.543,1.59)
  ball((x+s*.331,-.62,1.54),(.094,.109,.123),jersey)
def aim(o,p):o.rotation_euler=(Vector(p)-o.location).to_track_quat('-Z','Y').to_euler()
for pos,power,tint in [((-3,-3,6),650,(1,.82,.59)),((2,2,5),890,(.56,.73,1)),((4,-3,4),380,(1,.4,.24))]:
 b.ops.object.light_add(type='AREA',location=pos);o=b.context.object;o.data.energy=power;o.data.color=tint;o.data.size=4;aim(o,(0,0,1))
b.ops.object.camera_add(location=(0,-11,4.5));sc.camera=b.context.object;aim(sc.camera,(0,0,1.18))
sc.render.resolution_x=1440;sc.render.resolution_y=900
with open('meshes.json','w') as f:json.dump(data,f,separators=(',',':'))
b.ops.wm.save_as_mainfile(filepath=os.path.abspath('Grill-Boxing.blend'))

