extends RefCounted

# Decisions use only the last observed position and action, never the player's inputs.
const THINK=[.38,.21,.115]
const PRESS=[.46,.76,.93]
const DEFEND=[.22,.55,.84]
const PACE=[.58,.78,1.0]
var level=1
var rng=RandomNumberGenerator.new()
var decision=0.0
var cooldown=0.0
var movement=Vector2.ZERO
var blocking=false
var side=1
var circle_until=0.0
var combo=0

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

func sample(game):
	var hand=-1
	if game.phase!="fight": return {move=Vector2.ZERO,hand=-1,block=false}
	var me=game.pair[1]
	var foe=game.pair[0]
	var dt=game.DT
	decision-=dt
	cooldown-=dt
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
		elif me.energy<13 or (me.energy<24 and cooldown>0):
			movement=across if edge else -axis
			blocking=threat and me.energy>8
			combo=0
		elif me.attack<0 and (threat or (approach and dist<2.18 and rng.randf()<.4)) and rng.randf()<DEFEND[level]:
			blocking=true
			if level and rng.randf()<.58: movement=across if edge else -axis
		elif dist>2.04 or me.dir.dot(axis)<.72:
			movement=axis+across*(.16*level if dist>2.7 else .03)
		elif foe.guard>.6 and level>0 and foe.dir.dot(-axis)>.81 and me.energy>=22 and rng.randf()<.84:
			movement=across+axis*.38
		elif me.attack<0 and cooldown<=0 and rng.randf()<PRESS[level]:
			var close=dist<1.73
			var flank=foe.dir.dot(-axis)<.82
			var roll=rng.randf()
			if close and me.energy>=25 and roll<.33 and not flank: hand=2
			elif me.energy>=22 and (flank or roll<.63): hand=1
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