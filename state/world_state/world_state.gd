class_name WorldState
extends RefCounted
## Live persistent state for 3D Life City (schema_version = 2).
## Separates permanent world data from loaded SceneTree nodes:
## - Every object has ONE permanent instance_id & content_id.
## - Spatial cell index guarantees relocating an entity from cell A -> cell B removes it
##   from A and indexes it in B (never spawning duplicate copies!).

const _Cfg := preload("res://environment/world_10km_config.gd")

const SCHEMA_VERSION := 2
const DEFAULT_WORLD_SEED := 20261001
const DEFAULT_GENERATOR_VERSION := 1
const CELL_SIZE := _Cfg.TILE_SIZE
const WORLD_MIN := _Cfg.WORLD_MIN_X

var schema_version := SCHEMA_VERSION
var world_seed := DEFAULT_WORLD_SEED
var generator_version := DEFAULT_GENERATOR_VERSION
var game_time_s := 0.0

var player: Dictionary = {
	"has_saved_pos": false,
	"position_m": [1.0, 0.15, 16.0],
	"yaw_rad": 0.0,
	"mode": "on_foot",
}

# instance_id (String) -> {content_id, position_m:[x,y,z], yaw_rad, state, removed, extra:{}}
var entities: Dictionary = {}
# cell_key ("cx,cz") -> Array[String] of instance_ids currently residing in that cell
var _cell_index: Dictionary = {}

var visited_landmarks: Dictionary = {}
var stats: Dictionary = {"tilled_m2": 0.0, "crops_cut": 0}


static func cell_for_pos(pos: Vector3) -> Vector2i:
	var cx := int(floor((pos.x - WORLD_MIN) / CELL_SIZE))
	var cz := int(floor((pos.z - WORLD_MIN) / CELL_SIZE))
	return Vector2i(clampi(cx, 0, _Cfg.GRID_COLS - 1), clampi(cz, 0, _Cfg.GRID_ROWS - 1))


static func _cell_key(cell: Vector2i) -> String:
	return "%d,%d" % [cell.x, cell.y]


func clear() -> void:
	entities.clear()
	_cell_index.clear()
	visited_landmarks.clear()
	stats = {"tilled_m2": 0.0, "crops_cut": 0}
	game_time_s = 0.0
	player = {
		"has_saved_pos": false,
		"position_m": [1.0, 0.15, 16.0],
		"yaw_rad": 0.0,
		"mode": "on_foot",
	}


func set_player_state(pos: Vector3, yaw_rad: float = 0.0, mode: String = "on_foot") -> void:
	player = {
		"has_saved_pos": true,
		"position_m": [pos.x, pos.y, pos.z],
		"yaw_rad": yaw_rad,
		"mode": mode,
	}


func get_player_position() -> Vector3:
	var arr = player.get("position_m", [1.0, 0.15, 16.0])
	if arr is Array and arr.size() >= 3:
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3(1.0, 0.15, 16.0)


func has_saved_player_position() -> bool:
	return bool(player.get("has_saved_pos", false))


func set_entity(instance_id: String, content_id: String, pos: Vector3, yaw_rad: float, state: String = "parked", removed: bool = false, extra: Dictionary = {}) -> void:
	if instance_id.is_empty():
		return
	# Remove from previous cell index if entity moved!
	if entities.has(instance_id):
		var old_rec: Dictionary = entities[instance_id]
		var old_pos_arr = old_rec.get("position_m", null)
		if old_pos_arr is Array and old_pos_arr.size() >= 3:
			var old_key := _cell_key(cell_for_pos(Vector3(float(old_pos_arr[0]), float(old_pos_arr[1]), float(old_pos_arr[2]))))
			if _cell_index.has(old_key):
				var arr: Array = _cell_index[old_key]
				arr.erase(instance_id)
				if arr.is_empty():
					_cell_index.erase(old_key)

	var rec := {
		"content_id": content_id,
		"position_m": [pos.x, pos.y, pos.z],
		"yaw_rad": yaw_rad,
		"state": state,
		"removed": removed,
	}
	if not extra.is_empty():
		rec["extra"] = extra.duplicate(true)
	entities[instance_id] = rec

	if not removed:
		var new_key := _cell_key(cell_for_pos(pos))
		if not _cell_index.has(new_key):
			_cell_index[new_key] = []
		var ids: Array = _cell_index[new_key]
		if not ids.has(instance_id):
			ids.append(instance_id)


