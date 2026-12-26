class_name MiniMapHUD
extends Control
## Draggable live "Desh Nav-Radar" Mini-Map HUD for the 50 km x 50 km India open world.
## Features:
## - Circle or Rounded-Square shape, Heading-Up or North-Up rotation
## - Smart Auto-Zoom (Walk 320m / Bike-Car-Boat 1100m / Kestrel 2800m)
## - Cached local coastline, rivers, canals, Neel Tal Lake, roads, Bihar Village box & landmarks
## - Glowing waypoint beacon line & clamped rim arrow when target is outside radar radius
## - Live Region + km/h + ALT m + vehicle-mode pill underneath
## - Tap to open full 50x50 km Atlas; Edit HUD mode unlocks drag-to-reposition with corner snapping.

signal map_tapped
signal layout_changed(norm_pos: Vector2)
signal edit_finished

const Cfg := preload("res://environment/world_10km_config.gd")
const Regions := preload("res://ui/india_regions.gd")

const TELEMETRY_H := 26.0
const SNAP_MARGIN := 14.0
const SNAP_DIST := 22.0

var enabled := true
var shape := "circle"        # "circle" | "square"
var rotation_mode := "heading" # "heading" | "north"
var auto_zoom := true
var map_size_px := 144.0
var hud_opacity := 0.92
var show_roads := true
var show_waypoint := true
var norm_pos := Vector2(0.015, 0.020) # Normalized inside parent viewport

var edit_mode := false
var accent := Color("82f3ce")
var panel_color := Color("11202be0")

var player_pos := Vector3(1.0, 0.15, 16.0)
var heading_deg := 0.0
var speed_kmh := 0.0
var vehicle_tag := "Walk"
var area_label := "Bihar Village"
var radar_radius_m := 340.0

var waypoint_active := false
var waypoint_pos := Vector3.ZERO
var waypoint_label := ""

# Cached local world polylines refreshed only on > 40 m travel or radius shift
var _cache_xz := Vector2(1e9, 1e9)
var _cache_radius := 0.0
var _cached_roads: Array[PackedVector2Array] = []
var _cached_rivers: Array[PackedVector2Array] = []
var _cached_bridges: Array[Dictionary] = []
var _cached_dests: Array[Dictionary] = []
var _cached_cities: Array[Dictionary] = []
var _cached_coast: PackedVector2Array = PackedVector2Array()

# Live blue radar pulse animation state (throttled ~20 FPS while visible)
var _radar_phase := 0.0
var _pulse_accum := 0.0
const RADAR_BLUE := Color("38bdf8")
const RADAR_BLUE_DEEP := Color("0ea5e9")

var _last_draw_pos := Vector3(1e9, 0.0, 1e9)
var _last_draw_deg := -999.0
var _last_draw_speed := -1.0
var _dragging := false
var _drag_offset := Vector2.ZERO
var _done_btn: Button = null
var _reset_btn: Button = null
var _edit_bar: HBoxContainer = null
var _snap_guides_alpha := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP
	_build_edit_controls()
	_apply_box_size()
	resized.connect(_apply_box_size)
	call_deferred("_apply_norm_pos")
	set_process(true)


func _process(delta: float) -> void:
	if not visible:
		return
	_radar_phase = fmod(_radar_phase + delta, TAU * 100.0)
	_pulse_accum += delta
	if _pulse_accum >= 0.05:
		_pulse_accum = 0.0
		queue_redraw()


func _build_edit_controls() -> void:
	_edit_bar = HBoxContainer.new()
	_edit_bar.add_theme_constant_override("separation", 4)
	_edit_bar.visible = false
	add_child(_edit_bar)

	_done_btn = Button.new()
	_done_btn.text = "Done"
	_done_btn.focus_mode = Control.FOCUS_NONE
	_done_btn.add_theme_font_size_override("font_size", 11)
	_done_btn.pressed.connect(func(): set_edit_mode(false))
	_edit_bar.add_child(_done_btn)

	_reset_btn = Button.new()
	_reset_btn.text = "Reset"
	_reset_btn.focus_mode = Control.FOCUS_NONE
	_reset_btn.add_theme_font_size_override("font_size", 11)
	_reset_btn.pressed.connect(func():
		norm_pos = Vector2(0.015, 0.020)
		_apply_norm_pos()
		layout_changed.emit(norm_pos)
		queue_redraw())
	_edit_bar.add_child(_reset_btn)
	_style_edit_buttons()


