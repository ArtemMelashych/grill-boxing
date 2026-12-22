extends RefCounted

var combat_rng=RandomNumberGenerator.new()
const DT = 1.0/120
const LIMIT = Vector2(4.05,1.94)
# Rope lines (x for the side ropes, z for the front and back ones).
const ROPE = Vector2(4.66,2.57)
const APRON_EDGE = ROPE+Vector2(2.16,2.16)
const ROPE_LOAD = [.08,.33,1.0,.23]
const ROPE_RADIUS = .044
const ROPE_STEP = .473
const ROPE_LOW = .36
const START = [.064,.162,.176]
const LAND = [.205,.352,.324]
const END = [.427,.674,.729]
const REACH = [1.51,1.389,1.115]
const SUPER_POWER=.9   # power needed for the charged super hook
const CHARGE_MIN = 50.0
const COST = [8,13,16]
# Base damage of a clean jab, hook and uppercut: a fight takes a dozen or more clean shots.
const POWER = [4.3,7.4,8.6]
const ROCK_HP = 10.0
const ROCK_WINDOW = .9
var rocked = false
var rock_left = 0.0
var rock_start = Vector2.ZERO
var retreat = Vector2.ZERO
var step_from = []
var fall_speed=0.0
var fall_nudge=Vector2.ZERO
var shoe_release=[-1.0,-1.0]
var shoe_origin=[null,null]
var heel_impact_delay=.11
var landing_energy=0.0
var rope_deflection=Vector2.ZERO
var rope_push=[0.0,0.0,0.0,0.0]
var rope_at=[0.0,0.0,0.0,0.0]

func relative_mass():
	return [1.0,.88,1.08,1.19,1.23][clampi(profile.model_index,0,4)]

# Head and both heels share the shoulder impact tick. Only their rebound speeds differ.
func rebound_height(speed):
	if not landed or rope_down or not knockdown_fall or recovery>0: return 0.0
	var age=down-land_time
	var velocity=speed*clampf(sqrt(landing_energy),.84,1.12)
	return maxf(0,age*(velocity-4.905*age))

func heel_speed(j):
	return (1.52 if j==support else 1.85)*(sqrt(2.0) if floored else 2.0)*clampf(sqrt(landing_energy),.84,1.12)

func heel_height(j):
	if not landed:
		var release=.36 if j==support else .27
		var phase=sat((fall_pose-release)/(1-release))
		return .22*curve(phase/.64)
	if recovery>0 or rope_down: return 0.0
	var age=down-land_time
	if age<heel_impact_delay:
		return .22*(1-pow(age/heel_impact_delay,2))
	age-=heel_impact_delay
	var speed=heel_speed(j)
	if not floored and age>=speed/4.905:
		age-=speed/4.905
		speed*=sqrt(.5)
	return maxf(0,age*(speed-4.905*age))

func head_rebound():
	return rebound_height(1.25)

var rope_down=false
var rope_load=0.0
var fall_length = .68
var support = 0
var rock_turn = 0.0
var exhaustion=0.0
var live=0.0   # 0..1 how much of the idle life layer shows (bounce, weave, pawing): only when he is free
var evade=0.0      # 0..1, how far he is slipping or ducking an incoming punch behind the guard
var low_attack=false   # this punch goes to the body (thrown with the down arrow held)
var queued_low=false
var queued_groin=false
var aim_belt=.6       # live height of his belt plate while a low blow is on its way
var foul_aim=false     # this body shot is going below the belt: the fist heads for his belt plate
var low_drop=.6        # how far below the head a body shot aims
var fouls=0            # low blows this bout: a warning, then a point off, then disqualified
var foul_hard=false   # the low blow came with the right: longer, deeper agony
var groin=0.0          # 0..1 doubled over after a low blow
var bounce=0.0         # hopping on his heels while he gets over it
var glove_up=0.0       # glove raised: ready to go on
var victory=0.0        # 0..1 winner: one glove punched up to the sky
var bow_w=0.0          # 0..1 winner bowing to the crowd
# Sick after a long run of lefts: lefts landed on him in a row, doubled over with a glove held
# out (0..1), heaving (0..1), wiping his mouth with the right glove (0..1 across).
var jabbed := 0
var supered := 0   # super hooks landed on him in a row
var jabbed_at := -10.0
var sick := 0.0
var spread := 0.0   # 0..1 feet planted wide (bracing himself)
var face_to := Vector2.ZERO   # when set, he turns to face this way instead of the opponent
var rope_hand := -1  # the glove propped on a rope while he is sick
var rope_rest := Vector3.ZERO
# The whirl finisher (forward + left, left, right): the striker holds the dazed man with his
# left, winds the right glove round and round, and swings it into him; he flies into the ropes,
# slides down to sit, shakes his head and climbs back up the ropes.
var whirl_grab := 0.0
var whirl_hand := 1       # the arm that winds (the one toward the camera); the other holds
var whirl_hold := Vector3.ZERO
var whirl_wind := 0.0
var whirl_angle := 0.0
var whirl_strike := 0.0
var whirl_aim := Vector3.ZERO
var sit := 0.0             # 0..1 slid down the ropes onto the canvas, legs out
var sit_n := Vector2.ZERO  # outward normal of the ropes at his back
var head_shake := 0.0
var climb := 0.0           # 0..1 pulling himself up by the ropes
var reel := 0.0   # 0..1 reeling back first: swaying side to side, knees buckling
var retch := 0.0
var wipe := 0.0
# The referee holding this winner's glove up (0..1), and which one: 1 right, -1 left.
var held_up := 0.0
var held_side := 1
var defeat=0.0         # 0..1 loser: down on one knee, a glove propped on the canvas, head hanging
var deny=0.0           # 0..1 the offender strolls about with one glove up, waving it: "no, no, nothing happened"
var shove_t=0.0        # both hands out, pushing the opponent off
var dash_cool=0.0
# Caught by a signature combo twice in a row: down on one knee for a moment with a glove held out,
# or slumped on the ropes if his back was to them; shakes his head and comes back.
var stagger=0.0
var stagger_kind=0     # 0 one knee, 1 on the ropes
const STAGGER_KNEE=2.4
const STAGGER_ROPE=1.5
var touch_w=0.0      # reaching out to touch gloves before the bell
var touch_front=.5
var touch_back=0.0   # gloves drawn back before the touch
var sig_streak=0       # own signature combos landed back to back (the second one staggers him)
var sig_last=-100.0
const SHOVE=.32
var evade_kind=0   # 0 slip to the side (jab), 1 bob under (hook), 2 sway back (uppercut)
var windup = 0.0
var hook_level=0.0
var shoulder_drive=0.0
var hip_drive=0.0
const DAZE = .95
# The first part of the stagger: forced steps back, no punching.
const DAZE_BACK = .6
# Pinned on the ropes by a clean hit: hangs on them by the arms, then pushes off.
const HANG = 1.05
const HANG_REST = 1.7
const RIG_HEIGHT = 1.306  # third rope, where the arms drape
# Named combinations: the last hands of a chain of clean hits (0 jab, 1 hook, 2 uppercut).
const COMBOS = {
	"0,1,2":"ДЖЕБ · ХУК · АППЕРКОТ",
	"0,0,1":"ТРОЙКА",
	"1,1,2":"ДВА ХУКА + АППЕРКОТ",
	"0,1":"ДВОЙКА",
	"1,2":"ХУК · АППЕРКОТ",
	"0,2":"ДЖЕБ · АППЕРКОТ",
	"0,0":"ДВОЙНОЙ ДЖЕБ",
}
const CHAIN_GAP = 1.13
# Health given back on getting up from the first and the second knockdown.
const RISE_HP = [40.0,25.0]

var profile
var id:int
var pos:Vector2
var dir:Vector2
var vel := Vector2.ZERO
var slip := Vector2.ZERO
var hp := 100.0
var energy := 100.0

func energy_limit() -> float:
	return clampf(50.0+hp,51.0,100.0)
var damage := [0.0,0.0]
var received := 0
# Cumulative clean impacts per hand, retained between rounds but not rematches.
var wrap_hits := [0,0]
var wig_lost := false
# The knocked-off wig on the canvas (ring x,z): fighters and the referee shove it about,
# past the ropes it drops off the ring, and the pickle picks it up when he walks into it.
const WIG_R := .36
# Picking it up: knee down and reach, grab, rise with it, pull it on (wig back on), done.
const PICK := [.3,.48,.9,1.1,1.42]
var wig_pos := Vector2.ZERO
var wig_vel := Vector2.ZERO
var wig_land := 0.0   # when it lands (or, once gone, when it went over the edge)
var wig_gone := false
var wig_out := Vector2.ZERO
var wig_pick := -1.0
var score := 0.0
var wins := 0
var guard := 0.0
var low_guard := 0.0  # glove travel between the cheeks and ribs
var held := 0.0
var stun := 0.0
# Seconds left of the stagger after an unblocked right (hook or uppercut): backs off, shakes it off.
var daze := 0.0
var broken := 0.0
var hit := 0.0
var regen := 0.0
var pain := -9.0
var hurt := -9.0
var last_hit := -5.0
var combo := 0
var strike := 0
var flank := false
var attack := -1
var queued := -1
var until := 0.0
var t := 0.0
var contact := -1.0
var drive := 0.0
var fatigue := 0.0
var arc := 0.0
var lean := 0.0
var tilt := 0.0
var lean_v := 0.0
var tilt_v := 0.0
var walk := 0.0
var gait := 0.0
var leg_drive=0.0
var push_axis=Vector2.ZERO
var feet := []
var active := -1
var next := 0
var step_t := 0.0
# Each footfall the knees take the weight: the body sinks a little and comes back up.
var step_sink := 1.0   # 0..1 through the dip after the last footfall (1 = settled)
var step_sink_depth := 0.0
var sink_off := 0.0   # the dip actually applied, eased so fast strides never jitter
var origin:Vector2
var head:Vector3
var torso:Vector3
var fists := [Vector3.ZERO,Vector3.ZERO]
var y := .81
var bend := 0.0
var ext := 0.0
var wind := 0.0
var down := 0.0
var lift := 0.0
var vertical := 0.0
var over := false
var landed := false
var cleared := false
var fall_dir := Vector2.ZERO
var launch_dir := Vector2.ZERO
var land_time := -1.0
var spin := 1
# Knockout by a hook: one full turn on the spot before going down (radians, signed).
var twist := 0.0
var face_down := false
var knockdown_fall := false
var fall_pose := 0.0
var recovery := 0.0
var hang := 0.0
var hang_w := 0.0
var slow_hang_exit := false
var hang_cool := 0.0
var rope_n := Vector2.ZERO
var rope_drive := Vector2.ZERO
var rope_drive_timer := 0.0
# Thrown into the ropes: they stretch like a spring, stop him, then throw him back a little.
var rope_spring := -1.0   # seconds since contact, -1 = not in the ropes
var rope_spring_at := 0.0   # contact depth along rope_n
var rope_press := 0.0   # 0..1, how far the ropes are stretched (arena bends them)
# Knockdown: on one knee while the count runs. kneel animates 0..1.
var floored := false
var kneel := 0.0
var knockdowns := 0
# Punishment to the head that adds up: a long run of clean shots, or two super punches
# within 12 s, puts him down even with health left.
var head_rock=0.0
var super_times=[]
const ROCK_DOWN=6.0
var chain := []
var combo_name := ""
var combo_bonus := 1.0
var clinch_t := -1.0
var clinch_role := 0
var break_pose := 0.0
var charging_right := false
var held_right_last_tick := false
var charge_time := 0.0
var charge_start_energy := 0.0
var charge_w := 0.0
var queued_charge := false
var charged_attack := false
var charge_forward := false
var queued_forward_charge := false
var charged_forward_attack := false
var queued_spin := false
var queued_lunge := false
var lunging := false
var three_steps := false
const LUNGE_DAMAGE=1.15
var spin_active := false
var spin_turn_started := false
var spin_elapsed := 0.0
var spin_origin := Vector2.RIGHT
const SPIN_DURATION := .54
var lost := 0.0   # seconds of disorientation after eating a clean super hook
var lost_kind := 0   # 0 wobbling about, 1 legs gone (sagging, backing off), 2 drunken spin
var tremor := 0.0   # seconds of shaking left after taking a super hook on the gloves
const AUTO_RELEASE=2.0
var charge_broken := false   # knocked out of the wind-up: the release that follows does nothing
var swing_through := 0.0   # a missed super hook carrying on past the target
var impact := 0.0
var super_hit_time := -100.0
var last_contact := Vector3.ZERO
var pad_time=[-1.0,-1.0]
var pad_depth=[0.0,0.0]
var pad_axis=[Vector3.ZERO,Vector3.ZERO]

