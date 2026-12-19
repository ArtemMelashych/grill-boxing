extends RefCounted

var stick=Vector2.ZERO
var move=Vector2.ZERO
var centers=[]
var radius=82.0
var fingers={}
var punch=-1
var keys={}
var touch_active=false

func layout(area):
	var y=area.end.y-122
	stick=Vector2(area.position.x+149,y)
	var right=area.end.x-138
	centers=[Vector2(right-125,y-10),Vector2(right-30,y-105),Vector2(right+49,y-14),Vector2(right-45,y+63)]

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
	if pos.distance_to(stick)<=radius*1.35 and -1 not in fingers.values():
		fingers[index]=-1
		drag(pos)
		return
	for j in 4:
		if pos.distance_to(centers[j])<=(61 if j==3 else 56) and j not in fingers.values():
			fingers[index]=j
			if j!=3 and fight: punch=j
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
	var cmd={move=move if move else v.limit_length(),hand=punch,block=3 in fingers.values() or KEY_R in keys}
	punch=-1
	return cmd