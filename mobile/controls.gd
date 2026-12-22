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
# Arrows: the finger picks one of eight sectors (diagonals between the arms); a second tap on the
# same arrow within DOUBLE_MS is a double tap (shove, hop back, step aside).
var double=Vector2.ZERO
var spin_tap=Vector2.ZERO
var spin_tap_until=-1
var last_tap=-1
var last_tap_ms=-100000
const DOUBLE_MS=320
# Double tap ▼ arms a low blow for a punch thrown within GROIN_MS.
const GROIN_MS=700
var groin_until=-100000
const KEY_DIRS={KEY_D:Vector2.RIGHT,KEY_RIGHT:Vector2.RIGHT,KEY_A:Vector2.LEFT,KEY_LEFT:Vector2.LEFT,KEY_W:Vector2.UP,KEY_UP:Vector2.UP,KEY_S:Vector2.DOWN,KEY_DOWN:Vector2.DOWN}

static func sector(v): return posmod(roundi(v.angle()/(PI/4)),8)

func tapped(v):
	var s=sector(v)
	var ms=Time.get_ticks_msec()
	if s==last_tap and ms-last_tap_ms<DOUBLE_MS:
		if s==2: groin_until=ms+GROIN_MS   # ▼▼: the next punch goes below the belt
		else:
			double=Vector2.from_angle(s*PI/4)
			spin_tap=double
			spin_tap_until=ms+550
		last_tap=-1
	else:
		last_tap=s
		last_tap_ms=ms

func layout(area):
	radius=clampf(area.size.y*.23,82.0,104.0)
	action_radius=clampf(area.size.y*.105,42.0,56.0)
	block_radius=action_radius*1.08
	var y=area.end.y-radius*1.17-14
	stick=Vector2(area.position.x+radius*1.17+26,y)
	# Diamond layout: jab left, hook right, uppercut top, block bottom.
	# A slightly wider center spacing keeps the larger block target from overlapping.
	var spacing=action_radius*1.58
	var center=Vector2(area.end.x-action_radius-spacing-16,area.end.y-block_radius-spacing-20)
	centers=[center+Vector2(-spacing,0),center+Vector2(spacing,0),center+Vector2(0,spacing),center+Vector2(0,-spacing)]

func clear():
	move=Vector2.ZERO
	punch=-1
	right_release=false
	double=Vector2.ZERO
	spin_tap=Vector2.ZERO
	spin_tap_until=-1
	groin_until=-100000
	last_tap=-1
	fingers.clear()
	keys.clear()

func drag(pos):
	var v=pos-stick
	move=Vector2.ZERO if v.length()<radius*.2 else Vector2.from_angle(sector(v)*PI/4)

func touch(index,pos,pressed,fight):
	if not pressed:
		var held=fingers.get(index,-2)
		if held==-1: move=Vector2.ZERO
		elif held==1 and fight:
			punch=1
			right_release=true
		fingers.erase(index)
		return
	if pos.distance_to(stick)<=radius*1.35 and -1 not in fingers.values():
		fingers[index]=-1
		drag(pos)
		if move: tapped(move)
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
			if code in KEY_DIRS: tapped(KEY_DIRS[code])
			if fight and code==KEY_Q: punch=0
			elif fight and code==KEY_Z: punch=2
		else:
			if fight and code==KEY_E and KEY_E in keys:
				punch=1
				right_release=true
			keys.erase(code)

func sample():
	var v=Vector2.ZERO
	for code in keys:
		if code in KEY_DIRS: v+=KEY_DIRS[code]
	v=v.sign().normalized()
	var m=move if move else v
	# Down arrow held (straight down, not a diagonal) as the punch goes: it goes to the body.
	var groin=punch>=0 and Time.get_ticks_msec()<groin_until
	if groin: groin_until=-100000
	# A double tap used for a shove cannot also arm a running right.
	if double and (2 in fingers.values() or KEY_R in keys): spin_tap=Vector2.ZERO
	var spin=spin_tap if punch==1 and Time.get_ticks_msec()<spin_tap_until else Vector2.ZERO
	if punch==1 and Time.get_ticks_msec()>=spin_tap_until: spin_tap=Vector2.ZERO
	if spin: spin_tap=Vector2.ZERO
	var cmd={groin=groin,move=m,hand=punch,block=2 in fingers.values() or KEY_R in keys,hold_right=1 in fingers.values() or KEY_E in keys,release_right=right_release,low=m.y>.6 and absf(m.x)<.45,double=double,spin=spin}
	punch=-1
	right_release=false
	double=Vector2.ZERO
	return cmd
