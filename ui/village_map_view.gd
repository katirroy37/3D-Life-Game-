extends Control
## Interactive 50 km x 50 km (2500 km^2) India Satellite-Terrain & Bihar Village Hub 2D Map.
## Driven directly by World10KmConfig & india_states.res using exact un-expanded Survey of India
## proportions (true tall J&K/Ladakh crown, accurate Gujarat, Peninsula & Islands), while keeping
## <0.001 m exact round-trip coordinate conversion for teleports & waypoints.
## - Baked 1024x1024 game-terrain Satellite Relief map (with dark-UI vector fallback)
## - Toggleable state borders, biomes, international frontier, rivers, highways & 18 bridges
## - Original Bihar Village hub, 16 playable landmarks, 4 outposts, 30 reserved city sites
## - Live cursor coordinate readout, multi-point distance Measure mode, zoom/pan/pinch & teleport.

signal landmark_selected(landmark_id: String)
signal waypoint_selected(world_xz: Vector2)
signal feature_inspected(info: Dictionary)
signal cursor_moved(world_xz: Vector2, region_name: String, biome_name: String)
signal measure_updated(total_m: float, point_count: int)

const Regions := preload("res://ui/india_regions.gd")
const Cfg := preload("res://environment/world_10km_config.gd")
const RELIEF_TEX_PATH := "res://environment/india_relief_map.png"

const VILLAGE_MIN := Vector2(-360.0, -390.0)
const VILLAGE_MAX := Vector2(280.0, 90.0)

# Un-expanded (_original) geographic atlas bounds (~lon 65.2E..100.6E, lat 5.3N..38.6N)
const ATLAS_MIN := Vector2(-9200.0, -9300.0)
const ATLAS_MAX := Vector2(9600.0, 9900.0)
const ATLAS_CENTER := Vector2(200.0, 300.0)

const BIOME_COLORS := [
	Color("82f3ce"), # 0: Bihar Village
	Color("cbd5e1"), # 1: Himalayas
	Color("6b9e56"), # 2: Indo-Gangetic Plains
	Color("d9a959"), # 3: Thar Desert
	Color("c9b37c"), # 4: Gujarat & Kutch
	Color("3c6e47"), # 5: Central Highlands
	Color("528c63"), # 6: Bengal Delta & East Plains
	Color("2d6a4f"), # 7: Northeast Hills
	Color("3f7d58"), # 8: Western Ghats & Coast
	Color("8f8e4d"), # 9: Deccan & South India
	Color("2ec4b6"), # 10: Indian Islands
]

var view_mode := "world" # "world" (50 km x 50 km India) or "village" (central Bihar Village zoom)
var zoom_factor := 1.0
var pan_center := ATLAS_CENTER

var layers := {
	"relief": true,
	"states": true,
	"biomes": false,
	"frontier": true,
	"roads": true,
	"bridges": true,
	"rivers": true,
	"cities": true,
	"outposts": true,
	"pins": true,
	"labels": true,
	"grid": true,
}

var measure_mode := false
var measure_points: PackedVector2Array = PackedVector2Array()

var route_points: PackedVector2Array = PackedVector2Array()
var landmarks: Array[Dictionary] = []
var outposts: Array[Dictionary] = []
var selected_id := "aangan"
var custom_waypoint := Vector2(1e9, 1e9)
var has_custom_waypoint := false
var player_world_xz := Vector2(1.0, 16.0)
var player_heading_yaw := 0.0
var cursor_world_xz := Vector2.ZERO
var cursor_inside := false
var _last_cursor_emit := 0
var accent := Color("82f3ce")

var _dragging := false
var _drag_moved := false
var _drag_start := Vector2.ZERO
var _drag_last := Vector2.ZERO
var _touch_points: Dictionary = {}
var _pinch_start_dist := 0.0
var _pinch_start_zoom := 1.0

var _biome_tex: ImageTexture = null
var _relief_tex: Texture2D = null
var _relief_checked := false
var _state_rings_d1: Array[PackedVector2Array] = []
var _state_rings_d2: Array[PackedVector2Array] = []
var _state_rings_built := false
var _shoreline_proj: PackedVector2Array = PackedVector2Array()
var _frontier_proj: PackedVector2Array = PackedVector2Array()
var _india_poly_proj: PackedVector2Array = PackedVector2Array()
var _islands_proj: Dictionary = {}
var _geo_proj_built := false


# --- Exact Monotonic Projection Helpers (True Survey of India Proportions) ---

static func _unexpand(wxz: Vector2) -> Vector2:
	return Vector2(Cfg._axis(wxz.x, Cfg.X_OUT, Cfg.X_IN), Cfg._axis(wxz.y, Cfg.Z_OUT, Cfg.Z_IN))


static func _expand_back(oxz: Vector2) -> Vector2:
	return Vector2(Cfg._axis(oxz.x, Cfg.X_IN, Cfg.X_OUT), Cfg._axis(oxz.y, Cfg.Z_IN, Cfg.Z_OUT))


static func _latlon_to_proj(lat: float, lon: float) -> Vector2:
	return Vector2(
		(lon - Cfg.GEO_LON_ORIGIN) * Cfg.M_PER_DEG_LON,
		-(lat - Cfg.GEO_LAT_ORIGIN) * Cfg.M_PER_DEG_LAT
	)


func _ready() -> void:
	custom_minimum_size = Vector2(540, 250)
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	_init_landmarks()
	_init_outposts()
	_load_route()


func _ensure_geo_proj() -> void:
	if _geo_proj_built:
		return
	_geo_proj_built = true
	var sl_raw := Cfg.shoreline()
	_shoreline_proj.resize(sl_raw.size())
	for i in range(sl_raw.size()):
		_shoreline_proj[i] = _unexpand(sl_raw[i])

	var fr_raw := Cfg.india_frontier()
	_frontier_proj.resize(fr_raw.size())
	for i in range(fr_raw.size()):
		_frontier_proj[i] = _unexpand(fr_raw[i])

	var ip_raw := Cfg.india_polygon()
	_india_poly_proj.resize(ip_raw.size())
	for i in range(ip_raw.size()):
		_india_poly_proj[i] = _unexpand(ip_raw[i])

	_islands_proj.clear()
	var isl_dict := Cfg.island_polygons()
	for iid: String in isl_dict:
		var src: PackedVector2Array = isl_dict[iid]
		var dst := PackedVector2Array()
		dst.resize(src.size())
		for i in range(src.size()):
			dst[i] = _unexpand(src[i])
		_islands_proj[iid] = dst


