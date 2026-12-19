extends RefCounted

var rig
var player
var profile
var state=""
func setup(scene,data):
	profile=data
	rig=data.model.instantiate()
	scene.add_child(rig)
	rig.scale=data.model_scale
	if not data.player_path.is_empty(): player=rig.get_node(data.player_path)
	if not data.skeleton_path.is_empty():
		var skeleton=rig.get_node(data.skeleton_path)
		for slot in data.accessories:
			var bone=data.bone_map.get(slot,slot)
			if skeleton.find_bone(bone)<0:
				push_warning("Missing bone "+bone)
				continue
			var socket=BoneAttachment3D.new()
			skeleton.add_child(socket)
			socket.bone_name=bone
			socket.add_child(data.accessories[slot].instantiate())

func update(a,paused):
	rig.position=a.xyz(a.pos,a.lift)
	rig.rotation.y=atan2(a.dir.x,a.dir.y)+profile.facing_offset
	if not player: return
	player.speed_scale=0.0 if paused else 1.0
	var clip="idle"
	if a.down: clip="ko"
	elif a.hit: clip="hurt"
	elif a.attack>=0: clip=["jab","hook","uppercut"][a.attack]
	elif a.guard>.2: clip="guard"
	elif a.gait>.2: clip="walk"
	var anim=profile.clips.get(clip,clip)
	if anim!=state and player.has_animation(anim):
		player.play(anim,.08)
		state=anim
	if a.attack>=0 and clip in ["jab","hook","uppercut"] and player.has_animation(anim):
		player.seek(player.current_animation_length*a.t/a.END[a.attack],true)