extends Node
## Distance-based sector activation streamer powered by C++ WorldChunkHelper GDExtension
## with a bit-for-bit identical pure-GDScript fallback for Web (wasm32) builds.
## Runs on its own child Node so streaming stays active during EV car driving
## (when car_logic.gd pauses VillageEnvironment._physics_process).

const BOUNDS_MIN_X := -800.0
const BOUNDS_MAX_X := 800.0
const BOUNDS_MIN_Z := -830.0
const BOUNDS_MAX_Z := 570.0

const FLORA_LAYERS := [
	"GrassLayer", "GroundcoverLayer", "DetailLayer",
	"NaturalGrassLayer", "RiverbankLayer", "FarmlandLayer",
]
const DISTANT_PROP_PATHS := [
	"RiversideHouse/HouseMerged",
	"AddedContent/BikeStuntRampHolder",
	"AddedContent/BikeStuntRampEastHolder",
]

const FLORA_CHUNK_SIZE := 128.0
const FLORA_ACTIVE_RADIUS := 175.0
const FLORA_UNLOAD_MARGIN := 36.0

const TREE_CHUNK_SIZE := 160.0
const TREE_ACTIVE_RADIUS := 510.0
const TREE_UNLOAD_MARGIN := 50.0

const POLL_INTERVAL := 0.15
const MOVE_THRESH_SQ := 256.0 # 16m horizontal travel
const JUMP_IMMEDIATE_SQ := 4225.0 # 65m jump triggers instant sync
const MAX_TOGGLES_PER_FRAME := 48

@export var force_gdscript_fallback := false

var _game: Node3D = null
var _using_native := false
var _flora_helper = null
var _tree_helper = null

var _flora_sectors: Dictionary = {} # Vector2i -> Array[Node3D]
var _tree_sectors: Dictionary = {}  # Vector2i -> Array[Node3D]
var _flora_loaded: Array[Vector2i] = []
var _tree_loaded: Array[Vector2i] = []
var _flora_total_nodes := 0
var _tree_total_nodes := 0
var _flora_active_nodes := 0
var _tree_active_nodes := 0

var _last_pos := Vector3(1e9, 0.0, 1e9)
var _last_aerial := false
var _poll_timer := 0.0
var _toggle_queue: Array = [] # Array of [Node3D, bool, bool_is_flora]
var _queue_head := 0
var world_10km: World10KmStreamer = null


func setup(game_node: Node3D) -> void:
	_game = game_node
	_rebuild_helpers()
	_index_world()
	sync_now()
	if world_10km == null:
		world_10km = World10KmStreamer.new()
		world_10km.name = "World10KmStreamer"
		add_child(world_10km)
	world_10km.setup(_game, force_gdscript_fallback)


func set_force_gdscript_fallback(force: bool) -> void:
	if force_gdscript_fallback == force:
		return
	force_gdscript_fallback = force
	_rebuild_helpers()
	if world_10km != null:
		world_10km.set_force_gdscript_fallback(force)
	sync_now()


func set_low_mobile_mode(low: bool) -> void:
	if world_10km != null:
		world_10km.set_low_mobile_mode(low)


func prepare_location_sync(target_pos: Vector3) -> void:
	if world_10km != null:
		world_10km.prepare_location_sync(target_pos)
	sync_now()


func sample_height(x: float, z: float) -> float:
	if world_10km != null:
		return world_10km.sample_height(x, z)
	return 0.7


func _rebuild_helpers() -> void:
	_using_native = (not force_gdscript_fallback) and ClassDB.class_exists("WorldChunkHelper")
	if _using_native:
		_flora_helper = _make_native_helper(FLORA_CHUNK_SIZE, FLORA_ACTIVE_RADIUS, FLORA_UNLOAD_MARGIN)
		_tree_helper = _make_native_helper(TREE_CHUNK_SIZE, TREE_ACTIVE_RADIUS, TREE_UNLOAD_MARGIN)
	else:
		_flora_helper = null
		_tree_helper = null


func _make_native_helper(c_size: float, act_r: float, unl_m: float):
	var h = ClassDB.instantiate("WorldChunkHelper")
	h.chunk_size = c_size
	h.active_radius = act_r
	h.unload_margin = unl_m
	h.set_world_bounds(BOUNDS_MIN_X, BOUNDS_MAX_X, BOUNDS_MIN_Z, BOUNDS_MAX_Z)
	return h