func compress_pad(hand,axis,depth,now):
	pad_time[hand]=now
	pad_axis[hand]=axis
	pad_depth[hand]=depth

static func sat(x):
	return clampf(x,0,1)

# Accelerate into contact. Recovery uses the separate eased return.
static func drive_curve(value):
	var p=sat(value)
	return p*p*(1.55-.55*p)

static func curve(x):
	return smoothstep(0.0,1.0,x)

static func xyz(v,h):
	return Vector3(v.x,h,v.y)

func _init(index,data,old=null):
	id=index
	profile=data
	dir=Vector2(1-2*id,0)
	pos=-dir*1.65
	for s in [-1,1]:
		feet.append(xyz(pos+Vector2(.329,-.2)*s*dir.x,0))
	if old:
		hp=minf(100,old.hp+24)
		damage=old.damage.duplicate()
		received=old.received
		wrap_hits=old.wrap_hits.duplicate()
		wig_lost=old.wig_lost
		wig_gone=wig_lost   # the seconds cleared it off the canvas in the break
		wins=old.wins
		fouls=old.fouls
	energy=energy_limit()
	pose(0,1.97)

func can_pick() -> bool:
	return wig_pick<0 and attack<0 and stun<=0 and stagger<=0 and rock_left<=0 and lost<=0 and hang<=0 and hp>0 and not floored and clinch_t<0 and not spin_active and rope_drive_timer<=0.0 and not charging_right

func cancel_hands():
	attack=-1
	queued=-1
	queued_lunge=false
	lunging=false
	queued_spin=false
	charging_right=false
	charge_forward=false
	queued_forward_charge=false
	charged_attack=false
	charged_forward_attack=false
	spin_active=false
	spin_turn_started=false
	spin_elapsed=0.0
	queued_charge=false
	charge_time=0
	charge_w=0

func start_rock(push=Vector2.ZERO):
	three_steps=push!=Vector2.ZERO
	if not three_steps: rocked=true
	rock_left=ROCK_WINDOW
	cancel_hands()
	guard=0
	daze=0
	hang=0
	clinch_t=-1
	vel=Vector2.ZERO
	rock_start=pos
	retreat=push.normalized()*1.14 if three_steps else -dir*.43
	if three_steps:
		lean_v=0
		lean=0
		support=1
	for i in 2:
		if absf(retreat[i])>.001:
			retreat*=sat((LIMIT[i]-signf(retreat[i])*pos[i])/absf(retreat[i]))
	if retreat.length()<.15: retreat=Vector2.ZERO
	step_from=feet.duplicate()
	if not three_steps: support=1 if active==0 or (active<0 and (feet[0]-feet[1]).dot(xyz(dir,0))<0) else 0
	active=-1

func stagger_step():
	var u=1.0-rock_left/ROCK_WINDOW
	if three_steps:
		# Rear foot catches the blow, lead foot follows, rear foot braces.
		var first=curve(u/.31)
		var second=curve((u-.31)/.31)
		var third=curve((u-.62)/.32)
		pos=rock_start+retreat*(.42*first+.34*second+.24*third)
		var lift=.13*sat(retreat.length()/.55)
		feet[0]=joint_limit(step_from[0]+xyz(retreat*(.54*first+.46*third),lift*(sin(PI*first)+.72*sin(PI*third))-step_from[0].y*first),.33)
		feet[1]=joint_limit(step_from[1]+xyz(retreat*second,lift*sin(PI*second)-step_from[1].y*second),.33)
		return
	var progress=.62*curve(u/.36)+.38*curve((u-.35)/.32)
	pos=rock_start+retreat*progress
	for j in 2:
		var first=j!=support
		var p=sat(u/.31 if first else (u-.34)/.29)
		var arc=sin(PI*p)
		feet[j]=step_from[j]+xyz(retreat*curve(p),-step_from[j].y*curve(p)+arc*(.105 if first else .067)*sat(retreat.length()/.32))

func queue_punch(input,now):
	queued=input.hand
	queued_charge=false
	# The pad carries the last double tap until the right button is released.
	var tap:Vector2=input.get("spin",Vector2.ZERO)
	if tap.is_zero_approx(): tap=input.get("double",Vector2.ZERO)
	var toward=tap.normalized().dot(dir)
	queued_spin=queued==1 and toward<-.5
	queued_groin=bool(input.get("groin",false))
	queued_low=bool(input.get("low",false)) or queued_groin
	queued_lunge=queued==1 and toward>.5 and not input.block and not queued_low
	until=now+.18

