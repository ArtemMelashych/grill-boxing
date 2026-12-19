extends RefCounted

# Decisions use only the last observed position and action, never the player's inputs.
const THINK=[.38,.21,.115]
const PRESS=[.46,.76,.93]
const DEFEND=[.22,.55,.84]
const PACE=[.58,.78,1.0]
# Whiff punish: chance to counter a missed punch and how long the bot needs to notice it.
const PUNISH=[.2,.55,.9]
const REACT=[.3,.17,.09]
# Chance to follow a landed punch with the next one of a combination.
const FOLLOW=[.15,.45,.72]
const Boxer=preload("res://boxer.gd")
var level=1
var whiff_seen=-1.0
var whiff_try=false
var whiff_hand=0
var rng=RandomNumberGenerator.new()
var decision=0.0
var cooldown=0.0
var movement=Vector2.ZERO
var blocking=false
var side=1
var circle_until=0.0
var combo=0
var followed=false

func reset(difficulty,seed_value):
	level=clampi(difficulty,0,2)
	rng.seed=seed_value
	decision=.12
	cooldown=0.0
	movement=Vector2.ZERO
	blocking=false
	side=1
	circle_until=0.0
	combo=0
	whiff_seen=-1.0
	whiff_try=false
	whiff_hand=0

# A punch that passed its landing point without contact leaves the attacker open until it ends,
# and the guard needs a moment to come back up, so the bot keeps pressing briefly after that.
func punish(game,me,foe):
	var whiff=foe.attack>=0 and foe.contact<0 and foe.t>Boxer.LAND[foe.attack]+.017
	if whiff and whiff_seen<0:
		whiff_seen=game.now
		whiff_try=rng.randf()<PUNISH[level]
		whiff_hand=foe.attack
	if whiff_seen<0: return -1
	var age=game.now-whiff_seen
	# Give up once the window closes, the foe covers up, or swings again.
	if age>REACT[level]+.45 or foe.guard>.5 or (foe.attack>=0 and not whiff):
		whiff_seen=-1.0
		return -1
	if not whiff_try or age<REACT[level]: return -1
	if me.attack>=0 or me.stun or me.broken or me.guard>.2: return -1
	if me.energy<Boxer.COST[0]: return -1
	var dist=me.pos.distance_to(foe.pos)
	# Out of reach: step in while the attacker is still recovering.
	if dist>1.9: return -2
	# The quick jab beats the recovery; the slower hook only pays off up close after a big miss.
	var hand=1 if whiff_hand>0 and dist<1.6 and me.energy>=Boxer.COST[1] else 0
	whiff_try=false
	return hand

func sample(game):
	var hand=-1
	if game.phase!="fight": return {move=Vector2.ZERO,hand=-1,block=false}
	var me=game.pair[1]
	var foe=game.pair[0]
	var dt=game.DT
	decision-=dt
	cooldown-=dt
	if me.attack<0: followed=false
	elif me.contact>=0 and not followed and foe.hp>0:
		followed=true
		if rng.randf()<FOLLOW[level]:
			var close=me.pos.distance_to(foe.pos)<1.73
			var next_hand=-1
			match me.attack:
				0: next_hand=1 if rng.randf()<.6 and me.energy>=Boxer.COST[1]+4 else 0
				1: next_hand=2 if close and me.energy>=Boxer.COST[2]+4 else -1
			if next_hand>=0 and me.energy>=Boxer.COST[next_hand]:
				return {move=me.pos.direction_to(foe.pos)*.2,hand=next_hand,block=false}
	var counter=punish(game,me,foe)
	if counter==-2:
		return {move=me.pos.direction_to(foe.pos)*PACE[level],hand=-1,block=false}
	if counter>=0:
		hand=counter
		blocking=false
		movement=me.pos.direction_to(foe.pos)*.25*PACE[level]
		cooldown=maxf(cooldown,[1.0,.6,.4][level])
		decision=maxf(decision,.06)
		return {move=movement,hand=hand,block=false}
	if decision<=0:
		decision=THINK[level]*rng.randf_range(.8,1.24)
		var dist=me.pos.distance_to(foe.pos)
		var axis=me.pos.direction_to(foe.pos)
		var approach=axis.dot(foe.vel)<-.9
		var threat=foe.attack>=0 and foe.contact<0 and dist<2.52
		var edge=absf(me.pos.x)>3.55 or absf(me.pos.y)>1.55
		if game.now>=circle_until:
			side=1 if rng.randf()<.5 else -1
			circle_until=game.now+rng.randf_range(.48,1.27)
		var across=axis.orthogonal()*side
		if edge and across.dot(me.pos)>0:
			side=-side
			across=-across
		blocking=false
		movement=Vector2.ZERO
		if me.stun or me.broken:
			movement=-axis*.4
		elif me.energy<Boxer.COST[1]+3 or (me.energy<Boxer.COST[2]+4 and cooldown>0):
			movement=across if edge else -axis
			blocking=threat and me.energy>8
			combo=0
		elif me.attack<0 and (threat or (approach and dist<2.18 and rng.randf()<.4)) and rng.randf()<DEFEND[level]:
			blocking=true
			if level and rng.randf()<.58: movement=across if edge else -axis
		elif dist>2.04 or me.dir.dot(axis)<.72:
			movement=axis+across*(.16*level if dist>2.7 else .03)
		elif foe.guard>.6 and level>0 and foe.dir.dot(-axis)>.81 and me.energy>=Boxer.COST[1]+4 and rng.randf()<.84:
			movement=across+axis*.38
		elif me.attack<0 and cooldown<=0 and rng.randf()<PRESS[level]:
			var close=dist<1.73
			var flank=foe.dir.dot(-axis)<.82
			var roll=rng.randf()
			if close and me.energy>=Boxer.COST[2]+4 and roll<.33 and not flank: hand=2
			elif me.energy>=Boxer.COST[1]+4 and (flank or roll<.63): hand=1
			else: hand=0
			cooldown=[1.44,.81,.52][level]*rng.randf_range(.88,1.32)
			combo+=1
			if combo>level+1:
				cooldown+=.44
				combo=0
			movement=axis*.25
		elif me.attack<0:
			movement=across*.54 if edge or rng.randf()<.55 else -axis*.35
			blocking=dist<1.97 and rng.randf()<DEFEND[level]*.65
		if edge and movement.dot(me.pos)>0: movement=across
		movement=movement.limit_length()*PACE[level]
	return {move=movement,hand=hand,block=blocking}
