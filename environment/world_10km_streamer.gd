class_name World10KmStreamer
extends Node
## Asynchronous 50 km x 50 km (40000 logical cells, 2500 km^2) India streaming manager integrated under WorldSectorStreamer.
## Preserves active tile budgets (never grows active tiles despite 4x larger world area).
## Features:
## - Single owner per tile with explicit state machine:
##   UNLOADED -> REQUESTED -> LOADING -> READY -> ACTIVE -> RETIRING
## - Uses C++ WorldChunkHelper GDExtension with bit-for-bit identical GDScript fallback.
## - WorkerThreadPool isolated numeric array generation (zero SceneTree/Physics on workers).
## - Frame-budgeted (~2 ms/frame) main-thread instantiation & eviction, prioritizing LOD0 ground.
## - Predictive lookahead collision loading for walking, bike, cars & tractor.
## - Unload hysteresis & safe-ground retention so player/vehicles never fall through seams.
## - Synchronous destination preparation for teleports & save loads.
## - Bounded memory/tile budget & persistent world state keyed by stable IDs.

const Cfg := preload("res://environment/world_10km_config.gd")
const Gen := preload("res://environment/world_10km_generator.gd")

const STATE_UNLOADED := 0
const STATE_REQUESTED := 1
const STATE_LOADING := 2
const STATE_READY := 3
const STATE_ACTIVE := 4
const STATE_RETIRING := 5

# Streaming radii (metres, tile-AABB edge distance from focus point).
# Tuned for 3x3 LOD0 detailed + collision, 5x5 LOD1 prefetch, coarse LOD2 horizon proxy.
const LOD0_RADIUS := 310.0
const LOD0_MARGIN := 105.0
const LOD1_RADIUS := 560.0
const LOD1_MARGIN := 120.0
const LOD2_RADIUS_MOBILE := 1050.0
const LOD2_RADIUS_DESKTOP := 1420.0
const LOD2_MARGIN := 160.0

const FRAME_BUDGET_USEC := 1600 # One mounting budget per rendered frame.
const MAX_CONCURRENT_WORKERS := 4
const MAX_BG_WORKERS := 2 # Keep 2 worker slots always reserved for urgent LOD0 collision tiles!
const MAX_ACTIVE_TILES_MOBILE := 96
const MAX_ACTIVE_TILES_DESKTOP := 148
const POLL_INTERVAL := 0.10

var _game: Node3D = null
var _world_root: Node3D = null
var _connectors_node: Node3D = null
var _ocean_node: Node3D = null
var _generator: Gen = null
var _using_native := false
var _force_fallback := false
var _low_mobile := false

# C++ WorldChunkHelper instances (one per LOD tier when native is available)
var _helper_lod0 = null
var _helper_lod1 = null
var _helper_lod2 = null

# Active cell sets per tier (in 0..79 cell coordinates)
var _loaded_lod0: Array[Vector2i] = []
var _loaded_lod1: Array[Vector2i] = []
var _loaded_lod2: Array[Vector2i] = []

# Single owner table: cell_id (int 0..39999) -> Dictionary tile record
var _tiles: Dictionary = {}
var _request_queue: Array[int] = [] # cell_ids waiting for worker
var _ready_queue: Array[int] = []   # cell_ids with finished worker data awaiting staged mount
var _mount_queue: Array[int] = []   # cell_ids mid-way through 4-stage main-thread mounting
var _retire_queue: Array[int] = []  # cell_ids queued for frame-budgeted eviction (max 1/frame!)
var _active_worker_jobs := 0
var _in_flight_tasks: Dictionary = {} # task_id -> cell_id
var _worker_mutex := Mutex.new()
var _completed_results: Dictionary = {} # cell_id -> {gen, lod, data, compute_us}

var _teleport_gen := 1
var _poll_timer := 0.0
var _last_eval_pos := Vector3(1e9, 0.0, 1e9)
var _last_player_pos := Vector3.ZERO
var _last_prediction := Vector3.ZERO
var _last_aerial := false
var _contact_tiles := {}
var stats_contact_patches := 0
var stats_max_guard_us := 0
var _est_velocity := Vector3.ZERO
var _worst_load_ms := 12.0
var _use_threads := true

# Persistent world state keyed by stable IDs (independent of loaded/unloaded tile nodes)
var world_state: WorldState = WorldState.new()
var persistent_state: Dictionary = {
	"version": WorldState.SCHEMA_VERSION,
	"visited_landmarks": {},
	"vehicles": {},
	"stats": {"tilled_m2": 0.0, "crops_cut": 0},
}
var state_save_path := SaveStore.DEFAULT_SAVE_PATH

# Telemetry counters for diagnostics & automated tests
var stats_tiles_built := 0
var stats_tiles_evicted := 0
var stats_stale_discarded := 0
var stats_max_frame_us := 0
var stats_load_failures := 0


func setup(game_node: Node3D, force_gdscript_fallback := false) -> void:
	_game = game_node
	_force_fallback = force_gdscript_fallback
	_use_threads = not OS.has_feature("web")
	_low_mobile = OS.has_feature("mobile") or OS.has_feature("web")

	_generator = Gen.new()
	_generator.ensure_main_thread_assets()

	_world_root = _game.get_node_or_null("World10KmRoot") as Node3D
	if _world_root == null:
		_world_root = Node3D.new()
		_world_root.name = "World10KmRoot"
		_game.add_child(_world_root)

	# Hide the old 1.6 km decorative skybox mountain ring (DistantRanges) which spans ±1887m
	# and has zero collision, so our real 10 km playable landscape opens seamlessly around the village!
	var distant_ranges := _game.get_node_or_null("TerrainDetails/DistantRanges") as Node3D
	if distant_ranges != null:
		distant_ranges.visible = false

	# Add the 4 non-destructive village-exit connector roads (N, E, S, W) linking the existing loop!
	if _connectors_node == null:
		_connectors_node = _generator.build_village_connectors()
		_world_root.add_child(_connectors_node)
		_generator.highways.apply_clearance(_game)

	# The mainland continues north. Open water lies on the other three sides.
	if _ocean_node == null:
		_ocean_node = _generator.build_surround_ocean()
		_world_root.add_child(_ocean_node)

	_rebuild_helpers()
	load_persistent_state()

	var p := _get_ground_focus_pos()
	_last_player_pos = p
	prepare_location_sync(p)