func advance(b,input,now,emit):
	head_rock=maxf(0.0,head_rock-DT*.45)
	# Worn out from 10 HP down: clearly sluggish and swaying at 10, strong at 5, all of it from 3.
	var steady=rock_left<=0 and lost<=0 and hang<=0 and clinch_t<0
	var worn=pow(sat((11.0-hp)/8.0),.8) if hp>0 and steady else 0.0
	exhaustion=move_toward(exhaustion,worn,DT*(3.6 if worn>exhaustion else 2.8))
	if rock_left>0:
		rock_left=maxf(0,rock_left-DT)
		stagger_step()
		input={move=Vector2.ZERO,hand=-1,block=input.block and rock_left<ROCK_WINDOW*.22}
		queued=-1
		vel=Vector2.ZERO
	if stagger>0:
		stagger=maxf(0,stagger-DT)
		input={move=Vector2.ZERO,hand=-1,block=false}
		queued=-1
		vel=vel.move_toward(Vector2.ZERO,DT*12)
		if stagger_kind==0:
			var k=STAGGER_KNEE-stagger
			kneel=curve(k/.3)*(1-curve((k-(STAGGER_KNEE-.65))/.6))
		if stagger<=0: kneel=0.0
	if wig_pick>=0:
		if stun>0 or stagger>0 or rock_left>0 or lost>0 or hang>0 or floored or hp<=0:
			# Knocked off the job: whatever he was holding drops in front of him.
			if wig_lost and wig_pick>PICK[1]:
				wig_pos=(pos+dir*(profile.body_radius+WIG_R+.05)).clamp(-LIMIT,LIMIT)
				wig_vel=Vector2.ZERO
			wig_pick=-1.0
		else:
			wig_pick+=DT
			if wig_pick<PICK[1]: dir=dir.slerp(pos.direction_to(wig_pos),1.0-exp(-DT*16.0)).normalized()
			if wig_lost and wig_pick>=PICK[3]: wig_lost=false
			if wig_pick>=PICK[4]: wig_pick=-1.0
			input={move=Vector2.ZERO,hand=-1,block=false}
			queued=-1
			charging_right=false
			charge_w=0.0
			vel=vel.move_toward(Vector2.ZERO,DT*12)
	var previous_t=t
	var move:Vector2=input.move
	if clinch_t>=0.0:
		clinch_t+=DT
		if clinch_t>.48:
			clinch_t=-1.0
			clinch_role=0
	var released_charge=false
	if input.get("release_right",false) and charging_right:
		charge_forward=move.dot(dir)>.45
		released_charge=release_charge(now)
	if input.get("release_right",false) and charge_broken:
		# Letting go of a broken wind-up throws nothing (no limp hook).
		charge_broken=false
		input.hand=-1
	if input.hand>=0 and not released_charge:
		# Two lefts just landed and he is still in reach: forward + right starts the whirl.
		var lefts=chain.size()>=2 and chain[-1]==0 and chain[-2]==0 and now-last_hit<CHAIN_GAP
		var forward=Vector2(input.get("move",Vector2.ZERO)).dot(dir)>.55
		if input.hand==1 and lefts and forward and b.hp>0 and not b.floored and pos.distance_to(b.pos)<2.2 and attack<0 and not charging_right:
			chain=[]
			emit.call("whirl",self,true)
			input.hand=-1
		else: queue_punch(input,now)
	if lost>0:
		# Disoriented: no punches, no guard, legs wander off where they like.
		lost=maxf(0,lost-DT)
		var wander=Vector2.from_angle(now*2.3+id*1.7+sin(now*5.1)*1.4)*.45
		if lost_kind==1: wander=-dir*.3+dir.orthogonal()*sin(now*6)*.35
		elif lost_kind==2: wander=dir.orthogonal()*.5*signf(sin(id+1.0))+dir*sin(now*4)*.2
		input={move=wander,hand=-1,block=false}
		move=wander
		queued=-1
	if spin_active or rope_drive_timer>0.0:
		input={move=Vector2.ZERO,hand=-1,block=false}
		move=Vector2.ZERO
		queued=-1
		queued_spin=false
	stun=maxf(0,stun-DT)
	tremor=maxf(0,tremor-DT)
	daze=maxf(0,daze-DT)
	var backing=daze>DAZE-DAZE_BACK
	if backing and not lost: move=-dir*.48
	hang=maxf(0,hang-DT)
	hang_cool=maxf(0,hang_cool-DT)
	hang_w=move_toward(hang_w,1.0 if hang>.12 else 0.0,DT*(5.0 if hang>.12 else (1.25 if slow_hang_exit else 3.2)))
	if hang_w<=0.0: slow_hang_exit=false
	var hanging=hang>0
	if hanging:
		move=rope_n*.3
		guard=0
	broken=maxf(0,broken-DT)
	regen=maxf(0,regen-DT)
	hit=maxf(0,hit-DT)
	if attack>=0:
		# Tired punches take longer to extend and recover.
		var rate=1.0
		if charged_attack and contact<0 and t<LAND[1]:
			# Released from the full load: explosive from the very first frame.
			rate=4.2+2.8*sat((t-START[1])/(LAND[1]-START[1]))
		elif charged_attack:
			rate=1.6   # snaps back to guard quickly too
		elif attack==1 and contact<0 and t<LAND[1]:
			# A fresh fighter whips the right hand in; it slows as health and stamina run down.
			var fresh=.6*sat(energy/100.0)+.4*sat(hp/100.0)
			rate=lerpf(1.0,1.75,fresh)
		# In a combination every next punch comes faster and snappier.
		if not charged_attack and combo>0 and now-last_hit<CHAIN_GAP+.3: rate*=1.0+.15*mini(combo,3)
		rate*=1.0-exhaustion*(.16 if charged_attack else .28)
		t+=DT*(.58+.42*sat(fatigue/50.0))*profile.speed*rate
		if charged_attack and previous_t<LAND[1]: t=minf(t,LAND[1])
		if charged_attack and contact<0 and previous_t<LAND[1] and t>=LAND[1]: vel+=dir*1.4   # overcommitted
		if t>=END[attack]:
			attack=-1
			lunging=false
			t=0
			contact=-1
			if charged_attack: charge_w=0
			charged_attack=false
			charged_forward_attack=false
	if now>until:
		queued=-1
		queued_charge=false
		queued_spin=false
		queued_forward_charge=false
	if hp>0 and now-pain>3: hp=minf(100,hp+.45*DT)
	var blocking=input.block and attack<0 and stun==0 and broken==0 and not hanging and not spin_active and rope_drive_timer<=0.0
	var cover_body=blocking and move.y>.6 and absf(move.x)<.45
	low_guard=move_toward(low_guard,1.0 if cover_body else 0.0,DT*9)
	if cover_body: move=Vector2.ZERO
	held=held+DT if blocking else 0.0
	var guard_rate=6.0+5.0*(guard if blocking else 1.0-guard)
	guard=sat(guard+DT*guard_rate*(1 if blocking else -1))
	var wants_charge=bool(input.get("hold_right",false))
	var began_hold=wants_charge and not held_right_last_tick
	held_right_last_tick=wants_charge
	# The charged super hook needs power of 90 or more (trained up in the career).
	if began_hold and profile.power>=SUPER_POWER-.005 and not charging_right and attack<0 and not blocking and stun==0 and broken==0 and not hanging and energy>CHARGE_MIN:
		charging_right=true
		charge_broken=false
		charge_time=0.0
		charge_start_energy=energy
		charge_w=0.0
		charge_forward=false
		queued_forward_charge=false
	if charging_right:
		if wants_charge and not blocking and not stun and not hanging and queued<0:
			charge_forward=move.dot(dir)>.45
			if charge_time<1.0 and charge_time+DT>=1.0: emit.call("charged",self,true)
			if charge_time+DT>=AUTO_RELEASE:
				# Held for 2 s: the super hook goes by itself (no running round with a cocked fist);
				# letting go of the button afterwards throws nothing.
				release_charge(now)
				charge_broken=true
			charge_time=minf(4.5,charge_time+DT)
			charge_w=.8*curve((charge_time-.11)/.55)+.2*curve((charge_time-.66)/.34)
			regen=.18
		else:
			charging_right=false
			charge_time=0.0
			charge_forward=false
	elif queued_charge:
		charge_w=1.0
	elif not charged_attack:
		charge_w=move_toward(charge_w,0.0,DT*6.0)
	var gap=pos.distance_to(b.pos)
	if spin_active and attack==1 and t>=LAND[1] and not spin_turn_started:
		spin_turn_started=true
		spin_elapsed=0.0
		spin_origin=dir
	if spin_turn_started:
		spin_elapsed+=DT
		var spin_u=sat(spin_elapsed/SPIN_DURATION)
		dir=spin_origin.rotated(TAU*curve(spin_u)).normalized()
		if spin_u>=1.0:
			dir=spin_origin
			spin_active=false
			spin_turn_started=false
	if not spin_turn_started and (attack<0 or t<START[attack]*.58 or t>LAND[attack]+.055):
		var steering=queued>=0 or attack>=0 or gait>.45
		var rate=10.0 if steering else (1.1 if stun else (1.55 if blocking else 3.1))
		var follow=23.0 if steering else (1.43 if blocking else 2.55)
		if face_to!=Vector2.ZERO:
			dir=dir.rotated(clampf(dir.angle_to(face_to),-1.6*DT,1.6*DT)).normalized()
		elif lost>0:
			# Facing anywhere but the opponent: a drift, a sway, or a full drunken turn.
			var spin=[1.9+1.4*sin(now*3.3),1.6*sin(now*5.0),5.6][lost_kind]
			dir=dir.rotated(spin*DT*signf(sin(id+1.0))).normalized()
		else: dir=dir.rotated(clampf(dir.angle_to(b.pos-pos)*(1-exp(-DT*follow)),-rate*DT,rate*DT)).normalized()
	# Combination: once a punch has connected, the next one (another hand, or a second jab)
	# starts straight from the landing instead of waiting out the recovery.
	if queued>=0 and attack>=0 and contact>=0 and t>=LAND[attack]+.045 and (queued!=attack or attack==0) and energy>=COST[queued]:
		attack=-1
		t=0
		contact=-1
	if queued>=0 and attack<0 and not spin_active and not blocking and not stun and not backing and not hanging and guard<.2:
		queued_charge=queued_charge and queued==1 and energy>CHARGE_MIN
		var energy_cost=COST[queued]+(27 if queued_charge else 0)
		if energy>=energy_cost:
			attack=queued
			charged_attack=queued_charge
			charged_forward_attack=charged_attack and (charge_forward or queued_forward_charge)
			charge_forward=false
			queued_forward_charge=false
			spin_active=queued_spin and queued==1 and not charged_attack
			lunging=queued_lunge and queued==1 and not charged_attack and not spin_active
			spin_turn_started=false
			spin_elapsed=0.0
			spin_origin=dir
			low_attack=queued_low and not queued_charge
			low_drop=clampf(b.head.y-b.torso.y,.35,.9)
			# ▼ + punch is a clean body shot; ▼▼ + punch goes deliberately below the belt.
			foul_aim=low_attack and queued_groin
			if charged_attack: charge_w=0.0
			previous_t=0
			t=START[1] if charged_attack else 0
			contact=-1
			drive=clampf(vel.dot(dir)*.11,-.13,.19)
			fatigue=energy
			arc=maxf(.92,minf(REACH[attack]*profile.reach,gap-.31+.25*b.hang_w))
			energy-=energy_cost
			regen=.16
			if charged_attack:
				vel+=dir*2.6   # pushes off the back foot and drives in
			emit.call("swing",self,false)
		elif queued_charge:
			charge_w=0.0
		queued_charge=false
		queued_spin=false
		queued=-1
	if not regen and attack<0 and not charging_right: energy=minf(energy_limit(),energy+DT*(16 if blocking else 25)*profile.stamina)
	# Double tap on the arrows: toward him behind the guard shoves him off, away hops back, up or down steps aside.
	shove_t=maxf(0,shove_t-DT)
	dash_cool=maxf(0,dash_cool-DT)
	var tap:Vector2=input.get("double",Vector2.ZERO)
	if tap and dash_cool<=0 and attack<0 and not spin_active and not stun and not hanging and rock_left<=0 and lost<=0 and not charging_right:
		var toward=tap.normalized().dot(dir)
		if toward>.5:
			if input.block and gap<1.8 and energy>=8: shove(b,emit)
		elif energy>=5:
			vel=-dir*5.4 if toward<-.5 else tap.project(dir.orthogonal()).normalized()*4.8
			energy-=5
			regen=.2
			dash_cool=.5
			emit.call("step",self,false)
	if attack>=0 and low_attack: move=Vector2.ZERO   # plants his feet for the body shot
	if foul_aim: aim_belt=belt_height(b)
	var stamina_drive=.42+.58*sat(energy/65.0)
	stamina_drive*=1.0-.24*exhaustion
	var speed=(1.12 if attack>=0 else (1.46 if blocking else 3.26))*stamina_drive*profile.speed*(.38 if charging_right else 1.0)
	var planted=1.0 if active<0 else .86+.14*cos(step_t*TAU)
	var desired=move.limit_length()*(0.0 if stun or spin_active or rope_drive_timer>0.0 else speed)
	var braking=desired.dot(vel)<0 or desired.length_squared()<vel.length_squared()
	leg_drive=move_toward(leg_drive,1.0 if desired and not braking else 0.0,DT*(10 if braking else 7))
	var accel=15.0 if braking else lerpf(7.5,16,curve(leg_drive))   # softer starts and stops
	# In the ropes only the ropes act on him; leg braking would cancel their spring.
	if rope_spring<0.0: vel=vel.move_toward(desired,accel*DT*(.31 if stun else 1.0)*planted)
	if clinch_t>=0 and clinch_t<.16:
		var shove=drive_curve(clinch_t/.16)-drive_curve((clinch_t-DT)/.16)
		vel+=push_axis*shove
	if attack==1 and lunging and contact<0:
		# Push off before the glove extends. Stop the rush at body contact.
		var surge=curve((t-.025)/.275)-curve((previous_t-.025)/.275)
		# Reserve space for the leaning head and the defender's guard.
		var room=maxf(0,gap-maxf(1.68,profile.body_radius+b.profile.body_radius+.06))
		if vel.dot(dir)>0: vel-=dir*vel.dot(dir)
		pos+=dir*minf(room,.92*maxf(0,surge))
	elif attack>=0 and t>=START[attack] and previous_t<START[attack] and gap>1.45:
		vel+=dir*[1.15,1.35,.72][attack]*sat((gap-1.45)/.36)
	pos+=vel*DT
	if rope_spring>=0.0:
		# In the ropes: spring k/m≈150 (ω≈12 rad/s), light damping. The torso keeps going
		# over the top rope while the hips are stopped.
		rope_spring+=DT
		var into=pos.dot(rope_n)-rope_spring_at
		var v_in=vel.dot(rope_n)
		v_in+=(-150.0*into-5.0*v_in)*DT
		var slide=(vel-rope_n*vel.dot(rope_n)).move_toward(Vector2.ZERO,9.0*DT)
		vel=rope_n*v_in+slide
		rope_press=sat(into/.22)
		pos=pos.clamp(-LIMIT,LIMIT)
		if (v_in<0 and into<=.02) or rope_spring>.7:
			# Thrown back off the ropes: a small rebound, then he sags onto them.
			rope_spring=-1.0
			rope_press=0.0
			rope_drive=Vector2.ZERO
			rope_drive_timer=0.0
			vel=rope_n*minf(0.0,v_in)*.35
			cancel_hands()
			stagger_kind=1
			stagger=0.0
			hang=2.15
			hang_cool=hang+HANG_REST
			slow_hang_exit=true
			guard=0.0
			lost=0.0
	elif rope_drive_timer>0.0:
		rope_drive_timer=maxf(0.0,rope_drive_timer-DT)
		if against_rope(rope_drive):
			# Contact: the ropes take him from here; the impact whips his torso back.
			rope_spring=0.0
			rope_spring_at=pos.dot(rope_n)
			rope_drive_timer=1.0
			lean_v+=minf(4.0,vel.dot(rope_n)*.9)
			emit.call("rope",self,true)
		elif rope_drive_timer<=0.0:
			rope_drive=Vector2.ZERO
			vel*=.35
	# Punching with a sideways direction held: throws it leaning off to that side.
	var side_lean=Vector2.ZERO
	var diagonal=absf(move.x)>.4 and absf(move.y)>.4
	if (attack>=0 or charging_right) and move and not spin_active:
		if diagonal:
			# Retain both components of the stick, just as when leaning in guard.
			side_lean=move.normalized()*.34
		elif attack>=0:
			var lat=move.project(dir.orthogonal())
			if lat.length()>.3: side_lean=lat.normalized()*.24
	var balance=move.normalized()*.34 if blocking else side_lean
	# Behind the guard he reads the incoming punch: slips a jab, bobs under a hook, sways back from an uppercut.
	var target_evade=0.0
	if blocking and not cover_body and b.attack>=0 and b.contact<0 and not b.charged_attack:
		var land_at=LAND[b.attack]
		# Fully committed by the time the fist is halfway out: a jab meets the gloves well before its landing point.
		target_evade=sat(b.t/(START[b.attack]+(land_at-START[b.attack])*.45))*(1-sat((b.t-land_at)/.14))
		evade_kind=mini(b.attack,2)
		if evade_kind==0:
			var from=Vector2(b.fists[0].x,b.fists[0].z)
			var away=signf((pos-from).dot(dir.orthogonal()))
			balance+=dir.orthogonal()*(away if away!=0 else 1.0)*.44*target_evade
	evade=move_toward(evade,target_evade,DT*(22.0 if target_evade>evade else 5.0))
	if exhaustion>0 and not blocking:
		var phase=now*3.35+id*2.2
		balance+=dir.orthogonal()*(.21*sin(phase)+.055*sin(phase*1.73))*exhaustion*(1.0-.85*ext)
	slip=slip.lerp(balance,1-exp(-DT*11))
	lean_v+=(-87*lean-12*lean_v)*DT
	lean+=lean_v*DT
	tilt_v+=(-102*tilt-13*tilt_v)*DT
	tilt+=tilt_v*DT
	gait=lerpf(gait,sat(vel.length()/2.45),DT*16)
	walk+=DT*(2+vel.length()*4.3)

