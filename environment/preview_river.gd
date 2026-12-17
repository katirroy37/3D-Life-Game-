extends SceneTree
func _initialize():run.call_deferred()
func run():
	var game=load("res://environment/VillageEnvironment.tscn").instantiate();root.add_child(game)
	game.set_physics_process(false)
	for view in ["RiverOverview","WholeMap"]:
		game.show_view(view)
		for i in 20:await process_frame
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("C:/3d game/3DLife Game/Environment/"+view+".png")
	game.go_to_bridge()
	for i in 20:await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("C:/3d game/3DLife Game/Environment/BridgeWalk.png")
	game.queue_free();await process_frame;quit()
