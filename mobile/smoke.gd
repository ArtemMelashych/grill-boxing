extends SceneTree
func _initialize():
	run.call_deferred()

func shot(key):
	for j in 4: await process_frame
	await RenderingServer.frame_post_draw
	var img=root.get_texture().get_image()
	print(key," ",img.get_size()," ",Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	img.save_jpg("res://build/"+key+".jpg",.92)

func run():
	var app=load("res://main.tscn").instantiate()
	root.add_child(app)
	await shot("menu")
	app.game.choose(0,2)
	app.game.choose(1,0)
	app.action("next")
	await shot("opponent")
	app.action("next")
	await shot("difficulty")
	app.action("start")
	app.game.phase="fight"
	app.game.pop=""
	app.game.pair[0].pos.x=-.87
	app.game.pair[1].pos.x=.87
	app.pad.punch=1
	await create_timer(.26).timeout
	await shot("fight")
	app.arena.quality(true)
	await shot("low")
	app.set_physics_process(false)
	app.game.pair[1].hp=1
	app.game.pair[1].energy=app.game.pair[1].energy_limit()
	app.update_vision(1.0)
	assert(not app.vision.visible)
	for hp in [3,2,1]:
		var player=app.game.pair[0]
		player.hp=hp
		player.energy=player.energy_limit()
		app.update_vision(1.0)
		assert(app.vision.visible and app.vision_strength==app.VISION_LEVELS[hp])
		await shot("vision%d"%hp)
	app.action("pause")
	assert(not app.vision.visible)
	await shot("paused")
	app.action("pause")
	app.update_vision(1.0)
	assert(app.vision.visible)
	app.game.pair[0].hp=3.01
	app.update_vision(1.0)
	assert(not app.vision.visible)
	app.game.finish(0,true)
	await shot("result")
	for p in app.sound.get_children(): p.stop()
	app.sound.on=false
	await create_timer(.15).timeout
	app.queue_free()
	await process_frame
	quit()