func start_stagger(push,emit):
	cancel_hands()
	rock_left=0
	lost=0
	daze=0
	guard=0
	vel=Vector2.ZERO
	# Back to the ropes: hangs on them instead of going down.
	var roped=false
	for i in 2:
		if absf(pos[i])>LIMIT[i]-.75 and push[i]*signf(pos[i])>.4:
			rope_n=Vector2.ZERO
			rope_n[i]=signf(pos[i])
			roped=true
	if roped:
		stagger_kind=1
		stagger=STAGGER_ROPE
		hang=STAGGER_ROPE
		hang_cool=STAGGER_ROPE+HANG_REST
		emit.call("rope",self,true)
	else:
		stagger_kind=0
		stagger=STAGGER_KNEE

# Both gloves into his chest: he stumbles back a step with the guard knocked open.
func shove(b,emit):
	shove_t=SHOVE
	dash_cool=1.1
	energy-=8
	regen=.3
	clinch_t=-1.0
	clinch_role=0
	b.clinch_t=-1.0
	b.clinch_role=0
	b.cancel_hands()
	b.guard=0
	b.low_guard=0
	b.held=0
	b.broken=maxf(b.broken,.45)
	b.stun=maxf(b.stun,.3)
	b.vel=dir*5.6
	b.lean_v+=2.4
	emit.call("shove",b,true)

func release_charge(now):
	queued=1
	queued_lunge=false
	queued_spin=false
	queued_low=false
	queued_groin=false
	queued_charge=charge_time+0.00001>=1.0 and charge_start_energy>CHARGE_MIN and energy>CHARGE_MIN
	queued_forward_charge=charge_forward
	charge_forward=false
	until=now+(.5 if queued_charge else .24)   # outlasts a stun, so the blow is never lost
	charging_right=false
	charge_time=0.0
	return queued_charge

func footwork(emit):
	step_sink=minf(1.0,step_sink+DT/.42)
	var sink_goal=step_sink_depth*sin(PI*pow(step_sink,.7)) if step_sink<1.0 else 0.0
	sink_off=lerpf(sink_off,sink_goal,1.0-exp(-DT/.09))
	if rock_left>0: return
	var stride=dir*(.292+.046*guard)*(1.0-.7*spread)+dir.orthogonal()*(.2+.2*spread)
	var targets=[pos-stride+vel*.085,pos+stride+vel*.085]
	if active<0:
		var i=next
		var dist=[]
		for j in 2: dist.append(Vector2(feet[j].x,feet[j].z).distance_to(targets[j]))
		if dist[1-i]>dist[i]+.18: i=1-i
		if dist[i]>(.235 if gait>.2 else .105):
			active=i
			step_t=0
			origin=Vector2(feet[i].x,feet[i].z)
			next=1-i
	if active>=0:
		step_t=sat(step_t+DT/(.16-.05*gait))
		feet[active]=xyz(origin.lerp(targets[active],curve(step_t)),sin(PI*step_t)*.126)
		if step_t==1:
			# One dip per stride (the lead foot's landing), a little deeper and slower.
			if active==0:
				# A dip still going is not restarted: fast running would only shiver.
				if step_sink>=.8: step_sink=0.0
				step_sink_depth=.02+.045*gait   # walking ~2 cm, running ~6 cm
			active=-1
			if gait>.52: emit.call("step",self,false)
	for i in 2:
		var f=feet[i]
		var offset=(Vector2(f.x,f.z)-pos).limit_length(.668)
		var outside=dir.orthogonal()*(2*i-1)
		offset+=outside*maxf(0,.15-offset.dot(outside))
		feet[i]=joint_limit(xyz(pos+offset,f.y),.33)

# Keep joint centres on this side of the midpoint and inside the rope padding.
static func joint_limit(point,margin):
	var bounds=ROPE-Vector2.ONE*margin
	return xyz(Vector2(point.x,point.z).clamp(-bounds,bounds),maxf(0,point.y))

func separate_limbs(mid,toward,touch):
	var plane=xyz(mid,0)
	var n=xyz(toward,0)
	for j in 2:
		var glove=fists[j]
		var radius=profile.glove_radius*1.1
		if j==0:
			glove=glove.lerp(xyz(mid-toward*radius,1.42),touch)
		glove-=n*maxf(0,(glove-plane).dot(n)+radius)
		fists[j]=joint_limit(glove,radius+.06)
		var boot=feet[j]
		boot-=n*maxf(0,(boot-plane).dot(n)+.32)
		feet[j]=joint_limit(boot,.38)

# Menu timing: start, duration. The first three punches match the fighter card.
const SHOW_PERIOD=3.35
# Photo poses (the card's camera): held still, but alive (waving, pumping a glove).
const POSES=["СТОЙКА","ДЖЕБ","ХУК","АПЕРКОТ","БЛОК","ПОБЕДА","ПОКЛОН","НЕ-НЕ"]
var held_kind=-1
var held_clock=0.0
# After showcase(): put him in photo pose kind (-1 none), easing in from the last one.
func hold_pose(kind:int,dt:float):
	if kind!=held_kind:
		held_kind=kind
		held_clock=0.0
	held_clock+=dt
	var e=curve(held_clock/.3)
	var ease=1.0-exp(-dt*9.0)
	victory=lerpf(victory,1.0 if kind==5 else 0.0,ease)
	bow_w=lerpf(bow_w,1.0 if kind==6 else 0.0,ease)
	deny=lerpf(deny,1.0 if kind==7 else 0.0,ease)
	if kind==4: guard=e
	if kind in [1,2,3]:
		# The punch thrown out to where it lands and held there.
		attack=[0,1,2][kind-1]
		t=lerpf(START[attack],LAND[attack],e)
		arc=REACH[attack]*profile.reach
var demo_hand=-1
const ROUTINES=[
	[[.36,.30],[.68,.30],[1.01,.47]],
	[[.62,.26],[.89,.38],[1.28,.27]],
	[[.87,.52],[1.42,.34],[1.81,.53]],
	[[.36,.32],[.72,.46],[1.25,.57]],
	[[.38,.28],[.72,.44],[1.24,.39]]]

func showcase(clock):
	demo_hand=-1
	var k=clampi(profile.model_index,0,4)
	var beat=clock*TAU/SHOW_PERIOD
	var ready=curve(clock/.3)*(1-curve((clock-SHOW_PERIOD+.38)/.38))
	attack=-1
	t=0.0
	guard=0.0
	slip=Vector2.ZERO
	lean=0.0
	tilt=0.0
	gait=0.0
	var step=0.0
	if ready>0:
		walk=beat*(8 if k==1 else 5)
		gait=(.68 if k==1 else .27)*ready
		for i in 3:
			var punch=ROUTINES[k][i]
			var progress=(clock-punch[0])/punch[1]
			if progress>=0 and progress<1:
				attack=profile.signature().hands[i]
				demo_hand=i
				var load_end=.16 if attack==0 else .26
				var hit=.46
				if progress<load_end:
					t=START[attack]*curve(progress/load_end)
				elif progress<hit:
					t=lerpf(START[attack],LAND[attack],(progress-load_end)/(hit-load_end))
				else:
					t=lerpf(LAND[attack],END[attack],sat((progress-.54)/.46))
				arc=REACH[attack]*profile.reach
				step=curve(progress/hit)*(1-curve((progress-.54)/.46))
				break
		match k:
			0,4: guard=.8*curve((clock-1.54)/.19)*(1-curve((clock-2.24)/.26))
			1:
				var dodge=curve((clock-.19)/.23)*(1-curve((clock-.43)/.23))
				slip=dir.orthogonal()*(.32*dodge-.17*sin(beat*3)*ready)
				lean=.2*dodge
			2:
				guard=curve((clock-.19)/.22)*(1-curve((clock-.64)/.24))
				tilt=-dir.x*.21*guard*sin(beat*3)
			3:
				lean=.17*curve((clock-1.07)/.19)*(1-curve((clock-1.30)/.2))
				tilt=dir.x*.22*step
		pos+=dir*(.105*step)
	for j in 2:
		var stride=(.33 if j else -.33)+(.09 if j else -.105)*step
		feet[j]=xyz(pos+dir*stride+dir.orthogonal()*(.2 if j else -.2),.052*sin(PI*step) if j else 0.0)

# Smooth irregular wobble in -1..1: three incommensurate sines, so nothing repeats like a metronome.
static func wobble(t:float) -> float:
	return (sin(t)+.55*sin(2.31*t+1.7)+.3*sin(3.73*t+.4))/1.85