func _style_edit_buttons() -> void:
	if _done_btn == null:
		return
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = accent
	dsb.set_corner_radius_all(6)
	dsb.content_margin_left = 8
	dsb.content_margin_right = 8
	dsb.content_margin_top = 2
	dsb.content_margin_bottom = 2
	_done_btn.add_theme_stylebox_override("normal", dsb)
	_done_btn.add_theme_stylebox_override("hover", dsb)
	_done_btn.add_theme_stylebox_override("pressed", dsb)
	_done_btn.add_theme_color_override("font_color", Color("0c1a22"))

	var rsb := StyleBoxFlat.new()
	rsb.bg_color = Color("11202be6")
	rsb.border_color = Color(1, 1, 1, 0.35)
	rsb.set_border_width_all(1)
	rsb.set_corner_radius_all(6)
	rsb.content_margin_left = 8
	rsb.content_margin_right = 8
	rsb.content_margin_top = 2
	rsb.content_margin_bottom = 2
	_reset_btn.add_theme_stylebox_override("normal", rsb)
	_reset_btn.add_theme_stylebox_override("hover", rsb)
	_reset_btn.add_theme_stylebox_override("pressed", rsb)
	_reset_btn.add_theme_color_override("font_color", Color.WHITE)


func set_theme_colors(p_accent: Color, p_panel: Color) -> void:
	accent = p_accent
	panel_color = p_panel
	_style_edit_buttons()
	queue_redraw()


func apply_config(cfg: Dictionary) -> void:
	if cfg.has("show_minimap"):
		enabled = bool(cfg["show_minimap"])
	if cfg.has("shape"):
		shape = "square" if String(cfg["shape"]) == "square" else "circle"
	if cfg.has("rotation_mode"):
		rotation_mode = "north" if String(cfg["rotation_mode"]) == "north" else "heading"
	if cfg.has("auto_zoom"):
		auto_zoom = bool(cfg["auto_zoom"])
	if cfg.has("map_size"):
		map_size_px = clampf(float(cfg["map_size"]), 110.0, 210.0)
	if cfg.has("opacity"):
		hud_opacity = clampf(float(cfg["opacity"]), 0.50, 1.00)
	if cfg.has("show_roads"):
		show_roads = bool(cfg["show_roads"])
	if cfg.has("show_waypoint"):
		show_waypoint = bool(cfg["show_waypoint"])
	if cfg.has("norm_x") and cfg.has("norm_y"):
		norm_pos = Vector2(clampf(float(cfg["norm_x"]), 0.0, 1.0), clampf(float(cfg["norm_y"]), 0.0, 1.0))
	modulate = Color(1, 1, 1, hud_opacity)
	_apply_box_size()
	_apply_norm_pos()
	visible = enabled
	queue_redraw()


func set_edit_mode(on: bool) -> void:
	var was_on := edit_mode
	edit_mode = on
	_dragging = false
	_snap_guides_alpha = 1.0 if on else 0.0
	if _edit_bar:
		_edit_bar.visible = on
		_edit_bar.position = Vector2(0.0, size.y + 4.0)
	if on:
		visible = true
		modulate = Color(1, 1, 1, 1.0)
	else:
		modulate = Color(1, 1, 1, hud_opacity)
		visible = enabled
		if was_on:
			layout_changed.emit(norm_pos)
			edit_finished.emit()
	queue_redraw()


func set_waypoint(active: bool, pos: Vector3 = Vector3.ZERO, label: String = "") -> void:
	waypoint_active = active
	waypoint_pos = pos
	waypoint_label = label
	queue_redraw()


