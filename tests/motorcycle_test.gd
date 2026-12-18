extends SceneTree
## Godot --headless --fixed-fps 60 --script res://tests/motorcycle_test.gd
var game
var fails := 0

func _initialize():
	run.call_deferred()

func check(ok: bool, title: String):
	print("PASS " if ok else "FAIL ",title)
	if not ok: fails += 1

func frames(n: int):
	for i in n: await physics_frame

func spawn(at: Vector3, yaw: float):
	game.teleport(at)
	await frames(45)
	game.orbit.yaw = yaw
	game.toggle_bike()
	await frames(3)

func run():
	game = load("res://environment/VillageEnvironment.tscn").instantiate()
	root.add_child(game)
	await frames(40)
	var motor = game.motor
	var player = game.player
	var controls = game.controls
	game.toggle_bike()
	controls.stick = Vector2.UP
	await frames(140)
	check(player.position.x>16 and motor.speed>12, "Home start clears the courtyard")
	check(motor.foot_down<.01 and motor.tuck>.45, "Rider lifts boot and leans forward")
	var start = player.position
	var f = motor.front.basis
	var r = motor.rear.basis
	await frames(2)
	var meters = start.distance_to(player.position)
	check(absf(f.y.angle_to(motor.front.basis.y)*.297-meters)<.005, "Front tyre rolls at road speed")
	check(absf(r.y.angle_to(motor.rear.basis.y)*.307-meters)<.005, "Rear tyre rolls at road speed")
	controls.stick = Vector2.ZERO
	game.on_command("jump")
	await frames(80)
	check(absf(motor.speed)<.01 and motor.foot_down>.9, "Braking to a supported stop")
	var stopped = motor.front.basis
	await frames(12)
	check(stopped.is_equal_approx(motor.front.basis),"No wheel spin when stopped")

	await spawn(Vector3(1,.6,12),0)
	controls.stick = Vector2.UP
	await frames(120)
	check(motor.blocked and player.position.z>9.0 and player.position.z<9.5,"Front tyre stops outside house wall")
	start = player.position
	controls.stick = Vector2.DOWN
	await frames(75)
	check(player.position.z>start.z+2 and motor.speed<0, "Reverse immediately clears wall")
	controls.stick = Vector2.RIGHT
	var angle = motor.heading
	await frames(30)
	check(absf(motor.heading-angle)>.06,"Low-speed steering")
	await spawn(Vector3(138,4,-195),.4)
	controls.stick = Vector2.UP
	await frames(135)
	check(motor.speed>11 and player.position.z< -210 and player.position.x>136.5, "Glancing rail impact realigns with bridge")
	await spawn(Vector3(140,3.8,-161),0)
	var bump := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	shape.shape = BoxShape3D.new()
	shape.shape.size = Vector3(3,.17,1.8)
	bump.add_child(shape)
	game.add_child(bump)
	bump.position = Vector3(140,3.285,-166)
	controls.stick = Vector2.UP
	await frames(125)
	check(player.position.z < -171 and player.is_on_floor(), "Climb 17 cm lip and settle back on road")
	bump.queue_free()
	await circuit(1)
	await circuit(-1)
	print("MOTORCYCLE failures=",fails)
	game.reset_player()
	# Allow the audio thread to release the last mixed engine buffer before shutdown.
	await frames(120)
	game.queue_free()
	await process_frame
	await process_frame
	quit(fails)

# Drive the real control inputs in both directions along the river road.
func circuit(direction: int):
	var path: Curve3D = game.get_node("RiverAndBridge/RoadRoute").curve
	var length := path.get_baked_length()
	var start := 1.0 if direction > 0 else length-1.0
	var pos := path.sample_baked(start)
	var nose := path.sample_baked(start+direction)-pos
	await spawn(pos + Vector3.UP*.4,atan2(-nose.x,-nose.z))
	var finished := false
	for i in 6300:
		var p: Vector3 = game.player.position
		var at := path.get_closest_offset(p)
		if (direction>0 and at>length-3) or (direction<0 and at<3):
			finished = true
			break
		if p.distance_to(path.sample_baked(at))>2.5: break
		var next := path.sample_baked(clampf(at+direction*6,0,length))-p
		var error := angle_difference(game.heading,atan2(next.x,next.z))
		game.controls.stick = Vector2(clampf(-error*3.45,-1,1),-.76)
		await physics_frame
	check(finished,"Both bridges, hill and hairpin, road direction %d" % direction)
