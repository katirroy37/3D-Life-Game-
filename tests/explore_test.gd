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
	var model = game.model
	check(game.player.is_on_floor() and model.state=="idle","Grounded idle at spawn")
	key(KEY_B,true)
	key(KEY_B,false)
	await frames(22)
	check(game.area_name()=="East bridge","Keyboard bridge shortcut")
	var start: Vector3 = game.player.position
	key(KEY_W,true)
	await frames(40)
	check(model.state=="walk" and game.player.position.z < start.z-1.0,"Keyboard walk")
	key(KEY_SHIFT,true)
	await frames(34)
	check(model.state=="run" and game.player.velocity.z < -5.5,"Shift sprint")
	key(KEY_SPACE,true)
	await frames(14)
	check(model.state=="jump" and game.player.position.y>start.y+.5,"Jump")
	key(KEY_SPACE,false)
	key(KEY_W,false)
	key(KEY_SHIFT,false)
	await frames(55)
	check(model.state=="idle" and game.player.is_on_floor(),"Land and stop")
	check(model.get_node("Boy_Rig").position.length()<.01,"FBX stays on the body")
	touch(0,c.stick_center+Vector2.UP*78,true)
	touch(1,c.size*.5,true)
	var swipe := InputEventScreenDrag.new()
	swipe.index = 1
	swipe.relative = Vector2(PI/.008,0)
	c._input(swipe)
	await frames(22)
	check(game.player.velocity.x > 2.0 and absf(game.player.velocity.z)<.1,"Swipe while holding joystick changes direction")
	touch(1,c.size*.5,false)
	touch(2,c.buttons.run,true)
	await frames(18)
	check(model.state=="run","Touch run")
	touch(2,c.buttons.jump,true)
	await frames(12)
	check(model.state=="jump","Touch jump while running")
	touch(0,c.stick_center,false)
	check(c.stick == Vector2.ZERO,"Stick release")
	touch(2,c.buttons.map,true)
	check(game.overview_mode and game.get_node("WholeMap").current,"Touch map")
	touch(2,c.buttons.map,true)
	check(game.camera.current and not game.overview_mode,"Back to player")
	touch(2,c.buttons.home,true)
	await frames(30)
	check(game.area_name()=="Aangan" and not c.sprint,"Return home resets controls")
	touch(2,c.buttons.closer,true)
	check(game.orbit.zoom<4.2,"Touch zoom")
	game.orbit.orbit(Vector2(TAU*2,0))
	check(absf(game.orbit.yaw)<.001,"Full camera turn")
	var wall := StaticBody3D.new()
	var collider := CollisionShape3D.new()
	collider.shape = BoxShape3D.new()
	collider.shape.size = Vector3(5,4,.2)
	wall.add_child(collider)
	game.add_child(wall)
	wall.position=game.player.position+Vector3(0,1,2)
	await frames(5)
	check(game.orbit.distance<2.0,"Camera stops before obstacle")
	wall.queue_free()
	await frames(45)
	check(game.orbit.distance>3.4,"Camera recovers when clear")
	game.queue_free()
	await process_frame
	print("EXPLORE failures=",failures)
	quit(failures)