func _apply_box_size() -> void:
	var total_h := map_size_px + TELEMETRY_H
	custom_minimum_size = Vector2(map_size_px, total_h)
	size = Vector2(map_size_px, total_h)
	if _edit_bar:
		_edit_bar.position = Vector2(0.0, total_h + 4.0)


func _viewport_size() -> Vector2:
	var p := get_parent() as Control
	if p != null and p.size.x > 10.0 and p.size.y > 10.0:
		return p.size
	if is_inside_tree():
		return get_viewport_rect().size
	return Vector2(1280.0, 720.0)


func _apply_norm_pos() -> void:
	if not is_inside_tree():
		return
	var vs := _viewport_size()
	var max_x := maxf(SNAP_MARGIN, vs.x - size.x - SNAP_MARGIN)
	var max_y := maxf(SNAP_MARGIN, vs.y - size.y - SNAP_MARGIN - (32.0 if edit_mode else 0.0))
	position = Vector2(
		clampf(norm_pos.x * vs.x, SNAP_MARGIN, max_x),
		clampf(norm_pos.y * vs.y, SNAP_MARGIN, max_y)
	)


func _sync_norm_from_pos() -> void:
	var vs := _viewport_size()
	var max_x := maxf(SNAP_MARGIN, vs.x - size.x - SNAP_MARGIN)
	var max_y := maxf(SNAP_MARGIN, vs.y - size.y - SNAP_MARGIN - (32.0 if edit_mode else 0.0))
	position.x = clampf(position.x, SNAP_MARGIN, max_x)
	position.y = clampf(position.y, SNAP_MARGIN, max_y)
	norm_pos = Vector2(position.x / maxf(vs.x, 1.0), position.y / maxf(vs.y, 1.0))


func _snap_position() -> void:
	var vs := _viewport_size()
	var max_x := maxf(SNAP_MARGIN, vs.x - size.x - SNAP_MARGIN)
	var max_y := maxf(SNAP_MARGIN, vs.y - size.y - SNAP_MARGIN - 32.0)
	if absf(position.x - SNAP_MARGIN) < SNAP_DIST:
		position.x = SNAP_MARGIN
	elif absf(position.x - max_x) < SNAP_DIST:
		position.x = max_x
	if absf(position.y - SNAP_MARGIN) < SNAP_DIST:
		position.y = SNAP_MARGIN
	elif absf(position.y - max_y) < SNAP_DIST:
		position.y = max_y


func update_state(pos: Vector3, yaw_rad: float, vel: Vector3, mode_tag: String, place_name: String, should_show: bool) -> void:
	visible = (enabled and should_show) or edit_mode
	if not visible:
		return

	var target_r := 340.0
	if auto_zoom:
		match mode_tag:
			"Kestrel": target_r = 2800.0
			"Car", "Bike", "Boat": target_r = 1100.0
			_: target_r = 340.0
	else:
		target_r = 750.0

	radar_radius_m = lerpf(radar_radius_m, target_r, 0.25)
	if absf(radar_radius_m - target_r) < 12.0:
		radar_radius_m = target_r

	var next_deg := fposmod(-rad_to_deg(yaw_rad), 360.0)
	var spd := Vector2(vel.x, vel.z).length() * 3.6
	var xz := Vector2(pos.x, pos.z)
	if xz.distance_to(_cache_xz) > 40.0 or absf(radar_radius_m - _cache_radius) > 120.0:
		_refresh_local_cache(xz, radar_radius_m)

	var dirty := pos.distance_to(_last_draw_pos) >= 0.8 \
		or absf(wrapf(next_deg - _last_draw_deg, -180.0, 180.0)) >= 0.8 \
		or absf(spd - _last_draw_speed) >= 0.8 \
		or mode_tag != vehicle_tag \
		or place_name != area_label

	player_pos = pos
	heading_deg = next_deg
	speed_kmh = spd
	vehicle_tag = mode_tag
	area_label = place_name
	if dirty:
		_last_draw_pos = pos
		_last_draw_deg = next_deg
		_last_draw_speed = spd
		queue_redraw()