func pose(now,target_height):
	# The life layer: light on his toes, weaving, shoulders rolling, the lead glove pawing out.
	var at_ease=attack<0 and stun<=0 and stagger<=0 and lost<=0 and hang<=0 and not floored and hp>0 and charge_w<.05 and sick<=0 and reel<=0 and defeat<=0 and victory<=0 and groin<=0 and rock_left<=0 and touch_w<=0 and shove_t<=0
	live=move_toward(live,1.0 if at_ease else 0.0,DT*(2.5 if at_ease else 9.0))
	var calm=curve(live)
	var pep=.55+.45*sat(energy/65.0)   # tired: slower and smaller
	var seed=id*7.3
	if attack>=0 and foul_aim: target_height=aim_belt   # straight at the belt plate
	elif attack>=0 and low_attack: target_height-=low_drop
	var h=maxi(0,attack)
	var u=t if attack>=0 else 0.0
	var start=START[h]
	var land=LAND[h]
	ext=drive_curve((u-start)/(land-start)) if u<land else 1-curve((u-land)/(END[h]-land))
	if attack>=0 and contact>=0:
		ext=maxf(.16,drive_curve((contact-start)/(land-start)))*(1-curve((u-contact)/(END[h]-contact)))
	wind=curve(u/start) if u<start else 1-curve((u-start)/.11)
	var loaded=charged_attack and attack==1
	var progress=0.0
	var follow=0.0
	shoulder_drive=0
	hip_drive=0
	if loaded:
		var stop=contact if contact>=0 else land
		progress=sat((minf(u,stop)-start)/(land-start))
		follow=1-curve((u-stop-.023)/.26)
		# Hips fire first, the shoulder right behind, and the fist whips through last.
		hip_drive=drive_curve((u-start)/.05)*follow
		shoulder_drive=drive_curve((u-start-.008)/.075)*follow
		# Missed: momentum carries the arm on across and twists the body past square.
		if contact<0 and u>land:
			swing_through=curve((u-land)/.05)*(1-curve((u-land-.1)/.22))
			shoulder_drive+=.4*swing_through
		else: swing_through=0.0
		ext=pow(progress,1.35)*follow
		wind=0
	# A slow, soft rise and fall on the toes (a smooth wave, no hard bounce off the floor).
	var hop=sin(now*(3.4+.35*wobble(now*.23+seed))*pep)
	var flex=.008*sin(now*2.6+id*2)+calm*pep*.016*hop*(1-.6*gait)+.042*gait*cos(walk)-guard*.098-[.018,.053,.27][h]*wind+(.105*ext if h==2 else 0.0)-.24*maxf(feet[0].y,feet[1].y)
	var ribs=curve(low_guard)*curve(guard)
	var dodge=curve(guard)*.322*(1.0-ribs)
	bend=.068+ext*(.228 if h else .148)-wind*.117-lean-dodge+calm*.045*wobble(now*.62+seed+2.0)+.035*gait*sin(walk*2.0+.4)
	if lunging and attack==1:
		var thrust=curve(u/.245)*(1-curve((u-.34)/.32))
		bend+=.235*thrust
		flex-=.12*thrust
	if loaded: bend+=.06*hip_drive   # a little weight forward; the arm does the work
	if evade>0:
		if evade_kind==1:
			flex-=.21*evade   # bob under the hook
			bend+=.1*evade
		elif evade_kind==2: bend-=.25*evade   # sway back from the uppercut
		else: flex-=.04*evade
	if attack>=0 and low_attack: flex-=(.24 if foul_aim else .1)*ext   # dips at the knees into the body shot
	if attack>=0 and foul_aim: bend+=.12*ext
	if attack==1 and low_attack: bend-=.07*wind   # sits back a touch as he cocks the body hook
	if groin>0:
		bend+=.4*groin   # doubled over
		flex-=.27*groin
	if reel>0:
		# The same slow groggy sway as a fighter out of breath and low on health, only heavier,
		# and the knees sagging now and then.
		var phase=now*2.6+id*2.2
		bend+=reel*(.06+.26*sin(phase*.83+.9))
		flex-=reel*(.09+.05*cos(phase*2-.45)+.1*pow(absf(sin(now*2.1)),4))
	if sick>0:
		# Bent over once, face to the canvas; each heave a smooth push down and back up.
		var sway=retch*sin(now*8.5)
		bend+=curve(sick)*(.62+.07*retch+.012*sway)
		flex-=curve(sick)*(.08+.03*retch)
	flex+=bounce
	if shove_t>0: bend+=.1*sin(PI*(1-shove_t/SHOVE))
	# Weight onto the landing foot: quick sink, slower rise.
	flex-=sink_off
	if bow_w>0:
		bend+=.85*bow_w   # a deep bow from the waist
		flex-=.1*bow_w
	y=.81+flex
	var u_rock=1.0-rock_left/ROCK_WINDOW
	var unsteady=curve(u_rock/.13)*(1-curve((u_rock-.62)/.38))
	rock_turn=unsteady*sin(17*u_rock)*.23
	if reel>0: rock_turn+=reel*.36*sin(now*2.6+id*2.2-.6)   # swaying from side to side, slowly
	rock_turn+=calm*.1*wobble(now*.48+seed+4.0)   # shoulders rolling
	rock_turn+=.075*gait*sin(walk+.3)   # shoulders swing with the steps
	if exhaustion>0:
		var sway=exhaustion*(1-guard)*(1-.85*ext)*(1-charge_w)
		var phase=now*3.35+id*2.2
		rock_turn+=.14*sin(phase-.6)*sway
		bend+=(.095+.15*sin(phase*.83+.9))*sway
		flex-=(.065+.036*cos(phase*2-.45))*sway
		y=.81+flex
	if unsteady:
		slip=dir.orthogonal()*(.09*sin(10*u_rock)*unsteady)
		bend-=(.49 if three_steps else .13*cos(u_rock*8))*unsteady
		flex-=.115*unsteady
		y=.81+flex
	hook_level=follow if loaded else curve(charge_w/.78)
	windup=1-curve((u-start)/.135) if loaded else charge_w
	if windup>0:
		bend-=.115*windup
		y-=.065*windup
	keep_inside_ropes()
	# Weaving: the head and chest drift off the line from side to side, never quite in rhythm.
	var weave=dir.orthogonal()*calm*pep*.07*wobble(now*.74+seed+1.0)
	var shift=Vector2(sin(slip.x),sin(slip.y))+weave
	var sink=1.16*(2-cos(slip.x)-cos(slip.y))
	head=xyz(pos+dir*bend+shift*1.16,profile.head_height*profile.stature+flex-.41*bend*bend-sink)
	torso=xyz(pos+dir*bend*.52+shift*.55,profile.torso_height*profile.stature-.75*sink)
	for i in 2:
		var s=2*i-1
		var punching=attack>=0 and mini(1,h)==i
		var front=.555-.14*s*(1-guard)+.025*guard-dodge*.81-(wind*.149 if punching else 0.0)-lean*.69
		# Gloves circle a little, each its own way; now and then the lead one paws out.
		var circle=now*(1.5+.25*i)+seed+i*1.9
		var paw=pow(maxf(0.0,sin(now*1.05+seed)),4)*smoothstep(0.0,.4,wobble(now*.27+seed+3.0)) if i==0 else 0.0
		front+=calm*(.018*sin(circle)+.08*paw)
		var side=s*(.418-.224*guard)+.008*sin(now*2.2+id)+calm*.02*cos(circle)
		var height=1.54*profile.stature-.121*s*(1-guard)+flex+.51*guard+.006*cos(now*3.1+i)+calm*(.018*sin(circle*1.3)-.022*paw)+profile.head_height-1.97
		if ribs>0:
			front=lerpf(front,.59,ribs)
			side=lerpf(side,s*.206,ribs)
			height=lerpf(height,profile.torso_height*profile.stature+.106+.018*sin(now*5),ribs)
		if loaded and i==1:
			# The glove trails the shoulder, then cuts across the target at full speed.
			var travel=pow(progress,1.35)
			var arc_out=4*progress*(1-progress)
			front=lerpf(front,lerpf(-.56,arc,travel)+.17*arc_out-.25*swing_through,follow)
			side=lerpf(side,lerpf(.61,.055,travel)+.26*arc_out-.6*swing_through,follow)
			height=lerpf(height,lerpf(1.56,target_height+.045,progress)+.115*arc_out,follow)
		elif punching:
			var target=target_height+.045
			match h:
				0:
					front=lerpf(.695,REACH[0]*profile.reach,ext)
					side=lerpf(-.418,0,ext)
					height=lerpf(1.661*profile.stature+profile.head_height-1.97,target,ext)
				1:
					var sweep=sin(PI*ext)*(1-curve((u-(contact if contact>=0 else land))/.135))
					if low_attack:
						# Body hook: the elbow drops and the glove is drawn back to the hip, then it whips
						# round and up into him. On the way back the arm's weight lets it sag a little.
						var after=sat((u-land)/(END[1]-land)) if u>land else 0.0
						front=lerpf(front-.4*wind,arc,ext)+.2*sweep
						side=lerpf(side+.3*wind,.07,ext)+.5*sweep
						height=lerpf(height-.45*wind,target,ext)-.1*sweep-.13*sin(PI*after)
					else:
						front=lerpf(front,arc,ext)+.235*sweep
						side=lerpf(side+.18*wind,.055,ext)+.46*sweep
						height=lerpf(height+.35*wind,target,ext)+.145*sweep
				2:
					front=lerpf(front,arc,ext*(1.32-.32*ext))
					side=lerpf(side,.043,ext)
					height=lerpf(height-.23*wind,target+.22,ext*ext)-.16*sin(PI*ext)
		if touch_back>0:
			front=lerpf(front,.2,touch_back)
			height=lerpf(height,1.35*profile.stature+profile.head_height-1.97,touch_back)
		if touch_w>0:
			# Both gloves out to meet his in the middle.
			front=lerpf(front,touch_front,touch_w)
			side=lerpf(side,s*.13,touch_w)
			height=lerpf(height,1.3*profile.stature+profile.head_height-1.97,touch_w)
		if shove_t>0:
			var k=sin(PI*(1-shove_t/SHOVE))
			front=lerpf(front,.9*profile.reach,k)
			side=lerpf(side,s*.2,k)
			height=lerpf(height,target_height-.55,k)
		if groin>0:
			front=lerpf(front,.3,groin)
			side=lerpf(side,s*.1,groin)
			height=lerpf(height,.95*profile.stature+profile.head_height-1.97,groin)
		if glove_up>0 and i==1:
			front=lerpf(front,.2,glove_up)
			side=lerpf(side,s*.42,glove_up)
			height=lerpf(height,2.5*profile.stature+profile.head_height-1.97,glove_up)
		if three_steps and unsteady>0:
			front=lerpf(front,-.12,unsteady)
			side=lerpf(side,s*1.04,unsteady)
			height=lerpf(height,2.1+.14*sin(PI*u_rock),unsteady)
		else: height-=.53*unsteady
		if broken>0:
			var open=curve(broken/.22)
			side=lerpf(side,s*.8,open)
			height=lerpf(height,1.34,open)
		height-=.23*exhaustion*(1-guard)*(1-ext if punching else 1.0)
		if i==0 and windup>0:
			front=lerpf(front,.51,windup)
			side=lerpf(side,-.21,windup)
			height=lerpf(height,1.79,windup)
		if i==1 and windup>0 and not loaded:
			front=lerpf(front,-.56,windup)
			side=lerpf(side,.61,windup)
			height=lerpf(height,1.56+.014*sin(now*23)*float(charge_time>=1),windup)
		fists[i]=xyz(pos+dir*front-dir.orthogonal()*side+shift*.9,height-.75*sink)
	if windup>0 or loaded:
		var margin=ROPE-Vector2.ONE*(profile.glove_radius+.025)
		fists[1].x=clampf(fists[1].x,-margin.x,margin.x)
		fists[1].z=clampf(fists[1].z,-margin.y,margin.y)
	if lost>0:
		var k=sat(lost/.25)*sat((1.0-lost)/.12)
		if lost_kind==1:
			# Legs gone: sags at the knees, arms hang down.
			y-=(.17+.04*sin(now*9))*k
			for i in 2: fists[i]=fists[i].lerp(xyz(pos+dir*.35-dir.orthogonal()*(2*i-1)*.48,.85),.8*k)
			head.y-=.17*k
		elif lost_kind==2:
			# Spinning: arms fling out to the sides.
			for i in 2: fists[i]=fists[i].lerp(xyz(pos-dir.orthogonal()*(2*i-1)*1.05+dir*.2*sin(now*7+i),1.45+.2*sin(now*8+i*2)),.85*k)
	if tremor>0:
		# Gloves driven back into the face, then a fading shake through arms and head.
		var k=tremor/.55
		var jolt=curve((k-.75)/.25)
		for i in 2:
			fists[i]+=xyz(-dir*.16*jolt,0)+Vector3(sin(now*61+i*2.1),sin(now*53+i),cos(now*67+i*1.3))*.028*k
		head+=Vector3(sin(now*47),0,cos(now*59))*.018*k
		tilt+=sin(now*43)*.01*k
	if deny>0:
		# Right glove raised high, waved side to side like a wagging finger; the left hangs easy.
		var k=curve(deny)
		var base_h=profile.head_height-1.97
		var wag=sin(now*7.5)
		var up=xyz(pos+dir*.32-dir.orthogonal()*(.42+.2*wag),2.35*profile.stature+base_h-.04*absf(wag))
		fists[1]=fists[1].lerp(up,k)
		fists[0]=fists[0].lerp(xyz(pos+dir*(profile.body_radius+.18)+dir.orthogonal()*.28,1.12*profile.stature+base_h),k*.8)
	if victory>0:
		# The right glove thrust up high and pumped; the left out in front, shaking with joy.
		var k=curve(victory)
		var base_h=profile.head_height-1.97
		var wave=sin(now*5.5)
		fists[1]=fists[1].lerp(xyz(pos+dir*.3-dir.orthogonal()*(.45+.2*wave),2.45*profile.stature+base_h-.05*absf(wave)),k)
		fists[0]=fists[0].lerp(xyz(pos+dir*(profile.body_radius+.22)+dir.orthogonal()*.3,1.3*profile.stature+base_h+.05*sin(now*9+1.3)),k*.8)
	if bow_w>0:
		# Arms hang down by his sides as he bows.
		var k=curve(bow_w)
		head+=xyz(dir*.2,-.3)*k
		for i in 2: fists[i]=fists[i].lerp(xyz(pos+dir*(.3+.35*k)-dir.orthogonal()*(2*i-1)*.42,.95*profile.stature+profile.head_height-1.97-.15*k),k)
	if sick>0:
		# Legs wide, one glove propped on the rope beside him, the other on his knee;
		# the head drops further at each heave.
		var k=curve(sick)
		var base_h=profile.head_height-1.97
		var free=1-rope_hand if rope_hand>=0 else 1
		if rope_hand>=0: fists[rope_hand]=fists[rope_hand].lerp(rope_rest+Vector3(0,.012*sin(now*2.3),0),k)
		var knee_side=-dir.orthogonal()*(2*free-1)
		fists[free]=fists[free].lerp(xyz(pos+dir*.3+knee_side*.24,.62*profile.stature+base_h+.04*retch),k)
		head+=xyz(dir*(.2+.05*retch),-.33-.07*retch+.008*retch*sin(now*8.5))*k
	if wipe>0:
		# Back up straight, the right glove drawn across his mouth from one side to the other.
		var across=-dir.orthogonal()
		var mouth=head+xyz(dir*.24,-.1)
		fists[1]=fists[1].lerp(mouth+xyz(across*lerpf(.3,-.26,curve(wipe)),.02*sin(PI*wipe)),sin(PI*wipe))
	if held_up>0:
		# The referee has his glove and holds it high: the winner.
		var k=curve(held_up)
		var i=1 if held_side>0 else 0
		fists[i]=fists[i].lerp(xyz(pos+dir*.08-dir.orthogonal()*held_side*(.4 if wig_lost or profile.model_index!=1 else .58),2.38*profile.stature+profile.head_height-1.97),k)
	if defeat>0:
		# Down on one knee, head hanging: one glove propped on the canvas, the other resting on the knee.
		var kn=curve(defeat)
		fists[0]=fists[0].lerp(xyz(pos+dir*.55-dir.orthogonal()*.32,profile.glove_radius+.03),kn)
		fists[1]=fists[1].lerp(xyz(pos+dir*.45+dir.orthogonal()*.2,.6),kn)
		head+=xyz(dir*.14,-.34)*kn
	if stagger>0 and stagger_kind==0 and kneel>0:
		# Down on one knee, head bowed: one glove held straight out in front, the other on the knee.
		var kn=curve(kneel)
		# The outstretched glove sways a little and trembles: holding him off while he gets his breath.
		var held=xyz(pos+dir*(.9+.04*sin(now*3.1))-dir.orthogonal()*.1,profile.stature+profile.head_height-1.97-.3+.04*sin(now*2.3)+.012*sin(now*23))
		fists[0]=fists[0].lerp(held,kn)
		fists[1]=fists[1].lerp(xyz(pos+dir*.45+dir.orthogonal()*.2,.6),kn)
		head+=xyz(dir*.1,-.28)*kn
	if spin_active and spin_turn_started:
		var spin_spread=curve(spin_elapsed/.09)*(1-curve((spin_elapsed-(SPIN_DURATION-.1))/.1))
		fists[0]=fists[0].lerp(xyz(pos+dir*.06-dir.orthogonal()*.76,1.52),spin_spread)
		fists[1]=fists[1].lerp(xyz(pos+dir*.06+dir.orthogonal()*.76,1.52),spin_spread)
	if hang_w>0:
		var shake=sin(now*17.0+id)*.055*hang_w
		head+=xyz(rope_n*.27*hang_w+rope_n.orthogonal()*shake,-.17*hang_w+.035*sin(now*8.0)*hang_w)
		for i in 2: fists[i]=fists[i].lerp(xyz(rope_grip(2*i-1),RIG_HEIGHT+.05),curve(hang_w))
	if whirl_grab>0: fists[1-whirl_hand]=fists[1-whirl_hand].lerp(whirl_hold,curve(whirl_grab))
	if whirl_wind>0:
		# A windmill on the straight arm: the glove swings round the shoulder at full arm's length
		# (shoulder to glove 1.2 m keeps the doll's arm straight), in an upright circle turned a
		# little outward so it passes beside the man he holds.
		var arm_side=-dir.orthogonal() if whirl_hand==1 else dir.orthogonal()
		var shoulder=xyz(pos+arm_side*.418,y+.56)
		var ahead=dir*cos(.42)+arm_side*sin(.42)
		var g=shoulder+(xyz(ahead,0)*cos(whirl_angle)+Vector3.UP*sin(whirl_angle))*1.18
		g.y=maxf(g.y,profile.glove_radius+.08)
		fists[whirl_hand]=fists[whirl_hand].lerp(g,curve(whirl_wind))
	if sit>0:
		# Arms hanging, the gloves lying on his outstretched legs.
		var k=curve(sit)
		var across=sit_n.orthogonal()
		for i in 2: fists[i]=fists[i].lerp(xyz(pos-sit_n*.66+across*(2*i-1)*.4,.27+.015*sin(now*1.3+i)),k)
	if climb>0:
		# Reaching back for the ropes either side and hauling himself up on them.
		var hold=curve(climb/.12)*(1-curve((climb-.86)/.14))
		var across=sit_n.orthogonal()
		var ax=0 if absf(sit_n.x)>.5 else 1
		var grip_h=lerpf(ROPE_LOW+ROPE_STEP,ROPE_LOW+2*ROPE_STEP,curve(climb))+ROPE_RADIUS+.2
		for i in 2:
			var p=pos+across*(2*i-1)*.55
			p[ax]=ROPE[ax]*signf(sit_n[ax])-sit_n[ax]*.06
			fists[i]=fists[i].lerp(xyz(p,grip_h),hold)
	clamp_gloves_to_ropes()

