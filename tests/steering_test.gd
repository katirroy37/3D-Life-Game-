extends SceneTree
## Compare steering taps and holds at the same initial speed with --fixed-fps 60.
var game
var failures := 0

func _initialize():
	run.call_deferred()

func frames(count: int):
	for i in count: await physics_frame

func key(code: Key, down: bool):
	var event := InputEventKey.new()
	event.physical_keycode = code
	event.keycode = code
	event.pressed = down
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func check(ok: bool, label: String):
	print("PASS " if ok else "FAIL ",label)
	if not ok: failures += 1

func sample(code: Key, duration: int, fast := false) -> Vector2:
	game.teleport(Vector3(140,3.5,-159.3))
	await frames(30)
	game.toggle_bike()
	if fast: key(KEY_SHIFT,true)
	key(KEY_W,true)
	await frames(215 if fast else 142)
	var start: float = game.heading
	var top := 0.0
	key(code,true)
	for i in duration+24:
		if i == duration: key(code,false)
		await physics_frame
		top = maxf(top,absf(game.motor.lean))
	key(KEY_W,false)
	key(KEY_SHIFT,false)
	var turn := rad_to_deg(angle_difference(start,game.heading))
	print(OS.get_keycode_string(code)," ",duration," frames, fast=",fast," angle=",snappedf(turn,.01)," peak lean=",snappedf(rad_to_deg(top),.01))
	return Vector2(turn,rad_to_deg(top))

func run():
	game = load("res://environment/VillageEnvironment.tscn").instantiate()
	root.add_child(game)
	var left := await sample(KEY_A,6)
	var right := await sample(KEY_D,6)
	var alternate := await sample(KEY_B,6)
	var longer := await sample(KEY_D,24)
	var fast := await sample(KEY_A,6,true)
	check(left.x>.9 and left.x<3.6 and left.y<10,"Gentle 100 ms correction")
	check(right.x<0 and absf(left.x+right.x)<.05,"Left/right symmetry")
	check(game.riding and absf(alternate.x-right.x)<.05,"B and D both steer right on the bike")
	check(-longer.x>3*left.x and longer.y<24,"Held turn builds smoothly within lean limit")
	check(fast.x>0 and fast.x<left.x,"Finer handling at high speed")
	check(absf(game.motor.steering)<.001 and absf(game.motor.lean)<.02,"Wheel and rider settle after release")
	game.reset_player()
	key(KEY_B,true)
	key(KEY_B,false)
	await frames(260)
	check(game.area_name()=="East bridge","B still travels to bridge on foot")
	game.queue_free()
	await process_frame
	quit(failures)
