extends RefCounted

var stick=Vector2.ZERO
var move=Vector2.ZERO
var centers=[]
var radius=82.0
var action_radius=52.0
var block_radius=59.0
var fingers={}
var punch=-1
var keys={}
var touch_active=false

func layout(area):
	radius=clampf(area.size.y*.23,82.0,104.0)
	action_radius=clampf(area.size.y*.105,42.0,56.0)
	block_radius=action_radius*1.08
	var y=area.end.y-radius-20
	stick=Vector2(area.position.x+radius+38,y)
	var right=area.end.x-block_radius-18
	var left=right-action_radius-block_radius-18
	var bottom=area.end.y-block_radius-20
	var top=bottom-action_radius-block_radius-16
	# Compact 2x2 action cluster with a real gap between every touch target.
	centers=[Vector2(left,bottom),Vector2(right,top),Vector2(right,bottom),Vector2(left,top)]

func clear():
	move=Vector2.ZERO
	punch=-1
	fingers.clear()
	keys.clear()

func drag(pos):
	var v=(pos-stick)/(radius*.64)
	move=v.normalized()*clampf((v.length()-.13)/.87,0,1)

func touch(index,pos,pressed,fight):
	if not pressed:
		if fingers.get(index,-2)==-1: move=Vector2.ZERO
		fingers.erase(index)
		return
	if pos.distance_to(stick)<=radius*1.25 and -1 not in fingers.values():
		fingers[index]=-1
		drag(pos)
		return
	for j in 4:
		var touch_radius=block_radius+12 if j==2 else action_radius+12
		if pos.distance_to(centers[j])<=touch_radius and j not in fingers.values():
			fingers[index]=j
			if j==3 and fight: punch=2
			elif j<2 and fight: punch=j
			return

func handle(e,fight):
	if e is InputEventScreenTouch:
		touch_active=true
		touch(e.index,e.position,e.pressed and not e.canceled,fight)
	elif e is InputEventScreenDrag:
		if fingers.get(e.index,-2)==-1: drag(e.position)
	elif e is InputEventMouseButton and e.button_index==MOUSE_BUTTON_LEFT and e.device!=InputEvent.DEVICE_ID_EMULATION:
		touch(-5,e.position,e.pressed,fight)
	elif e is InputEventMouseMotion and fingers.get(-5,-2)==-1: drag(e.position)
	elif e is InputEventKey and not e.echo:
		var code=e.physical_keycode
		if e.pressed:
			keys[code]=true
			var index=[KEY_Q,KEY_E,KEY_Z].find(code)
			if index>=0 and fight: punch=index
		else: keys.erase(code)

func sample():
	var v=Vector2(int(KEY_D in keys)-int(KEY_A in keys),int(KEY_S in keys)-int(KEY_W in keys))
	var cmd={move=move if move else v.limit_length(),hand=punch,block=2 in fingers.values() or KEY_R in keys}
	punch=-1
	return cmd
