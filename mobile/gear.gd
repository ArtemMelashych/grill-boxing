extends RefCounted

# Shop items for the player's fighter: sunglasses, stubble, headwear (a knitted bobble hat,
# "петушок", or a 90s mesh trucker cap) and wraps. Built once on every body, then shown or hidden
# each frame.
const ITEMS=[
	{id="glasses",name="ОЧКИ",line="Тёмные очки. Соперник не видит, куда ты смотришь.",price=1500},
	{id="stubble",name="ЩЕТИНА",line="Трёхдневная небритость. Суровый вид.",price=500},
	{id="hat",name="ШАПКА-ПЕТУШОК",line="Вязаная шапка «СПОРТ» с кисточкой. Шаурме не налезает.",price=10000},
	{id="wraps",name="БОКСЁРСКИЕ БИНТЫ",line="Вместо перчаток. Краснеют от точных ударов.",price=250}]
# The headwear row flips between these, like the frames: each is its own purchase and gear id.
const HATS=[
	{id="hat",name="ШАПКА-ПЕТУШОК",line="Вязаная шапка «СПОРТ» с кисточкой. Шаурме не налезает.",price=10000},
	{id="cap",name="КЕПКА-СЕТОЧКА",line="Тракер из 90-х: орёл, USA, сетка на затылке.",price=15000}]
# Who cannot wear what: nothing goes on the shawarma (its filling sticks out) or the corn.
const NOT_ON={hat=[3,4],cap=[3,4]}

# The knitted crown and cuff share a mipmapped yarn atlas.

# Per model, in body space: [hat band height, head radius at the band, face radius at the mouth].
# Cap on the band: [tilt back, height over the band, forward], and its size over the head radius.
const CAP_FIT=Vector3(-.1,-.03,-.01)
const CAP_SIZE=1.14
const FIT={0:[1.38,.442,.465],1:[1.38,.46,.47],2:[1.38,.48,.48],3:[1.9,.56,.545],4:[1.38,.421,.448]}

# The transform of node relative to its ancestor top (works before the scene is in the tree).
static func rel(node:Node3D,top:Node3D) -> Transform3D:
	var t=Transform3D()
	var n=node
	while n and n!=top:
		t=n.transform*t
		n=n.get_parent()
	return t

# The yellow wrap, piping and embroidery have different names on P0 and P1.
# Remove them before warm-up, which would otherwise unhide obsolete parts.
static func tie_bandana(body,parts):
	for m in body.get_children():
		if m is MeshInstance3D:
			var bounds=rel(m,body)*m.get_aabb()
			if bounds.position.y>1.37 and bounds.end.y<1.61 and bounds.size.x>.8:
				m.free()
	parts.Ribbon.free()
	var cloth=preload("res://bandana.glb").instantiate()
	var cotton=StandardMaterial3D.new()
	cotton.albedo_texture=preload("res://paisley.svg")
	cotton.roughness=.88
	cotton.cull_mode=BaseMaterial3D.CULL_DISABLED
	for piece in cloth.get_children():
		piece.material_override=cotton
		piece.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(cloth)
	parts.Ribbon=cloth.get_node("Ties")
	parts.kerchief=cloth

const STYLES=["ВАЙФАРЕРЫ","АВИАТОРЫ","КРУГЛЫЕ"]
const FRAME_PRICES=[1500,2000,4000]

static func product(index:int,style:int,headwear:int=0):
	var item=ITEMS[index].duplicate()
	if item.id=="hat": item=HATS[headwear].duplicate()
	if item.id=="glasses":
		item.style=style
		item.price=FRAME_PRICES[style]
	return item

# Outer corners flare on the acetate frame. The aviators dip below the outside
# of the eye. Both lenses and their matching rims use the same outline.
static func outline(a,side,style):
	var x=cos(a)
	var y=sin(a)
	if style==0:
		x=signf(x)*pow(absf(x),.49)
		y=signf(y)*pow(absf(y),.49)
		return Vector2(.137*x*(1.+.045*y)+side*.009*y,.107*y+.008*side*x)
	if style==1:
		return Vector2(.142*x,.121*y*(1.+.22*side*x)-.024*y*y)
	return Vector2(x,y)*.124

static func rim_mesh(side,style):
	var st=SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 48:
		var a=i*TAU/48
		var point=outline(a,side,style)
		var tangent=(outline(a+.03,side,style)-outline(a-.03,side,style)).normalized()
		var outward=Vector3(tangent.y,-tangent.x,0)
		var thick=[.012+.004*sin(a),.0065,.012][style]
		for j in 8:
			var b=j*TAU/8
			var normal=outward*cos(b)+Vector3.BACK*sin(b)
			st.set_normal(normal)
			st.add_vertex(Vector3(point.x,point.y,0)+outward*(thick-.003)+normal*thick)
			var v=i*8+j
			var w=i*8+(j+1)%8
			for idx in [v,w,(v+8)%384,w,(w+8)%384,(v+8)%384]: st.add_index(idx)
	return st.commit()

