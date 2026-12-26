extends SceneTree
## Automated verification of Kestrel 04 (Car, Bike, Boat, Helicopter morph + physics + HUD)

var failures := 0

func _initialize() -> void:
	call_deferred("_run")

func check(ok: bool, msg: String) -> void:
	print("PASS " if ok else "FAIL ", msg)
	if not ok:
		failures += 1

func frames(n: int) -> void:
	for _i in n:
		await physics_frame

func _run() -> void:
	var game = load("res://environment/VillageEnvironment.tscn").instantiate()
	game.start_in_menu = false
	root.add_child(game)
	await frames(25)

	var k: Node3D = game.get_node_or_null("Kestrel04")
	check(k != null and k._anim != null, "Kestrel 04 spawned with AnimationPlayer & 7 animations")
	check(k._anim != null and k._anim.get_animation_list().size() >= 7, "All 7 Kestrel morph/rotor animations present")

	# Board Kestrel in Car mode
	game.teleport(Vector3(k.global_position.x - 3.5, k.global_position.y + 0.3, k.global_position.z))
	await frames(10)
	k._board()
	await frames(8)
	check(k.piloting and k._hud != null and k._hud.visible and k.active_mode == "Car", "Boarded Kestrel 04 in CAR mode & KestrelHUD visible")

	# Drive Car forward
	var p0 := k.global_position
	k._hud.gas_held = true
	await frames(70)
	k._hud.gas_held = false
	var d_car := Vector2(k.global_position.x - p0.x, k.global_position.z - p0.z).length()
	check(k.speed > 10.0 and d_car > 5.0, "CAR mode drives smoothly (%.1f km/h, dist=%.1fm)" % [k.speed * 3.6, d_car])
	k._hud.brake_held = true
	await frames(60)
	k._hud.brake_held = false

	# Morph Car -> Bike
	k.request_mode("Bike")
	await frames(160)
	check(k.active_mode == "Bike", "Morphed smoothly into BIKE mode")

	# Morph Bike -> Helicopter (chains BikeToCar -> CarToHelicopter -> RotorLoop)
	k.request_mode("Helicopter")
	await frames(420)
	check(k.active_mode == "Helicopter" and k._anim.current_animation == "RotorLoop",
		"Morphed smoothly into HELICOPTER mode with RotorLoop spinning")

	# Takeoff & Fly!
	k._hud.climb_held = true
	k._hud.gas_held = true
	await frames(95)
	k._hud.climb_held = false
	check(k.altitude_agl > 8.0 and k.speed > 12.0,
		"HELICOPTER takes off & flies (ALT=%.1fm, speed=%.1f km/h)" % [k.altitude_agl, k.speed * 3.6])

	# Capture GPU screenshot of Kestrel Helicopter flying over Bihar Village!
	if DisplayServer.get_name() != "headless":
		await frames(10)
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img != null:
			img.save_png("C:/Users/Katir Roy/.gemini/antigravity/brain/b71a283e-e4c5-4a4d-957b-d0e072897a65/kestrel_heli_hud.png")
			print("KESTREL_SCREENSHOT_SAVED")
	k._hud.gas_held = false

	# Land cleanly and morph to Boat (real AGL descent from +12.5 m/s climb takes ~2.8 s)
	k._hud.descend_held = true
	await frames(175)
	k._hud.descend_held = false
	check(k.altitude_agl < 1.5, "HELICOPTER lands cleanly (ALT=%.2fm)" % k.altitude_agl)

	k.request_mode("Boat")
	await frames(420)
	check(k.active_mode == "Boat", "Morphed smoothly into BOAT mode")

	k._exit()
	await frames(10)
	check(not k.piloting and not k._hud.visible, "Clean exit restores player controls")

	game.queue_free()
	await frames(3)
	print("KESTREL_TEST failures=%d" % failures)
	quit(failures)