func set_force_gdscript_fallback(force: bool) -> void:
	if _force_fallback == force:
		return
	_force_fallback = force
	_rebuild_helpers()


func set_low_mobile_mode(low: bool) -> void:
	if _low_mobile == low:
		return
	_low_mobile = low
	_rebuild_helpers()
	# Update visibility ranges on already-active tiles without reloading them
	var tree0_end := 110.0 if low else 155.0
	var tree1_end := 430.0 if low else 560.0
	var grass_end := 46.0 if low else 78.0
	for tid: int in _tiles:
		var rec: Dictionary = _tiles[tid]
		var node: Node3D = rec.get("node")
		if node == null or not is_instance_valid(node):
			continue
		for ch in node.get_children():
			if ch is MultiMeshInstance3D:
				var cname := String(ch.name)
				if cname.begins_with("TreeL0_"):
					ch.visibility_range_end = tree0_end
					ch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				elif cname.begins_with("TreeL1_"):
					ch.visibility_range_begin = tree0_end if int(rec["active_lod"]) == 0 else 0.0
					ch.visibility_range_end = tree1_end
				elif cname.begins_with("Grass_"):
					ch.visibility_range_end = grass_end


func get_generator() -> Gen:
	return _generator


func sample_height(x: float, z: float) -> float:
	if _generator == null:
		return 0.7
	return _generator.sample_height(x, z)


func _lod2_radius() -> float:
	return LOD2_RADIUS_MOBILE if _low_mobile else LOD2_RADIUS_DESKTOP


func _max_active_tiles() -> int:
	return MAX_ACTIVE_TILES_MOBILE if _low_mobile else MAX_ACTIVE_TILES_DESKTOP


func _rebuild_helpers() -> void:
	_using_native = (not _force_fallback) and ClassDB.class_exists("WorldChunkHelper")
	if _using_native:
		_helper_lod0 = _make_helper(LOD0_RADIUS, LOD0_MARGIN)
		_helper_lod1 = _make_helper(LOD1_RADIUS, LOD1_MARGIN)
		_helper_lod2 = _make_helper(_lod2_radius(), LOD2_MARGIN)
	else:
		_helper_lod0 = null
		_helper_lod1 = null
		_helper_lod2 = null


func _make_helper(act_r: float, unl_m: float):
	var h = ClassDB.instantiate("WorldChunkHelper")
	h.chunk_size = Cfg.TILE_SIZE
	h.active_radius = act_r
	h.unload_margin = unl_m
	# Note: WorldChunkHelper clamps max_cx = floor(max_x / chunk_size), so pass max - 1.0 to keep indices in -100..+99!
	h.set_world_bounds(Cfg.WORLD_MIN_X, Cfg.WORLD_MAX_X - 1.0, Cfg.WORLD_MIN_Z, Cfg.WORLD_MAX_Z - 1.0)
	return h


# --- Native C++ & Identical GDScript Fallback Selection ---

func compute_tier_delta(pos: Vector3, loaded_cells: Array[Vector2i], act_r: float, unl_m: float, helper = null) -> Dictionary:
	if _using_native and helper != null:
		var signed_loaded: Array[Vector2i] = []
		for c: Vector2i in loaded_cells:
			signed_loaded.append(Cfg.cell_to_signed_chunk(c))
		var raw: Dictionary = helper.compute_chunk_delta(pos, signed_loaded)
		var out_load: Array[Vector2i] = []
		var out_unload: Array[Vector2i] = []
		for raw_l in raw["load"]:
			var cell := Cfg.signed_chunk_to_cell(raw_l as Vector2i)
			if cell != Cfg.INVALID_CELL:
				out_load.append(cell)
		for raw_u in raw["unload"]:
			var cell := Cfg.signed_chunk_to_cell(raw_u as Vector2i)
			if cell != Cfg.INVALID_CELL:
				out_unload.append(cell)
		return {"load": out_load, "unload": out_unload}
	return gdscript_compute_tier_delta(pos, loaded_cells, act_r, unl_m)


