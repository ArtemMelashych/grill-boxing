extends RefCounted

# Ordered control batches, independent of display frequency. The host chooses
# the exact physics tick of each action. Cosmetic RNG never enters this stream.
const BATCH=2
const CHECKPOINT=60
const RESERVE=8
var target=RESERVE
var stable_ticks=0
var pace_tick=0
var pending=[]
var queue=[]
var received=0
var buffering=true
var stalls=0
var corrections=0
var drift_fields=0   # fields a checkpoint had to change: 0 while the guest stays in step
var fields={}

func command_row(c):
	return [c.move.x,c.move.y,c.hand,c.block,c.hold_right,c.release_right,c.low,
		c.double.x,c.double.y,c.spin.x,c.spin.y,c.groin,c.get("mash",false)]

func command(row):
	return {"move":Vector2(row[0],row[1]),"hand":int(row[2]),"block":row[3],
		"hold_right":row[4],"release_right":row[5],"low":row[6],"double":Vector2(row[7],row[8]),
		"spin":Vector2(row[9],row[10]),"groin":row[11],"mash":row[12]}

func host_step(game,network,player,remote):
	var row=[command_row(player),command_row(remote),game.referee_enabled]
	pending.append(row if pending.is_empty() or row!=pending[0] else null)
	game.tick([player,remote])
	if pending.size()<BATCH: return
	var packet={"type":"event","ticks":pending,"end":game.tick_id}
	if game.tick_id%CHECKPOINT==0:
		packet.checkpoint=Marshalls.raw_to_base64(var_to_bytes(checkpoint(game)))
	network._send(packet)
	pending=[]

# Only local script fields can be restored. Keep rendering caches, resources,
# signals and RNG objects on the device. Binary variants preserve doubles/INF.
func keys_for(obj):
	var script=obj.get_script()
	if not fields.has(script):
		var keys=[]
		for p in obj.get_property_list():
			if not (p.usage & PROPERTY_USAGE_SCRIPT_VARIABLE): continue
			if p.name in ["pair","roster","rng","combat_rng","profile","shoe_origin","rope_deflection","picks","id"]: continue
			keys.append(p.name)
		keys.sort()
		fields[script]=keys
	return fields[script]

func checkpoint(game):
	var rows=[game.rng.state]
	for obj in [game,game.pair[0],game.pair[1]]:
		var row=[]
		for key in keys_for(obj): row.append(obj.get(key))
		rows.append(row)
	return rows

func restore(game,encoded):
	var rows=bytes_to_var(Marshalls.base64_to_raw(encoded))
	if not rows is Array or rows.size()!=4 or not rows[0] is int: return false
	var objects=[game,game.pair[0],game.pair[1]]
	for i in 3:
		if not rows[i+1] is Array or rows[i+1].size()!=keys_for(objects[i]).size(): return false
	var phase=game.phase
	game.rng.state=rows[0]
	for i in 3:
		var obj=objects[i]
		var keys=keys_for(obj)
		for j in keys.size():
			var value=rows[i+1][j]
			if obj.get(keys[j])!=value:
				obj.set(keys[j],value)
				drift_fields+=1
	if phase!=game.phase: game.changed.emit()
	return true

func enqueue(packet):
	var ticks=packet.ticks
	if not ticks is Array or ticks.size()!=BATCH: return false
	if not packet.get("checkpoint","") is String: return false
	var last=int(packet.get("end",-1))
	if last<=received: return true
	if last!=received+BATCH: return false
	for i in BATCH:
		var row=ticks[0] if ticks[i]==null else ticks[i]
		if not row is Array or row.size()!=3 or not row[2] is bool: return false
		for j in 2:
			if not row[j] is Array or row[j].size()!=13: return false
			for k in [0,1,2,7,8,9,10]:
				if not (row[j][k] is float or row[j][k] is int): return false
			if row[j][2]<-1 or row[j][2]>2: return false
		queue.append([row,packet.get("checkpoint","") if i==BATCH-1 else ""])
	received=last
	return true

func guest_step(game):
	if queue.is_empty():
		if not buffering:
			stalls+=1
			target=mini(16,target+2)
			stable_ticks=0
		buffering=true
	if buffering and queue.size()<target: return true
	buffering=false
	# Following a background tab or a long network stall, jump to the last
	# complete checkpoint instead of playing seconds of stale hits and audio.
	if queue.size()>CHECKPOINT+target:
		for i in range(queue.size()-target-1,-1,-1):
			if queue[i][1]:
				if not restore(game,queue[i][1]): return false
				queue=queue.slice(i+1)
				corrections+=1
				break
	var steps=1
	# Add headroom when jitter consumes the reserve. Release it slowly on
	# a stable link, without skipping any of the authoritative commands.
	stable_ticks+=1
	pace_tick+=1
	if stable_ticks>=600:
		target=maxi(RESERVE,target-1)
		stable_ticks=0
	if queue.size()<target-BATCH and pace_tick%5==0: return true
	if queue.size()>target+BATCH+2 and pace_tick%6==0: steps=2
	for i in steps:
		var item=queue.pop_front()
		var row=item[0]
		game.referee_enabled=row[2]
		game.tick([command(row[0]),command(row[1])])
		if item[1] and not restore(game,item[1]): return false
	return true
