extends SceneTree
## Verifies distant/far-bank shadows and world-edge boundary barriers across walk, bike, and swim.

var game
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, msg: String) -> void:
	print("PASS " if ok else "FAIL ", msg)
	if not ok:
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func run() -> void:
	game = load("res://environment/VillageEnvironment.tscn").instantiate()
	root.add_child(game)
	await frames(20)

	var oak_batches := 0
	for layer in ["TreeLayer", "TerrainDetails"]:
		for node in game.get_node(layer).get_children():
			if node is MultiMeshInstance3D and node.multimesh and node.multimesh.mesh:
				if "village_oak" in node.multimesh.mesh.resource_path:
					oak_batches += 1
	check(oak_batches == 0, "Village and hillside batches contain no retired oaks")
	var off_hills := 0
	for c in game.get_node("RiverAndBridge").get_children():
		if c is MeshInstance3D and c.mesh and c.mesh.resource_path.ends_with("GradedLandscape.res"):
			if c.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				off_hills += 1
	check(off_hills == 0, "Outer hills & landscape cast shadows")

	# 2. Swimming into east Bay of Bengal deep-sea ocean boundary stops cleanly without resetting home
	var c = game.controls
	var ex: float = game.WORLD_MAX_X
	var nz: float = game.WORLD_MIN_Z
	game.teleport(Vector3(ex - 1.0, -0.95, 18500.0))
	await frames(15)
	c.stick = Vector2.RIGHT
	c.sprint = true
	game.orbit.yaw = 0.0
	await frames(70)
	check(game.swimming and is_equal_approx(game.player.position.x, ex), "Ocean swim clamps cleanly at east deep-sea border instead of resetting home")
	check(c.location == "Deep Sea Boundary", "Deep Sea Boundary notice displays cleanly")
	c.stick = Vector2.ZERO
	c.sprint = false

	# 3. Riding bike near northern Himalayan mainland stays stable & reverses cleanly
	var ny: float = game.sector_streamer.sample_height(-2420.0, -4980.0) + 0.5
	game.teleport(Vector3(-2420.0, ny, -4980.0))
	await frames(20)
	game.orbit.yaw = 0.0
	game.toggle_bike()
	await frames(5)
	check(game.riding, "Mount bike near northern mainland")
	game.motor.heading = PI
	c.stick = Vector2.UP
	await frames(75)
	check(game.riding and game.player.position.z < -4983.0, "Bike rides smoothly toward north ridge")
	c.stick = Vector2.DOWN
	await frames(45)
	check(game.riding, "Bike brakes & reverses cleanly in hills")
	c.stick = Vector2.ZERO
	game.stop_special()

	# 4. The northern boundary is now grounded mainland.
	game.teleport(Vector3(10.0, 0.0, nz + 2.5))
	await frames(24)
	check(not game.swimming and game.player.is_on_floor(), "North ridge is solid land")
	c.stick = Vector2.UP
	await frames(90)
	check(not game.swimming and game.player.position.z >= nz - 0.01 and game.player.position.z < nz + 1.0, "Walk clamps at north ridge")
	c.stick = Vector2.ZERO

	game.queue_free()
	await process_frame
	print("WORLD_LOGIC failures=", failures)
	quit(failures)

