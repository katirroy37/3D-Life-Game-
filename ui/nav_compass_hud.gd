class_name NavCompassHUD
extends Control
## Top-center 360-degree rotating India Heritage Compass Strip.
## Shows continuous degree ticks, cardinal/intercardinal labels, active waypoint bearing & distance,
## nearby iconic landmarks / concrete bridges along the player's sightline, and biome-tinted accent bar.

const Cfg := preload("res://environment/world_10km_config.gd")

const FOV_DEG := 150.0
const CARDINALS := {
	0: "N", 45: "NE", 90: "E", 135: "SE",
	180: "S", 225: "SW", 270: "W", 315: "NW",
}

var enabled := true
var show_waypoint := true
var show_landmarks := true
var accent := Color("82f3ce")
var panel_color := Color("11202bd8")

var heading_deg := 0.0
var player_pos := Vector3(1.0, 0.15, 16.0)
var biome_id := 0
var biome_tint := Color("82f3ce")

var waypoint_active := false
var waypoint_pos := Vector3.ZERO
var waypoint_label := ""

var _nearby_markers: Array[Dictionary] = []
var _last_cache_xz := Vector2(1e9, 1e9)
var _last_drawn_deg := -999.0
var _last_drawn_wp := false
var _last_drawn_dist := -1.0


static func yaw_to_heading_deg(yaw_rad: float) -> float:
	## Matches explore_controls.gd convention: yaw=0 faces -Z (North = 0 deg), clockwise positive.
	return fposmod(-rad_to_deg(yaw_rad), 360.0)


static func bearing_deg(from_xz: Vector2, to_xz: Vector2) -> float:
	## Clockwise degrees from North (-Z) toward East (+X).
	var dx := to_xz.x - from_xz.x
	var dz := to_xz.y - from_xz.y
	return fposmod(rad_to_deg(atan2(dx, -dz)), 360.0)


static func signed_angle_diff(target_deg: float, current_deg: float) -> float:
	## Shortest signed angle in [-180, +180]. Positive = target is to the right.
	return wrapf(target_deg - current_deg, -180.0, 180.0)


static func cardinal_for_deg(deg: float) -> String:
	var idx := posmod(roundi(deg / 45.0), 8)
	return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][idx]


static func biome_accent_color(bid: int, fallback: Color) -> Color:
	match bid:
		Cfg.BIOME_HIMALAYAS: return Color("bae6fd")
		Cfg.BIOME_THAR_DESERT: return Color("fcd34d")
		Cfg.BIOME_GUJARAT_COAST: return Color("e9d8a6")
		Cfg.BIOME_WESTERN_GHATS: return Color("5eead4")
		Cfg.BIOME_ISLANDS: return Color("22d3ee")
		Cfg.BIOME_NORTHEAST_HILLS: return Color("6ee7b7")
		Cfg.BIOME_DECCAN_SOUTH: return Color("fdba74")
		Cfg.BIOME_CENTRAL_FOREST: return Color("86efac")
		Cfg.BIOME_EAST_DELTA: return Color("a7f3d0")
		_: return fallback


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	custom_minimum_size = Vector2(0, 56)
	offset_top = 6.0
	offset_bottom = 62.0


func set_theme_colors(p_accent: Color, p_panel: Color) -> void:
	accent = p_accent
	panel_color = p_panel
	biome_tint = biome_accent_color(biome_id, accent)
	queue_redraw()


func apply_config(cfg: Dictionary) -> void:
	if cfg.has("show_compass"):
		enabled = bool(cfg["show_compass"])
	if cfg.has("show_waypoint"):
		show_waypoint = bool(cfg["show_waypoint"])
	if cfg.has("show_landmarks"):
		show_landmarks = bool(cfg["show_landmarks"])
	visible = enabled
	queue_redraw()


func set_waypoint(active: bool, pos: Vector3 = Vector3.ZERO, label: String = "") -> void:
	waypoint_active = active
	waypoint_pos = pos
	waypoint_label = label
	_last_drawn_wp = not active
	queue_redraw()