func _index_world() -> void:
	_flora_sectors.clear()
	_tree_sectors.clear()
	_flora_loaded.clear()
	_tree_loaded.clear()
	_flora_total_nodes = 0
	_tree_total_nodes = 0
	_flora_active_nodes = 0
	_tree_active_nodes = 0

	if _game == null:
		return

	# Tier A: Short/Mid Flora MultiMeshes (all have vis_end <= 145m < 175m active radius)
	for lname: String in FLORA_LAYERS:
		var layer := _game.get_node_or_null(lname)
		if layer == null:
			continue
		for ch in layer.get_children():
			if ch is MultiMeshInstance3D and ch.multimesh != null:
				var mmi := ch as MultiMeshInstance3D
				var aabb: AABB = mmi.multimesh.custom_aabb
				var center: Vector3 = mmi.global_transform * (aabb.position + aabb.size * 0.5)
				var cid := Vector2i(floori(center.x / FLORA_CHUNK_SIZE), floori(center.z / FLORA_CHUNK_SIZE))
				if not _flora_sectors.has(cid):
					_flora_sectors[cid] = []
				_flora_sectors[cid].append(mmi)
				mmi.visible = false
				_flora_total_nodes += 1

	# Tier B: Trees (vis_end <= 480m < 510m active radius) + distant static landmark visuals
	var tree_layer := _game.get_node_or_null("TreeLayer")
	if tree_layer != null:
		for ch in tree_layer.get_children():
			if ch is MultiMeshInstance3D and ch.multimesh != null:
				var mmi := ch as MultiMeshInstance3D
				var aabb: AABB = mmi.multimesh.custom_aabb
				var center: Vector3 = mmi.global_transform * (aabb.position + aabb.size * 0.5)
				var cid := Vector2i(floori(center.x / TREE_CHUNK_SIZE), floori(center.z / TREE_CHUNK_SIZE))
				if not _tree_sectors.has(cid):
					_tree_sectors[cid] = []
				_tree_sectors[cid].append(mmi)
				mmi.visible = false
				_tree_total_nodes += 1

	for np: String in DISTANT_PROP_PATHS:
		var prop := _game.get_node_or_null(np) as Node3D
		if prop == null:
			continue
		var p := prop.global_position
		var cid := Vector2i(floori(p.x / TREE_CHUNK_SIZE), floori(p.z / TREE_CHUNK_SIZE))
		if not _tree_sectors.has(cid):
			_tree_sectors[cid] = []
		_tree_sectors[cid].append(prop)
		prop.visible = false
		_tree_total_nodes += 1


func _focus_state() -> Dictionary:
	var vp := get_viewport()
	var cam: Camera3D = vp.get_camera_3d() if vp != null else null
	var pos := Vector3.ZERO
	if cam != null:
		pos = cam.global_position
	elif _game != null and _game.get("player") != null:
		pos = _game.player.global_position
	var aerial := (cam != null and (cam.name == "WholeMap" or cam.global_position.y > 150.0))
	return {"pos": pos, "aerial": aerial}


func sync_now() -> void:
	if _game == null:
		return
	var st := _focus_state()
	sync_immediate(st["pos"], bool(st["aerial"]))


func sync_immediate(pos: Vector3, is_aerial: bool = false) -> void:
	_flush_queue_silently()
	_apply_delta(pos, is_aerial, true)
	_last_pos = pos
	_last_aerial = is_aerial
	set_process(false)


func _flush_queue_silently() -> void:
	if _queue_head < _toggle_queue.size():
		for i in range(_queue_head, _toggle_queue.size()):
			var entry: Array = _toggle_queue[i]
			var node: Node3D = entry[0]
			if is_instance_valid(node):
				node.visible = bool(entry[1])
		_toggle_queue.clear()
		_queue_head = 0


func _physics_process(delta: float) -> void:
	if _game == null:
		return
	_poll_timer -= delta
	if _poll_timer > 0.0:
		return
	_poll_timer = POLL_INTERVAL

	var st := _focus_state()
	var pos: Vector3 = st["pos"]
	var is_aerial: bool = bool(st["aerial"])
	var dx := pos.x - _last_pos.x
	var dz := pos.z - _last_pos.z
	var d_sq := dx * dx + dz * dz
	if d_sq < MOVE_THRESH_SQ and is_aerial == _last_aerial:
		return

	if d_sq > JUMP_IMMEDIATE_SQ or (is_aerial and not _last_aerial):
		sync_immediate(pos, is_aerial)
	else:
		_apply_delta(pos, is_aerial, false)
		_last_pos = pos
		_last_aerial = is_aerial
		if _queue_head < _toggle_queue.size():
			set_process(true)


func _process(_delta: float) -> void:
	var budget := MAX_TOGGLES_PER_FRAME
	while _queue_head < _toggle_queue.size() and budget > 0:
		var entry: Array = _toggle_queue[_queue_head]
		_queue_head += 1
		var node: Node3D = entry[0]
		if is_instance_valid(node):
			node.visible = bool(entry[1])
		budget -= 1
	if _queue_head >= _toggle_queue.size():
		_toggle_queue.clear()
		_queue_head = 0
		set_process(false)


func _apply_delta(pos: Vector3, is_aerial: bool, immediate: bool) -> void:
	# Tier A: Flora
	var flora_delta: Dictionary = _compute_delta(
		pos, _flora_loaded, _flora_helper,
		FLORA_CHUNK_SIZE, FLORA_ACTIVE_RADIUS, FLORA_UNLOAD_MARGIN
	)
	_commit_tier(flora_delta, _flora_sectors, _flora_loaded, immediate, true)

	# Tier B: Trees & Distant Props (all active during WholeMap / high aerial overview)
	var tree_delta: Dictionary
	if is_aerial:
		var loaded_set := {}
		for c: Vector2i in _tree_loaded:
			loaded_set[c] = true
		var to_load: Array[Vector2i] = []
		for cid: Vector2i in _tree_sectors:
			if not loaded_set.has(cid):
				to_load.append(cid)
		var empty_unload: Array[Vector2i] = []
		tree_delta = {"load": to_load, "unload": empty_unload}
	else:
		tree_delta = _compute_delta(
			pos, _tree_loaded, _tree_helper,
			TREE_CHUNK_SIZE, TREE_ACTIVE_RADIUS, TREE_UNLOAD_MARGIN
		)
	_commit_tier(tree_delta, _tree_sectors, _tree_loaded, immediate, false)


