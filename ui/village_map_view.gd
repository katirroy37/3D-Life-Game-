extends Control
## Interactive 2D village map rendered directly from route.json & river geometry.
signal landmark_selected(landmark_id: String)

const WORLD_MIN := Vector2(-330.0, -375.0)
const WORLD_MAX := Vector2(265.0, 58.0)

var route_points: PackedVector2Array = PackedVector2Array()
var landmarks: Array[Dictionary] = [
	{"id": "aangan", "title": "Aangan Home", "pos": Vector2(1.0, 16.0), "color": Color("82f3ce"), "radius": 8.0},
	{"id": "pond", "title": "Village Pond", "pos": Vector2(43.0, -28.0), "color": Color("ffd166"), "radius": 7.5},
	{"id": "east_bridge", "title": "East Bridge", "pos": Vector2(140.0, -182.3), "color": Color("e2e8f0"), "radius": 7.5},
	{"id": "west_bridge", "title": "West Bridge", "pos": Vector2(-230.0, -187.7), "color": Color("e2e8f0"), "radius": 7.0},
	{"id": "riverside", "title": "Riverside House", "pos": Vector2(26.4, -340.8), "color": Color("fb7185"), "radius": 8.0},
]
var selected_id := "aangan"
var player_world_xz := Vector2(1.0, 16.0)
var accent := Color("82f3ce")

func _ready() -> void:
	custom_minimum_size = Vector2(520, 220)
	mouse_filter = Control.MOUSE_FILTER_STOP
	_load_route()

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

func set_selected_landmark(landmark_id: String) -> void:
	selected_id = landmark_id
	queue_redraw()

func set_player_position(world_pos: Vector3) -> void:
	player_world_xz = Vector2(world_pos.x, world_pos.z)
	queue_redraw()

func set_accent(color: Color) -> void:
	accent = color
	landmarks[0]["color"] = color
	queue_redraw()

func _map_rect() -> Rect2:
	var pad := 16.0
	var inner := Rect2(pad, pad, maxf(10.0, size.x - pad * 2.0), maxf(10.0, size.y - pad * 2.0))
	var world_span := WORLD_MAX - WORLD_MIN
	var map_scale := minf(inner.size.x / world_span.x, inner.size.y / world_span.y)
	var drawn := world_span * map_scale
	var origin := inner.position + (inner.size - drawn) * 0.5
	return Rect2(origin, drawn)

func _to_screen(xz: Vector2) -> Vector2:
	var r := _map_rect()
	var tx := (xz.x - WORLD_MIN.x) / (WORLD_MAX.x - WORLD_MIN.x)
	var tz := (xz.y - WORLD_MIN.y) / (WORLD_MAX.y - WORLD_MIN.y)
	return Vector2(r.position.x + tx * r.size.x, r.position.y + tz * r.size.y)

func _river_z(x: float) -> float:
	return -186.0 + 7.0 * sin(x * 0.014) + 3.0 * sin(x * 0.031)

func _gui_input(event: InputEvent) -> void:
	var click_pos := Vector2.ZERO
	var clicked := false
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		click_pos = event.position
		clicked = true
	elif event is InputEventScreenTouch and event.pressed:
		click_pos = event.position
		clicked = true
	if not clicked:
		return
	var best_id := ""
	var best_dist := 34.0
	for lm: Dictionary in landmarks:
		var d: float = click_pos.distance_to(_to_screen(lm["pos"]))
		if d < best_dist:
			best_dist = d
			best_id = lm["id"]
	if not best_id.is_empty():
		selected_id = best_id
		landmark_selected.emit(best_id)
		queue_redraw()
		accept_event()

func _draw() -> void:
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color("2b3e26")
	bg.border_color = Color(1, 1, 1, 0.16)
	bg.set_border_width_all(1)
	bg.set_corner_radius_all(12)
	draw_style_box(bg, Rect2(Vector2.ZERO, size))

	# Far bank green zone (north of river)
	var river_split := _to_screen(Vector2(WORLD_MIN.x, -186.0)).y
	draw_rect(Rect2(2, 2, size.x - 4, maxf(0.0, river_split - 2.0)), Color("364f2d"))

	# River polyline
	var river_pts := PackedVector2Array()
	var rx := WORLD_MIN.x
	while rx <= WORLD_MAX.x:
		river_pts.append(_to_screen(Vector2(rx, _river_z(rx))))
		rx += 12.0
	draw_polyline(river_pts, Color("388ea6"), 14.0, true)
	draw_polyline(river_pts, Color("6ec9de"), 4.0, true)

	# Village Pond
	var pond_pt := _to_screen(Vector2(43.0, -28.0))
	draw_circle(pond_pt, 10.0, Color("4aa4ba"))
	draw_arc(pond_pt, 10.0, 0, TAU, 24, Color("a6dce8"), 1.5, true)

	# Main Road Loop from route.json + Courtyard street
	if route_points.size() > 1:
		var screen_road := PackedVector2Array()
		for p in route_points:
			screen_road.append(_to_screen(p))
		draw_polyline(screen_road, Color("454943"), 6.5, true)
		draw_polyline(screen_road, Color("cbbd8f"), 1.3, true)
	var lane_pts := PackedVector2Array([
		_to_screen(Vector2(-155.0, 23.0)),
		_to_screen(Vector2(1.0, 16.0)),
		_to_screen(Vector2(137.0, -97.0)),
	])
	draw_polyline(lane_pts, Color("454943"), 6.5, true)
	draw_polyline(lane_pts, Color("cbbd8f"), 1.3, true)

	# Bridges
	for bx in [140.0, -230.0]:
		var bp := _to_screen(Vector2(bx, _river_z(bx)))
		draw_rect(Rect2(bp - Vector2(5, 11), Vector2(10, 22)), Color("d8e1e8"))

	# Landmarks & labels
	var font := ThemeDB.fallback_font
	for lm: Dictionary in landmarks:
		var pt: Vector2 = _to_screen(lm["pos"])
		var r: float = lm["radius"]
		var is_sel: bool = lm["id"] == selected_id
		if is_sel:
			draw_circle(pt, r + 6.0, Color(accent.r, accent.g, accent.b, 0.30))
			draw_arc(pt, r + 6.0, 0, TAU, 28, accent, 2.0, true)
		draw_circle(pt, r, lm["color"])
		draw_arc(pt, r, 0, TAU, 24, Color("0c1a22"), 1.8, true)
		var label_text: String = lm["title"]
		var lpos := pt + Vector2(12, 4)
		if lm["id"] == "east_bridge":
			lpos = pt + Vector2(12, 4)
		elif lm["id"] == "west_bridge":
			lpos = pt + Vector2(-86, -12)
		elif lm["id"] == "aangan":
			lpos = pt + Vector2(-42, 22)
		elif lm["id"] == "pond":
			lpos = pt + Vector2(12, 5)
		draw_string(font, lpos + Vector2(1, 1), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0, 0, 0, 0.85))
		draw_string(font, lpos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)

	# Live player dot
	var p_screen := _to_screen(player_world_xz)
	draw_circle(p_screen, 4.0, Color.WHITE)
	draw_arc(p_screen, 4.0, 0, TAU, 16, Color("0c1a22"), 1.5, true)
