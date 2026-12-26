extends SceneTree
## Real scene integration, at the west-facing shore just north of the Goa boat.
const Cfg := preload("res://environment/world_10km_config.gd")
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print("PASS " if ok else "FAIL ", label)
	if not ok:
		failures += 1

func frames(n: int) -> void:
	for i in n:
		await physics_frame

func run() -> void:
	var game = load("res://environment/VillageEnvironment.tscn").instantiate()
	root.add_child(game)
	var ocean = game.ocean
	var beach := Cfg.expand(Vector2(-4636.03,4020))
	for i in 8:
		beach.x -= Cfg.ocean_signed_distance(beach.x,beach.y)
	var feet := beach + Vector2(1.5,0)
	var off := -Cfg.ocean_signed_distance(feet.x,feet.y)
	var sand: float = game.sector_streamer.sample_height(feet.x,feet.y)
	var low := INF
	var high := -INF
	for i in 240:
		ocean.phase = i * 0.05
		var water: float = ocean.height_at(feet,off)
		low = minf(low,water)
		high = maxf(high,water)
	check(low < sand and high > sand+0.04, "Swash covers and exposes sand %.3f m, water %.3f to %.3f" % [sand,low,high])
	check(ocean.height_at(Vector2(25000,5500)) == 0.0, "Flat horizon panel join")
	var gen = game.sector_streamer.world_10km.get_generator()
	var cell := Cfg.world_to_cell(feet.x,feet.y)
	var counts := []
	for lod in 3:
		var data: Dictionary = gen.compute_tile_data(cell,lod,true).water
		var indices: PackedInt32Array = data.oc_indices
		var verts: PackedVector3Array = data.oc_verts
		var valid: bool = verts.size() == data.oc_uvs.size() and verts.size() == data.oc_norms.size()
		for i in range(0,indices.size(),3):
			var a := verts[indices[i]]
			var b := verts[indices[i+1]]
			var c := verts[indices[i+2]]
			valid = valid and (b-a).cross(c-a).y < 0.0
		check(valid,"LOD %d winding & attributes" % lod)
		counts.append(indices.size()/3)
	check(counts[0] > counts[1] and counts[1] > counts[2],"Goa ocean triangles by LOD: %s" % str(counts))
	game.teleport(Vector3(feet.x,0.0,feet.y))
	await frames(25)
	check(ocean._surf.playing,"Positional surf starts near beach")
	var boat = game.get_node("BoatFleet/CoralBoat_ArabianSea")
	var bp: Vector3 = boat.global_position
	check(absf(bp.y - boat.WATERLINE_Y - ocean.height_at(Vector2(bp.x,bp.z))) < 0.002,"Boat heave agrees with wave sampler")
	game.controls.stick = Vector2.LEFT
	game.controls.sprint = true
	var splash := false
	var wading := false
	for i in 580:
		await physics_frame
		splash = splash or game._rings_active
		wading = wading or (game.player.position.y < -0.3 and not game.swimming)
		if game.swimming:
			break
	check(wading and splash,"Walk through shallows with foot rings")
	check(game.swimming,"Enter ocean swim from dry beach")
	game.controls.stick = Vector2.ZERO
	await frames(30)
	var min_y := 10.0
	var max_y := -10.0
	var safe := true
	for i in 180:
		await physics_frame
		min_y = minf(min_y,game.player.position.y)
		max_y = maxf(max_y,game.player.position.y)
		var eye: Vector3 = game.camera.global_position
		safe = safe and game.swimming and eye.y > ocean.height_at(Vector2(eye.x,eye.z))
	check(safe and max_y-min_y > 0.1,"Swimmer follows waves, camera stays above water (range %.2f m)" % (max_y-min_y))
	game.controls.stick = Vector2.RIGHT
	for i in 360:
		await physics_frame
		if not game.swimming:
			break
	check(not game.swimming and game.player.position.y > -0.8,"Return to wading")
	game.teleport(game.SPAWN)
	await frames(20)
	check(not ocean._surf.playing and not game.swimming,"No surf audio or swim state after inland teleport")
	game.queue_free()
	await frames(4)
	print("SAGAR failures=",failures)
	quit(failures)