func _commit_tier(delta: Dictionary, sectors: Dictionary, loaded: Array[Vector2i], immediate: bool, is_flora: bool) -> void:
	var to_unload: Array = delta["unload"]
	var to_load: Array = delta["load"]
	if to_unload.is_empty() and to_load.is_empty():
		return

	var unload_set := {}
	for raw_u in to_unload:
		var cid: Vector2i = raw_u
		unload_set[cid] = true
		if sectors.has(cid):
			var arr: Array = sectors[cid]
			for node: Node3D in arr:
				if immediate:
					node.visible = false
				else:
					_toggle_queue.append([node, false, is_flora])
			if is_flora:
				_flora_active_nodes -= arr.size()
			else:
				_tree_active_nodes -= arr.size()

	if not unload_set.is_empty():
		var kept: Array[Vector2i] = []
		for c: Vector2i in loaded:
			if not unload_set.has(c):
				kept.append(c)
		loaded.assign(kept)

	for raw_l in to_load:
		var cid: Vector2i = raw_l
		if sectors.has(cid):
			loaded.append(cid)
			var arr: Array = sectors[cid]
			for node: Node3D in arr:
				if immediate:
					node.visible = true
				else:
					_toggle_queue.append([node, true, is_flora])
			if is_flora:
				_flora_active_nodes += arr.size()
			else:
				_tree_active_nodes += arr.size()


func _compute_delta(pos: Vector3, loaded: Array[Vector2i], helper, c_size: float, act_r: float, unl_m: float) -> Dictionary:
	if _using_native and helper != null:
		return helper.compute_chunk_delta(pos, loaded)
	return _gdscript_compute_delta(pos, loaded, c_size, act_r, unl_m)


func _rect_distance_sq(px: float, pz: float, rx0: float, rx1: float, rz0: float, rz1: float) -> float:
	var dx := maxf(rx0 - px, maxf(0.0, px - rx1))
	var dz := maxf(rz0 - pz, maxf(0.0, pz - rz1))
	return dx * dx + dz * dz


func _gdscript_compute_delta(pos: Vector3, loaded: Array[Vector2i], c_size: float, act_r: float, unl_m: float) -> Dictionary:
	var load_r_sq := act_r * act_r
	var unload_r := act_r + unl_m
	var unload_r_sq := unload_r * unload_r

	var loaded_set := {}
	var to_unload: Array[Vector2i] = []
	for c: Vector2i in loaded:
		loaded_set[c] = true
		var rx0 := float(c.x) * c_size
		var rz0 := float(c.y) * c_size
		if _rect_distance_sq(pos.x, pos.z, rx0, rx0 + c_size, rz0, rz0 + c_size) > unload_r_sq:
			to_unload.append(c)

	var min_cx := maxi(floori((pos.x - act_r) / c_size), floori(BOUNDS_MIN_X / c_size))
	var max_cx := mini(floori((pos.x + act_r) / c_size), floori(BOUNDS_MAX_X / c_size))
	var min_cz := maxi(floori((pos.z - act_r) / c_size), floori(BOUNDS_MIN_Z / c_size))
	var max_cz := mini(floori((pos.z + act_r) / c_size), floori(BOUNDS_MAX_Z / c_size))

	var to_load: Array[Vector2i] = []
	for cx in range(min_cx, max_cx + 1):
		for cz in range(min_cz, max_cz + 1):
			var cid := Vector2i(cx, cz)
			if loaded_set.has(cid):
				continue
			var rx0 := float(cx) * c_size
			var rz0 := float(cz) * c_size
			if _rect_distance_sq(pos.x, pos.z, rx0, rx0 + c_size, rz0, rz0 + c_size) <= load_r_sq:
				to_load.append(cid)

	return {"load": to_load, "unload": to_unload}


func get_stats() -> Dictionary:
	var out := {
		"using_native_cpp": _using_native,
		"flora_active_sectors": _flora_loaded.size(),
		"flora_total_sectors": _flora_sectors.size(),
		"flora_active_nodes": _flora_active_nodes,
		"flora_total_nodes": _flora_total_nodes,
		"tree_active_sectors": _tree_loaded.size(),
		"tree_total_sectors": _tree_sectors.size(),
		"tree_active_nodes": _tree_active_nodes,
		"tree_total_nodes": _tree_total_nodes,
		"queued_toggles": maxi(0, _toggle_queue.size() - _queue_head),
	}
	if world_10km != null:
		out["world_10km"] = world_10km.get_stats()
	return out
