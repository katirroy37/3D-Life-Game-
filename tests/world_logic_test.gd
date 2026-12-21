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

	# 2. Walking into world boundary stops cleanly without teleporting back to Aangan Home
	var c = game.controls
	game.teleport(Vector3(786.8, 2.0, 40.0))
	await frames(15)
	c.stick = Vector2.RIGHT
	game.orbit.yaw = 0.0
	await frames(60)
	check(is_equal_approx(game.player.position.x, 788.0), "Walk clamps at east map border instead of resetting home")
	check(game.area_name() == "Countryside" and c.location == "Map boundary", "Border notice displays cleanly on foot")
	c.stick = Vector2.ZERO

	# 3. Riding bike into north map boundary stops at border and can reverse cleanly
	game.teleport(Vector3(10.0, 1.5, -815.0))
	await frames(20)
	game.orbit.yaw = 0.0
	game.toggle_bike()
	await frames(5)
	check(game.riding, "Mount bike near north edge")
	game.motor.heading = PI
	c.stick = Vector2.UP
	await frames(85)
	check(is_equal_approx(game.player.position.z, -818.0), "Bike clamps at north border instead of teleporting home")
	check(game.riding and absf(game.speed) < 0.1, "Bike remains mounted and stopped at border")
	c.stick = Vector2.DOWN
	await frames(35)
	check(game.player.position.z > -817.5, "Bike reverses back away from border")
	c.stick = Vector2.ZERO
	game.stop_special()

	# 4. Swimming to river end stays at border without resetting home
	game.teleport(Vector3(785.0, -0.95, game.river_center(785.0)))
	await frames(15)
	check(game.swimming, "Enters swim near east river border")
	c.stick = Vector2.RIGHT
	await frames(40)
	check(game.swimming and game.player.position.x <= 788.01 and game.player.position.x > 780.0, "Swim clamps at east river edge instead of resetting home")
	c.stick = Vector2.ZERO

	game.queue_free()
	await process_frame
	print("WORLD_LOGIC failures=", failures)
	quit(failures)