func _refresh_local_cache(xz: Vector2, rad: float) -> void:
	_cache_xz = xz
	_cache_radius = rad
	var box := Rect2(xz - Vector2(rad * 1.45, rad * 1.45), Vector2(rad * 2.9, rad * 2.9))
	_cached_roads.clear()
	_cached_rivers.clear()
	_cached_bridges.clear()
	_cached_dests.clear()
	_cached_coast = PackedVector2Array()

	# Roads inside local box
	var roads := Cfg.get_road_polylines()
	for rid: String in roads:
		var raw: PackedVector2Array = roads[rid]
		var run := PackedVector2Array()
		for i in range(raw.size()):
			var p := raw[i]
			if box.has_point(p):
				run.append(p)
			elif run.size() >= 2:
				_cached_roads.append(run)
				run = PackedVector2Array()
			else:
				run.clear()
		if run.size() >= 2:
			_cached_roads.append(run)

	# Major rivers inside local box
	var maj_r := Cfg.major_river_polylines()
	for rid: String in maj_r:
		var raw: PackedVector2Array = maj_r[rid]
		var run := PackedVector2Array()
		for p: Vector2 in raw:
			if box.has_point(p):
				run.append(p)
			elif run.size() >= 2:
				_cached_rivers.append(run)
				run = PackedVector2Array()
			else:
				run.clear()
		if run.size() >= 2:
			_cached_rivers.append(run)

	# Central village / Narmada / Hooghly river sampled cleanly across box
	var step := maxf(18.0, rad / 18.0)
	var crun := PackedVector2Array()
	var rx := box.position.x
	while rx <= box.end.x:
		var rz := Cfg.river_center(rx)
		var pt := Vector2(rx, rz)
		if box.has_point(pt) and not Cfg.is_in_ocean(rx, rz):
			crun.append(pt)
		elif crun.size() >= 2:
			_cached_rivers.append(crun)
			crun = PackedVector2Array()
		else:
			crun.clear()
		rx += step
	if crun.size() >= 2:
		_cached_rivers.append(crun)

	# Nearby coastline segment
	var coast := Cfg.shoreline()
	var cs := PackedVector2Array()
	for p: Vector2 in coast:
		if box.grow(400.0).has_point(p):
			cs.append(p)
	if cs.size() >= 2:
		_cached_coast = cs

	# Bridges
	for br: Dictionary in Cfg.get_bridges():
		var bp: Vector2 = br["center"]
		if box.has_point(bp):
			_cached_bridges.append({"pos": bp, "name": String(br["name"])})

	# Playable landmarks
	for lid: String in Cfg.DESTINATIONS:
		var info: Dictionary = Cfg.DESTINATIONS[lid]
		var p3: Vector3 = info["pos"]
		var dp := Vector2(p3.x, p3.z)
		if box.has_point(dp):
			var raw_t := String(info["title"])
			_cached_dests.append({
				"pos": dp,
				"title": _short_place_name(lid, raw_t),
				"col": Color(String(info.get("color", "82f3ce"))),
				"is_village": bool(info.get("is_village", false)),
			})

	# Nearby future cities (for place names across open India highways)
	_cached_cities.clear()
	var fc := Cfg.get_future_cities()
	for cid: String in fc:
		var ci: Dictionary = fc[cid]
		var cp: Vector2 = ci["pos"]
		if box.has_point(cp):
			_cached_cities.append({
				"pos": cp,
				"title": String(ci["name"]),
				"tier": String(ci["tier"]),
			})


static func _short_place_name(id: String, fallback: String) -> String:
	match id:
		"aangan": return "Aangan"
		"pond": return "Pond"
		"east_bridge": return "E. Bridge"
		"west_bridge": return "W. Bridge"
		"riverside": return "Riverside"
		"north_pass": return "Shivalik"
		"east_mandi": return "Mandi"
		"south_bazaar": return "Dakshinpura"
		"west_lake": return "Neel Tal"
		"kashmir_valley": return "Kashmir"
		"thar_desert": return "Thar"
		"goa_coast": return "Goa"
		"kanyakumari": return "Kanyakumari"
		"assam_hills": return "Assam Hills"
		"andaman_islands": return "Port Blair"
		"lakshadweep": return "Kavaratti"
		"patna_ganga": return "Ganga Ghat"
		_: return fallback.left(12)