func gdscript_compute_tier_delta(pos: Vector3, loaded_cells: Array[Vector2i], act_r: float, unl_m: float) -> Dictionary:
	var load_r_sq := act_r * act_r
	var unload_r := act_r + unl_m
	var unload_r_sq := unload_r * unload_r

	var loaded_set := {}
	var to_unload: Array[Vector2i] = []
	for c: Vector2i in loaded_cells:
		loaded_set[c] = true
		var rx0 := Cfg.WORLD_MIN_X + float(c.x) * Cfg.TILE_SIZE
		var rz0 := Cfg.WORLD_MIN_Z + float(c.y) * Cfg.TILE_SIZE
		if _rect_dist_sq(pos.x, pos.z, rx0, rx0 + Cfg.TILE_SIZE, rz0, rz0 + Cfg.TILE_SIZE) > unload_r_sq:
			to_unload.append(c)

	var min_cx := maxi(int(floor((pos.x - act_r - Cfg.WORLD_MIN_X) / Cfg.TILE_SIZE)), 0)
	var max_cx := mini(int(floor((pos.x + act_r - Cfg.WORLD_MIN_X) / Cfg.TILE_SIZE)), Cfg.GRID_COLS - 1)
	var min_cz := maxi(int(floor((pos.z - act_r - Cfg.WORLD_MIN_Z) / Cfg.TILE_SIZE)), 0)
	var max_cz := mini(int(floor((pos.z + act_r - Cfg.WORLD_MIN_Z) / Cfg.TILE_SIZE)), Cfg.GRID_ROWS - 1)

	var to_load: Array[Vector2i] = []
	for cx in range(min_cx, max_cx + 1):
		for cz in range(min_cz, max_cz + 1):
			var c := Vector2i(cx, cz)
			if loaded_set.has(c):
				continue
			var rx0 := Cfg.WORLD_MIN_X + float(cx) * Cfg.TILE_SIZE
			var rz0 := Cfg.WORLD_MIN_Z + float(cz) * Cfg.TILE_SIZE
			if _rect_dist_sq(pos.x, pos.z, rx0, rx0 + Cfg.TILE_SIZE, rz0, rz0 + Cfg.TILE_SIZE) <= load_r_sq:
				to_load.append(c)

	return {"load": to_load, "unload": to_unload}


static func _rect_dist_sq(px: float, pz: float, rx0: float, rx1: float, rz0: float, rz1: float) -> float:
	var dx := maxf(rx0 - px, maxf(0.0, px - rx1))
	var dz := maxf(rz0 - pz, maxf(0.0, pz - rz1))
	return dx * dx + dz * dz


# --- Focus, Velocity Prediction & Synchronous Teleport Sync ---

func _get_ground_focus_pos() -> Vector3:
	if _game != null and _game.get("player") != null:
		return (_game.player as Node3D).global_position
	return Vector3.ZERO


func _get_predicted_pos(cur_pos: Vector3, dt: float) -> Vector3:
	var vel := Vector3.ZERO
	if _game != null and _game.get("player") != null:
		var p_node = _game.player
		if p_node is CharacterBody3D:
			vel = (p_node as CharacterBody3D).velocity
	if vel.length_squared() < 0.25 and dt > 0.001:
		vel = (cur_pos - _last_player_pos) / dt
	_est_velocity = _est_velocity.lerp(Vector3(vel.x, 0.0, vel.z), 0.35)
	var spd := _est_velocity.length()
	if spd < 1.5:
		return cur_pos
	# Predict aggressively ahead while driving fast cars/bikes (up to 480 m ahead = ~12s before arrival!)
	# so LOD0 tiles finish on worker threads long before the vehicle ever reaches a seam!
	var load_s := clampf(_worst_load_ms / 1000.0 + 1.8, 1.8, 3.8)
	var brake_dist := (spd * spd) / 18.0
	var lead_dist := minf(spd * load_s + brake_dist, 480.0)
	var pred := cur_pos + _est_velocity.normalized() * lead_dist
	pred.x = clampf(pred.x, Cfg.WORLD_MIN_X, Cfg.WORLD_MAX_X)
	pred.z = clampf(pred.z, Cfg.WORLD_MIN_Z, Cfg.WORLD_MAX_Z)
	return pred


func _is_aerial_camera() -> bool:
	var vp := get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	return cam != null and (cam.name == "WholeMap" or cam.global_position.y > 150.0)


func prepare_location_sync(target_pos: Vector3) -> void:
	## Synchronously builds solid LOD0 collision for the destination cell & immediate neighbors
	## before releasing player/vehicle movement after a teleport or save load!
	if _generator == null or _world_root == null:
		return
	_teleport_gen += 1
	_est_velocity = Vector3.ZERO
	_last_player_pos = target_pos
	_last_prediction = target_pos
	for tid: int in _contact_tiles.keys():
		_clear_contact(tid)
	# Keep overlapping queued/partially mounted tiles alive. Evaluation
	# retires off-route records and collection rejects stale worker results.

	var center_cell := Cfg.world_to_cell(
		clampf(target_pos.x, Cfg.WORLD_MIN_X, Cfg.WORLD_MAX_X),
		clampf(target_pos.z, Cfg.WORLD_MIN_Z, Cfg.WORLD_MAX_Z)
	)
	if center_cell != Cfg.INVALID_CELL:
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				var c := Vector2i(center_cell.x + dx, center_cell.y + dz)
				var tid := Cfg.cell_to_id(c)
				if tid < 0:
					continue
				if Cfg.cell_village_relation(c) == Cfg.VILLAGE_FULL:
					continue
				var r := Cfg.cell_rect(c)
				# Only tiles touching the arrival area must block a teleport.
				if r.grow(36.0).has_point(Vector2(target_pos.x, target_pos.z)):
					_ensure_tile_sync(c, 0)

	# Re-evaluate full desired tiers around destination and immediately retire far stale tiles
	_last_eval_pos = Vector3(1e9, 0.0, 1e9)
	_evaluate_streaming(target_pos, target_pos, false)
	_drain_retire_queue(8000) # fast cleanup of far tiles on teleport
	_record_landmark_visit(target_pos)


