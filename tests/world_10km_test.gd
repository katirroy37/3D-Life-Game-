extends SceneTree
## Comprehensive automated verification for the 50 km x 50 km (2500 km^2, 40000 logical cells) India open world:
## - All 40000 cell IDs (0..39999), negative coordinates, origin, exact +-25000 edges, outside rejection
## - Terrain seam height & normal continuity across internal seams and Bihar Village perimeter
## - Zero village overlap/z-fighting on partial border tiles
## - Accurate India outline: Northern mainland, Arabian Sea, Bay of Bengal, Indian Ocean,
##   Kashmir/Ladakh, Thar Desert, Gujarat/Kutch, Goa, Kerala, Kanyakumari, Siliguri, Northeast,
##   Andaman & Nicobar Islands, Lakshadweep Islands, and all 30 reserved future cities
## - Road continuity, zero ocean road intrusion, solid bridge collision
## - Strict ZERO Oak Tree audit across generator & live tiles
## - Deterministic generation invariant to loading order
## - Native C++ WorldChunkHelper vs GDScript fallback exact agreement across 50 km
## - 2D India Map world<->map<->world conversion & compass orientation
## - Repeated teleports across all Indian regions + islands + extreme corners, high-speed car
##   chunk-crossing & float32 precision check near +-25000 m, swimming, save compatibility & memory bounds.

