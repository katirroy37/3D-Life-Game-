extends SceneTree
func _initialize() -> void:
	run.call_deferred()
func run() -> void:
	var game=load("res://environment/VillageEnvironment.tscn").instantiate()
	root.add_child(game)
	game.get_node("WarmMorningSun").shadow_bias=.12
	game.get_node("WarmMorningSun").shadow_normal_bias=2.0
	for i in 30: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("C:/3d game/3DLife Game/Environment/Godot - arriving home.png")
	game.toggle_overview()
	for i in 20: await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("C:/3d game/3DLife Game/Environment/Godot - environment.png")
	print("FINAL_PREVIEW_OK fps=",Engine.get_frames_per_second()," objects=",Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)," primitives=",Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME))
	game.queue_free()
	await process_frame
	quit()