func update_state(pos: Vector3, yaw_rad: float, should_show: bool) -> void:
	visible = enabled and should_show
	if not visible:
		return
	var next_deg := yaw_to_heading_deg(yaw_rad)
	var xz := Vector2(pos.x, pos.z)
	var moved := xz.distance_to(_last_cache_xz)
	if moved > 45.0:
		_last_cache_xz = xz
		biome_id = Cfg.dominant_biome(pos.x, pos.z)
		biome_tint = biome_accent_color(biome_id, accent)
		_refresh_nearby_markers(xz)

	var wp_dist := xz.distance_to(Vector2(waypoint_pos.x, waypoint_pos.z)) if waypoint_active else -1.0
	var need_draw := absf(signed_angle_diff(next_deg, _last_drawn_deg)) >= 0.45 \
		or waypoint_active != _last_drawn_wp \
		or absf(wp_dist - _last_drawn_dist) >= 2.0 \
		or pos.distance_squared_to(player_pos) > 4.0

	player_pos = pos
	heading_deg = next_deg
	if need_draw:
		_last_drawn_deg = next_deg
		_last_drawn_wp = waypoint_active
		_last_drawn_dist = wp_dist
		queue_redraw()


func _refresh_nearby_markers(xz: Vector2) -> void:
	_nearby_markers.clear()
	# Playable destinations (village hubs within 1.2 km; regional hubs within 10 km)
	for lid: String in Cfg.DESTINATIONS:
		var info: Dictionary = Cfg.DESTINATIONS[lid]
		var is_v := bool(info.get("is_village", false))
		var p3: Vector3 = info["pos"]
		var d := xz.distance_to(Vector2(p3.x, p3.z))
		var max_d := 1200.0 if (is_v and lid != "aangan") else 10000.0
		if d > 25.0 and d <= max_d:
			_nearby_markers.append({
				"pos": Vector2(p3.x, p3.z),
				"col": Color(String(info.get("color", "82f3ce"))),
				"kind": "dest",
				"dist": d,
			})
	# Nearest bridges within 3.5 km
	for br: Dictionary in Cfg.get_bridges():
		var bp: Vector2 = br["center"]
		var d := xz.distance_to(bp)
		if d > 30.0 and d <= 3500.0:
			_nearby_markers.append({
				"pos": bp,
				"col": Color("e2e8f0"),
				"kind": "bridge",
				"dist": d,
			})
	_nearby_markers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a["dist"]) < float(b["dist"]))
	if _nearby_markers.size() > 6:
		_nearby_markers.resize(6)


