extends RefCounted

var stick=Vector2.ZERO
var move=Vector2.ZERO
var centers=[]
var radius=82.0
var action_radius=52.0
var block_radius=59.0
var fingers={}
var punch=-1
var right_release=false
var keys={}
var touch_active=false

func layout(area):
	radius=clampf(area.size.y*.23,82.0,104.0)
	action_radius=clampf(area.size.y*.105,42.0,56.0)
	block_radius=action_radius*1.08
	var y=area.end.y-radius-20
	stick=Vector2(area.position.x+radius+38,y)
	# Diamond layout: jab left, hook right, uppercut top, block bottom.
	# A slightly wider center spacing keeps the larger block target from overlapping.
	var spacing=action_radius*1.58
	var center=Vector2(area.end.x-action_radius-spacing-16,area.end.y-block_radius-spacing-20)
	centers=[center+Vector2(-spacing,0),center+Vector2(spacing,0),center+Vector2(0,spacing),center+Vector2(0,-spacing)]

func clear():
	move=Vector2.ZERO
	punch=-1
	right_release=false
	fingers.clear()
	keys.clear()

func drag(pos):
	var v=(pos-stick)/(radius*.64)
	move=v.normalized()*clampf((v.length()-.13)/.87,0,1)

func touch(index,pos,pressed,fight):
	if not pressed:
		var held=fingers.get(index,-2)
		if held==-1: move=Vector2.ZERO
		elif held==1 and fight:
			punch=1
			right_release=true
		fingers.erase(index)
		return
	if pos.distance_to(stick)<=radius*1.25 and -1 not in fingers.values():
		fingers[index]=-1
		drag(pos)
		return
	var nearest=-1
	var nearest_dist=INF
	for j in 4:
		if j in fingers.values(): continue
		var distance=pos.distance_to(centers[j])
		var touch_radius=block_radius+4 if j==2 else action_radius+4
		if distance<=touch_radius and distance<nearest_dist:
			nearest=j
			nearest_dist=distance
	if nearest>=0:
		fingers[index]=nearest
		if nearest==3 and fight: punch=2
		elif nearest==0 and fight: punch=0

func handle(e,fight):
	if e is InputEventScreenTouch:
		touch_active=true
		touch(e.index,e.position,e.pressed and not e.canceled,fight and not e.canceled)
	elif e is InputEventScreenDrag:
		if fingers.get(e.index,-2)==-1: drag(e.position)
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.device!=InputEvent.DEVICE_ID_EMULATION:
		touch(-5,e.position,e.pressed,fight)
	elif e is InputEventMouseMotion and fingers.get(-5,-2)==-1: drag(e.position)
	elif e is InputEventKey and not e.echo:
		var code=e.physical_keycode
		if e.pressed:
			keys[code]=true
			if fight and code==KEY_Q: punch=0
			elif fight and code==KEY_Z: punch=2
		else:
			if fight and code==KEY_E and KEY_E in keys:
				punch=1
				right_release=true
			keys.erase(code)

func sample():
	var v=Vector2(int(KEY_D in keys)-int(KEY_A in keys),int(KEY_S in keys)-int(KEY_W in keys))
	var cmd={move=move if move else v.limit_length(),hand=punch,block=2 in fingers.values() or KEY_R in keys,hold_right=1 in fingers.values() or KEY_E in keys,release_right=right_release}
	punch=-1
	right_release=false
	return cmd
