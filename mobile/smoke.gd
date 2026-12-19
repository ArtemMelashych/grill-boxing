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
	app.game.select=2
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
	for p in app.sound.get_children(): p.stop()
	app.sound.on=false
	await create_timer(.15).timeout
	app.queue_free()
	await process_frame
	quit()