# The two halves meet on the same zigzag and can break apart in combat.
static func half_lenses(style,sign_x,seed:int) -> Array:
	var rng=RandomNumberGenerator.new()
	rng.seed=seed
	var crack=[]
	for i in 7:
		var point=outline(0,sign_x,style).lerp(outline(PI,sign_x,style),i/6.)
		point.y+=rng.randf_range(-.023,.023)
		crack.append(point)
	var out=[]
	for side in 2:
		var poly=PackedVector2Array()
		for i in 25:
			poly.append(outline(PI*i/24.+PI*side,sign_x,style))
		var line=crack.duplicate()
		if side==0: line.reverse()
		for i in range(1,line.size()-1): poly.append(line[i])
		var tris=Geometry2D.triangulate_polygon(poly)
		var verts=PackedVector3Array()
		var normals=PackedVector3Array()
		for i in tris:
			verts.append(Vector3(poly[i].x,poly[i].y,0))
			normals.append(Vector3.BACK)
		var arrays=[]
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX]=verts
		arrays[Mesh.ARRAY_NORMAL]=normals
		var mesh=ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		out.append(mesh)
	return out

static func eyewear(body,parts,k,style):
	var fit=FIT[k]
	var face:Node3D=parts.Face
	var to_face=rel(face,body).affine_inverse()
	var out={style=style}
	# Sunglasses on the face, so they move with it.
	var glasses=Node3D.new()
	glasses.name="GearGlasses"
	var frame=StandardMaterial3D.new()
	frame.albedo_color=[Color("131620"),Color("e9be6c"),Color("393646")][style]
	frame.roughness=.25
	frame.metallic=.75 if style==1 else .28
	var lens=ShaderMaterial.new()
	lens.shader=preload("res://lens.gdshader")
	var eyes=[rel(parts.e0,body).origin,rel(parts.e1,body).origin]
	var z=fit[2]+.1   # in front of the bulging eyes
	var r=[.137,.142,.124][style]
	lens.set_shader_parameter("tint",[Color("224344"),Color("234575"),Color("484260")][style])
	lens.set_shader_parameter("radius",r+.004)
	for j in 2:
		var c=to_face*Vector3(eyes[j].x*1.04,eyes[j].y+.005,z)
		var rim=MeshInstance3D.new()
		var side=signf(eyes[j].x)
		rim.mesh=rim_mesh(side,style)
		rim.material_override=frame
		rim.position=c
		glasses.add_child(rim)
		# Each lens in two halves split along a jagged crack: the lower one can break off.
		var halves=half_lenses(style,side,j*5+k)
		for half in 2:
			var glass=MeshInstance3D.new()
			glass.mesh=halves[half]
			glass.material_override=lens
			glass.position=c+Vector3(0,0,.004)
			glasses.add_child(glass)
			if j==1 and half==1: out.shard=glass
		# Arm: from the hinge on the outer edge of the rim, level, straight back to the ear on the
		# side of the head, clear of the face all the way.
		var hinge=Vector3(eyes[j].x*1.04+side*(r+.009),eyes[j].y+(.082 if style==0 else .024),z-.004)
		var ear=Vector3(side*(fit[2]+.007),hinge.y,.18)
		var arm=MeshInstance3D.new()
		var bar=BoxMesh.new()
		bar.size=Vector3(.019,.046 if style==0 else .017,hinge.distance_to(ear)+.021)
		arm.mesh=bar
		arm.material_override=frame
		var mid=(hinge+ear)*.5
		arm.transform=to_face*Transform3D(Basis.looking_at(ear-hinge,Vector3.UP),mid)
		glasses.add_child(arm)
		if style==0:
			var stud=MeshInstance3D.new()
			var pin=SphereMesh.new()
			pin.radial_segments=10
			pin.rings=4
			stud.mesh=pin
			stud.scale=Vector3(.033,.014,.013)
			stud.position=to_face*(hinge+Vector3(-side*.006,.003,.022))
			glasses.add_child(stud)
	var bridge=MeshInstance3D.new()
	var bb=BoxMesh.new()
	bb.size=Vector3(absf(eyes[1].x-eyes[0].x)*1.04-2*r+.012,.036 if style==0 else .017,.022)
	bridge.mesh=bb
	bridge.material_override=frame
	bridge.position=to_face*Vector3((eyes[0].x+eyes[1].x)*.5,eyes[0].y+(.067 if style==0 else .036),z+.005)
	glasses.add_child(bridge)
	if style==1:
		var crossbar=bridge.duplicate()
		crossbar.mesh=BoxMesh.new()
		crossbar.mesh.size=Vector3(.221,.012,.014)
		crossbar.position.y+=.057
		glasses.add_child(crossbar)
	for m in glasses.get_children(): m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for m in glasses.get_children(): m.set_meta("home",m.transform)
	glasses.visible=false
	face.add_child(glasses)
	out.glasses=glasses
	return out

