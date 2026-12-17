extends SceneTree
func key(code,down):
	var e = InputEventKey.new()
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)
func _initialize():
	run.call_deferred()
func run():
	var game = load("res://main.tscn").instantiate()
	root.add_child(game)
	for j in 20: await physics_frame
	for i in range(1,5):
		var goal = game.route[i]
		key(KEY_W,true)
		var jumped = false
		for frame in 110:
			var pos = game.player.position
			key(KEY_D,goal.x-pos.x>0.09)
			key(KEY_A,pos.x-goal.x>0.09)
			if not jumped and pos.z < goal.z+5.1:
				game.queued = 0.14
				jumped = true
			if pos.z <= goal.z+0.1: key(KEY_W,false)
			await physics_frame
			if jumped and game.player.is_on_floor() and game.player.position.z < goal.z+0.2: break
		print(game.player.position, " score ", game.score)
	print("win ",game.won)
	quit(0 if game.won else 1)
