extends RefCounted

# Transport-independent input format. The simulation owns damage and scoring.
static func pack_input(tick,move,hand,block):
	return [tick,roundi(move.x*127),roundi(move.y*127),hand,int(block)]

static func unpack_input(packet,tick):
	if not packet is Array or packet.size()!=5: return {}
	for value in packet:
		if typeof(value)!=TYPE_INT: return {}
	if packet[0]!=tick or packet[1]<-127 or packet[1]>127 or packet[2]<-127 or packet[2]>127: return {}
	if packet[3]<-1 or packet[3]>2 or packet[4] not in [0,1]: return {}
	return {move=(Vector2(packet[1],packet[2])/127).limit_length(),hand=packet[3],block=bool(packet[4])}

var last=[-1,-1]
var pending=[{},{}]
var previous=[{},{}]
var misses=[0,0]

func accept(slot,packet,now):
	if slot not in [0,1] or not packet is Array or packet.size()!=5 or typeof(packet[0])!=TYPE_INT: return false
	var tick=packet[0]
	if tick<now or tick>now+24 or tick<=last[slot] or pending[slot].has(tick): return false
	var input=unpack_input(packet,tick)
	if not input: return false
	pending[slot][tick]=input
	return true

func take(slot,tick):
	for old in pending[slot].keys():
		if old<tick: pending[slot].erase(old)
	last[slot]=tick
	var input=pending[slot].get(tick,{})
	pending[slot].erase(tick)
	if input:
		previous[slot]=input
		misses[slot]=0
		return input
	misses[slot]+=1
	if misses[slot]<=12 and previous[slot]:
		return {move=previous[slot].move,hand=-1,block=previous[slot].block}
	return {move=Vector2.ZERO,hand=-1,block=false}