func _gui_input(event: InputEvent) -> void:
	if edit_mode:
		if event is InputEventMouseButton:
			var mb := event as InputEventMouseButton
			if mb.button_index == MOUSE_BUTTON_LEFT:
				_dragging = mb.pressed
				if _dragging:
					_drag_offset = mb.position
				else:
					_snap_position()
					_sync_norm_from_pos()
					layout_changed.emit(norm_pos)
				accept_event()
		elif event is InputEventMouseMotion and _dragging:
			position += (event as InputEventMouseMotion).position - _drag_offset
			_snap_position()
			_sync_norm_from_pos()
			accept_event()
		elif event is InputEventScreenTouch:
			var st := event as InputEventScreenTouch
			_dragging = st.pressed
			if _dragging:
				_drag_offset = st.position
			else:
				_snap_position()
				_sync_norm_from_pos()
				layout_changed.emit(norm_pos)
			accept_event()
		elif event is InputEventScreenDrag and _dragging:
			position += (event as InputEventScreenDrag).relative
			_snap_position()
			_sync_norm_from_pos()
			accept_event()
		return

	# Normal gameplay: single click/tap inside radar opens full 50x50 km Atlas
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed and mb.position.y <= map_size_px:
			map_tapped.emit()
			accept_event()
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed and st.position.y <= map_size_px:
			map_tapped.emit()
			accept_event()


func _world_to_radar(wxz: Vector2, center: Vector2, rad_px: float) -> Vector2:
	var dx := wxz.x - player_pos.x
	var dz := wxz.y - player_pos.z
	var sc := rad_px / maxf(radar_radius_m, 1.0)
	if rotation_mode == "heading":
		var a := -deg_to_rad(heading_deg)
		var ca := cos(a)
		var sa := sin(a)
		return center + Vector2(dx * ca - dz * sa, dx * sa + dz * ca) * sc
	return center + Vector2(dx, dz) * sc


func _inside_radar(pt: Vector2, center: Vector2, rad_px: float) -> bool:
	if shape == "circle":
		return pt.distance_squared_to(center) <= rad_px * rad_px
	return absf(pt.x - center.x) <= rad_px and absf(pt.y - center.y) <= rad_px


func _draw_clipped_polyline(world_pts: PackedVector2Array, center: Vector2, rad_px: float, col: Color, width: float) -> void:
	if world_pts.size() < 2:
		return
	var inner_r := rad_px - 2.0
	for i in range(world_pts.size() - 1):
		var a := _world_to_radar(world_pts[i], center, inner_r)
		var b := _world_to_radar(world_pts[i + 1], center, inner_r)
		if _inside_radar(a, center, inner_r) and _inside_radar(b, center, inner_r):
			draw_line(a, b, col, width, true)