func clamp_gloves_to_ropes():
	rope_push=[0.0,0.0,0.0,0.0]
	rope_at=[0.0,0.0,0.0,0.0]
	if hp<=0 or over or rope_down or hang_w>.65: return
	for i in 2:
		var glove:Vector3=fists[i]
		for axis in 2:
			# Ring coordinates are (x,z). The glove's y is its height.
			var component=Vector3.AXIS_X if axis==0 else Vector3.AXIS_Z
			var margin=ROPE[axis]-profile.glove_radius-ROPE_RADIUS
			var side=signf(glove[component])
			var contact=absf(glove[component])>=ROPE[axis]-profile.glove_radius-.045
			if not contact: continue
			var rope_id=clampi(roundi((glove.y-ROPE_LOW)/ROPE_STEP),0,3)
			var rope_height=ROPE_LOW+rope_id*ROPE_STEP
			if absf(glove.y-rope_height)>profile.glove_radius+ROPE_RADIUS: continue
			var id=axis*2+(1 if side>0 else 0)
			var activity=ext if attack>=0 else .18
			rope_push[id]=maxf(rope_push[id],.28+.72*activity)
			rope_at[id]=glove.z if axis==0 else -glove.x
			glove[component]=clampf(glove[component],-margin,margin)
		fists[i]=glove

# Where a glove rests on the rope while hanging: either side of him along the rope line.
func rope_grip(s):
	var along=rope_n.orthogonal()*s*.8
	var p=pos+along
	var ax=0 if absf(rope_n.x)>.5 else 1
	p[ax]=ROPE[ax]*signf(rope_n[ax])
	return p

# Only the fighter's centre is held inside LIMIT; leaning back or slipping toward the ropes
# could still carry the upper body through them. Scale both down to the room that is left.
func keep_inside_ropes():
	if hp<=0: return
	var offset=dir*bend+Vector2(sin(slip.x),sin(slip.y))*1.16
	var scale_by=1.0
	for i in 2:
		var outward=offset[i]*signf(pos[i])
		if outward<=0: continue
		var room=maxf(0,ROPE[i]-profile.head_radius-.06-absf(pos[i]))
		scale_by=minf(scale_by,room/outward)
	if scale_by<1:
		bend*=scale_by
		slip*=scale_by

func belt_height(b): return b.y+.04   # just above the white belt plate