func _ensure_state_rings() -> void:
	if _state_rings_built:
		return
	_state_rings_built = true
	_state_rings_d1.clear()
	_state_rings_d2.clear()
	for region in Regions.regions:
		for part in region[2]:
			for ring: PackedVector2Array in part[1]:
				var pr := PackedVector2Array()
				pr.resize(ring.size())
				for i in range(ring.size()):
					pr[i] = _unexpand(ring[i])
				_state_rings_d1.append(pr)
			for ring2: PackedVector2Array in part[2]:
				var pr2 := PackedVector2Array()
				pr2.resize(ring2.size())
				for i in range(ring2.size()):
					pr2[i] = _unexpand(ring2[i])
				_state_rings_d2.append(pr2)


func _init_landmarks() -> void:
	landmarks.clear()
	var order := [
		"aangan", "pond", "east_bridge", "west_bridge", "riverside",
		"north_pass", "east_mandi", "south_bazaar", "west_lake",
		"kashmir_valley", "thar_desert", "goa_coast", "kanyakumari",
		"assam_hills", "andaman_islands", "lakshadweep", "patna_ganga",
	]
	for lid: String in order:
		if not Cfg.DESTINATIONS.has(lid):
			continue
		var info: Dictionary = Cfg.DESTINATIONS[lid]
		var p3: Vector3 = info["pos"]
		landmarks.append({
			"id": lid,
			"title": String(info["title"]),
			"region": String(info["region"]),
			"pos": Vector2(p3.x, p3.z),
			"is_village": bool(info.get("is_village", false)),
			"color": Color(String(info.get("color", "82f3ce"))),
			"radius": 5.5 if bool(info.get("is_village", false)) else 6.0,
		})


func _init_outposts() -> void:
	outposts.clear()
	for lz: Dictionary in Cfg.LANDMARK_ZONES:
		var lid := String(lz["id"])
		if Cfg.DESTINATIONS.has(lid):
			continue
		var parts := lid.split("_")
		var label_parts := PackedStringArray()
		for part in parts:
			if not part.is_empty():
				label_parts.append(part.capitalize())
		outposts.append({
			"id": lid,
			"title": " ".join(label_parts),
			"pos": lz["center"] as Vector2,
			"radius_m": float(lz["radius"]),
			"biome": Cfg.biome_label(int(lz["biome"])),
		})


func _load_route() -> void:
	if not FileAccess.file_exists("res://environment/assets/river/route.json"):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string("res://environment/assets/river/route.json"))
	if parsed is Dictionary and parsed.has("route"):
		var pts := PackedVector2Array()
		var raw: Array = parsed["route"]
		for i in range(0, raw.size(), 3):
			var p: Array = raw[i]
			pts.append(Vector2(float(p[0]), float(p[2])))
		if raw.size() > 0:
			var last: Array = raw[-1]
			pts.append(Vector2(float(last[0]), float(last[2])))
		route_points = pts


func _ensure_biome_texture() -> ImageTexture:
	if _biome_tex != null:
		return _biome_tex
	var n := 50
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var span := ATLAS_MAX - ATLAS_MIN
	for gz in range(n):
		var oz := ATLAS_MIN.y + (float(gz) + 0.5) * (span.y / float(n))
		for gx in range(n):
			var ox := ATLAS_MIN.x + (float(gx) + 0.5) * (span.x / float(n))
			var w := _expand_back(Vector2(ox, oz))
			if Cfg.is_inside_world(w.x, w.y) and Cfg.is_inside_india(w.x, w.y):
				var bid := clampi(Cfg.dominant_biome(w.x, w.y), 0, BIOME_COLORS.size() - 1)
				var col: Color = BIOME_COLORS[bid]
				col.a = 0.52
				img.set_pixel(gx, gz, col)
			else:
				img.set_pixel(gx, gz, Color(0, 0, 0, 0))
	_biome_tex = ImageTexture.create_from_image(img)
	return _biome_tex


func _ensure_relief_texture() -> Texture2D:
	if _relief_checked:
		return _relief_tex
	_relief_checked = true
	if ResourceLoader.exists(RELIEF_TEX_PATH):
		var res := load(RELIEF_TEX_PATH)
		if res is Texture2D:
			_relief_tex = res as Texture2D
	return _relief_tex


func set_layer_enabled(layer_id: String, enabled: bool) -> void:
	if not layers.has(layer_id):
		return
	layers[layer_id] = enabled
	queue_redraw()


func is_layer_enabled(layer_id: String) -> bool:
	return bool(layers.get(layer_id, false))


func toggle_layer(layer_id: String) -> bool:
	var next := not is_layer_enabled(layer_id)
	set_layer_enabled(layer_id, next)
	return next


func set_measure_mode(enabled: bool) -> void:
	measure_mode = enabled
	if not enabled and measure_points.is_empty():
		measure_updated.emit(0.0, 0)
	queue_redraw()


func clear_measure() -> void:
	measure_points.clear()
	measure_updated.emit(0.0, 0)
	queue_redraw()


func get_measure_total_m() -> float:
	var total := 0.0
	for i in range(1, measure_points.size()):
		total += measure_points[i - 1].distance_to(measure_points[i])
	return total


func set_selected_landmark(landmark_id: String) -> void:
	selected_id = landmark_id
	has_custom_waypoint = false
	queue_redraw()


func set_player_position(world_pos: Vector3, heading_yaw := 0.0) -> void:
	player_world_xz = Vector2(world_pos.x, world_pos.z)
	player_heading_yaw = heading_yaw
	queue_redraw()


func set_accent(color: Color) -> void:
	accent = color
	for lm: Dictionary in landmarks:
		if lm["id"] == "aangan":
			lm["color"] = color
			break
	queue_redraw()


func set_view_mode(mode: String) -> void:
	view_mode = "village" if mode == "village" else "world"
	zoom_factor = 1.0
	pan_center = Vector2(-40.0, -150.0) if view_mode == "village" else ATLAS_CENTER
	queue_redraw()


func toggle_view_mode() -> String:
	set_view_mode("village" if view_mode == "world" else "world")
	return view_mode


func reset_view() -> void:
	set_view_mode(view_mode)