func _draw() -> void:
	if not visible or size.x < 180.0:
		return
	var strip_w := clampf(size.x * 0.40, 220.0, 390.0)
	var strip_h := 32.0
	var sx := (size.x - strip_w) * 0.5
	var sy := 2.0
	var rect := Rect2(sx, sy, strip_w, strip_h)

	# Soft glass backing pill
	var sb := StyleBoxFlat.new()
	sb.bg_color = panel_color
	sb.border_color = Color(biome_tint.r, biome_tint.g, biome_tint.b, 0.34)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(10)
	draw_style_box(sb, rect)

	# Subtle biome accent bottom hairline
	draw_line(
		Vector2(sx + 16.0, sy + strip_h - 1.5),
		Vector2(sx + strip_w - 16.0, sy + strip_h - 1.5),
		Color(biome_tint.r, biome_tint.g, biome_tint.b, 0.55),
		1.5
	)

	var font := ThemeDB.fallback_font
	var cx := sx + strip_w * 0.5
	var half_w := strip_w * 0.5 - 12.0
	var px_per_deg := half_w / (FOV_DEG * 0.5)

	# Degree ticks every 5 degrees around current heading
	var start_deg := floori((heading_deg - FOV_DEG * 0.5) / 5.0) * 5
	var end_deg := ceili((heading_deg + FOV_DEG * 0.5) / 5.0) * 5
	for d_raw in range(start_deg, end_deg + 1, 5):
		var diff := signed_angle_diff(float(d_raw), heading_deg)
		if absf(diff) > FOV_DEG * 0.5:
			continue
		var tx := cx + diff * px_per_deg
		var edge_fade := clampf(1.0 - pow(absf(diff) / (FOV_DEG * 0.5), 2.4), 0.12, 1.0)
		var norm_d := posmod(d_raw, 360)
		var is_cardinal := CARDINALS.has(norm_d)
		var is_major := norm_d % 15 == 0
		if is_cardinal:
			var label: String = CARDINALS[norm_d]
			var is_north := norm_d == 0
			var lcol := (accent if is_north else Color.WHITE)
			lcol.a *= edge_fade
			var fs := 12 if norm_d % 90 == 0 else 10
			var tw := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			draw_line(Vector2(tx, sy + 3.0), Vector2(tx, sy + 9.0), lcol, 1.8)
			draw_string(font, Vector2(tx - tw * 0.5, sy + 23.0), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, lcol)
		elif is_major:
			var mcol := Color(0.84, 0.90, 0.94, 0.65 * edge_fade)
			draw_line(Vector2(tx, sy + 4.0), Vector2(tx, sy + 10.0), mcol, 1.2)
			var num_s := str(norm_d)
			var ntw := font.get_string_size(num_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
			draw_string(font, Vector2(tx - ntw * 0.5, sy + 22.0), num_s, HORIZONTAL_ALIGNMENT_LEFT, -1, 9, Color(0.82, 0.88, 0.92, 0.55 * edge_fade))
		else:
			draw_line(Vector2(tx, sy + 5.0), Vector2(tx, sy + 9.0), Color(1, 1, 1, 0.28 * edge_fade), 1.0)

	# Nearby landmarks & bridges bearing pips
	var pxz := Vector2(player_pos.x, player_pos.z)
	if show_landmarks:
		for m: Dictionary in _nearby_markers:
			var b := bearing_deg(pxz, m["pos"] as Vector2)
			var diff := signed_angle_diff(b, heading_deg)
			if absf(diff) > FOV_DEG * 0.48:
				continue
			var mx := cx + diff * px_per_deg
			var mcol: Color = m["col"]
			if m["kind"] == "bridge":
				draw_rect(Rect2(mx - 2.2, sy + strip_h - 6.8, 4.4, 4.4), mcol)
			else:
				draw_circle(Vector2(mx, sy + strip_h - 4.5), 3.0, mcol)

	# Active Waypoint bearing pin (clamped cleanly to strip edges if behind player!)
	var wp_text := ""
	if show_waypoint and waypoint_active:
		var wp_xz := Vector2(waypoint_pos.x, waypoint_pos.z)
		var wp_dist := pxz.distance_to(wp_xz)
		var wp_b := bearing_deg(pxz, wp_xz)
		var wp_diff := signed_angle_diff(wp_b, heading_deg)
		var clamped_diff := clampf(wp_diff, -FOV_DEG * 0.48, FOV_DEG * 0.48)
		var wx := cx + clamped_diff * px_per_deg
		var diamond := PackedVector2Array([
			Vector2(wx, sy + strip_h - 11.5), Vector2(wx + 4.5, sy + strip_h - 7.0),
			Vector2(wx, sy + strip_h - 2.5), Vector2(wx - 4.5, sy + strip_h - 7.0),
		])
		draw_colored_polygon(diamond, Color("fde68a"))
		var arrow := ""
		if wp_diff < -40.0:
			arrow = "◀ "
		elif wp_diff > 40.0:
			arrow = " ▶"
		var dist_s := ("%.1f km" % (wp_dist / 1000.0)) if wp_dist >= 1000.0 else ("%d m" % roundi(wp_dist))
		wp_text = "%s%s • %s" % [arrow, waypoint_label if not waypoint_label.is_empty() else "Waypoint", dist_s]

	# Center heading pointer triangle
	var tri := PackedVector2Array([
		Vector2(cx - 5.0, sy - 1.0), Vector2(cx + 5.0, sy - 1.0), Vector2(cx, sy + 5.0),
	])
	draw_colored_polygon(tri, accent)

	# Compact readout pill underneath strip (bearing + active waypoint distance)
	var deg_s := "%03d° %s" % [posmod(roundi(heading_deg), 360), cardinal_for_deg(heading_deg)]
	var sub_txt := deg_s if wp_text.is_empty() else ("%s   |   %s" % [deg_s, wp_text])
	var ssz := font.get_string_size(sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10)
	var pill_rect := Rect2(cx - ssz.x * 0.5 - 8.0, sy + strip_h + 2.0, ssz.x + 16.0, 17.0)
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(panel_color.r, panel_color.g, panel_color.b, 0.85)
	psb.border_color = Color(1, 1, 1, 0.16)
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(8)
	draw_style_box(psb, pill_rect)
	draw_string(font, pill_rect.position + Vector2(8.0, 12.0), sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("fde68a") if not wp_text.is_empty() else Color.WHITE)