func check_contact(b):
	if b.stagger>0 and b.stagger_kind==0: return {}
	if foul_aim and attack>=0 and contact<0 and t>=START[attack] and t<=LAND[attack]+.017:
		var fist=fists[mini(1,attack)]
		var belt=xyz(b.pos,belt_height(b))
		var flat=Vector2(fist.x,fist.z).distance_to(b.pos)
		if fist.y<belt.y+.4 and flat<=profile.glove_radius+b.profile.body_radius+.1:
			contact=t
			return {hand=attack,block=false,flank=false,counter=false,zone="belt",zone_scale=1.0,point=fist}
	if attack<0 or contact>=0 or t<START[attack] or t>LAND[attack]+.017: return {}
	var p=fists[mini(1,attack)]
	var alignment=(pos-b.pos).normalized().dot(b.dir)
	var around=attack==1 and alignment<.82
	# Crossing between the two guard heights leaves a brief opening. A body
	# guard never absorbs the early, rising part of a punch aimed at the head.
	var covered=b.low_guard>.68 if low_attack else b.low_guard<.32
	var block=covered and b.guard>.67 and not b.broken and not around and alignment>.32 and minf(p.distance_to(b.fists[0]),p.distance_to(b.fists[1]))<profile.glove_radius+b.profile.glove_radius-.01
	if attack==2 and not low_attack and p.y<b.head.y-.41: return {}
	var head_dist=p.distance_to(b.head)
	var torso_dist=p.distance_to(b.torso)
	var head_hit=head_dist<=profile.glove_radius+b.profile.head_radius and not low_attack
	var torso_hit=torso_dist<=profile.glove_radius+b.profile.torso_radius
	if not block and not head_hit and not torso_hit: return {}
	if (block and low_attack) or (not block and torso_hit and (not head_hit or torso_dist<head_dist)):
		var body_scale=clampf(1.0-absf(p.y-b.torso.y)/maxf(.1,profile.glove_radius+b.profile.torso_radius),.45,1.0)
		contact=t
		return {hand=attack,block=block,flank=around,counter=b.attack>=0 and b.contact<0,zone="body",zone_scale=body_scale,point=p}
	contact=t
	var head_scale=clampf(1.0-head_dist/maxf(.1,profile.glove_radius+b.profile.head_radius),.45,1.0)
	return {hand=attack,block=block,flank=around,counter=b.attack>=0 and b.contact<0,zone="head",zone_scale=head_scale,point=p}

func resolve(b,c,now,emit):
	var previous_hp=b.hp
	# A body shot that ended up on the belt plate: a low blow.
	if c.zone=="belt":
		if b.hp>0 and not b.floored:
			# With the right it hurts a lot more.
			b.foul_hard=c.hand>=1
			b.hp=maxf(1,b.hp-(5.0 if b.foul_hard else 2.0))
			b.pain=now
			b.cancel_hands()
			emit.call("foul",b,true)
			return
	var h=c.hand
	var hard=h!=0
	var parry=c.block and b.held<.21
	var stamina_impact=.52+.68*pow(sat(fatigue/100.0),1.45)
	var charged=charged_attack and h==1
	var lunge=lunging and h==1 and not charged
	var charged_forward=charged and charged_forward_attack
	var precision=.78+.22*c.zone_scale
	var impulse=(.88 if c.block else minf(5.2,[2.17,3.5,2.45][h]*stamina_impact*profile.power*precision*(1.34 if charged else 1.0)))*clampf(1+.058*(vel-b.vel).dot(dir),.8,1.26)
	var power=POWER[h]*profile.power
	if lunge: power*=LUNGE_DAMAGE
	if charged: power*=2.5
	b.last_contact=c.get("point",b.head)
	b.impact=stamina_impact*profile.power*c.zone_scale*(1.55 if charged else 1.0)
	var guard_hand=0 if b.last_contact.distance_squared_to(b.fists[0])<b.last_contact.distance_squared_to(b.fists[1]) else 1
	var target=b.fists[guard_hand] if c.block else (b.head if c.zone=="head" else b.torso)
	var axis=b.last_contact.direction_to(target)
	if axis.is_zero_approx(): axis=xyz(dir,0)
	var depth=clampf(.012+.026*b.impact*(1.0 if hard else .65),.012,.052)
	compress_pad(mini(1,h),axis,depth*(.8 if c.block else 1.0),now)
	if c.block: b.compress_pad(guard_hand,-axis,depth*.62,now)
	if c.block:
		if charged:
			# The super hook hammers through the guard: a third of its damage and a big
			# bite out of stamina, parried or not.
			b.hp=maxf(1,b.hp-lerpf(10.0,20.0,sat((profile.power-.82)/.48))*(.36 if charged_forward else .3))
			b.energy=maxf(0,b.energy-25)
			b.pain=now
			# The blow still comes through the gloves: rocked back a step, arms shaking.
			b.tremor=.55
			b.lean_v+=3.2
			b.tilt_v+=2.4*signf(combat_rng.randf()-.5)
			b.vel+=dir*2.1   # shoved back a step
		elif not parry and b.hp>1:
			b.hp=maxf(1,b.hp-power*.07)
			b.pain=now
		b.energy=maxf(0,b.energy-(2 if parry else (8 if hard else 4)))
		b.regen=.32
		if not b.energy:
			b.guard=0
			b.broken=.92
			b.stun=.43
		chain=[]
		combo=0
		b.jabbed=0   # a blocked one breaks the run
		b.supered=0
		if parry:
			stun=.235
			vel-=dir*.68
		emit.call("block",b,parry)
	else:
		# Lefts landing on him one after another, with no answer: seven in a row and he is sick.
		# Or two super hooks landed on him in a row.
		jabbed=0
		supered=0
		if charged:
			b.supered+=1
			b.jabbed=0
		else:
			b.supered=0
			if h==0: b.jabbed=b.jabbed+1 if now-b.jabbed_at<1.6 else 1
			else: b.jabbed=0
		b.jabbed_at=now
		if b.jabbed>=7 or b.supered>=2:
			b.jabbed=0
			b.supered=0
			emit.call("sick",b,true)
		chain=chain+[h] if now-last_hit<CHAIN_GAP else [h]
		combo=chain.size()
		combo_name=""
		if combo>=3: combo_name=COMBOS.get(",".join(chain.slice(-3).map(func(x): return str(x))),"")
		if combo>=2 and not combo_name: combo_name=COMBOS.get(",".join(chain.slice(-2).map(func(x): return str(x))),"")
		# Every clean hit in a chain lands a little harder; a named combination adds more.
		var staggers=false
		var special=combo>=3 and chain.slice(-3)==profile.signature().hands and not charged
		if special:
			combo_name=profile.signature().title.to_upper()
			# Every landed signature combo: the chef peeks in. Twice in a row (within 8 s, untouched
			# in between): the victim also goes down on a knee or hangs on the ropes.
			sig_streak=sig_streak+1 if now-sig_last<8.0 else 1
			sig_last=now
			emit.call("cameo",self,true)
			if sig_streak>=2:
				sig_streak=0
				staggers=true
		combo_bonus=(1+.06*mini(combo-1,5))*(1.25 if special else (1.1 if combo_name else 1.0))
		power*=(1+drive)*(1.18 if c.counter else 1.0)*(1.14 if c.flank else 1.0)*(.82+.18*sat(fatigue/50))*combo_bonus
		# No two punches land the same: a glancing one takes less, a flush one more.
		power*=c.zone_scale*combat_rng.randf_range(.92,1.08)
		power*=stamina_impact
		if charged:
			# Super hook: a fixed blow by the fighter's strength, 20 for shawarma, 22 for corn
			# down to half of that for the weakest (.82).
			power=profile.super_hook_damage()
			if charged_forward: power*=1.25
		# Only a right hook or an uppercut can put a man down: the jab leaves him on 1 at worst.
		if hard and fatigue>=50.0:
			b.hp=maxf(0,b.hp-power)
		else:
			b.hp=maxf(b.hp-power,1.0)
		b.pain=now
		b.chain=[]
		b.sig_streak=0
		b.combo=0
		var full_charge=charged and charge_start_energy>=96.0 and fatigue>=85.0
		var direct_ko = hard and c.zone=="head" and h>=1 and (fatigue>=95.0 or full_charge) and c.zone_scale>=.88 and b.knockdowns==0 and power>=8.5 and combat_rng.randf() < (.55 if charged else .24)
		if direct_ko:
			b.hp=0.0
			b.launch(dir,power,h)
		elif not b.hp:
			# Two knockdowns already: the third one stays down.
			if b.knockdowns>=2: b.launch(dir,power,h)
			else: b.knock_down(dir,h,impulse,c.zone=="head")
		b.hit=.17
		if charged: b.super_hit_time=now
		if c.zone=="head" and b.hp>0 and not b.floored and not direct_ko:
			b.head_rock+=2.6 if charged else (1.0 if hard else .55)
			if charged: b.super_times.append(now)
			b.super_times=b.super_times.filter(func(x): return now-x<12.0)
			# Two supers straight after each other make him sick instead (see below).
			if b.knockdowns<2 and (b.head_rock>=ROCK_DOWN or (b.super_times.size()>=2 and not (charged and b.supered>=1))):
				b.head_rock=0.0
				b.super_times=[]
				b.knock_down(dir,maxi(h,1),impulse,true)
		b.received+=1
		wrap_hits[mini(1,h)]+=2 if charged else 1
		if charged and b.profile.model_index==1 and not b.wig_lost:
			b.wig_lost=true
			b.wig_gone=false
			b.wig_pick=-1.0
			# Kicked up and off to the side, but always onto open canvas well inside the ropes
			# and clear of both fighters: only a shove later can put it out of the ring.
			var lateral=b.dir.orthogonal()
			if lateral.dot(b.pos)>0: lateral=-lateral
			var edge=LIMIT-Vector2(WIG_R+.75,WIG_R+.45)
			var best=Vector2.ZERO
			var best_room=-INF
			for k in 8:
				var side=lateral if k<4 else -lateral
				var reach=[1.55,1.15,.8,1.9][k%4]
				var spot=(b.pos-b.dir*1.2+side*reach).clamp(-edge,edge)
				var room=minf(spot.distance_to(b.pos)-b.profile.body_radius,spot.distance_to(pos)-profile.body_radius)-WIG_R
				if room>.35:
					best=spot
					break
				if room>best_room:
					best_room=room
					best=spot
			b.wig_pos=best
			b.wig_vel=Vector2.ZERO
			b.wig_land=now+1.23
		b.damage[int(hard)]+=1.32 if hard else 1.0
		b.stun=.233 if hard else .142
		b.hurt=now
		b.strike=h
		b.flank=c.flank
		if c.zone=="body":
			# Body shots wear down the opponent's gas tank even when their raw damage is modest.
			b.energy=maxf(0,b.energy-7.0*c.zone_scale)
			b.regen=maxf(b.regen,.58)
		b.tilt_v=[-2.65,5.8,.7][h]*(1.0+minf(.75,b.impact*.45))
		if h==2 and b.hp>0: b.lean_v+=minf(1.4,b.impact*.8)
		if b.hp>0 and not b.rocked and previous_hp>ROCK_HP and b.hp<=ROCK_HP:
			b.start_rock()
		elif b.hp>0 and not b.rock_left and not b.hang and not b.hang_cool and b.against_rope(dir):
			b.hang=HANG
			b.hang_cool=HANG+HANG_REST
			b.daze=0
			emit.call("rope",b,true)
		elif hard and b.hp>0 and not b.rock_left:
			b.daze=DAZE
			b.vel+=dir*.5
		b.attack=-1
		b.lunging=false
		b.spin_active=false
		b.spin_turn_started=false
		b.charged_attack=false
		# Caught while loading up: the charge is gone and the wasted effort costs him stamina.
		if b.charging_right or b.queued_charge:
			b.energy=maxf(0,b.energy-15)
			b.charge_broken=b.charging_right
			emit.call("charge_lost",b,true)
			b.charge_w=0.0
			b.charge_time=0.0
		b.charging_right=false
		b.queued_charge=false
		last_hit=now
		score+=power
		if staggers and b.hp>0 and not b.floored: b.start_stagger(dir,emit)
		emit.call("hit",b,hard)
		if charged: charge_w=0.0
	if c.block and not b.rocked and previous_hp>ROCK_HP and b.hp>0 and b.hp<=ROCK_HP:
		b.start_rock()
	b.energy=minf(b.energy,b.energy_limit())
	lean_recoil(b,impulse,h,c.block)
	if lunge and not c.block and b.hp>0 and not b.floored and b.rock_left<=0 and b.hang<=0 and b.stagger<=0:
		b.start_rock(dir)
	if charged and not c.block:
		# The super hook whips his head round and throws him off his feet a step.
		b.tilt_v*=2.3
		b.lean_v+=4.5
		if charged_forward and b.hp>0 and not b.floored:
			b.rock_left=0.0
			b.lost=0.0
			b.rope_drive=dir.normalized()
			b.rope_drive_timer=1.0
			# Feet skid under him: friction bleeds the speed off (about 6 m/s² while stunned).
			# Launch fast enough to reach the ropes still moving ~2.5 m/s: v0² = v1² + 2·a·d.
			var reach=INF
			for i in 2:
				if absf(b.rope_drive[i])>.05:
					reach=minf(reach,((LIMIT[i]-.3)*signf(b.rope_drive[i])-b.pos[i])/b.rope_drive[i])
			reach=clampf(reach,0.0,8.0)
			var v0=minf(11.0,sqrt(3.2*3.2+2.0*8.0*reach))
			b.vel=b.rope_drive*v0
			b.rope_spring=-1.0
			b.rope_drive_timer=(v0-3.2)/8.0+.5
			b.stun=maxf(b.stun,b.rope_drive_timer)
			b.daze=0.0
			b.cancel_hands()
			b.guard=0.0
		elif b.hp>0 and b.rock_left<=0:
			b.vel+=dir*2.2+dir.orthogonal()*1.2
		if b.hp>0 and not b.floored and not charged_forward:
			b.lost=1.0
			b.lost_kind=combat_rng.randi()%3
			b.cancel_hands()
			b.guard=0

