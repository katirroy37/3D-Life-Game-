class_name SaveStore
extends RefCounted
## Atomic, versioned JSON snapshot persistence with backup rotation and legacy v1 ConfigFile migration.
## Write sequence: write <path>.tmp -> validate parse -> rotate existing <path> -> <path>.bak -> move .tmp -> <path>.
## Load sequence: try primary <path> -> fallback <path>.bak -> migrate legacy v1 ConfigFile if encountered.

const _WorldState := preload("res://state/world_state/world_state.gd")

const DEFAULT_SAVE_PATH := "user://world_state_v2.json"
const LEGACY_V1_PATH := "user://world_state_10km.cfg"

const LEGACY_CONTENT_MAP := {
	"apache_bike": "bike.apache160",
	"silver_car": "car.silver_vanta",
	"blue_car": "car.blue_ev",
	"tractor": "tractor.indian",
	"rotavator": "implement.rotavator",
}


static func save_atomic(ws: _WorldState, path: String = DEFAULT_SAVE_PATH) -> Error:
	if ws == null:
		return ERR_INVALID_PARAMETER
	var json_text := JSON.stringify(ws.to_dict(), "\t")
	if json_text.is_empty():
		return ERR_INVALID_DATA

	var tmp_path := path + ".tmp"
	var bak_path := path + ".bak"
	var abs_path := ProjectSettings.globalize_path(path)
	var abs_tmp := ProjectSettings.globalize_path(tmp_path)
	var abs_bak := ProjectSettings.globalize_path(bak_path)

	var wf := FileAccess.open(tmp_path, FileAccess.WRITE)
	if wf == null:
		return FileAccess.get_open_error()
	wf.store_string(json_text)
	wf.flush()
	wf = null

	# Validate written snapshot before touching previous good save!
	if not _validate_json_file(tmp_path):
		if FileAccess.file_exists(tmp_path):
			DirAccess.remove_absolute(abs_tmp)
		return ERR_FILE_CORRUPT

	if FileAccess.file_exists(path):
		if FileAccess.file_exists(bak_path):
			DirAccess.remove_absolute(abs_bak)
		DirAccess.rename_absolute(abs_path, abs_bak)

	var err := DirAccess.rename_absolute(abs_tmp, abs_path)
	if err != OK:
		# Attempt rollback from backup if rename failed
		if FileAccess.file_exists(bak_path) and not FileAccess.file_exists(path):
			DirAccess.rename_absolute(abs_bak, abs_path)
		return err
	return OK


static func load_with_recovery(ws: _WorldState, path: String = DEFAULT_SAVE_PATH) -> bool:
	if ws == null:
		return false
	# 1. Try primary path (handles both schema v2 JSON and legacy v1 ConfigFile!)
	if FileAccess.file_exists(path):
		if _try_load_json(ws, path):
			return true
		if _try_migrate_legacy_cfg(ws, path):
			return true
	# 2. Fall back to .bak backup if primary is missing or corrupted
	var bak_path := path + ".bak"
	if FileAccess.file_exists(bak_path):
		if _try_load_json(ws, bak_path):
			return true
	# 3. Legacy v1 default path migration fallback when loading default save
	if path == DEFAULT_SAVE_PATH and FileAccess.file_exists(LEGACY_V1_PATH):
		if _try_migrate_legacy_cfg(ws, LEGACY_V1_PATH):
			return true
	return false


static func _validate_json_file(path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var text := f.get_as_text()
	f = null
	var parser := JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		return false
	var d: Dictionary = parser.data
	return int(d.get("schema_version", 0)) == _WorldState.SCHEMA_VERSION


static func _try_load_json(ws: _WorldState, path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var text := f.get_as_text()
	f = null
	if not text.strip_edges().begins_with("{"):
		return false
	var parser := JSON.new()
	if parser.parse(text) != OK or not (parser.data is Dictionary):
		return false
	return ws.from_dict(parser.data as Dictionary)


static func _try_migrate_legacy_cfg(ws: _WorldState, path: String) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return false
	var head := f.get_as_text().strip_edges()
	f = null
	# Never misinterpret a corrupted JSON object as an empty legacy ConfigFile!
	# (INI/ConfigFile sections legitimately begin with '[', e.g. '[player]'.)
	if head.is_empty() or head.begins_with("{"):
		return false
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return false
	var has_known := cfg.has_section("meta") or cfg.has_section("player") or cfg.has_section("vehicles") or cfg.has_section("world")
	if not has_known:
		return false
	ws.clear()
	if cfg.has_section_key("player", "position"):
		var pp = cfg.get_value("player", "position")
		if pp is Vector3 and is_finite(pp.x) and is_finite(pp.y) and is_finite(pp.z):
			ws.set_player_state(pp, 0.0, "on_foot")
	for key: String in LEGACY_CONTENT_MAP:
		var pk := key + "_pos"
		if cfg.has_section_key("vehicles", pk):
			var vp = cfg.get_value("vehicles", pk)
			if vp is Vector3 and is_finite(vp.x) and is_finite(vp.y) and is_finite(vp.z):
				var ry := float(cfg.get_value("vehicles", key + "_rot_y", 0.0))
				ws.set_entity(key, String(LEGACY_CONTENT_MAP[key]), vp, ry, "parked")
	var vl = cfg.get_value("world", "visited_landmarks", {})
	if vl is Dictionary:
		ws.visited_landmarks = (vl as Dictionary).duplicate(true)
	return true
