extends SceneTree
## Run from the project or against an exported pack using --fixed-fps 60.
var game
var failures := 0

func _initialize():
	test.call_deferred()

func check(ok: bool, message: String):
	print("PASS " if ok else "FAIL ", message)
	if not ok: failures += 1

func frames(count: int):
	for i in count: await physics_frame

func key(code: Key, down: bool):
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func touch(index: int, point: Vector2, pressed: bool):
	var event := InputEventScreenTouch.new()
	event.index = index
	event.position = point
	event.pressed = pressed
	game.controls._input(event)

func test():
	game = load("res://environment/VillageEnvironment.tscn").instantiate()
	root.add_child(game)
	await frames(35)
	var c = game.controls
	key(KEY_E,true)
	key(KEY_E,false)
	await frames(20)
	check(game.riding and game.model.state=="ride","Mount bike")
	if DisplayServer.get_name() != "headless":
		game.orbit.yaw = 1.23
		game.orbit.zoom = 3.2
		await frames(20)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("C:/3d game/.map-check/bike56.png")
	game.go_to_bridge()
	await frames(40)
	touch(1,c.buttons.bike,true)
	touch(0,c.stick_center+Vector2.UP*78,true)
	await frames(125)
	check(game.speed>10 and game.player.position.z < -170,"Touch acceleration")
	touch(0,c.stick_center,false)
	c.stick=Vector2.RIGHT
	await frames(12)
	check(game.heading<PI-.1,"Steering")
	c.stick=Vector2.ZERO
	touch(1,c.buttons.jump,true)
	await frames(50)
	check(abs(game.speed)<1,"Brake")
	touch(1,c.buttons.bike,true)
	await frames(10)
	check(not game.riding,"Dismount")
	touch(1,c.buttons.bank,true)
	await frames(70)
	c.stick=Vector2.UP
	c.sprint=true
	await frames(220)
	print(game.player.position)
	check(game.swimming and game.model.state=="swim","Walk into river")
	c.stick=Vector2.ZERO
	var x = game.player.position.x
	await frames(60)
	check(game.player.position.x>x and abs(game.player.position.y+1)<.08,"Current and buoyancy")
	if DisplayServer.get_name() != "headless":
		game.orbit.yaw = 1.8
		game.orbit.zoom = 3.4
		await frames(20)
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("C:/3d game/.map-check/swim56.png")
	game.orbit.yaw = 0
	c.stick=Vector2.UP
	c.sprint=true
	await frames(820)
	print(game.player.position)
	check(not game.swimming and game.player.position.z<game.river_center(game.player.position.x)-26,"Climb opposite bank")
	quit(failures)