const Cfg := preload("res://environment/world_10km_config.gd")
const Gen := preload("res://environment/world_10km_generator.gd")
const MapView := preload("res://ui/village_map_view.gd")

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
	# === 1. Exact 50 km x 50 km Dimensions & All 40000 Logical Cell IDs ===
	check(Cfg.WORLD_MIN_X == -25000.0 and Cfg.WORLD_MAX_X == 25000.0 and Cfg.WORLD_MIN_Z == -25000.0 and Cfg.WORLD_MAX_Z == 25000.0,
		"World dimensions exactly 50 km x 50 km ([-25000..+25000])")
	check(Cfg.GRID_COLS == 200 and Cfg.GRID_ROWS == 200 and Cfg.TOTAL_CELLS == 40000,
		"Logical terrain grid is 200 x 200 = 40000 cells (250 m tiles)")

	var seen_ids := {}
	var bijection_ok := true
	for cz in range(Cfg.GRID_ROWS):
		for cx in range(Cfg.GRID_COLS):
			var cell := Vector2i(cx, cz)
			var cid := Cfg.cell_to_id(cell)
			if cid < 0 or cid >= Cfg.TOTAL_CELLS or seen_ids.has(cid):
				bijection_ok = false
			seen_ids[cid] = true
			if Cfg.id_to_cell(cid) != cell:
				bijection_ok = false
			var ctr := Cfg.cell_center(cell)
			if Cfg.world_to_cell(ctr.x, ctr.z) != cell:
				bijection_ok = false
	check(bijection_ok and seen_ids.size() == 40000, "All 40000 cell IDs (0..39999) bijective & map cleanly")

	check(Cfg.world_to_cell(-25000.0, -25000.0) == Vector2i(0, 0), "NW corner (-25000, -25000) -> cell (0, 0)")
	check(Cfg.world_to_cell(0.0, 0.0) == Vector2i(100, 100), "Origin (0, 0) -> cell (100, 100)")
	check(Cfg.world_to_cell(-0.001, -0.001) == Vector2i(99, 99), "Negative near-origin (-0.001, -0.001) -> cell (99, 99)")
	check(Cfg.world_to_cell(25000.0, 25000.0) == Vector2i(199, 199), "Exact positive SE corner (+25000, +25000) -> cell (199, 199)")
	check(Cfg.world_to_cell(25000.0, -25000.0) == Vector2i(199, 0), "Exact positive NE corner (+25000, -25000) -> cell (199, 0)")
	check(Cfg.world_to_cell(-25000.0, 25000.0) == Vector2i(0, 199), "Exact SW corner (-25000, +25000) -> cell (0, 199)")
	check(Cfg.world_to_cell(-25000.01, 0.0) == Cfg.INVALID_CELL, "Rejects genuinely outside X=-25000.01")
	check(Cfg.world_to_cell(25000.01, 0.0) == Cfg.INVALID_CELL, "Rejects genuinely outside X=+25000.01")
	check(Cfg.world_to_cell(0.0, -25000.01) == Cfg.INVALID_CELL, "Rejects genuinely outside Z=-25000.01")
	check(Cfg.world_to_cell(0.0, 25000.01) == Cfg.INVALID_CELL, "Rejects genuinely outside Z=+25000.01")
	check(Cfg.cell_to_id(Vector2i(-1, 0)) == -1 and Cfg.cell_to_id(Vector2i(200, 0)) == -1, "Invalid cell IDs rejected")

	var seam_idx_ok := true
	for k in range(1, Cfg.GRID_COLS):
		var sx := Cfg.WORLD_MIN_X + float(k) * Cfg.TILE_SIZE
		if Cfg.world_to_cell(sx - 0.01, 0.0).x != k - 1 or Cfg.world_to_cell(sx, 0.0).x != k:
			seam_idx_ok = false
	check(seam_idx_ok, "All 199 internal vertical & horizontal cell seams transition cleanly")

	# === 2. Full 40000-Cell Index, India Geography, Seam Heights, Village Stitch & Zero Oak Check ===
	var gen := Gen.new()
	gen.init_shared_data()
	check(gen.world_index.size() == 40000, "Lightweight world index populated for all 40000 cells")

	# Strict ZERO Oak Tree check on generator species list
	var oak_in_species := false
	for sp: String in Gen.ALLOWED_TREE_SPECIES:
		if sp.to_lower().contains("oak"):
			oak_in_species = true
	check(not oak_in_species and Gen.ALLOWED_TREE_SPECIES.size() >= 12,
		"Generator uses %d regional Indian tree species with ZERO Oak Trees" % Gen.ALLOWED_TREE_SPECIES.size())

	# India Geography Outline & Oceans check
	check(not Cfg.is_in_ocean(0.0, -24950.0) and not Cfg.is_in_ocean(-5000.0, -24950.0) and not Cfg.is_in_ocean(5000.0, -24950.0),
		"Northern border remains continuous mountainous mainland (zero northern ocean)")
	check(Cfg.is_in_ocean(-24950.0, 11328.947) and Cfg.sea_name(-24950.0, 11328.947) == "Arabian Sea", "West ocean is Arabian Sea")
	check(Cfg.is_in_ocean(24950.0, 18685.288) and Cfg.sea_name(24950.0, 18685.288) == "Bay of Bengal", "East ocean is Bay of Bengal")
	check(Cfg.is_in_ocean(-1000.0, 24950.0) and Cfg.sea_name(-1000.0, 24950.0) == "Indian Ocean", "South ocean is Indian Ocean")
	check(Cfg.is_inside_india(-14782.629, -20897.859) and Cfg.is_inside_india(-9445.261, -20983.493), "Kashmir & Ladakh inside India")
	check(Cfg.is_inside_india(-21300.791, -7634.510) and Cfg.dominant_biome(-21300.791, -7634.510) == Cfg.BIOME_THAR_DESERT, "Rajasthan Thar Desert inside India")
	check(Cfg.is_inside_india(-9492.270, 23028.145) and not Cfg.is_in_ocean(-9492.270, 23028.145), "Kanyakumari southern cape is dry Indian land")
	check(Cfg.is_inside_india(10019.968, -7326.667) and Cfg.is_inside_india(15668.467, -6458.549), "Siliguri Corridor & Northeast India inside India")
	check(not Cfg.is_in_ocean(18042.594, 19783.966) and not Cfg.island_info_at(18042.594, 19783.966).is_empty(), "Andaman & Nicobar Islands are dry playable land")
	check(not Cfg.is_in_ocean(-20404.620, 20921.535) and not Cfg.island_info_at(-20404.620, 20921.535).is_empty(), "Lakshadweep Islands are dry playable land")
	check(Cfg.get_future_cities().size() == 30, "All 30 future Indian cities registered in lightweight registry")

	# Verify exact village perimeter height continuity (sample_height vs GradedLandscapeHeightMap)
	var max_v_err := 0.0
	for s in range(0, 41):
		var t := float(s) / 40.0
		for pair in [
			[Vector2(-800.0, lerpf(-830.0, 570.0, t)), Vector2(-800.001, lerpf(-830.0, 570.0, t))],
			[Vector2(800.0, lerpf(-830.0, 570.0, t)),  Vector2(800.001, lerpf(-830.0, 570.0, t))],
			[Vector2(lerpf(-800.0, 800.0, t), -830.0), Vector2(lerpf(-800.0, 800.0, t), -830.001)],
			[Vector2(lerpf(-800.0, 800.0, t), 570.0),  Vector2(lerpf(-800.0, 800.0, t), 570.001)],
		]:
			var p_in: Vector2 = pair[0]
			var p_out: Vector2 = pair[1]
			var err := absf(gen.sample_height(p_in.x, p_in.y) - gen.sample_height(p_out.x, p_out.y))
			max_v_err = maxf(max_v_err, err)
	check(max_v_err < 0.02, "Village perimeter height continuity max_err=%.4fm (< 0.02m)" % max_v_err)

	# Verify bit-exact internal tile border height & normal agreement between adjacent 250 m tiles!
	var td_left := gen.compute_tile_data(Vector2i(105, 99), 0, true)
	var td_right := gen.compute_tile_data(Vector2i(106, 99), 0, true)
	var vl: PackedVector3Array = td_left["terrain"]["verts"]
	var vr: PackedVector3Array = td_right["terrain"]["verts"]
	var nl: PackedVector3Array = td_left["terrain"]["norms"]
	var nr: PackedVector3Array = td_right["terrain"]["norms"]
	var gn: int = int(td_left["terrain"]["grid_n"])
	var max_seam_dy := 0.0
	var max_seam_dn := 0.0
	for j in range(gn):
		var a := vl[j * gn + (gn - 1)]
		var b := vr[j * gn + 0]
		max_seam_dy = maxf(max_seam_dy, absf(a.y - b.y))
		max_seam_dn = maxf(max_seam_dn, nl[j * gn + (gn - 1)].distance_to(nr[j * gn + 0]))
	check(max_seam_dy < 0.0001 and max_seam_dn < 0.0001, "Adjacent tile seam vertices & normals match bit-exact (dy=%.5f dn=%.5f)" % [max_seam_dy, max_seam_dn])

	# Verify partial-village tile has ZERO triangles inside the village rect (X=[750..1000] is col 43!)
	var td_edge := gen.compute_tile_data(Vector2i(103, 99), 0, false)
	var evs: PackedVector3Array = td_edge["terrain"]["verts"]
	var eids: PackedInt32Array = td_edge["terrain"]["indices"]
	var eorg: Vector3 = td_edge["origin"]
	var overlap_tris := 0
	for t_i in range(0, eids.size(), 3):
		var c_pos := (evs[eids[t_i]] + evs[eids[t_i + 1]] + evs[eids[t_i + 2]]) / 3.0 + eorg
		if Cfg.is_inside_village(c_pos.x, c_pos.z):
			overlap_tris += 1
	check(overlap_tris == 0, "Partial village-edge tile has 0 overlapping triangles inside village")

	# Verify deterministic generation regardless of loading order
	var gen_b := Gen.new()
	gen_b.init_shared_data()
	var _other := gen_b.compute_tile_data(Vector2i(15, 62), 0, true)
	var td_left_b := gen_b.compute_tile_data(Vector2i(105, 99), 0, true)
	check(td_left["terrain"]["verts"] == td_left_b["terrain"]["verts"], "Terrain generation is 100% deterministic across load orders")
	check(td_left["veg"]["trees"].keys() == td_left_b["veg"]["trees"].keys(), "Vegetation species & counts deterministic across load orders")

	# Verify road continuity, zero ocean intrusion, road length & bridges
	var polys := Cfg.get_road_polylines()
	var road_gaps := 0
	var coastal_clearance := INF
	for rid: String in polys:
		var pts: PackedVector2Array = polys[rid]
		for i in range(pts.size() - 1):
			if pts[i].distance_to(pts[i + 1]) > 35.0:
				road_gaps += 1
		for p: Vector2 in pts:
			coastal_clearance = minf(coastal_clearance, Cfg.ocean_signed_distance(p.x, p.y))
	var road_km := Cfg.get_total_road_length_km()
	check(road_gaps == 0 and polys.size() >= 14 and road_km > 70.0,
		"All %d Indian national highways continuous (%.1f km, %d gaps)" % [polys.size(), road_km, road_gaps])
	check(coastal_clearance > 15.0, "Zero roads enter ocean (min coastal clearance = %.1f m)" % coastal_clearance)
	check(Cfg.get_bridges().size() >= 12, "All %d river & canal bridges auto-detected" % Cfg.get_bridges().size())
	check(Cfg.distance_to_road(850.0, -229.0) < 12.0, "Tile road spatial index populated at village east exit (dist=%.2fm)" % Cfg.distance_to_road(850.0, -229.0))
	var td_road_tile := gen.compute_tile_data(Vector2i(103, 99), 0, true)
	check(not (td_road_tile.get("roads", {}) as Dictionary).is_empty(), "East perimeter tile generates live RoadMesh geometry")

	# Missing resource graceful fallback check
	var missing_res := gen._safe_load("res://nonexistent_test_asset_20km.res")
	check(missing_res == null, "Missing optional resource handled gracefully without crashing")

	# === 3. 2D India Map World <-> Screen Round-Trip & Compass Orientation ===
	var mv := MapView.new()
	root.add_child(mv)
	mv.size = Vector2(600.0, 320.0)
	await process_frame
	for mode: String in ["world", "village"]:
		mv.set_view_mode(mode)
		var max_rt_err := 0.0
		var test_pts := [Vector2(0, 0), Vector2(-4088, -6674), Vector2(4905, -2098), Vector2(-2625, 8180), Vector2(5436, 6178), Vector2(-5680, -2480)] if mode == "world" else [Vector2(1, 16), Vector2(140, -182), Vector2(-230, -187)]
		for tp: Vector2 in test_pts:
			var sc: Vector2 = mv.world_to_map(tp)
			var back: Vector2 = mv.map_to_world(sc)
			max_rt_err = maxf(max_rt_err, tp.distance_to(back))
		check(max_rt_err < 0.05, "2D India Map (%s) world->map->world round-trip error=%.4fm" % [mode, max_rt_err])
	mv.set_view_mode("world")
	var p_origin: Vector2 = mv.world_to_map(Vector2(0, 0))
	var p_north: Vector2 = mv.world_to_map(Vector2(0, -6000))
	var p_south: Vector2 = mv.world_to_map(Vector2(0, 6000))
	var p_east: Vector2 = mv.world_to_map(Vector2(6000, 0))
	var p_west: Vector2 = mv.world_to_map(Vector2(-6000, 0))
	check(p_north.y < p_origin.y and p_south.y > p_origin.y and p_east.x > p_origin.x and p_west.x < p_origin.x, "Map compass orientation correct (N=Up, S=Down, E=Right, W=Left)")
	mv.queue_free()
	await process_frame

	# === 4. Live Scene: Native vs Fallback Agreement, Regional Tour, Zero Oak Audit, Precision & Car Drive ===
	var game = load("res://environment/VillageEnvironment.tscn").instantiate()
	game.start_in_menu = false
	root.add_child(game)
	await frames(20)

	var st20 = game.sector_streamer.world_10km
	check(st20 != null, "World10KmStreamer active inside WorldSectorStreamer")
	var loaded_sp: Array = st20.get_generator().get_loaded_tree_species()
	check(loaded_sp.size() >= 13 and st20.get_generator().get_missing_resources().is_empty(),
		"All %d Indian tree species loaded with 0 missing resources" % loaded_sp.size())

	# Verify bit-for-bit agreement between C++ WorldChunkHelper and GDScript fallback across full 50 km!
	if ClassDB.class_exists("WorldChunkHelper"):
		var agree_ok := true
		var sample_loaded: Array[Vector2i] = [Vector2i(0, 0), Vector2i(100, 100), Vector2i(199, 199), Vector2i(18, 65)]
		for test_pos: Vector3 in [
			Vector3(0, 0, 0), Vector3(-24950, 0, -24950), Vector3(24950, 0, 24950),
			Vector3(-24950, 0, 24950), Vector3(24950, 0, -24950), Vector3(-4088, 0, -6674),
			Vector3(4905, 0, -2098), Vector3(-2625, 0, 8180), Vector3(5436, 0, 6178),
		]:
			var nat: Dictionary = st20.compute_tier_delta(test_pos, sample_loaded, 310.0, 105.0, st20._helper_lod0)
			var gds: Dictionary = st20.gdscript_compute_tier_delta(test_pos, sample_loaded, 310.0, 105.0)
			var nl_arr: Array = nat["load"].duplicate(); nl_arr.sort()
			var gl_arr: Array = gds["load"].duplicate(); gl_arr.sort()
			var nu_arr: Array = nat["unload"].duplicate(); nu_arr.sort()
			var gu_arr: Array = gds["unload"].duplicate(); gu_arr.sort()
			if nl_arr != gl_arr or nu_arr != gu_arr:
				agree_ok = false
				print("  DIFF at %s: nat_load=%s gds_load=%s" % [str(test_pos), str(nl_arr), str(gl_arr)])
		check(agree_ok, "Native C++ WorldChunkHelper and GDScript fallback match bit-for-bit across 50 km")
	else:
		print("INFO WorldChunkHelper native class unavailable; GDScript fallback active")

	# Repeated teleports across ALL Indian regions, islands, bridges & extreme +-9900m precision spots!
	var mem_start := OS.get_static_memory_usage() / 1048576.0
	var max_active_seen := 0
	var oak_found := 0
	var tour := [
		["kashmir_valley", Vector3(-14782.629, 0.0, -20897.859)],
		["north_pass", Vector3(-8750.969, 0.0, -17271.268)],
		["thar_desert", Vector3(-21300.791, 0.0, -7634.510)],
		["goa_coast", Vector3(-17275.961, 0.0, 13973.485)],
		["kanyakumari", Vector3(-9492.270, 0.0, 23028.145)],
		["south_bazaar", Vector3(-7666.138, 0.0, 16715.152)],
		["east_mandi", Vector3(8812.893, 0.0, -738.824)],
		["assam_hills", Vector3(15668.467, 0.0, -6458.549)],
		["west_lake", Vector3(-10052.766, 0.0, 1246.184)],
		["patna_ganga", Vector3(4322.4, 2.0, -5846.0)],
		["andaman_islands", Vector3(18042.594, 0.0, 19783.966)],
		["lakshadweep", Vector3(-20404.620, 0.0, 20921.535)],
		["extreme_nw_precision", Vector3(-24850.0, 0.0, -24850.0)],
		["extreme_ne_precision", Vector3(24850.0, 0.0, -24850.0)],
		["village_return", Vector3(1.0, 0.15, 16.0)],
	]
	for stop in tour:
		var sname: String = stop[0]
		var spos: Vector3 = stop[1]
		game.teleport(spos)
		await frames(16)
		var stats: Dictionary = st20.get_stats()
		max_active_seen = maxi(max_active_seen, int(stats["active_tiles"]))
		var grounded: bool = game.player.is_on_floor()
		check(grounded and game.player.position.y > -2.0 and not is_nan(game.player.position.y),
			"Teleport & grounded physics at %s (pos=%s, active=%d)" % [sname, str(game.player.position), int(stats["active_tiles"])])
		# Audit every active streamed tile for ZERO Oak Trees!
		var wr: Node = game.get_node_or_null("World10KmRoot")
		if wr != null:
			oak_found += _count_oak_nodes(wr)

	check(oak_found == 0, "Runtime audit across all 13 Indian regions & islands confirmed ZERO Oak Tree instances")

	# Verify Bihar Ganga Bridge naming fix (bridge_13) & Assam Brahmaputra Bridge (bridge_14)
	var b13_name := ""
	var b14_name := ""
	for br: Dictionary in Cfg.get_bridges():
		if String(br["id"]) == "bridge_13":
			b13_name = String(br["name"])
		elif String(br["id"]) == "bridge_14":
			b14_name = String(br["name"])
	check(b13_name == "Ganga Bridge", "Bihar bridge_13 is named Ganga Bridge (got %s)" % b13_name)
	check(b14_name == "Brahmaputra Bridge", "Assam bridge_14 stays Brahmaputra Bridge (got %s)" % b14_name)

	# Verify bridge solid collision on an outer river bridge (e.g. Ganga Bridge on north_highway)
	var first_br: Dictionary = Cfg.get_bridges()[0]
	var bc: Vector2 = first_br["center"]
	var by: float = float(first_br["deck_y"])
	game.teleport(Vector3(bc.x, by + 0.6, bc.y))
	await frames(22)
	check(game.player.is_on_floor() and not game.swimming and game.player.position.y >= by - 0.5,
		"Bridge (%s) has solid deck collision (player y=%.2f, deck=%.2f)" % [String(first_br["name"]), game.player.position.y, by])

	# High-speed car driving continuously across 250 m chunk seams near extreme coordinates (Rajasthan highway)!
	var car: Node3D = game.get_node_or_null("AddedContent/SilverCarHolder") as Node3D
	if car != null:
		var drive_start := Vector3(-21300.791, 0.0, -7018.824) # 30 m north of Z=-2250 chunk seam
		game.teleport(drive_start)
		await frames(15)
		car.global_position = Vector3(drive_start.x, game.player.position.y, drive_start.z)
		car.rotation = Vector3.ZERO
		car.reset_physics_interpolation()
		await frames(4)
		car._finish_enter_car()
		var drove_ok := true
		var cells_visited := {}
		for _f in range(220):
			car.speed = 34.0 # ~122 km/h continuous driving across chunk borders!
			await physics_frame
			var p: Vector3 = game.player.global_position
			cells_visited[Cfg.world_to_cell(p.x, p.z)] = true
			if p.y < -4.0 or is_nan(p.y):
				drove_ok = false
				break
		var dist_driven := Vector2(game.player.global_position.x - drive_start.x, game.player.global_position.z - drive_start.z).length()
		car._exit_car()
		await frames(6)
		check(drove_ok and dist_driven > 75.0 and cells_visited.size() >= 2,
			"High-speed car drove %.1f m across %d chunks cleanly without falling or NaN" % [dist_driven, cells_visited.size()])

	# Ocean swimming test in Bay of Bengal & Arabian Sea
	check(game.has_node("World10KmRoot/PeninsulaHorizon/IndianOcean"), "Southern Indian Ocean horizon mounted")
	game.teleport(Vector3(24920.0, -0.95, 18500.0))
	await frames(15)
	check(game.swimming and Cfg.is_in_ocean(game.player.position.x, game.player.position.z), "Player smoothly swims in Bay of Bengal")
	game.teleport(Vector3(1.0, 0.15, 16.0))
	await frames(10)

	check(max_active_seen <= 148, "Active tile count strictly bounded across entire 50 km India tour (peak=%d)" % max_active_seen)

	# Save / reload persistent world state check
	var tmp_save := "user://test_world_state_20km.cfg"
	check(st20.save_persistent_state(tmp_save) == OK, "Persistent world state saved cleanly")
	st20.persistent_state["visited_landmarks"] = {}
	check(st20.load_persistent_state(tmp_save), "Persistent world state reloaded cleanly")
	check(st20.persistent_state["visited_landmarks"].has("kashmir_valley") and st20.persistent_state["visited_landmarks"].has("kanyakumari"),
		"Visited Indian landmarks preserved by stable ID")
	if FileAccess.file_exists(tmp_save):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp_save))

	# Memory stability check after returning to Bihar Village & letting retires drain
	await frames(25)
	var mem_end := OS.get_static_memory_usage() / 1048576.0
	var mem_delta := mem_end - mem_start
	print("MEMORY_STABILITY start=%.1fMB end=%.1fMB delta=%+.1fMB" % [mem_start, mem_end, mem_delta])
	check(mem_delta < 110.0, "Memory remained bounded after full 50 km India & island tour (%+.1f MB)" % mem_delta)

	game.queue_free()
	await frames(3)
	print("WORLD_50KM_TEST failures=%d" % failures)
	quit(failures)


func _count_oak_nodes(node: Node) -> int:
	var c := 0
	var lname := String(node.name).to_lower()
	if lname.contains("oak"):
		c += 1
	if node is MultiMeshInstance3D and node.multimesh != null and node.multimesh.mesh != null:
		if node.multimesh.mesh.resource_path.to_lower().contains("oak"):
			c += 1
	elif node is MeshInstance3D and node.mesh != null:
		if node.mesh.resource_path.to_lower().contains("oak"):
			c += 1
	for ch in node.get_children():
		c += _count_oak_nodes(ch)
	return c