func focus_world_point(world_xz: Vector2, target_zoom := 4.0) -> void:
	if view_mode == "village":
		if world_xz.x < VILLAGE_MIN.x or world_xz.x > VILLAGE_MAX.x or world_xz.y < VILLAGE_MIN.y or world_xz.y > VILLAGE_MAX.y:
			view_mode = "world"
	zoom_factor = clampf(target_zoom, 1.0, 16.0)
	pan_center = _unexpand(world_xz) if view_mode == "world" else world_xz
	_clamp_pan()
	queue_redraw()


func set_zoom(z: float) -> void:
	zoom_factor = clampf(z, 1.0, 16.0)
	_clamp_pan()
	queue_redraw()


func zoom_in() -> void:
	set_zoom(zoom_factor * 1.45)


func zoom_out() -> void:
	set_zoom(zoom_factor / 1.45)


func _clamp_pan() -> void:
	var base := _base_bounds()
	var span := base.size / zoom_factor
	var half_max := (base.size - span) * 0.5
	var base_c := base.position + base.size * 0.5
	pan_center.x = clampf(pan_center.x, base_c.x - half_max.x, base_c.x + half_max.x)
	pan_center.y = clampf(pan_center.y, base_c.y - half_max.y, base_c.y + half_max.y)


func _base_bounds() -> Rect2:
	if view_mode == "village":
		return Rect2(VILLAGE_MIN, VILLAGE_MAX - VILLAGE_MIN)
	return Rect2(ATLAS_MIN, ATLAS_MAX - ATLAS_MIN)


func get_visible_world_bounds() -> Rect2:
	var base := _base_bounds()
	var span := base.size / zoom_factor
	var center := (base.position + base.size * 0.5) if zoom_factor <= 1.001 else pan_center
	return Rect2(center - span * 0.5, span)


func _map_rect() -> Rect2:
	var pad := 10.0
	var inner := Rect2(pad, pad, maxf(10.0, size.x - pad * 2.0), maxf(10.0, size.y - pad * 2.0))
	var wb := get_visible_world_bounds()
	var map_scale := minf(inner.size.x / maxf(wb.size.x, 1.0), inner.size.y / maxf(wb.size.y, 1.0))
	var drawn := wb.size * map_scale
	var origin := inner.position + (inner.size - drawn) * 0.5
	return Rect2(origin, drawn)


func _proj_to_map(p: Vector2) -> Vector2:
	var r := _map_rect()
	var wb := get_visible_world_bounds()
	var tx := (p.x - wb.position.x) / maxf(wb.size.x, 1e-4)
	var tz := (p.y - wb.position.y) / maxf(wb.size.y, 1e-4)
	return Vector2(r.position.x + tx * r.size.x, r.position.y + tz * r.size.y)


func _map_to_proj(screen_pt: Vector2) -> Vector2:
	var r := _map_rect()
	var wb := get_visible_world_bounds()
	var tx := (screen_pt.x - r.position.x) / maxf(r.size.x, 1e-4)
	var tz := (screen_pt.y - r.position.y) / maxf(r.size.y, 1e-4)
	return Vector2(wb.position.x + tx * wb.size.x, wb.position.y + tz * wb.size.y)


func world_to_map(xz: Vector2) -> Vector2:
	## Converts game world (X, Z) metres to control pixel position.
	## In "world" mode uses exact un-expanded Survey of India projection.
	## Compass orientation: North (-Z) is UP (-Y), East (+X) is RIGHT (+X).
	if view_mode == "world":
		return _proj_to_map(_unexpand(xz))
	return _proj_to_map(xz)


func map_to_world(screen_pt: Vector2) -> Vector2:
	## Exact inverse of world_to_map(): converts pixel position back to game world (X, Z) metres.
	var p := _map_to_proj(screen_pt)
	if view_mode == "world":
		return _expand_back(p)
	return p


