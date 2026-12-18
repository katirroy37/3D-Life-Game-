extends SceneTree
## Exercise the real W input and sample joints in metres, including the loop seam.
var world
var actor
var failures := 0

func _initialize():
	test.call_deferred()

func key(code: Key, pressed: bool):
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	Input.parse_input_event(event)
	Input.flush_buffered_events()

func check(ok: bool, name: String):
	print("PASS " if ok else "FAIL ",name)
	if not ok: failures += 1

func joint(name: String) -> Vector3:
	return actor.skeleton.global_transform * actor.skeleton.get_bone_global_pose(actor.bones[name]).origin

func test():
	world = load("res://environment/VillageEnvironment.tscn").instantiate()
	root.add_child(world)
	actor = world.model
	world.go_to_bridge()
	for i in 40: await physics_frame
	key(KEY_W,true)
	for i in 16: await physics_frame
	var last := {}
	
	var largest_step := 0.0
	var max_slide := 0.0
	var min_sole := 1.0
	var max_gap := 0.0
	var samples := 0
	var left := 0
	var right := 0
	var worst_jump := 0.0
	var prev_pos := world.player.position as Vector3
	for frame in 170:
		await physics_frame
		var pos: Vector3 = world.player.position
		largest_step = maxf(largest_step,prev_pos.distance_to(pos))
		prev_pos = pos
		var phase: float = actor.anim.current_animation_position
		var low := 1.0
		for suffix in [".L",".R"]:
			var foot: String = "foot"+suffix
			var hand: String = "hand"+suffix
			var ankle := joint(foot)
			var wrist := joint(hand)
			var t := fposmod(phase + (.5 if suffix==".R" else 0.0),1.0)
			var basis: Basis = (actor.skeleton.global_transform * actor.skeleton.get_bone_global_pose(actor.bones[foot])).basis.orthonormalized()
			basis = basis * actor.axes[foot].transposed()
			var sole := minf((ankle+basis*Vector3(0,-.149,-.072)).y,(ankle+basis*Vector3(0,-.146,.19)).y)-pos.y
			min_sole = minf(min_sole,sole)
			low = minf(low,sole)
			if last.has(foot) and t>.15 and t<.31:
				max_slide = maxf(max_slide,ankle.distance_to(last[foot]))
				samples += 1
			if last.has(hand):
				worst_jump = maxf(worst_jump,wrist.distance_to(last[hand]))
			last[hand] = wrist
			last[foot] = ankle
		max_gap = maxf(max_gap,low)
		var leg := joint("foot.L").z-joint("foot.R").z
		var arm := joint("hand.L").z-joint("hand.R").z
		if leg<-.56 and arm>.28: left+=1
		if leg>.56 and arm<-.28: right+=1
	check(actor.state=="walk" and left>=15 and right>=15,"Opposite arms and legs swing in both directions")
	check(samples>42 and max_slide<.002,"Planted boots stay within 2 mm per frame")
	check(max_gap<.015 and min_sole>-.01,"Continuous ground contact on bridge")
	check(worst_jump<.095 and largest_step<.05,"No wrist or body jumps at loop boundary")
	print("Measured slide ",max_slide," min sole ",min_sole," max gap ",max_gap," wrist delta ",worst_jump)
	key(KEY_SHIFT,true)
	for i in 30: await physics_frame
	check(actor.state=="run","Shift+W enters run")
	key(KEY_SHIFT,false)
	for i in 30: await physics_frame
	check(actor.state=="walk","Release Shift returns to walking")
	key(KEY_W,false)
	for i in 35: await physics_frame
	check(actor.state=="idle" and absf(joint("foot.L").y-joint("foot.R").y)<.005,"W release settles both boots")
	world.controls.stick = Vector2.UP*.5
	for i in 32: await physics_frame
	check(actor.state=="walk" and absf(actor.anim.speed_scale*actor.STRIDE-1.225)<.01,"Half joystick speed scales cadence")
	world.queue_free()
	await process_frame
	quit(failures)