func _ensure_tile_sync(cell: Vector2i, lod: int) -> void:
	var tid := Cfg.cell_to_id(cell)
	if tid < 0 or Cfg.cell_village_relation(cell) == Cfg.VILLAGE_FULL:
		return
	var rec: Dictionary = _tiles.get(tid, {})
	if not rec.is_empty() and int(rec["state"]) == STATE_ACTIVE and int(rec["active_lod"]) == lod and is_instance_valid(rec.get("node")):
		rec["last_used_ms"] = Time.get_ticks_msec()
		return
	# Wait for any in-flight worker task on this specific tile before replacing it cleanly
	if not rec.is_empty():
		var in_tid: int = int(rec.get("task_id", -1))
		if in_tid >= 0:
			WorkerThreadPool.wait_for_task_completion(in_tid)
			_in_flight_tasks.erase(in_tid)
			_active_worker_jobs = maxi(0, _active_worker_jobs - 1)
			rec["task_id"] = -1
			_worker_mutex.lock()
			_completed_results.erase(tid)
			_worker_mutex.unlock()
		_request_queue.erase(tid)
		_ready_queue.erase(tid)
		_mount_queue.erase(tid)
		_retire_queue.erase(tid)

	var t0 := Time.get_ticks_usec()
	var data: Dictionary = _generator.compute_tile_data(cell, lod, true)
	var new_node: Node3D = _generator.materialize_tile(data, _low_mobile)
	var elapsed_ms := float(Time.get_ticks_usec() - t0) / 1000.0
	_worst_load_ms = maxf(_worst_load_ms, minf(elapsed_ms, 250.0))

	if not rec.is_empty():
		var old_node: Node3D = rec.get("node")
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()

	_world_root.add_child(new_node)
	_tiles[tid] = {
		"cell": cell,
		"id": tid,
		"state": STATE_ACTIVE,
		"active_lod": lod,
		"target_lod": lod,
		"node": new_node,
		"ready_data": {},
		"task_id": -1,
		"request_gen": _teleport_gen,
		"last_used_ms": Time.get_ticks_msec(),
	}
	if lod == 0 and not _loaded_lod0.has(cell):
		_loaded_lod0.append(cell)
	stats_tiles_built += 1


func _clear_contact(tid: int) -> void:
	if _contact_tiles.has(tid):
		_contact_tiles[tid].queue_free()
		_contact_tiles.erase(tid)


func _guard_active_ground_collision(cur_pos: Vector3) -> void:
	# Never join a worker or rebuild a whole sector on the driving path.
	var velocity: Vector3 = _game.player.velocity
	velocity.y = 0.0
	var ahead := cur_pos + velocity.limit_length(60.0) * 0.32
	for pt: Vector3 in [ahead, cur_pos]:
		var cell := Cfg.world_to_cell(pt.x, pt.z)
		if cell == Cfg.INVALID_CELL or Cfg.cell_village_relation(cell) == Cfg.VILLAGE_FULL:
			continue
		var tid := Cfg.cell_to_id(cell)
		var rec: Dictionary = _tiles.get(tid, {})
		if rec.is_empty():
			_evaluate_streaming(cur_pos, ahead, false)
			rec = _tiles.get(tid, {})
		if rec.is_empty() or (rec["active_lod"] == 0 and is_instance_valid(rec["node"])):
			continue
		if rec["state"] == STATE_REQUESTED and rec["target_lod"] == 0:
			_request_queue.erase(tid)
			_request_queue.push_front(tid)
		var origin := Cfg.cell_origin(cell)
		if not _contact_tiles.has(tid):
			var holder := Node3D.new()
			holder.position = origin
			_world_root.add_child(holder)
			_contact_tiles[tid] = holder
			for bi: int in _generator.world_index[tid]["bridge_ids"]:
				holder.add_child(_generator._build_bridge_node(Cfg.get_bridges()[bi], origin))
		var contact: Node3D = _contact_tiles[tid]
		var local := pt - origin
		var block := Vector2i(clampi(int(local.x / 31.25), 0, 7), clampi(int(local.z / 31.25), 0, 7))
		var key := "patch_%d_%d" % [block.x, block.y]
		if not contact.has_node(key):
			var patch := _generator.build_contact_patch(cell, block, not is_instance_valid(rec["node"]))
			patch.name = key
			contact.add_child(patch)
			stats_contact_patches += 1


func _physics_process(delta: float) -> void:
	if _game == null or _generator == null:
		return
	var cur_pos := _get_ground_focus_pos()
	var t0 := Time.get_ticks_usec()
	_guard_active_ground_collision(cur_pos)
	stats_max_guard_us = maxi(stats_max_guard_us, Time.get_ticks_usec() - t0)
	_poll_timer -= delta
	if _poll_timer <= 0.0:
		var pred_pos := _get_predicted_pos(cur_pos, POLL_INTERVAL - _poll_timer)
		_poll_timer = POLL_INTERVAL
		_last_player_pos = cur_pos
		var aerial := _is_aerial_camera()
		if cur_pos.distance_squared_to(_last_eval_pos) >= 196.0 or pred_pos.distance_squared_to(_last_prediction) >= 625.0 or aerial != _last_aerial or _tiles.is_empty():
			_evaluate_streaming(cur_pos, pred_pos, aerial)
			_last_eval_pos = cur_pos
			_last_prediction = pred_pos
			_last_aerial = aerial
			_record_landmark_visit(cur_pos)


func _process(_delta: float) -> void:
	# A 30 FPS phone can run two or more physics steps per redraw. Spend
	# the mesh upload / scene attachment budget only once per redraw.
	if _game == null or _generator == null:
		return
	_collect_worker_results()
	_dispatch_worker_jobs()
	_process_main_thread_budget()