func _emit_cursor(screen_pos: Vector2) -> void:
	var r := _map_rect()
	var inside := r.has_point(screen_pos)
	cursor_inside = inside
	if not inside:
		return
	var now := Time.get_ticks_msec()
	if now - _last_cursor_emit < 45:
		return
	_last_cursor_emit = now
	var wxz := map_to_world(screen_pos)
	wxz.x = clampf(wxz.x, Cfg.WORLD_MIN_X, Cfg.WORLD_MAX_X)
	wxz.y = clampf(wxz.y, Cfg.WORLD_MIN_Z, Cfg.WORLD_MAX_Z)
	cursor_world_xz = wxz
	var reg := Regions.at(wxz)
	if reg.is_empty():
		reg = Cfg.sea_name(wxz.x, wxz.y) if Cfg.is_in_ocean(wxz.x, wxz.y) else "Mainland"
	var bname := Cfg.biome_label(Cfg.dominant_biome(wxz.x, wxz.y))
	cursor_moved.emit(wxz, reg, bname)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom_in()
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom_out()
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_RIGHT or mb.button_index == MOUSE_BUTTON_MIDDLE:
			_dragging = mb.pressed
			_drag_moved = false
			_drag_start = mb.position
			_drag_last = mb.position
			accept_event()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_dragging = true
				_drag_moved = false
				_drag_start = mb.position
				_drag_last = mb.position
			else:
				var was_click := _dragging and not _drag_moved
				_dragging = false
				if was_click:
					_handle_click(mb.position)
			accept_event()
			return
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		_emit_cursor(mm.position)
		if _dragging:
			if mm.position.distance_to(_drag_start) > 5.0:
				_drag_moved = true
			if _drag_moved and zoom_factor > 1.001:
				var p0 := _map_to_proj(_drag_last)
				var p1 := _map_to_proj(mm.position)
				pan_center -= (p1 - p0)
				_clamp_pan()
				queue_redraw()
			_drag_last = mm.position
			accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touch_points[st.index] = st.position
			if _touch_points.size() == 2:
				var pts := _touch_points.values()
				_pinch_start_dist = maxf(10.0, (pts[0] as Vector2).distance_to(pts[1] as Vector2))
				_pinch_start_zoom = zoom_factor
			elif _touch_points.size() == 1:
				_emit_cursor(st.position)
				_handle_click(st.position)
		else:
			_touch_points.erase(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		var prev: Vector2 = _touch_points.get(sd.index, sd.position)
		_touch_points[sd.index] = sd.position
		if _touch_points.size() >= 2:
			var pts := _touch_points.values()
			var cur_d := maxf(10.0, (pts[0] as Vector2).distance_to(pts[1] as Vector2))
			set_zoom(_pinch_start_zoom * (cur_d / maxf(_pinch_start_dist, 10.0)))
			accept_event()
		elif zoom_factor > 1.05 and sd.relative.length() > 1.0:
			var p0 := _map_to_proj(prev)
			var p1 := _map_to_proj(sd.position)
			pan_center -= (p1 - p0)
			_clamp_pan()
			queue_redraw()
			accept_event()


func _handle_click(click_pos: Vector2) -> void:
	var r := _map_rect()
	if not r.has_point(click_pos):
		return

	# 0. Distance Measure mode captures clicks before selection/teleport
	if measure_mode:
		var mp := map_to_world(click_pos)
		mp.x = clampf(mp.x, Cfg.PLAYABLE_MIN_X, Cfg.PLAYABLE_MAX_X)
		mp.y = clampf(mp.y, Cfg.PLAYABLE_MIN_Z, Cfg.PLAYABLE_MAX_Z)
		measure_points.append(mp)
		measure_updated.emit(get_measure_total_m(), measure_points.size())
		queue_redraw()
		return

	# 1. Active playable landmarks
	if bool(layers["pins"]) or view_mode == "village":
		var best_id := ""
		var best_dist := 24.0
		for lm: Dictionary in landmarks:
			if view_mode == "world" and zoom_factor < 2.5 and bool(lm["is_village"]) and lm["id"] != "aangan":
				continue
			var d: float = click_pos.distance_to(world_to_map(lm["pos"]))
			if d < best_dist:
				best_dist = d
				best_id = String(lm["id"])
		if not best_id.is_empty():
			selected_id = best_id
			has_custom_waypoint = false
			landmark_selected.emit(best_id)
			if Cfg.DESTINATIONS.has(best_id):
				var info: Dictionary = Cfg.DESTINATIONS[best_id]
				var p3: Vector3 = info["pos"]
				feature_inspected.emit({
					"kind": "Bihar Village Hub" if bool(info.get("is_village", false)) else "Playable Landmark",
					"title": String(info["title"]),
					"subtitle": String(info["region"]),
					"desc": String(info.get("desc", "")),
					"pos": p3,
				})
			queue_redraw()
			return

	# 2. Secondary landmark outposts
	if view_mode == "world" and bool(layers["outposts"]):
		for op: Dictionary in outposts:
			if click_pos.distance_to(world_to_map(op["pos"])) < 16.0:
				var op_pos: Vector2 = op["pos"]
				custom_waypoint = op_pos
				has_custom_waypoint = true
				waypoint_selected.emit(op_pos)
				feature_inspected.emit({
					"kind": "Landmark Outpost",
					"title": String(op["title"]),
					"subtitle": String(op["biome"]),
					"desc": "Reserved flat landmark zone (%.0f m clear radius)." % float(op["radius_m"]),
					"pos": Vector3(op_pos.x, 0.0, op_pos.y),
				})
				queue_redraw()
				return

	# 3. Bridges
	if view_mode == "world" and bool(layers["bridges"]):
		for br: Dictionary in Cfg.get_bridges():
			var bp: Vector2 = br["center"]
			if click_pos.distance_to(world_to_map(bp)) < 12.0:
				custom_waypoint = bp
				has_custom_waypoint = true
				waypoint_selected.emit(bp)
				feature_inspected.emit({
					"kind": "Concrete Bridge",
					"title": String(br["name"]),
					"subtitle": String(br["road_id"]).replace("_", " ").capitalize(),
					"desc": "Span %.0f m · Deck Y = %.1f m" % [float(br["length"]), float(br["deck_y"])],
					"pos": Vector3(bp.x, float(br["deck_y"]), bp.y),
				})
				queue_redraw()
				return

	# 4. Future cities
	if view_mode == "world" and bool(layers["cities"]):
		var cities := Cfg.get_future_cities()
		for cid: String in cities:
			var ci: Dictionary = cities[cid]
			var cp: Vector2 = ci["pos"]
			if click_pos.distance_to(world_to_map(cp)) < 13.0:
				custom_waypoint = cp
				has_custom_waypoint = true
				waypoint_selected.emit(cp)
				feature_inspected.emit({
					"kind": "Future City Site (%s)" % String(ci["tier"]).capitalize(),
					"title": String(ci["name"]),
					"subtitle": String(ci["region"]),
					"desc": "Reserved flat pad & highway junction (not yet built).",
					"pos": Vector3(cp.x, 0.0, cp.y),
				})
				queue_redraw()
				return

	# 5. Open terrain click sets a custom teleport waypoint anywhere inside playable bounds
	var wxz := map_to_world(click_pos)
	wxz.x = clampf(wxz.x, Cfg.PLAYABLE_MIN_X, Cfg.PLAYABLE_MAX_X)
	wxz.y = clampf(wxz.y, Cfg.PLAYABLE_MIN_Z, Cfg.PLAYABLE_MAX_Z)
	custom_waypoint = wxz
	has_custom_waypoint = true
	waypoint_selected.emit(wxz)
	var reg := Regions.at(wxz)
	if reg.is_empty():
		reg = Cfg.area_name_at(Vector3(wxz.x, 0.0, wxz.y))
	feature_inspected.emit({
		"kind": "Custom Waypoint",
		"title": reg,
		"subtitle": Cfg.biome_label(Cfg.dominant_biome(wxz.x, wxz.y)),
		"desc": "Tap Spawn Here / Teleport Here to jump to this point.",
		"pos": Vector3(wxz.x, 0.0, wxz.y),
	})
	queue_redraw()


func _draw() -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("10212d")
	bg.border_color = Color(1, 1, 1, 0.22)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(12)
	draw_style_box(bg, Rect2(Vector2.ZERO, size))

	var mr := _map_rect()
	var used_label_boxes: Array[Rect2] = []
	if view_mode == "world":
		_draw_world_india(mr, used_label_boxes)
	else:
		draw_rect(mr, Color("293c24"))
		_draw_village_zoom(mr)

	if view_mode == "world" and bool(layers["outposts"]):
		_draw_outposts(mr)
	if bool(layers["pins"]) or view_mode == "village":
		_draw_landmarks(mr, used_label_boxes)
	if view_mode == "world" and bool(layers["cities"]):
		_draw_future_cities(mr, used_label_boxes)
	_draw_player_and_waypoint(mr)
	_draw_measure_overlay(mr)
	_draw_compass_and_scale(mr)


func _poly_to_screen(poly_world: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(poly_world.size())
	for i in range(poly_world.size()):
		out[i] = world_to_map(poly_world[i])
	return out


func _proj_poly_to_screen(poly_proj: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(poly_proj.size())
	for i in range(poly_proj.size()):
		out[i] = _proj_to_map(poly_proj[i])
	return out


func _draw_dashed_polyline(pts: PackedVector2Array, col: Color, width: float, dash_px := 6.0, gap_px := 4.0) -> void:
	if pts.size() < 2:
		return
	var step := maxf(dash_px + gap_px, 0.5)
	var acc := 0.0
	for i in range(pts.size() - 1):
		var a := pts[i]
		var b := pts[i + 1]
		var seg_len := a.distance_to(b)
		if seg_len < 0.25:
			continue
		var d := (b - a) / seg_len
		var pos := 0.0
		var guard := 0
		while pos < seg_len and guard < 2000:
			guard += 1
			var mod_p := fposmod(acc, step)
			if mod_p < dash_px:
				var take := minf(maxf(dash_px - mod_p, 0.25), seg_len - pos)
				draw_line(a + d * pos, a + d * (pos + take), col, width, true)
				pos += take
				acc += take
			else:
				var skip := minf(maxf(step - mod_p, 0.25), seg_len - pos)
				pos += skip
				acc += skip


func _draw_non_overlapping_label(font: Font, pos: Vector2, text: String, fs: int, color: Color, mr: Rect2, used: Array[Rect2], centered := false) -> bool:
	var sz := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
	var draw_pos := pos - Vector2(sz.x * 0.5, 0.0) if centered else pos
	var box := Rect2(draw_pos - Vector2(2.0, float(fs)), sz + Vector2(4.0, 4.0))
	if not mr.grow(-3.0).encloses(box):
		return false
	for u: Rect2 in used:
		if u.intersects(box):
			return false
	used.append(box)
	var shd := Color(0, 0, 0, 0.85)
	draw_string(font, draw_pos + Vector2(1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, shd)
	draw_string(font, draw_pos + Vector2(-1, -1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, shd)
	draw_string(font, draw_pos + Vector2(1, -1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.65))
	draw_string(font, draw_pos + Vector2(-1, 1), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.65))
	draw_string(font, draw_pos, text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, color)
	return true


func _draw_world_india(mr: Rect2, used_labels: Array[Rect2]) -> void:
	_ensure_geo_proj()
	_ensure_state_rings()
	var wb := get_visible_world_bounds()
	var scale_px := mr.size.x / maxf(wb.size.x, 1.0)
	var rtex := _ensure_relief_texture() if bool(layers["relief"]) else null
	var use_relief := rtex != null
	var coast_scr := _proj_poly_to_screen(_shoreline_proj)
	var tl := _proj_to_map(ATLAS_MIN)
	var br := _proj_to_map(ATLAS_MAX)

	# 1. Surrounding deep ocean backdrop
	draw_rect(mr, Color("07263f") if use_relief else Color("0b3550"))

	if use_relief:
		# Game-built 1024x1024 Satellite-Terrain India relief map aligned 1:1 to ATLAS_MIN..ATLAS_MAX
		draw_texture_rect(rtex, Rect2(tl, br - tl), false)
		if bool(layers["biomes"]):
			draw_texture_rect(_ensure_biome_texture(), Rect2(tl, br - tl), false, Color(1, 1, 1, 0.48))
	else:
		# Dark-UI vector fallback mode (zero white textbook style!)
		var inland_proj := PackedVector2Array([Vector2(ATLAS_MIN.x - 10.0, _shoreline_proj[0].y)])
		inland_proj.append_array(_shoreline_proj)
		inland_proj.append(Vector2(ATLAS_MAX.x + 10.0, _shoreline_proj[_shoreline_proj.size() - 1].y))
		inland_proj.append(Vector2(ATLAS_MAX.x + 10.0, ATLAS_MIN.y - 10.0))
		inland_proj.append(Vector2(ATLAS_MIN.x - 10.0, ATLAS_MIN.y - 10.0))

		draw_polyline(coast_scr, Color("145475"), maxf(5.0, 260.0 * scale_px), true)
		draw_polyline(coast_scr, Color("1f8890"), maxf(3.0, 110.0 * scale_px), true)
		draw_colored_polygon(_proj_poly_to_screen(inland_proj), Color("263934"))
		draw_colored_polygon(_proj_poly_to_screen(_india_poly_proj), Color("466b3c"))
		if bool(layers["biomes"]):
			draw_texture_rect(_ensure_biome_texture(), Rect2(tl, br - tl), false, Color(1, 1, 1, 0.65))
		for isl_id: String in _islands_proj:
			var ip_scr := _proj_poly_to_screen(_islands_proj[isl_id])
			var closed_ip := ip_scr.duplicate()
			closed_ip.append(ip_scr[0])
			draw_polyline(closed_ip, Color("208c96"), maxf(2.6, 80.0 * scale_px), true)
			draw_colored_polygon(ip_scr, Color("538b48"))
			draw_polyline(closed_ip, Color("e5cb94"), maxf(1.0, 16.0 * scale_px), true)

	# 2. Translucent Indian state borders with subtle dark casing
	if bool(layers["states"]):
		var rings := _state_rings_d1 if zoom_factor >= 2.0 else _state_rings_d2
		for rp: PackedVector2Array in rings:
			var sr := _proj_poly_to_screen(rp)
			draw_polyline(sr, Color(0.04, 0.08, 0.10, 0.45), 1.9, true)
			draw_polyline(sr, Color(1.0, 0.98, 0.90, 0.62), 0.9, true)

	# 3. India international frontier dashed line + golden beach coastline highlight
	if bool(layers["frontier"]):
		var fr_scr := _proj_poly_to_screen(_frontier_proj)
		draw_polyline(fr_scr, Color(0.05, 0.09, 0.12, 0.58), 2.8, true)
		_draw_dashed_polyline(fr_scr, Color(0.98, 0.99, 1.0, 0.90), 1.4, 6.0, 4.0)
	draw_polyline(coast_scr, Color(0.92, 0.80, 0.56, 0.68 if use_relief else 1.0), 1.15, true)

	# 4. Subtle lat/lon graticule grid
	if bool(layers["grid"]):
		var g_font := ThemeDB.fallback_font
		var gline_col := Color(1, 1, 1, 0.065)
		var gtxt_col := Color(0.86, 0.93, 0.98, 0.55)
		for lat_deg: float in [32.0, 24.0, 16.0, 8.0]:
			var gy := _proj_to_map(_latlon_to_proj(lat_deg, Cfg.GEO_LON_ORIGIN)).y
			if gy >= mr.position.y + 12.0 and gy <= mr.end.y - 24.0:
				draw_line(Vector2(mr.position.x, gy), Vector2(mr.end.x, gy), gline_col, 0.8)
				draw_string(g_font, Vector2(mr.position.x + 5.0, gy - 2.0), "%d°N" % int(lat_deg), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, gtxt_col)
		for lon_deg: float in [72.0, 80.0, 88.0, 96.0]:
			var gx := _proj_to_map(_latlon_to_proj(Cfg.GEO_LAT_ORIGIN, lon_deg)).x
			if gx >= mr.position.x + 22.0 and gx <= mr.end.x - 36.0:
				draw_line(Vector2(gx, mr.position.y), Vector2(gx, mr.end.y), gline_col, 0.8)
				draw_string(g_font, Vector2(gx + 3.0, mr.position.y + 11.0), "%d°E" % int(lon_deg), HORIZONTAL_ALIGNMENT_LEFT, -1, 8, gtxt_col)

	# 5. Central Bihar Village Hub highlight box
	var v0 := world_to_map(Vector2(Cfg.VILLAGE_MIN_X, Cfg.VILLAGE_MIN_Z))
	var v1 := world_to_map(Vector2(Cfg.VILLAGE_MAX_X, Cfg.VILLAGE_MAX_Z))
	var v_rect := Rect2(v0, v1 - v0).intersection(mr)
	if v_rect.has_area():
		draw_rect(v_rect, Color(accent.r, accent.g, accent.b, 0.16))
		draw_rect(v_rect, Color(accent.r, accent.g, accent.b, 0.65), false, 1.3)

	# 6. Neel Tal Lake, canals, central river & major Indian rivers
	if bool(layers["rivers"]):
		var lake_pts := PackedVector2Array()
		for k in range(28):
			var a := float(k) / 28.0 * TAU
			var wob := 1.0 + 0.08 * sin(a * 3.0 + 0.7) + 0.05 * cos(a * 5.0 - 0.4)
			lake_pts.append(world_to_map(Vector2(Cfg.LAKE_CENTER.x + cos(a) * Cfg.LAKE_RX * wob, Cfg.LAKE_CENTER.y + sin(a) * Cfg.LAKE_RZ * wob)))
		draw_colored_polygon(lake_pts, Color("2e86a6"))

		for c: Dictionary in Cfg.CANALS:
			draw_line(world_to_map(Vector2(float(c["x0"]), float(c["z"]))), world_to_map(Vector2(float(c["x1"]), float(c["z"]))), Color("48a4be"), 1.6, true)

		var rpts := PackedVector2Array()
		for rx in range(-21200, 13000, 110):
			var rz := Cfg.river_center(float(rx))
			if not Cfg.is_in_ocean(float(rx), rz):
				rpts.append(world_to_map(Vector2(float(rx), rz)))
		if rpts.size() >= 2:
			draw_polyline(rpts, Color("256d8c"), 2.1, true)
			draw_polyline(rpts, Color("6ecde4"), 0.95, true)

		var maj_rivers := Cfg.major_river_polylines()
		for rid: String in maj_rivers:
			var rp := _poly_to_screen(maj_rivers[rid])
			if rp.size() >= 2:
				draw_polyline(rp, Color("256d8c"), 2.0, true)
				draw_polyline(rp, Color("6ecde4"), 0.9, true)

	# 7. Connected National Highway Network
	if bool(layers["roads"]):
		var polylines := Cfg.get_road_polylines()
		for road_id: String in polylines:
			var raw: PackedVector2Array = polylines[road_id]
			if raw.size() < 2:
				continue
			var sp := PackedVector2Array()
			var stride := 3 if raw.size() > 90 else 1
			for i in range(0, raw.size(), stride):
				sp.append(world_to_map(raw[i]))
			sp.append(world_to_map(raw[raw.size() - 1]))
			var is_major := road_id.ends_with("_highway")
			draw_polyline(sp, Color("363b36"), 2.2 if is_major else 1.4, true)
			draw_polyline(sp, Color("dfd19d"), 0.95 if is_major else 0.55, true)

	# 8. Concrete Bridges
	if bool(layers["bridges"]):
		for bridge: Dictionary in Cfg.get_bridges():
			var bp := world_to_map(bridge["center"])
			if mr.has_point(bp):
				draw_rect(Rect2(bp - Vector2(2.4, 2.4), Vector2(4.8, 4.8)), Color("e2e8f0"))
				draw_rect(Rect2(bp - Vector2(2.4, 2.4), Vector2(4.8, 4.8)), Color("0f172a"), false, 0.8)

	# 9. Clip mask outside map viewport + subtle frame border
	for band in [Rect2(0, 0, mr.position.x, size.y), Rect2(mr.end.x, 0, size.x - mr.end.x, size.y), Rect2(0, 0, size.x, mr.position.y), Rect2(0, mr.end.y, size.x, size.y - mr.end.y)]:
		draw_rect(band, Color("10212d"))
	draw_rect(mr, Color(1, 1, 1, 0.25), false, 1.0)

	# 10. Crisp Sea, Mountain, Archipelago & State Labels (dark outlined white ink)
	if not bool(layers["labels"]):
		return
	var font := ThemeDB.fallback_font
	var sea_fs := clampi(floori(mr.size.y / 38.0), 9, 13)
	for sl in [
		["Arabian Sea", 16.5, 69.2, Color("a6dae6")],
		["Bay of Bengal", 15.6, 87.6, Color("a6dae6")],
		["Indian Ocean", 6.5, 78.2, Color("a6dae6")],
		["Himalayas", 33.9, 79.0, Color("dbeafe")],
		["Lakshadweep", 9.8, 70.6, Color("99f6e4")],
		["Andaman & Nicobar", 10.6, 92.6, Color("99f6e4")],
	]:
		var pt := _proj_to_map(_latlon_to_proj(float(sl[1]), float(sl[2])))
		_draw_non_overlapping_label(font, pt, String(sl[0]), sea_fs, sl[3], mr, used_labels, true)

	var marker_start := used_labels.size()
	for lm: Dictionary in landmarks:
		if zoom_factor < 2.5 and bool(lm["is_village"]) and lm["id"] != "aangan":
			continue
		used_labels.append(Rect2(world_to_map(lm["pos"]) - Vector2(7, 7), Vector2(14, 14)))
	used_labels.append(Rect2(world_to_map(player_world_xz) - Vector2(10, 10), Vector2(20, 20)))
	var marker_count := used_labels.size() - marker_start

	var fs := clampi(floori(mr.size.y / 54.0 + log(zoom_factor) * 1.8), 8, 13)
	for region in Regions.regions:
		var rname := String(region[0])
		if rname in ["Lakshadweep", "Andaman and Nicobar Islands", "Chandigarh", "Delhi", "Dadra and Nagar Haveli and Daman and Diu", "Puducherry"]:
			continue
		var bounds: Rect2 = region[2][0][0]
		if bounds.size.length() * (mr.size.x / 50000.0) < 18.0 and zoom_factor < 3.0:
			continue
		var anchor := world_to_map(region[1] as Vector2)
		for shift in [0, -14, 16, -26, 28]:
			var candidate := anchor + Vector2(0, shift)
			if shift != 0 and Regions.at(map_to_world(candidate)) != rname:
				continue
			if _draw_non_overlapping_label(font, candidate, rname, fs, Color("fff8dc"), mr, used_labels, true):
				break
	for _i in marker_count:
		used_labels.remove_at(marker_start)


func _draw_village_zoom(mr: Rect2) -> void:
	var river_split := world_to_map(Vector2(VILLAGE_MIN.x, -186.0)).y
	var top_h := clampf(river_split - mr.position.y, 0.0, mr.size.y)
	draw_rect(Rect2(mr.position, Vector2(mr.size.x, top_h)), Color("364f2d"))

	if bool(layers["grid"]):
		for gx in range(-350, 300, 50):
			var px := world_to_map(Vector2(float(gx), VILLAGE_MIN.y)).x
			if px >= mr.position.x and px <= mr.end.x:
				draw_line(Vector2(px, mr.position.y), Vector2(px, mr.end.y), Color(1, 1, 1, 0.06), 1.0)
		for gz in range(-350, 100, 50):
			var py := world_to_map(Vector2(VILLAGE_MIN.x, float(gz))).y
			if py >= mr.position.y and py <= mr.end.y:
				draw_line(Vector2(mr.position.x, py), Vector2(mr.end.x, py), Color(1, 1, 1, 0.06), 1.0)

	var river_pts := PackedVector2Array()
	var rx := VILLAGE_MIN.x
	while rx <= VILLAGE_MAX.x:
		river_pts.append(world_to_map(Vector2(rx, Cfg.river_center(rx))))
		rx += 12.0
	draw_polyline(river_pts, Color("2b6f86"), 14.0, true)
	draw_polyline(river_pts, Color("4aa4ba"), 10.0, true)
	draw_polyline(river_pts, Color("7cd4e8"), 2.2, true)

	var pond_pt := world_to_map(Vector2(43.0, -28.0))
	draw_circle(pond_pt, 9.5, Color("4aa4ba"))
	draw_arc(pond_pt, 9.5, 0, TAU, 24, Color("a6dce8"), 1.5, true)

	if route_points.size() > 1:
		var screen_road := PackedVector2Array()
		for p in route_points:
			screen_road.append(world_to_map(p))
		draw_polyline(screen_road, Color("454943"), 6.0, true)
		draw_polyline(screen_road, Color("cbbd8f"), 1.3, true)
	var lane_pts := PackedVector2Array([
		world_to_map(Vector2(-155.0, 23.0)),
		world_to_map(Vector2(1.0, 16.0)),
		world_to_map(Vector2(137.0, -97.0)),
	])
	draw_polyline(lane_pts, Color("454943"), 6.0, true)
	draw_polyline(lane_pts, Color("cbbd8f"), 1.3, true)

	for bx: float in [140.0, -230.0]:
		var bp := world_to_map(Vector2(bx, Cfg.river_center(bx)))
		draw_rect(Rect2(bp - Vector2(5, 10), Vector2(10, 20)), Color("d8e1e8"))
		draw_rect(Rect2(bp - Vector2(5, 10), Vector2(10, 20)), Color("0f172a"), false, 1.0)


func _draw_outposts(mr: Rect2) -> void:
	for op: Dictionary in outposts:
		var pt := world_to_map(op["pos"] as Vector2)
		if not mr.grow(-2.0).has_point(pt):
			continue
		var s := 4.4
		var diamond := PackedVector2Array([
			pt + Vector2(0, -s), pt + Vector2(s, 0),
			pt + Vector2(0, s), pt + Vector2(-s, 0),
		])
		draw_colored_polygon(diamond, Color("a78bfa"))
		var closed := diamond.duplicate()
		closed.append(diamond[0])
		draw_polyline(closed, Color("0f172a"), 1.1, true)


func _draw_landmarks(mr: Rect2, used_labels: Array[Rect2]) -> void:
	var font := ThemeDB.fallback_font
	var show_lbls := bool(layers["labels"]) or view_mode == "village"
	for lm: Dictionary in landmarks:
		var is_v: bool = bool(lm["is_village"])
		if view_mode == "world" and zoom_factor < 2.5 and is_v and lm["id"] != "aangan":
			continue
		var pt := world_to_map(lm["pos"])
		if not mr.grow(6.0).has_point(pt):
			continue
		var r: float = float(lm["radius"])
		var is_sel: bool = (not has_custom_waypoint and lm["id"] == selected_id)
		if is_sel:
			draw_circle(pt, r + 5.0, Color(accent.r, accent.g, accent.b, 0.30))
			draw_arc(pt, r + 5.0, 0, TAU, 24, accent, 2.0, true)
		draw_circle(pt, r, lm["color"])
		draw_arc(pt, r, 0, TAU, 20, Color("0c1a22"), 1.5, true)

		if not show_lbls:
			continue
		var lbl: String = String(lm["title"])
		if view_mode == "world" and zoom_factor < 2.5 and lm["id"] == "aangan":
			lbl = "Bihar Village"
		elif lm["id"] == "andaman_islands":
			lbl = "Port Blair"
		elif lm["id"] == "lakshadweep":
			lbl = "Kavaratti"
		var offsets := [Vector2(8, 4), Vector2(-font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x - 8, 4), Vector2(-28, -9), Vector2(-28, 16)]
		for off: Vector2 in offsets:
			if _draw_non_overlapping_label(font, pt + off, lbl, 10, Color.WHITE, mr, used_labels):
				break


func _draw_future_cities(mr: Rect2, used_labels: Array[Rect2]) -> void:
	var font := ThemeDB.fallback_font
	var show_lbls := bool(layers["labels"])
	var cities := Cfg.get_future_cities()
	for cid: String in cities:
		var ci: Dictionary = cities[cid]
		var tier: String = String(ci["tier"])
		var show_lbl := show_lbls and ((tier == "metro") or (tier == "major" and zoom_factor >= 1.45) or (zoom_factor >= 2.1))
		var pt := world_to_map(ci["pos"] as Vector2)
		if not mr.grow(-2.0).has_point(pt):
			continue
		var r := 3.2 if tier == "metro" else 2.2
		draw_arc(pt, r, 0, TAU, 14, Color(0.95, 0.90, 0.72, 0.85), 1.3, true)
		draw_circle(pt, 1.0, Color(0.95, 0.90, 0.72, 0.75))
		if show_lbl:
			_draw_non_overlapping_label(font, pt + Vector2(6, 3), String(ci["name"]), 9, Color(0.92, 0.90, 0.76, 0.90), mr, used_labels)


func _draw_player_and_waypoint(mr: Rect2) -> void:
	if has_custom_waypoint:
		var wp := world_to_map(custom_waypoint)
		if mr.grow(6.0).has_point(wp):
			draw_circle(wp, 7.0, Color(accent.r, accent.g, accent.b, 0.35))
			draw_arc(wp, 7.0, 0, TAU, 20, accent, 2.0, true)
			draw_line(wp + Vector2(-5, 0), wp + Vector2(5, 0), Color.WHITE, 1.5)
			draw_line(wp + Vector2(0, -5), wp + Vector2(0, 5), Color.WHITE, 1.5)

	var p_screen := world_to_map(player_world_xz)
	if mr.grow(8.0).has_point(p_screen):
		draw_circle(p_screen, 4.5, Color.WHITE)
		draw_arc(p_screen, 4.5, 0, TAU, 16, Color("0c1a22"), 1.6, true)


func _draw_measure_overlay(mr: Rect2) -> void:
	if measure_points.is_empty():
		return
	var spts := _poly_to_screen(measure_points)
	if spts.size() >= 2:
		_draw_dashed_polyline(spts, Color("fde68a"), 2.2, 7.0, 5.0)
	for sp: Vector2 in spts:
		draw_circle(sp, 4.2, Color("fde68a"))
		draw_arc(sp, 4.2, 0, TAU, 14, Color("0c1a22"), 1.3, true)
	var font := ThemeDB.fallback_font
	var total_m := get_measure_total_m()
	var msg := "Measure: tap 2nd point" if spts.size() < 2 else (
		"Measure (%d pts): %.2f km" % [spts.size(), total_m / 1000.0] if total_m >= 1000.0
		else "Measure (%d pts): %d m" % [spts.size(), roundi(total_m)]
	)
	var sz := font.get_string_size(msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 11)
	var pill := Rect2(mr.position + Vector2(10.0, 8.0), sz + Vector2(14.0, 8.0))
	draw_rect(pill, Color(0.05, 0.11, 0.15, 0.88))
	draw_rect(pill, Color("fde68a"), false, 1.0)
	draw_string(font, pill.position + Vector2(7.0, sz.y + 1.0), msg, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color("fde68a"))


func _draw_compass_and_scale(mr: Rect2) -> void:
	var font := ThemeDB.fallback_font
	# Compass rose (top-right inside map)
	var cc := Vector2(mr.end.x - 20.0, mr.position.y + 20.0)
	draw_circle(cc, 14.0, Color(0.05, 0.11, 0.15, 0.80))
	draw_arc(cc, 14.0, 0, TAU, 20, Color(1, 1, 1, 0.30), 1.0, true)
	draw_line(cc + Vector2(0, 6), cc + Vector2(0, -8), accent, 1.8)
	draw_string(font, cc + Vector2(-4, -9), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, accent)
	draw_string(font, cc + Vector2(-3, 12), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.8, 0.85, 0.9, 0.8))
	draw_string(font, cc + Vector2(8, 3), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.8, 0.85, 0.9, 0.8))
	draw_string(font, cc + Vector2(-13, 3), "W", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.8, 0.85, 0.9, 0.8))

	# Dynamic accurate distance scale bar (bottom-left inside map)
	var wb := get_visible_world_bounds()
	var meters_per_px := wb.size.x / maxf(mr.size.x, 1.0)
	var nice_steps := [5000.0, 2000.0, 1000.0, 500.0, 250.0, 100.0, 50.0]
	var bar_m := 2000.0 if view_mode == "world" else 100.0
	for s: float in nice_steps:
		var px := s / meters_per_px
		if px >= 28.0 and px <= 82.0:
			bar_m = s
			break
	var bar_px := clampf(bar_m / meters_per_px, 24.0, 86.0)
	var sb_pos := Vector2(mr.position.x + 10.0, mr.end.y - 10.0)
	draw_line(sb_pos, sb_pos + Vector2(bar_px, 0), Color.WHITE, 2.0)
	draw_line(sb_pos + Vector2(0, -4), sb_pos + Vector2(0, 2), Color.WHITE, 1.5)
	draw_line(sb_pos + Vector2(bar_px, -4), sb_pos + Vector2(bar_px, 2), Color.WHITE, 1.5)
	var slbl := ("%.1f km" % (bar_m / 1000.0)) if bar_m >= 1000.0 else ("%dm" % roundi(bar_m))
	draw_string(font, sb_pos + Vector2(0, -5), slbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color.WHITE)

	# Compact legend (bottom-right)
	if view_mode == "world" and mr.size.x >= 240.0:
		var leg_p := Vector2(mr.end.x - 106.0, mr.end.y - 10.0)
		draw_arc(leg_p, 3.0, 0, TAU, 12, Color(0.95, 0.90, 0.72, 0.85), 1.2, true)
		draw_string(font, leg_p + Vector2(7, 3), "Future City Site", HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.88, 0.90, 0.82, 0.85))