static func build(body:Node3D,parts:Dictionary,k:int) -> Dictionary:
	var fit=FIT[k]
	var face:Node3D=parts.Face
	var to_face=rel(face,body).affine_inverse()
	var out=eyewear(body,parts,k,0)
	# Stubble: a thin shell round the lower face, painted with dark dots, the lips left clear.
	var mouth=rel(parts.mouth,body).origin
	var shell=MeshInstance3D.new()
	shell.name="GearStubble"
	var cyl=CylinderMesh.new()
	cyl.top_radius=fit[2]+.008
	cyl.bottom_radius=fit[2]+.008
	cyl.height=.42
	cyl.radial_segments=40
	cyl.rings=4
	cyl.cap_top=false
	cyl.cap_bottom=false
	shell.mesh=cyl
	var sm=ShaderMaterial.new()
	sm.shader=preload("res://stubble.gdshader")
	sm.set_shader_parameter("radius",fit[2]+.008)
	sm.set_shader_parameter("mouth_x",mouth.x)
	shell.material_override=sm
	shell.position=to_face*Vector3(0,mouth.y-.05,0)
	shell.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	shell.visible=false
	face.add_child(shell)
	out.stubble=shell
	# The hat (art/petushok_hat.py in Blender → hat_knit.glb, metres, cuff 11.3 cm inside): a blue
	# knitted «петушок» with a thick ribbed cuff, the word СПОРТ and snowflakes, red and white
	# stripes, a crown narrowing to a comb, a braid over it and down the back. All of it sits fixed
	# on the head; only the tassel at the end of the braid swings (knot, then the strands).
	var hat=Node3D.new()
	hat.name="GearHat"
	hat.position=Vector3(0,fit[0]-.055,0)
	hat.scale=Vector3.ONE*fit[1]/.113
	var src=preload("res://hat_knit.glb").instantiate()
	var mats=["Hat_Body","Hat_Cuff","Hat_Cord","Hat_Tassel","Hat_Tassel_Strands"]
	var got={}
	for name in mats:
		var from:MeshInstance3D=src.find_child(name,true,false)
		var mi=MeshInstance3D.new()
		mi.mesh=from.mesh
		mi.name=name
		mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON if name in ["Hat_Body","Hat_Cuff"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		got[name]=[mi,from.position]
	src.free()
	for name in ["Hat_Body","Hat_Cuff","Hat_Cord"]: hat.add_child(got[name][0])
	var flop=Node3D.new()
	flop.name="Flop"
	flop.position=got.Hat_Tassel[1]
	flop.set_meta("rest",0.0)
	flop.set_meta("rest_z",0.0)
	hat.add_child(flop)
	flop.add_child(got.Hat_Tassel[0])
	var tip=Node3D.new()
	tip.name="Tip"
	tip.position=got.Hat_Tassel_Strands[1]
	flop.add_child(tip)
	tip.add_child(got.Hat_Tassel_Strands[0])
	out.flop=flop
	out.tip=tip
	hat.visible=false
	body.add_child(hat)
	out.hat=hat
	# The trucker cap (art/trucker_cap.py → cap_trucker.glb, metres, band 9 cm inside, visor
	# towards +Z): one rigid mesh, sitting a little lower and tipped back a touch.
	var cap=preload("res://cap_trucker.glb").instantiate()
	cap.name="GearCap"
	cap.position=Vector3(0,fit[0]+CAP_FIT.y,CAP_FIT.z)
	cap.rotation.x=CAP_FIT.x
	cap.scale=Vector3.ONE*fit[1]/.092*CAP_SIZE
	# The pattern is near-black twill and mesh: lifted a little so the panels and the eagle read in the ring.
	var cloth:StandardMaterial3D
	for m in cap.find_children("*","MeshInstance3D",true,false): cloth=m.mesh.surface_get_material(0).duplicate()
	cloth.metallic=0.0
	cloth.normal_enabled=false
	cloth.albedo_color=Color(1.55,1.55,1.6)
	cloth.roughness=.82
	cloth.rim_enabled=true
	cloth.rim=.25
	cloth.rim_tint=.6
	for m in cap.find_children("*","MeshInstance3D",true,false):
		m.material_override=cloth
		m.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	cap.visible=false
	body.add_child(cap)
	out.cap=cap
	# Nothing may peek out from under the cap: the sausage's knot and yellow band, the squash's stem.
	var under=[]
	for m in body.get_children():
		if m is MeshInstance3D and m.mesh and m.visible:
			var box=rel(m,body)*m.get_aabb()
			if box.size.y<.5 and box.end.y>fit[0]+.05: under.append(m)
	out.under=under
	# The headband (and its tails) comes off under the hat.
	var band=[]
	for m in body.get_children():
		if m is MeshInstance3D and m.mesh and m.visible:
			var box=rel(m,body)*m.get_aabb()
			if box.size.y<.25 and box.position.y>fit[0]-.3 and box.end.y<fit[0]+.12: band.append(m)
	if parts.get("Ribbon"): band.append(parts.Ribbon)
	if k==2: band=[parts.kerchief]
	if k==4: band=[body.get_node("Silk")]
	out.band=band
	return out