func get_entity(instance_id: String) -> Dictionary:
	return entities.get(instance_id, {})


func has_entity(instance_id: String) -> bool:
	return entities.has(instance_id)


func get_entity_position(instance_id: String) -> Vector3:
	var rec: Dictionary = entities.get(instance_id, {})
	var arr = rec.get("position_m", null)
	if arr is Array and arr.size() >= 3:
		return Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
	return Vector3.ZERO


func get_entities_in_cell(cell: Vector2i) -> Array:
	var key := _cell_key(cell)
	if not _cell_index.has(key):
		return []
	return (_cell_index[key] as Array).duplicate()


func rebuild_spatial_index() -> void:
	_cell_index.clear()
	for id_key in entities:
		var rec: Dictionary = entities[id_key]
		if bool(rec.get("removed", false)):
			continue
		var arr = rec.get("position_m", null)
		if not (arr is Array and arr.size() >= 3):
			continue
		var pos := Vector3(float(arr[0]), float(arr[1]), float(arr[2]))
		var key := _cell_key(cell_for_pos(pos))
		if not _cell_index.has(key):
			_cell_index[key] = []
		(_cell_index[key] as Array).append(String(id_key))


func to_dict() -> Dictionary:
	return {
		"schema_version": SCHEMA_VERSION,
		"world_seed": world_seed,
		"generator_version": generator_version,
		"game_time_s": game_time_s,
		"player": player.duplicate(true),
		"entities": entities.duplicate(true),
		"visited_landmarks": visited_landmarks.duplicate(true),
		"stats": stats.duplicate(true),
	}


func from_dict(data: Dictionary) -> bool:
	var ver := int(data.get("schema_version", 0))
	if ver != SCHEMA_VERSION:
		return false
	world_seed = int(data.get("world_seed", DEFAULT_WORLD_SEED))
	generator_version = int(data.get("generator_version", DEFAULT_GENERATOR_VERSION))
	game_time_s = float(data.get("game_time_s", 0.0))

	var p_raw = data.get("player", {})
	if p_raw is Dictionary:
		var pm = p_raw.get("position_m", [1.0, 0.15, 16.0])
		if pm is Array and pm.size() >= 3 and _is_finite_xyz(pm):
			player = {
				"has_saved_pos": bool(p_raw.get("has_saved_pos", true)),
				"position_m": [float(pm[0]), float(pm[1]), float(pm[2])],
				"yaw_rad": float(p_raw.get("yaw_rad", 0.0)),
				"mode": String(p_raw.get("mode", "on_foot")),
			}

	entities.clear()
	var e_raw = data.get("entities", {})
	if e_raw is Dictionary:
		for id_k in e_raw:
			var rec = e_raw[id_k]
			if not (rec is Dictionary):
				continue
			var pos_arr = rec.get("position_m", null)
			if not (pos_arr is Array and pos_arr.size() >= 3 and _is_finite_xyz(pos_arr)):
				continue
			entities[String(id_k)] = {
				"content_id": String(rec.get("content_id", "")),
				"position_m": [float(pos_arr[0]), float(pos_arr[1]), float(pos_arr[2])],
				"yaw_rad": float(rec.get("yaw_rad", 0.0)),
				"state": String(rec.get("state", "parked")),
				"removed": bool(rec.get("removed", false)),
			}
			if rec.has("extra") and rec["extra"] is Dictionary:
				entities[String(id_k)]["extra"] = (rec["extra"] as Dictionary).duplicate(true)

	var vl = data.get("visited_landmarks", {})
	visited_landmarks = (vl as Dictionary).duplicate(true) if vl is Dictionary else {}
	var st = data.get("stats", {})
	stats = (st as Dictionary).duplicate(true) if st is Dictionary else {"tilled_m2": 0.0, "crops_cut": 0}
	rebuild_spatial_index()
	return true


static func _is_finite_xyz(arr: Array) -> bool:
	return is_finite(float(arr[0])) and is_finite(float(arr[1])) and is_finite(float(arr[2]))