func _evaluate_streaming(cur_pos: Vector3, pred_pos: Vector3, is_aerial: bool) -> void:
	# 1. Update each tier's loaded sets with native/fallback chunk delta + hysteresis
	var d0 := compute_tier_delta(cur_pos, _loaded_lod0, LOD0_RADIUS, LOD0_MARGIN, _helper_lod0)
	_apply_cell_set_delta(_loaded_lod0, d0)
	# Also ensure predictive trajectory cells (both mid-way & full lead!) enter LOD0 long before seam!
	if pred_pos.distance_squared_to(cur_pos) > 100.0:
		for frac: float in [0.5, 1.0]:
			var wp := cur_pos.lerp(pred_pos, frac)
			var pred_cell := Cfg.world_to_cell(wp.x, wp.z)
			if pred_cell != Cfg.INVALID_CELL:
				for dz in range(-1, 2):
					for dx in range(-1, 2):
						var pc := Vector2i(pred_cell.x + dx, pred_cell.y + dz)
						if Cfg.cell_to_id(pc) >= 0 and not _loaded_lod0.has(pc):
							_loaded_lod0.append(pc)
	# Guarantee the player's current cell is ALWAYS retained in LOD0 (safe ground guarantee!)
	var cur_cell := Cfg.world_to_cell(clampf(cur_pos.x, Cfg.WORLD_MIN_X, Cfg.WORLD_MAX_X), clampf(cur_pos.z, Cfg.WORLD_MIN_Z, Cfg.WORLD_MAX_Z))
	if cur_cell != Cfg.INVALID_CELL and not _loaded_lod0.has(cur_cell):
		_loaded_lod0.append(cur_cell)

	# Aerial camera guard: do NOT force entire map into LOD0/LOD1 — keep LOD0/LOD1 anchored on ground player!
	var d1 := compute_tier_delta(cur_pos, _loaded_lod1, LOD1_RADIUS, LOD1_MARGIN, _helper_lod1)
	_apply_cell_set_delta(_loaded_lod1, d1)

	var lod2_r := _lod2_radius() * (1.25 if is_aerial else 1.0)
	var d2 := compute_tier_delta(cur_pos, _loaded_lod2, lod2_r, LOD2_MARGIN, _helper_lod2 if not is_aerial else null)
	_apply_cell_set_delta(_loaded_lod2, d2)

	# 2. Compute highest desired detail (0 = highest, 1 = mid, 2 = coarse) per desired cell
	var desired: Dictionary = {} # cell_id -> target_lod
	for c: Vector2i in _loaded_lod2:
		if Cfg.cell_village_relation(c) != Cfg.VILLAGE_FULL:
			desired[Cfg.cell_to_id(c)] = 2
	for c: Vector2i in _loaded_lod1:
		if Cfg.cell_village_relation(c) != Cfg.VILLAGE_FULL:
			desired[Cfg.cell_to_id(c)] = 1
	for c: Vector2i in _loaded_lod0:
		if Cfg.cell_village_relation(c) != Cfg.VILLAGE_FULL:
			desired[Cfg.cell_to_id(c)] = 0

	# Enforce hard tile budget (evict farthest LOD2 cells first if above budget)
	var max_tiles := _max_active_tiles()
	if desired.size() > max_tiles:
		var scored: Array = []
		for tid: int in desired:
			var c := Cfg.id_to_cell(tid)
			var cc := Cfg.cell_center(c)
			var dist_sq := Vector2(cc.x - cur_pos.x, cc.z - cur_pos.z).length_squared()
			scored.append([int(desired[tid]), dist_sq, tid])
		scored.sort_custom(func(a, b): return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
		var trimmed: Dictionary = {}
		for i in range(mini(max_tiles, scored.size())):
			var tid: int = int(scored[i][2])
			trimmed[tid] = desired[tid]
		desired = trimmed

	# 3. Enqueue requests for missing or LOD-changed cells (deduplicated!)
	for tid: int in desired:
		var target_lod: int = int(desired[tid])
		if not _tiles.has(tid):
			var c := Cfg.id_to_cell(tid)
			_tiles[tid] = {
				"cell": c,
				"id": tid,
				"state": STATE_REQUESTED,
				"active_lod": -1,
				"target_lod": target_lod,
				"node": null,
				"ready_data": {},
				"task_id": -1,
				"request_gen": _teleport_gen,
				"last_used_ms": Time.get_ticks_msec(),
			}
			_enqueue_request(tid)
		else:
			var rec: Dictionary = _tiles[tid]
			rec["last_used_ms"] = Time.get_ticks_msec()
			var resumed := int(rec["state"]) == STATE_RETIRING
			if resumed:
				_retire_queue.erase(tid)
			if resumed or int(rec["target_lod"]) != target_lod:
				rec["target_lod"] = target_lod
				rec["request_gen"] = _teleport_gen
				rec["ready_data"] = {}
				_ready_queue.erase(tid)
				if int(rec["task_id"]) >= 0:
					rec["state"] = STATE_LOADING
				elif not resumed and int(rec["active_lod"]) == target_lod and rec.get("mount_stage", 4) == 4:
					rec["state"] = STATE_ACTIVE
					_request_queue.erase(tid)
				else:
					rec["state"] = STATE_REQUESTED
					_enqueue_request(tid)

	# 4. Mark tiles no longer in desired set as RETIRING (never retire player's own cell!)
	var safe_tid := Cfg.cell_to_id(cur_cell)
	for tid: int in _tiles.keys():
		if desired.has(tid) or tid == safe_tid:
			continue
		var rec: Dictionary = _tiles[tid]
		if int(rec["state"]) != STATE_RETIRING:
			rec["state"] = STATE_RETIRING
			rec["mount_data"] = {}
			_request_queue.erase(tid)
			_ready_queue.erase(tid)
			_mount_queue.erase(tid)
			if not _retire_queue.has(tid):
				_retire_queue.append(tid)

	# Prioritize request queue: LOD0 closest to player/predicted pos FIRST!
	_request_queue.sort_custom(func(a_id: int, b_id: int):
		var ra: Dictionary = _tiles.get(a_id, {})
		var rb: Dictionary = _tiles.get(b_id, {})
		var la := int(ra.get("target_lod", 2))
		var lb := int(rb.get("target_lod", 2))
		if la != lb:
			return la < lb
		var ca := Cfg.cell_center(Cfg.id_to_cell(a_id))
		var cb := Cfg.cell_center(Cfg.id_to_cell(b_id))
		return Vector2(ca.x - pred_pos.x, ca.z - pred_pos.z).length_squared() < Vector2(cb.x - pred_pos.x, cb.z - pred_pos.z).length_squared()
	)


func _apply_cell_set_delta(loaded: Array[Vector2i], delta: Dictionary) -> void:
	var to_unload: Array = delta["unload"]
	if not to_unload.is_empty():
		var unl := {}
		for c: Vector2i in to_unload:
			unl[c] = true
		var kept: Array[Vector2i] = []
		for c: Vector2i in loaded:
			if not unl.has(c):
				kept.append(c)
		loaded.assign(kept)
	for c: Vector2i in delta["load"]:
		if not loaded.has(c):
			loaded.append(c)


func _enqueue_request(tid: int) -> void:
	if not _request_queue.has(tid):
		_request_queue.append(tid)


func _dispatch_worker_jobs() -> void:
	while not _request_queue.is_empty() and _active_worker_jobs < MAX_CONCURRENT_WORKERS:
		var peek_tid: int = _request_queue[0]
		var peek_lod: int = int(_tiles.get(peek_tid, {}).get("target_lod", 2))
		# Reserve dedicated worker capacity for urgent LOD0 tiles so background LOD1/LOD2 never starves collision!
		if peek_lod > 0 and _active_worker_jobs >= MAX_BG_WORKERS:
			break
		var tid: int = _request_queue.pop_front()
		if not _tiles.has(tid):
			continue
		var rec: Dictionary = _tiles[tid]
		if int(rec["state"]) != STATE_REQUESTED or int(rec["task_id"]) >= 0:
			continue
		var cell: Vector2i = rec["cell"]
		var lod: int = int(rec["target_lod"])
		var gen := _teleport_gen
		rec["request_gen"] = gen
		rec["state"] = STATE_LOADING
		if _use_threads:
			_active_worker_jobs += 1
			var task_id := WorkerThreadPool.add_task(_worker_compute_tile.bind(tid, cell, lod, gen))
			rec["task_id"] = task_id
			_in_flight_tasks[task_id] = tid
		else:
			# Synchronous fallback for Web (no threads)
			var t0 := Time.get_ticks_usec()
			var data := _generator.compute_tile_data(cell, lod, true)
			rec["ready_data"] = data
			rec["state"] = STATE_READY
			_worst_load_ms = maxf(_worst_load_ms, float(Time.get_ticks_usec() - t0) / 1000.0)
			if not _ready_queue.has(tid):
				_ready_queue.append(tid)
			break # 1 synchronous compute per tick on single-threaded Web


func _worker_compute_tile(tid: int, cell: Vector2i, lod: int, gen: int) -> void:
	var t0 := Time.get_ticks_usec()
	var data := _generator.compute_tile_data(cell, lod, true)
	var elapsed_us := Time.get_ticks_usec() - t0
	_worker_mutex.lock()
	_completed_results[tid] = {"gen": gen, "lod": lod, "data": data, "compute_us": elapsed_us}
	_worker_mutex.unlock()


func _collect_worker_results() -> void:
	var finished: Dictionary = {}
	_worker_mutex.lock()
	if not _completed_results.is_empty():
		finished = _completed_results.duplicate()
		_completed_results.clear()
	_worker_mutex.unlock()

	for tid: int in finished:
		_active_worker_jobs = maxi(0, _active_worker_jobs - 1)
		var res: Dictionary = finished[tid]
		var compute_ms := float(res["compute_us"]) / 1000.0
		_worst_load_ms = maxf(_worst_load_ms * 0.995, minf(compute_ms, 200.0))

		if not _tiles.has(tid):
			stats_stale_discarded += 1
			continue
		var rec: Dictionary = _tiles[tid]
		var task_id: int = int(rec.get("task_id", -1))
		if task_id >= 0:
			WorkerThreadPool.wait_for_task_completion(task_id)
			_in_flight_tasks.erase(task_id)
			rec["task_id"] = -1

		# Discard obsolete results from pre-teleport generations or already-retiring tiles!
		if int(res["gen"]) != _teleport_gen or int(rec["state"]) == STATE_RETIRING or int(res["lod"]) != int(rec["target_lod"]):
			stats_stale_discarded += 1
			if int(rec["state"]) != STATE_RETIRING:
				rec["state"] = STATE_REQUESTED
				_enqueue_request(tid)
			continue

		rec["ready_data"] = res["data"]
		rec["state"] = STATE_READY
		if not _ready_queue.has(tid):
			_ready_queue.append(tid)


func _process_main_thread_budget() -> void:
	var frame_t0 := Time.get_ticks_usec()

	# 1. Start Stage 0 (ground + collider + road + bridges) for the highest-priority ready tile!
	if _ready_queue.size() > 1:
		_ready_queue.sort_custom(func(a_id: int, b_id: int):
			var la := int(_tiles.get(a_id, {}).get("target_lod", 2))
			var lb := int(_tiles.get(b_id, {}).get("target_lod", 2))
			return la < lb
		)

	var did_work := false
	while not _ready_queue.is_empty():
		var tid: int = _ready_queue.pop_front()
		if not _tiles.has(tid):
			continue
		var rec: Dictionary = _tiles[tid]
		if int(rec["state"]) != STATE_READY:
			continue
		var data: Dictionary = rec["ready_data"]
		rec["ready_data"] = {}
		if data.is_empty():
			stats_load_failures += 1
			rec["state"] = STATE_REQUESTED
			_enqueue_request(tid)
			continue

		# Replace any short-lived contact surface in the same frame.
		_clear_contact(tid)
		_mount_queue.erase(tid)
		rec["mount_data"] = {}
		rec["mount_stage"] = 4
		var new_node: Node3D = _generator.create_tile_shell(data)
		_generator.materialize_tile_stage(new_node, data, 0, _low_mobile)
		_world_root.add_child(new_node)
		var old_node: Node3D = rec.get("node")
		if old_node != null and is_instance_valid(old_node):
			old_node.queue_free()
		rec["node"] = new_node
		rec["active_lod"] = int(data["lod"])
		rec["state"] = STATE_ACTIVE
		rec["last_used_ms"] = Time.get_ticks_msec()
		stats_tiles_built += 1
		did_work = true

		# LOD0 & LOD1 tiles drip-feed Stages 1..3 cleanly across subsequent frames (LOD2 finishes in Stage 0!)
		if int(data["lod"]) <= 1 and not bool(data.get("empty", true)):
			rec["mount_stage"] = 1
			rec["mount_data"] = data
			if not _mount_queue.has(tid):
				_mount_queue.append(tid)

		# On mobile, at most 1 new Stage-0 tile per frame to eliminate frame-time spikes!
		if _low_mobile or (Time.get_ticks_usec() - frame_t0) >= FRAME_BUDGET_USEC:
			break

	# 2. Advance ONE micro-stage (Water/Landmark -> TreeL0/Crops -> Grass/Colliders) within budget!
	while not _mount_queue.is_empty() and ((not did_work) or (Time.get_ticks_usec() - frame_t0) < FRAME_BUDGET_USEC):
		var mtid: int = _mount_queue.pop_front()
		if not _tiles.has(mtid):
			continue
		var mrec: Dictionary = _tiles[mtid]
		if int(mrec["state"]) != STATE_ACTIVE:
			mrec["mount_data"] = {}
			continue
		var mnode: Node3D = mrec.get("node")
		var mdata: Dictionary = mrec.get("mount_data", {})
		var stg: int = int(mrec.get("mount_stage", 4))
		if mnode == null or not is_instance_valid(mnode) or mdata.is_empty() or stg >= 4:
			mrec["mount_data"] = {}
			continue
		_generator.materialize_tile_stage(mnode, mdata, stg, _low_mobile)
		var next_stg := stg + 1
		var max_stg := 4 if int(mrec["active_lod"]) == 0 else 2
		if next_stg < max_stg:
			mrec["mount_stage"] = next_stg
			_mount_queue.append(mtid)
		else:
			mrec["mount_data"] = {}
			mrec["mount_stage"] = 4
		did_work = true
		if _low_mobile or (Time.get_ticks_usec() - frame_t0) >= FRAME_BUDGET_USEC:
			break

	# 3. Retire at most 1 stale tile per frame when budget allows (prevents Jolt removal spikes!)
	if not _retire_queue.is_empty() and (Time.get_ticks_usec() - frame_t0) < FRAME_BUDGET_USEC:
		_drain_retire_queue(FRAME_BUDGET_USEC - (Time.get_ticks_usec() - frame_t0), 1)

	var frame_elapsed := Time.get_ticks_usec() - frame_t0
	if frame_elapsed > stats_max_frame_us:
		stats_max_frame_us = frame_elapsed


func _drain_retire_queue(budget_us: int, max_count := 32) -> void:
	var t0 := Time.get_ticks_usec()
	var evicted_now := 0
	while not _retire_queue.is_empty() and evicted_now < max_count:
		var tid: int = _retire_queue.pop_front()
		if not _tiles.has(tid):
			continue
		var rec: Dictionary = _tiles[tid]
		if int(rec["state"]) != STATE_RETIRING:
			continue
		# The collector owns task completion and accounting, even after retirement.
		if int(rec.get("task_id", -1)) >= 0:
			_retire_queue.append(tid)
			break
		_clear_contact(tid)
		var node: Node3D = rec.get("node")
		if node != null and is_instance_valid(node):
			node.queue_free()
		_tiles.erase(tid)
		stats_tiles_evicted += 1
		evicted_now += 1
		if (Time.get_ticks_usec() - t0) >= budget_us:
			break


func _exit_tree() -> void:
	# Cleanly join every outstanding worker task before shutdown to avoid exit warnings!
	for task_id: int in _in_flight_tasks.keys():
		WorkerThreadPool.wait_for_task_completion(task_id)
	_in_flight_tasks.clear()
	_worker_mutex.lock()
	_completed_results.clear()
	_worker_mutex.unlock()
	_tiles.clear()
	_request_queue.clear()
	_ready_queue.clear()
	_mount_queue.clear()
	_retire_queue.clear()
	_helper_lod0 = null
	_helper_lod1 = null
	_helper_lod2 = null
	_generator = null


# --- Persistent Gameplay State (Stable IDs, Separate from Loaded Nodes) ---

func _record_landmark_visit(pos: Vector3) -> void:
	var p2 := Vector2(pos.x, pos.z)
	for lid: String in Cfg.DESTINATIONS:
		var info: Dictionary = Cfg.DESTINATIONS[lid]
		var dp: Vector3 = info["pos"]
		if p2.distance_to(Vector2(dp.x, dp.z)) < 95.0:
			var visited: Dictionary = persistent_state["visited_landmarks"]
			if not visited.has(lid):
				visited[lid] = true


func _collect_live_vehicle_nodes() -> Array:
	var out: Array = []
	if _game == null:
		return out
	for v_spec in [
		["apache_bike", "bike.apache160", "EnvironmentMeshes/ApacheBike"],
		["silver_car", "car.silver_vanta", "AddedContent/SilverCarHolder"],
		["blue_car", "car.blue_ev", "AddedContent/BlueCarHolder"],
		["tractor", "tractor.indian", "AddedContent/TractorHolder"],
		["rotavator", "implement.rotavator", "AddedContent/RotavatorHolder"],
		["Kestrel04", "vehicle.kestrel04", "Kestrel04"],
	]:
		var vn := _game.get_node_or_null(String(v_spec[2])) as Node3D
		if vn != null:
			out.append([String(v_spec[0]), String(v_spec[1]), vn])
	var fleet := _game.get_node_or_null("BoatFleet")
	if fleet != null:
		for ch in fleet.get_children():
			if ch is Node3D:
				out.append([String(ch.name), "boat.coral", ch])
	return out


func save_persistent_state(custom_path := "") -> Error:
	var path := custom_path if not custom_path.is_empty() else state_save_path
	world_state.visited_landmarks = (persistent_state.get("visited_landmarks", {}) as Dictionary).duplicate(true)
	world_state.stats = (persistent_state.get("stats", {"tilled_m2": 0.0, "crops_cut": 0}) as Dictionary).duplicate(true)
	if _game != null and _game.get("player") != null:
		var pl := _game.player as Node3D
		var mode := "on_foot"
		if _game.has_meta("active_car") and _game.get_meta("active_car") != null:
			mode = "vehicle"
		elif "riding" in _game and bool(_game.get("riding")):
			mode = "bike"
		elif "swimming" in _game and bool(_game.get("swimming")):
			mode = "swim"
		world_state.set_player_state(pl.global_position, pl.rotation.y, mode)

	for row: Array in _collect_live_vehicle_nodes():
		var inst_id: String = row[0]
		var content_id: String = row[1]
		var vn: Node3D = row[2]
		world_state.set_entity(inst_id, content_id, vn.global_position, vn.rotation.y, "parked")
		persistent_state["vehicles"][inst_id] = {"content_id": content_id, "pos": vn.global_position, "rot_y": vn.rotation.y}

	return SaveStore.save_atomic(world_state, path)


func load_persistent_state(custom_path := "") -> bool:
	var path := custom_path if not custom_path.is_empty() else state_save_path
	if not SaveStore.load_with_recovery(world_state, path):
		return false
	persistent_state["version"] = world_state.schema_version
	persistent_state["visited_landmarks"] = world_state.visited_landmarks.duplicate(true)
	persistent_state["stats"] = world_state.stats.duplicate(true)
	var veh_map := {}
	for inst_id: String in world_state.entities:
		var rec: Dictionary = world_state.entities[inst_id]
		if bool(rec.get("removed", false)):
			continue
		veh_map[inst_id] = {
			"content_id": String(rec.get("content_id", "")),
			"pos": world_state.get_entity_position(inst_id),
			"rot_y": float(rec.get("yaw_rad", 0.0)),
		}
	persistent_state["vehicles"] = veh_map
	return true


func apply_persistent_state_to_scene(restore_player: bool = true) -> int:
	if _game == null:
		return 0
	var restored := 0
	for row: Array in _collect_live_vehicle_nodes():
		var inst_id: String = row[0]
		if not world_state.has_entity(inst_id):
			continue
		var rec: Dictionary = world_state.get_entity(inst_id)
		if bool(rec.get("removed", false)):
			continue
		var vn: Node3D = row[2]
		var target_pos := world_state.get_entity_position(inst_id)
		var target_yaw := float(rec.get("yaw_rad", vn.rotation.y))
		if Cfg.is_inside_world(target_pos.x, target_pos.z):
			vn.global_position = target_pos
			vn.rotation.y = target_yaw
			if "heading" in vn:
				vn.set("heading", target_yaw)
			if vn.has_method("reset_physics_interpolation"):
				vn.reset_physics_interpolation()
			restored += 1
	if restore_player and world_state.has_saved_player_position() and _game.get("player") != null:
		var target_p := world_state.get_player_position()
		if Cfg.is_inside_world(target_p.x, target_p.z):
			prepare_location_sync(target_p)
			if _game.has_method("teleport"):
				_game.teleport(target_p)
			else:
				(_game.player as Node3D).global_position = target_p
	return restored


func get_stats() -> Dictionary:
	var lod0_active := 0
	var lod1_active := 0
	var lod2_active := 0
	var active_total := 0
	for tid: int in _tiles:
		var rec: Dictionary = _tiles[tid]
		if int(rec["state"]) == STATE_ACTIVE:
			active_total += 1
			match int(rec["active_lod"]):
				0: lod0_active += 1
				1: lod1_active += 1
				2: lod2_active += 1
	return {
		"using_native_cpp": _using_native,
		"total_logical_cells": Cfg.TOTAL_CELLS,
		"active_tiles": active_total,
		"lod0_tiles": lod0_active,
		"lod1_tiles": lod1_active,
		"lod2_tiles": lod2_active,
		"tracked_records": _tiles.size(),
		"request_queue": _request_queue.size(),
		"ready_queue": _ready_queue.size(),
		"retire_queue": _retire_queue.size(),
		"active_workers": _active_worker_jobs,
		"tiles_built": stats_tiles_built,
		"tiles_evicted": stats_tiles_evicted,
		"stale_discarded": stats_stale_discarded,
		"load_failures": stats_load_failures,
		"max_frame_us": stats_max_frame_us,
		"max_guard_us": stats_max_guard_us,
		"contact_patches": stats_contact_patches,
		"missing_resources": _generator.get_missing_resources().size() if _generator else 0,
		"tree_species_loaded": _generator.get_loaded_tree_species() if _generator else [],
		"reserved_cities": Cfg.get_future_cities().size(),
	}