func _draw() -> void:
	if not visible:
		return
	var r := map_size_px * 0.5
	var center := Vector2(r, r)
	var bg_col := Color("071f33") if Cfg.is_in_ocean(player_pos.x, player_pos.z) else Color("0a2335")
	var breathe := 0.5 + 0.5 * sin(_radar_phase * 3.8)
	var pulse_ring_col := Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, 0.45 + 0.45 * breathe)

	# 1. Blue Ball-Radar Backdrop + Concentric Rings + Crosshairs
	if shape == "circle":
		draw_circle(center, r, bg_col)
		draw_arc(center, r * 0.34, 0, TAU, 32, Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, 0.16), 1.0, true)
		draw_arc(center, r * 0.67, 0, TAU, 40, Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, 0.22), 1.0, true)
		draw_line(center + Vector2(-r + 5.0, 0.0), center + Vector2(r - 5.0, 0.0), Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, 0.13), 1.0)
		draw_line(center + Vector2(0.0, -r + 5.0), center + Vector2(0.0, r - 5.0), Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, 0.13), 1.0)
		# Soft outer blue glow breathing like a pulsing blue radar ball
		draw_arc(center, r + 1.0, 0, TAU, 48, Color(RADAR_BLUE_DEEP.r, RADAR_BLUE_DEEP.g, RADAR_BLUE_DEEP.b, 0.18 + 0.28 * breathe), 3.6, true)
		draw_arc(center, r - 1.2, 0, TAU, 48, pulse_ring_col, 2.2, true)
	else:
		var box_sb := StyleBoxFlat.new()
		box_sb.bg_color = bg_col
		box_sb.border_color = pulse_ring_col
		box_sb.set_border_width_all(2)
		box_sb.set_corner_radius_all(14)
		draw_style_box(box_sb, Rect2(Vector2.ZERO, Vector2(map_size_px, map_size_px)))
		draw_arc(center, r * 0.34, 0, TAU, 32, Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, 0.16), 1.0, true)
		draw_arc(center, r * 0.67, 0, TAU, 40, Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, 0.22), 1.0, true)
		draw_line(center + Vector2(-r + 8.0, 0.0), center + Vector2(r - 8.0, 0.0), Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, 0.13), 1.0)
		draw_line(center + Vector2(0.0, -r + 8.0), center + Vector2(0.0, r - 8.0), Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, 0.13), 1.0)

	# 1b. Expanding Blue Sonar Pulse Rings (2 staggered waves) + Rotating Sweep Wedge
	for w_i in range(2):
		var wave_t := fmod(_radar_phase * 0.48 + float(w_i) * 0.5, 1.0)
		var wave_r := maxf(4.0, wave_t * (r - 2.0))
		var wave_a := (1.0 - wave_t) * (1.0 - wave_t) * 0.62
		draw_arc(center, wave_r, 0, TAU, 40, Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, wave_a), 1.8, true)

	var sweep_ang := fmod(_radar_phase * 1.45, TAU) - PI * 0.5
	var fan_pts := PackedVector2Array([center])
	var sweep_span := 0.72 # ~41 deg trailing wedge
	var sweep_r := r - 2.5
	for s_i in range(9):
		var ang := sweep_ang - sweep_span * (1.0 - float(s_i) / 8.0)
		var dir := Vector2(cos(ang), sin(ang))
		var sr := sweep_r if shape == "circle" else minf(sweep_r, (r - 3.0) / maxf(absf(dir.x), absf(dir.y)))
		fan_pts.append(center + dir * sr)
	draw_colored_polygon(fan_pts, Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, 0.18))
	var lead_dir := Vector2(cos(sweep_ang), sin(sweep_ang))
	var lead_r := sweep_r if shape == "circle" else minf(sweep_r, (r - 3.0) / maxf(absf(lead_dir.x), absf(lead_dir.y)))
	draw_line(center, center + lead_dir * lead_r, Color(0.56, 0.89, 1.0, 0.68), 1.6, true)

	# 2. Coastline, rivers, roads, bridges
	if _cached_coast.size() >= 2:
		_draw_clipped_polyline(_cached_coast, center, r, Color("e2c790"), 2.0)

	if show_roads:
		for rv: PackedVector2Array in _cached_rivers:
			_draw_clipped_polyline(rv, center, r, Color("3ea4be"), 3.0)
		for rd: PackedVector2Array in _cached_roads:
			_draw_clipped_polyline(rd, center, r, Color("dfd19d"), 1.8)
		for br: Dictionary in _cached_bridges:
			var sbp := _world_to_radar(br["pos"] as Vector2, center, r - 4.0)
			if _inside_radar(sbp, center, r - 4.0):
				draw_rect(Rect2(sbp - Vector2(2.4, 2.4), Vector2(4.8, 4.8)), Color("e2e8f0"))

	# Landmarks & upcoming city dots inside radar
	var font := ThemeDB.fallback_font
	var label_candidates: Array[Dictionary] = []
	for d: Dictionary in _cached_dests:
		var wpos: Vector2 = d["pos"]
		var dp := _world_to_radar(wpos, center, r - 5.0)
		if _inside_radar(dp, center, r - 5.0):
			var dr := 2.8 if bool(d["is_village"]) else 3.8
			draw_circle(dp, dr, d["col"] as Color)
			draw_arc(dp, dr, 0, TAU, 12, Color("0c1a22"), 1.0, true)
			label_candidates.append({
				"pt": dp, "txt": String(d["title"]), "col": Color("f8fafc"),
				"dist": dp.distance_to(center), "prio": 0,
			})
	for ci: Dictionary in _cached_cities:
		var cp := _world_to_radar(ci["pos"] as Vector2, center, r - 5.0)
		if _inside_radar(cp, center, r - 5.0):
			draw_arc(cp, 2.6, 0, TAU, 12, Color("f2e6b8"), 1.2, true)
			label_candidates.append({
				"pt": cp, "txt": String(ci["title"]), "col": Color("fde68a"),
				"dist": cp.distance_to(center), "prio": 1,
			})
	for br: Dictionary in _cached_bridges:
		var bp := _world_to_radar(br["pos"] as Vector2, center, r - 6.0)
		if _inside_radar(bp, center, r - 6.0):
			label_candidates.append({
				"pt": bp, "txt": String(br["name"]), "col": Color("cbd5e1"),
				"dist": bp.distance_to(center), "prio": 2,
			})

	# 3. Waypoint beacon line + rim arrow
	if show_waypoint and waypoint_active:
		var wp_raw := _world_to_radar(Vector2(waypoint_pos.x, waypoint_pos.z), center, r - 6.0)
		var dv := wp_raw - center
		var clamped := wp_raw
		if dv.length() > r - 8.0:
			clamped = center + dv.normalized() * (r - 8.0)
		draw_line(center, clamped, Color(0.99, 0.90, 0.54, 0.78), 1.6, true)
		var wd := PackedVector2Array([
			clamped + Vector2(0, -4.5), clamped + Vector2(4.5, 0),
			clamped + Vector2(0, 4.5), clamped + Vector2(-4.5, 0),
		])
		draw_colored_polygon(wd, Color("fde68a"))

	# 4. Player facing cone, blue pulsing center blip & directional arrow
	var arrow_ang := -PI * 0.5 if rotation_mode == "heading" else deg_to_rad(heading_deg) - PI * 0.5
	var fwd := Vector2(cos(arrow_ang), sin(arrow_ang))
	var right := Vector2(-fwd.y, fwd.x)
	var cone := PackedVector2Array([
		center,
		center + (fwd * 0.88 - right * 0.44) * 26.0,
		center + (fwd * 0.88 + right * 0.44) * 26.0,
	])
	draw_colored_polygon(cone, Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, 0.28))
	draw_circle(center, 7.0 + 3.0 * breathe, Color(RADAR_BLUE.r, RADAR_BLUE.g, RADAR_BLUE.b, 0.30 * (1.0 - 0.3 * breathe)))
	var arrow := PackedVector2Array([
		center + fwd * 8.5,
		center - fwd * 5.0 + right * 5.5,
		center - fwd * 2.2,
		center - fwd * 5.0 - right * 5.5,
	])
	draw_colored_polygon(arrow, Color.WHITE)
	draw_polyline(PackedVector2Array([arrow[0], arrow[1], arrow[2], arrow[3], arrow[0]]), Color("071e30"), 1.2, true)

	# 5. Rotating N / E / S / W cardinal indicators inside radar rim
	var base_north_ang := -deg_to_rad(heading_deg) - PI * 0.5 if rotation_mode == "heading" else -PI * 0.5
	var rim_pad := r - 11.0
	var used_boxes: Array[Rect2] = [Rect2(center - Vector2(12, 12), Vector2(24, 24))]
	for pair in [["N", 0.0, true], ["E", PI * 0.5, false], ["S", PI, false], ["W", PI * 1.5, false]]:
		var lbl: String = pair[0]
		var ang: float = base_north_ang + float(pair[1])
		var dir := Vector2(cos(ang), sin(ang))
		var cp: Vector2
		if shape == "circle":
			cp = center + dir * rim_pad
		else:
			var edge_scale := rim_pad / maxf(absf(dir.x), absf(dir.y))
			cp = center + dir * edge_scale
		var is_n: bool = bool(pair[2])
		var badge_r := 7.6 if is_n else 6.6
		used_boxes.append(Rect2(cp - Vector2(badge_r + 1.0, badge_r + 1.0), Vector2(badge_r * 2.0 + 2.0, badge_r * 2.0 + 2.0)))
		draw_circle(cp, badge_r, Color("071826ec"))
		if is_n:
			draw_arc(cp, badge_r, 0, TAU, 16, RADAR_BLUE, 1.2, true)
		var lsz := font.get_string_size(lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
		draw_string(font, cp + Vector2(-lsz.x * 0.5, 3.3), lbl, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, RADAR_BLUE if is_n else Color("e2e8f0"))

	# 5b. Upcoming nearby place names inside radar (up to 4 non-overlapping labels)
	label_candidates.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["prio"]) != int(b["prio"]):
			return int(a["prio"]) < int(b["prio"])
		return float(a["dist"]) < float(b["dist"]))
	var drawn_names := 0
	for lc: Dictionary in label_candidates:
		if drawn_names >= 4:
			break
		var pt: Vector2 = lc["pt"]
		var txt: String = lc["txt"]
		var lsz := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8)
		var lp := pt + Vector2(-lsz.x * 0.5, -6.0)
		var lbox := Rect2(lp - Vector2(2.0, lsz.y), lsz + Vector2(4.0, 3.0))
		if not _inside_radar(lbox.position, center, r - 10.0) or not _inside_radar(lbox.end, center, r - 10.0):
			lp = pt + Vector2(-lsz.x * 0.5, 11.0)
			lbox = Rect2(lp - Vector2(2.0, lsz.y), lsz + Vector2(4.0, 3.0))
		if not _inside_radar(lbox.position, center, r - 10.0) or not _inside_radar(lbox.end, center, r - 10.0):
			continue
		var overlaps := false
		for ub: Rect2 in used_boxes:
			if ub.intersects(lbox):
				overlaps = true
				break
		if overlaps:
			continue
		used_boxes.append(lbox)
		draw_rect(lbox, Color(0.03, 0.10, 0.17, 0.78))
		draw_string(font, lp, txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 8, lc["col"] as Color)
		drawn_names += 1

	# 6. Edit HUD drag frame
	if edit_mode:
		var er := Rect2(Vector2(-2, -2), Vector2(size.x + 4, size.y + 4))
		draw_rect(er, Color("fde68a"), false, 2.0)
		var dmsg := "DRAG MAP"
		var dw := font.get_string_size(dmsg, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
		draw_string(font, Vector2(center.x - dw * 0.5, center.y + r - 18.0), dmsg, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("fde68a"))

	# 7. Compact Telemetry Pill underneath radar (Region + Speed + ALT)
	var pill_rect := Rect2(0.0, map_size_px + 3.0, map_size_px, TELEMETRY_H - 3.0)
	var psb := StyleBoxFlat.new()
	psb.bg_color = panel_color
	psb.border_color = Color(1, 1, 1, 0.18)
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(8)
	draw_style_box(psb, pill_rect)
	var short_area := area_label.left(14)
	var tele := "%s | %dkm/h | %dm" % [vehicle_tag.left(1), roundi(speed_kmh), roundi(player_pos.y)]
	var t_sz := font.get_string_size(short_area, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
	draw_string(font, Vector2(maxf(5.0, (map_size_px - t_sz.x) * 0.5), pill_rect.position.y + 10.0), short_area, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, accent)
	var b_sz := font.get_string_size(tele, HORIZONTAL_ALIGNMENT_LEFT, -1, 9)
	draw_string(font, Vector2(maxf(5.0, (map_size_px - b_sz.x) * 0.5), pill_rect.position.y + 20.0), tele, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color.WHITE)
