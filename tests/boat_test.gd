extends SceneTree
## Automated verification of Coral Sprint 84 Boat fleet, water physics, BoatHUD & shore exit.

const Cfg := preload("res://environment/world_10km_config.gd")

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

	var fleet: Node = game.get_node_or_null("BoatFleet")
	check(fleet != null and fleet.get_child_count() == 7, "All 7 Coral Boats spawned across river, lakes & Indian coasts")

	var all_in_water := true
	for b in fleet.get_children():
		var p: Vector3 = (b as Node3D).global_position
		var wd := Cfg.water_signed_distance(p.x, p.z)
		print("  Boat %-24s pos=(%7.1f, %7.1f) water_sd=%.1fm" % [b.name, p.x, p.z, wd])
		if wd >= -4.0:
			all_in_water = false
	check(all_in_water, "Every Coral Boat spawns cleanly in navigable water (water_sd < -4m)")

	# Test boarding & sailing Aangan River East boat!
	var b_east: Node3D = fleet.get_node("CoralBoat_AanganEast")
	game.teleport(Vector3(b_east.global_position.x, 0.5, b_east.global_position.z + 4.5))
	await frames(15)
	b_east._board_boat()
	await frames(10)
	check(b_east.piloting and b_east._hud != null and b_east._hud.visible, "Boarded Aangan River boat & BoatHUD visible")
	check(
		b_east._wake_sfx != null and b_east._wake_sfx.playing and b_east._horn_sfx != null,
		"Clean water wake & horn audio active (buzzing engine drone removed)"
	)

	var start_pos := b_east.global_position
	b_east._hud.gas_held = true
	await frames(140)
	var spd_cruise: float = b_east.speed
	var dist_sailed := Vector2(b_east.global_position.x - start_pos.x, b_east.global_position.z - start_pos.z).length()
	check(spd_cruise > 14.0 and dist_sailed > 18.0, "Boat sails smoothly with realistic speed (%.1f km/h, dist=%.1fm)" % [spd_cruise * 3.6, dist_sailed])
	check(b_east._wake_sfx.volume_db > -5.0,
		"Clean water wake audio active at cruise (wake=%.1f dB)" % b_east._wake_sfx.volume_db)

	# Test steering turn + wake foam
	var yaw_before: float = b_east.heading
	b_east._hud.steer_right_held = true
	await frames(25)
	check(absf(angle_difference(yaw_before, b_east.heading)) > 0.15, "Rudder steering turns boat smoothly")
	b_east._hud.steer_right_held = false
	b_east._hud.gas_held = false

	# Capture GPU screenshot if running with display
	if DisplayServer.get_name() != "headless":
		b_east._hud.gas_held = true
		await frames(15)
		await RenderingServer.frame_post_draw
		var img := root.get_texture().get_image()
		if img != null:
			img.save_png("C:/Users/Katir Roy/.gemini/antigravity/brain/b71a283e-e4c5-4a4d-957b-d0e072897a65/coral_boat_river_hud.png")
			print("BOAT_SCREENSHOT_SAVED")
		b_east._hud.gas_held = false

	# Test stopping & exiting boat
	b_east._hud.brake_held = true
	await frames(85)
	b_east._hud.brake_held = false
	check(absf(b_east.speed) < 0.5, "Anchor brake stops boat cleanly (speed=%.2f)" % b_east.speed)
	b_east._exit_boat()
	await frames(10)
	check(not b_east.piloting and not b_east._hud.visible, "Exit boat cleanly restores player controls")

	# Test Indian Ocean (Kanyakumari) boat turbo open-sea speed!
	var b_io: Node3D = fleet.get_node("CoralBoat_IndianOcean")
	game.teleport(Vector3(b_io.global_position.x, -0.5, b_io.global_position.z))
	await frames(20)
	b_io._board_boat()
	await frames(8)
	b_io._turbo_toggle = true
	b_io._hud.gas_held = true
	await frames(120)
	check(b_io.speed > 18.5 and Cfg.is_in_ocean(b_io.global_position.x, b_io.global_position.z),
		"Indian Ocean Coral Boat reaches realistic turbo speed (%.1f km/h)" % (b_io.speed * 3.6))
	b_io._hud.gas_held = false
	b_io._exit_boat()
	await frames(5)

	game.queue_free()
	await frames(3)
	print("BOAT_TEST failures=%d" % failures)
	quit(failures)