# Driven into the ropes: close to a rope line and pushed toward it.
func against_rope(push):
	for i in 2:
		if absf(pos[i])>LIMIT[i]-.3 and push[i]*signf(pos[i])>.4:
			rope_n=Vector2.ZERO
			rope_n[i]=signf(pos[i])
			return true
	return false

func knock_down(push,hand=0,hit_force=0.0,head_hit=false):
	floored=true
	face_down=false
	# A clean, heavy head shot takes him off his feet; a softer knockdown folds to one knee.
	knockdown_fall=head_hit and hand>0 and hit_force>=3.25
	fall_pose=0.0
	recovery=0.0
	knockdowns+=1
	kneel=0.0
	fall_dir=push
	begin_fall(push,false)
	attack=-1
	guard=0
	hang=0
	daze=0
	vertical=0.0
	down=0.0
	landed=false

# Back on his feet after a knockdown.
func get_up():
	exhaustion=0.0
	lost=0.0
	rope_drive=Vector2.ZERO
	rope_drive_timer=0.0
	rope_spring=-1.0
	rope_press=0.0
	slow_hang_exit=false
	if rope_down:
		var stride=dir*.292+dir.orthogonal()*.2
		feet=[xyz(pos-stride,0),xyz(pos+stride,0)]
	rope_down=false
	rope_load=0.0
	hang_w=0
	floored=false
	rocked=false
	rock_turn=0
	down=0
	land_time=-1
	landed=false
	fall_dir=Vector2.ZERO
	fall_nudge=Vector2.ZERO
	stun=0
	lean=0
	tilt=0
	lean_v=0
	tilt_v=0
	slip=Vector2.ZERO
	knockdown_fall=false
	fall_pose=0.0
	recovery=0.0
	hp=maxf(hp,RISE_HP[mini(knockdowns,2)-1])
	energy=clampf(energy,60,energy_limit())
	vel=Vector2.ZERO

func lean_recoil(b,impulse,h,block):
	b.lean_v+=impulse*(2.18 if h==2 else 1.42)
	if b.hp<=0 or b.rock_left>0:
		b.vel=Vector2.ZERO
	else:
		b.vel+=dir*impulse+dir.orthogonal()*(impulse*.44 if h==1 and not block else 0.0)
	vel-=dir*.33

func begin_fall(axis,ko):
	cancel_hands()
	rope_drive=Vector2.ZERO
	rope_drive_timer=0.0
	rope_spring=-1.0
	rope_press=0.0
	rock_left=0
	hang=0
	daze=0
	clinch_t=-1
	vel=Vector2.ZERO
	# Keep the front heel planted while the trailing leg unfolds.
	support=0 if feet[1].y>feet[0].y+.01 else 1
	active=-1
	# A rope behind the shoulders can catch both arms before the hips drop.
	var best_rope=0.0
	for i in 2:
		var normal=Vector2.ZERO
		normal[i]=signf(pos[i])
		var gap=ROPE[i]-absf(pos[i])
		var alignment=-dir.dot(normal)
		if gap<1.12 and alignment>.51 and axis.dot(normal)>.18 and alignment/gap>best_rope:
			best_rope=alignment/gap
			rope_n=normal
	if best_rope>0:
		rope_down=true
		knockdown_fall=true
		fall_dir=rope_n
		fall_length=.72 if ko else .85
		hang_w=0
		return
	if not ko and not knockdown_fall:
		fall_dir=axis
		return
	# Resolve the small recoil before choosing a landing corridor. Feet stay planted.
	var distance=clampf((.048+.036*impact)/relative_mass(),.045,.10) if ko else 0.0
	fall_nudge=(pos+axis.normalized()*distance).clamp(-LIMIT,LIMIT)-pos
	fall_speed=(1.22 if ko else .78)+minf(.50,impact*.29)/relative_mass()
	# Choose a clear landing corridor once, including headgear and shoulder width.
	var best=-INF
	for n in 64:
		var v=Vector2.from_angle(n*TAU/64)
		var edge=(pos+fall_nudge+v*2.28).abs()+v.orthogonal().abs()*.49
		var excess=(edge-ROPE+Vector2.ONE*.11).max(Vector2.ZERO)
		var rank=v.dot(axis)-100*excess.length()
		if rank>best:
			best=rank
			fall_dir=v

func launch(axis,_power,_h):
	knockdown_fall=true
	face_down=false
	begin_fall(axis,true)

func settle(dt,emit):
	down+=dt
	if rope_down:
		var u=sat(down/fall_length)
		rope_load=curve((u-.12)/.35)
		if u>=.47 and not landed:
			landed=true
			land_time=down
			emit.call("rope",self,true)
		return
	if landed: return
	if down<.16+dt:
		var before=1-sat((down-dt)/.16)
		var after=1-sat(down/.16)
		pos+=fall_nudge*(before*before-after*after)
	# Inverted pendulum, I/m = r? + k?. The pivot switches from heels to hips.
	var hips=fall_pose>=.54
	var r=.69 if hips else 1.14
	var k=.43 if hips else .59
	# The centre of mass starts behind the supporting heel as the knees give way.
	var offset=(.17 if floored else .24)*(1-curve(fall_pose/.54))
	var gravity=9.81*r*sin(fall_pose*PI*.5+offset)/(r*r+k*k)
	fall_speed+=gravity*dt
	var angle=fall_pose*PI*.5+fall_speed*dt
	fall_pose=sat(angle/(PI*.5))
	if not hips and fall_pose>=.54:
		fall_speed*=.98
		emit.call("hips",self,false)
	if fall_pose>=1:
		landed=true
		land_time=down
		landing_energy=clampf(relative_mass()*pow(fall_speed/4.15,2),.55,1.65)
		fall_speed=0
		emit.call("land",self,false)

func countout_fall():
	if knockdown_fall:
		floored=false
		return
	# Losing balance after the count: knees release, then chest and limbs follow
	# the remaining shove into a low, face-down canvas impact.
	floored=false
	# Keep the counted-out fighter's kneeling support pose as the chest starts to tip.
	kneel=1.0
	face_down=true
	knockdown_fall=false
	fall_pose=0.0
	recovery=0.0
	over=false
	landed=false
	cleared=false
	down=0.0
	lift=0.0
	vertical=.52
	vel=fall_dir.normalized()*.58
	spin=1
	twist=0.0
	land_time=-1.0

func fly(emit):
	if knockdown_fall:
		settle(DT,emit)
		if landed and not rope_down and not floored:
			for j in 2:
				var last_contact_time=land_time+heel_impact_delay+heel_speed(j)*(1.0+sqrt(.5))/4.905
				if shoe_release[j]<0 and down-DT<last_contact_time and down>=last_contact_time:
					shoe_release[j]=last_contact_time
		return
	down+=DT
	if over:
		var drag=7.4 if landed else .15
		var decay=exp(-drag*DT)
		pos+=vel*((1-decay)/drag)
		vel*=decay
		lift+=vertical*DT-4.905*DT*DT
		vertical-=9.81*DT
		if not cleared and (absf(pos.x)>=4.66 or absf(pos.y)>=2.57):
			cleared=true
			emit.call("clear",self,true)
		if lift<=-.66:
			if not landed:
				emit.call("land",self,true)
				land_time=down
			landed=true
			lift=-.66
			vertical=-vertical*.24 if vertical<-.9 else 0.0
		return
	vertical-=11.4*DT
	lift+=vertical*DT
	if lift<0:
		if not landed:
			if vertical< -2: emit.call("land",self,false)
			land_time=down
		landed=true
		lift=0
		vertical=-.22*vertical if vertical< -1 else 0.0
	pos+=vel*DT
	for i in 2:
		if absf(pos[i])>LIMIT[i]:
			pos[i]=signf(pos[i])*LIMIT[i]
			vel[i]*=-.36
	vel*=exp(-DT*(2.55 if lift>0 else 9.0))
	if down<.4:
		var best=-INF
		var prev=fall_dir
		for n in 72:
			var v=Vector2.from_angle(n*PI/36)
			var excess=((pos+v*1.92).abs()-Vector2(4.21,2.11)).max(Vector2.ZERO)
			var rank=v.dot(launch_dir)-4*(excess.x+excess.y)+(.42*v.dot(prev) if down>DT else 0.0)
			if rank>best:
				best=rank
				fall_dir=v
