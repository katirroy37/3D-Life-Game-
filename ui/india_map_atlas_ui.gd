class_name IndiaMapAtlasUI
extends VBoxContainer
## Reusable compact Atlas toolbar, live coordinate readout & collapsible Search/Directory panel
## shared by HomeScreen's Map drawer and explore.gd's in-game WholeMap overlay.
## Zero cost during gameplay: built once, only reacts to user clicks/hovers while map is visible.

const Cfg := preload("res://environment/world_10km_config.gd")
const Regions := preload("res://ui/india_regions.gd")

var map_view: Control = null
var _layer_btns: Dictionary = {}
var _measure_btn: Button = null
var _clear_measure_btn: Button = null
var _atlas_btn: Button = null
var _dir_panel: PanelContainer = null
var _search_edit: LineEdit = null
var _tab_btns: Dictionary = {}
var _list_box: VBoxContainer = null
var _status_lbl: Label = null
var _copy_btn: Button = null
var _active_tab := "places"
var _accent := Color("82f3ce")
var _selected_pos := Vector3(1.0, 0.15, 16.0)
var _has_selected_pos := true
var _on_dest_pick: Callable = Callable()
var _on_waypoint_pick: Callable = Callable()
var _on_status_text: Callable = Callable()


func setup(mv: Control, on_dest_pick := Callable(), on_waypoint_pick := Callable(), on_status_text := Callable(), compact := false) -> void:
	map_view = mv
	_on_dest_pick = on_dest_pick
	_on_waypoint_pick = on_waypoint_pick
	_on_status_text = on_status_text
	add_theme_constant_override("separation", 6)

	# 1. Horizontally scrollable compact Layer + Tool strip
	var strip_scroll := ScrollContainer.new()
	strip_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	strip_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	strip_scroll.custom_minimum_size = Vector2(0, 32 if compact else 34)
	add_child(strip_scroll)

	var strip := HBoxContainer.new()
	strip.add_theme_constant_override("separation", 4)
	strip_scroll.add_child(strip)

	var layer_defs := [
		["relief", "Satellite"],
		["states", "States"],
		["biomes", "Biomes"],
		["frontier", "Frontier"],
		["roads", "Roads"],
		["bridges", "Bridges"],
		["rivers", "Rivers"],
		["cities", "Cities"],
		["outposts", "Outposts"],
		["pins", "Pins"],
		["labels", "Labels"],
		["grid", "Grid"],
	]
	for pair in layer_defs:
		var lid: String = pair[0]
		var lbl: String = pair[1]
		var b := _make_pill(lbl, bool(map_view.is_layer_enabled(lid)))
		b.name = "Layer_" + lid
		b.pressed.connect(func():
			var on: bool = map_view.toggle_layer(lid)
			_style_pill(b, on))
		_layer_btns[lid] = b
		strip.add_child(b)

	var sep := VSeparator.new()
	strip.add_child(sep)

	_measure_btn = _make_pill("Measure", false)
	_measure_btn.name = "MapMeasureBtn"
	_measure_btn.pressed.connect(func():
		var next: bool = not bool(map_view.measure_mode)
		map_view.set_measure_mode(next)
		_style_pill(_measure_btn, next)
		if _clear_measure_btn:
			_clear_measure_btn.visible = next or map_view.measure_points.size() > 0)
	strip.add_child(_measure_btn)

	_clear_measure_btn = _make_pill("Clear", false)
	_clear_measure_btn.visible = false
	_clear_measure_btn.pressed.connect(func():
		map_view.clear_measure()
		if not bool(map_view.measure_mode):
			_clear_measure_btn.visible = false)
	strip.add_child(_clear_measure_btn)

	var reset_btn := _make_pill("Reset", false)
	reset_btn.pressed.connect(func(): map_view.reset_view())
	strip.add_child(reset_btn)

	_atlas_btn = _make_pill("Atlas ▸", false)
	_atlas_btn.name = "MapAtlasToggleBtn"
	_atlas_btn.pressed.connect(func(): toggle_directory())
	strip.add_child(_atlas_btn)

	# 2. Split body: Map on left + collapsible Atlas Directory on right
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	add_child(body)

	map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(map_view)

	_dir_panel = PanelContainer.new()
	_dir_panel.name = "AtlasDirectoryPanel"
	_dir_panel.visible = false
	_dir_panel.custom_minimum_size = Vector2(236 if compact else 264, 0)
	var dsb := StyleBoxFlat.new()
	dsb.bg_color = Color("0e1b24")
	dsb.border_color = Color(1, 1, 1, 0.16)
	dsb.set_border_width_all(1)
	dsb.set_corner_radius_all(10)
	dsb.content_margin_left = 8
	dsb.content_margin_right = 8
	dsb.content_margin_top = 8
	dsb.content_margin_bottom = 8
	_dir_panel.add_theme_stylebox_override("panel", dsb)
	body.add_child(_dir_panel)

	var dv := VBoxContainer.new()
	dv.add_theme_constant_override("separation", 6)
	_dir_panel.add_child(dv)

	_search_edit = LineEdit.new()
	_search_edit.placeholder_text = "Search places, cities, states..."
	_search_edit.clear_button_enabled = true
	_search_edit.add_theme_font_size_override("font_size", 11)
	_search_edit.text_changed.connect(func(_txt: String): _rebuild_list())
	dv.add_child(_search_edit)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	for pair in [["places", "Places"], ["cities", "Cities"], ["states", "States"], ["network", "Net"]]:
		var tk: String = pair[0]
		var tb := _make_pill(pair[1], tk == _active_tab)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.pressed.connect(func():
			_active_tab = tk
			for k: String in _tab_btns:
				_style_pill(_tab_btns[k], k == _active_tab)
			_rebuild_list())
		_tab_btns[tk] = tb
		tabs.add_child(tb)
	dv.add_child(tabs)

	var list_scroll := ScrollContainer.new()
	list_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	list_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dv.add_child(list_scroll)

	_list_box = VBoxContainer.new()
	_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list_box.add_theme_constant_override("separation", 3)
	list_scroll.add_child(_list_box)

	# 3. Thin bottom coordinate / inspection readout bar + Copy Vec3
	var foot := HBoxContainer.new()
	foot.add_theme_constant_override("separation", 8)
	add_child(foot)

	_status_lbl = Label.new()
	_status_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status_lbl.text = "Hover or tap map for X/Z coords, tile & biome • Click Atlas ▸ for directory"
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color(0.78, 0.88, 0.90, 0.88))
	_status_lbl.clip_text = true
	foot.add_child(_status_lbl)

	_copy_btn = _make_pill("Copy Vec3", false)
	_copy_btn.name = "MapCopyVec3Btn"
	_copy_btn.pressed.connect(func():
		if not _has_selected_pos:
			return
		var vec_txt := "Vector3(%.1f, %.1f, %.1f)" % [_selected_pos.x, _selected_pos.y, _selected_pos.z]
		DisplayServer.clipboard_set(vec_txt)
		_copy_btn.text = "Copied!"
		get_tree().create_timer(1.2).timeout.connect(func():
			if is_instance_valid(_copy_btn):
				_copy_btn.text = "Copy Vec3"))
	foot.add_child(_copy_btn)

	# Wire live signals from VillageMapView
	map_view.cursor_moved.connect(func(wxz: Vector2, reg: String, bname: String):
		var cell := Cfg.world_to_cell(wxz.x, wxz.y)
		var ll := Cfg.world_to_latlon(wxz.x, wxz.y)
		_status_lbl.text = "X:%d Z:%d m  |  Cell(%d,%d)  |  %.2f°N %.2f°E  |  %s (%s)" % [
			roundi(wxz.x), roundi(wxz.y), cell.x, cell.y, ll.x, ll.y, reg, bname
		])
	map_view.measure_updated.connect(func(total_m: float, count: int):
		if _clear_measure_btn:
			_clear_measure_btn.visible = count > 0 or bool(map_view.measure_mode)
		if count >= 2:
			var dist_s := ("%.2f km" % (total_m / 1000.0)) if total_m >= 1000.0 else ("%d m" % roundi(total_m))
			_status_lbl.text = "Measured (%d pts): %s straight-line path" % [count, dist_s]
		elif count == 1:
			_status_lbl.text = "Measure: tap 2nd point on map")
	map_view.feature_inspected.connect(func(info: Dictionary):
		var p3: Vector3 = info.get("pos", Vector3.ZERO)
		_selected_pos = p3
		_has_selected_pos = true
		var txt := "%s — %s (%d, %d m)" % [String(info.get("title", "")), String(info.get("kind", "")), roundi(p3.x), roundi(p3.z)]
		_status_lbl.text = txt
		if _on_status_text.is_valid():
			_on_status_text.call("%s — %s" % [String(info.get("title", "")), String(info.get("desc", ""))]))


func set_accent(color: Color) -> void:
	_accent = color
	for lid: String in _layer_btns:
		_style_pill(_layer_btns[lid], bool(map_view.is_layer_enabled(lid)))
	if _measure_btn:
		_style_pill(_measure_btn, bool(map_view.measure_mode))
	if _atlas_btn and _dir_panel:
		_style_pill(_atlas_btn, _dir_panel.visible)
	for tk: String in _tab_btns:
		_style_pill(_tab_btns[tk], tk == _active_tab)


func toggle_directory() -> void:
	if _dir_panel == null:
		return
	_dir_panel.visible = not _dir_panel.visible
	_atlas_btn.text = "Atlas ▾" if _dir_panel.visible else "Atlas ▸"
	_style_pill(_atlas_btn, _dir_panel.visible)
	if _dir_panel.visible:
		_rebuild_list()


func _make_pill(text: String, active: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 26)
	b.add_theme_font_size_override("font_size", 11)
	_style_pill(b, active)
	return b


func _style_pill(b: Button, active: bool) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = _accent if active else Color(1, 1, 1, 0.10)
	sb.border_color = _accent if active else Color(1, 1, 1, 0.22)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb)
	b.add_theme_stylebox_override("pressed", sb)
	b.add_theme_color_override("font_color", Color("0c1a22") if active else Color.WHITE)


func _add_section_hdr(text: String) -> void:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", 10)
	l.add_theme_color_override("font_color", _accent)
	_list_box.add_child(l)


func _add_row_btn(title: String, sub: String, right_txt: String, on_click: Callable) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.text = ("%s  [%s]\n%s" % [title, right_txt, sub]) if not sub.is_empty() else ("%s  [%s]" % [title, right_txt])
	b.add_theme_font_size_override("font_size", 11)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(1, 1, 1, 0.06)
	sb.border_color = Color(1, 1, 1, 0.12)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	var sb_h := sb.duplicate() as StyleBoxFlat
	sb_h.bg_color = Color(_accent.r, _accent.g, _accent.b, 0.18)
	b.add_theme_stylebox_override("normal", sb)
	b.add_theme_stylebox_override("hover", sb_h)
	b.add_theme_stylebox_override("pressed", sb_h)
	b.add_theme_color_override("font_color", Color.WHITE)
	b.pressed.connect(on_click)
	_list_box.add_child(b)


func _rebuild_list() -> void:
	for c in _list_box.get_children():
		c.queue_free()
	var q := _search_edit.text.strip_edges().to_lower()
	var aangan := Vector2(1.0, 16.0)

	if _active_tab == "places":
		_add_section_hdr("PLAYABLE DESTINATIONS (16)")
		for lid: String in Cfg.DESTINATIONS:
			var info: Dictionary = Cfg.DESTINATIONS[lid]
			var title := String(info["title"])
			var reg := String(info["region"])
			var desc := String(info.get("desc", ""))
			if not q.is_empty() and not (title + " " + reg + " " + desc).to_lower().contains(q):
				continue
			var p3: Vector3 = info["pos"]
			var dk := Vector2(p3.x, p3.z).distance_to(aangan) / 1000.0
			_add_row_btn(title, reg, "%.1f km" % dk, func():
				_selected_pos = p3
				_has_selected_pos = true
				map_view.set_selected_landmark(lid)
				map_view.focus_world_point(Vector2(p3.x, p3.z), 6.0 if bool(info.get("is_village", false)) else 3.2)
				if _on_dest_pick.is_valid():
					_on_dest_pick.call(lid)
				_status_lbl.text = "%s — %s (%d, %d m)" % [title, reg, roundi(p3.x), roundi(p3.z)])
		_add_section_hdr("SECONDARY OUTPOSTS (4)")
		for op: Dictionary in map_view.outposts:
			var otitle := String(op["title"])
			var obiome := String(op["biome"])
			if not q.is_empty() and not (otitle + " " + obiome).to_lower().contains(q):
				continue
			var op_p: Vector2 = op["pos"]
			_add_row_btn(otitle, obiome, "%dm" % roundi(float(op["radius_m"])), func():
				_selected_pos = Vector3(op_p.x, 0.0, op_p.y)
				_has_selected_pos = true
				map_view.custom_waypoint = op_p
				map_view.has_custom_waypoint = true
				map_view.focus_world_point(op_p, 4.0)
				if _on_waypoint_pick.is_valid():
					_on_waypoint_pick.call(op_p)
				_status_lbl.text = "%s — %s (%d, %d m)" % [otitle, obiome, roundi(op_p.x), roundi(op_p.y)])

	elif _active_tab == "cities":
		_add_section_hdr("FUTURE CITY SITES (30 — reserved pads)")
		var cities := Cfg.get_future_cities()
		for cid: String in cities:
			var ci: Dictionary = cities[cid]
			var cname := String(ci["name"])
			var creg := String(ci["region"])
			var tier := String(ci["tier"])
			if not q.is_empty() and not (cname + " " + creg + " " + tier).to_lower().contains(q):
				continue
			var cp: Vector2 = ci["pos"]
			_add_row_btn(cname, "%s · %s" % [tier.capitalize(), creg], "%.1f km" % (cp.distance_to(aangan) / 1000.0), func():
				_selected_pos = Vector3(cp.x, 0.0, cp.y)
				_has_selected_pos = true
				map_view.custom_waypoint = cp
				map_view.has_custom_waypoint = true
				map_view.focus_world_point(cp, 3.8)
				if _on_waypoint_pick.is_valid():
					_on_waypoint_pick.call(cp)
				_status_lbl.text = "%s (Future %s) — %d, %d m" % [cname, tier, roundi(cp.x), roundi(cp.y)])

	elif _active_tab == "states":
		_add_section_hdr("STATES & UNION TERRITORIES (%d)" % Regions.regions.size())
		for row in Regions.regions:
			var sname := String(row[0])
			if not q.is_empty() and not sname.to_lower().contains(q):
				continue
			var anchor: Vector2 = row[1]
			var bounds: Rect2 = row[2][0][0]
			var span_km := maxf(bounds.size.x, bounds.size.y) / 1000.0
			_add_row_btn(sname, "Region anchor", "%.1f km span" % span_km, func():
				_selected_pos = Vector3(anchor.x, 0.0, anchor.y)
				_has_selected_pos = true
				map_view.custom_waypoint = anchor
				map_view.has_custom_waypoint = true
				map_view.focus_world_point(anchor, clampf(22.0 / maxf(span_km, 2.0), 1.4, 5.0))
				if _on_waypoint_pick.is_valid():
					_on_waypoint_pick.call(anchor)
				_status_lbl.text = "%s — anchor (%d, %d m)" % [sname, roundi(anchor.x), roundi(anchor.y)])

	else:
		var total_km := Cfg.get_total_road_length_km()
		var roads := Cfg.get_road_polylines()
		_add_section_hdr("HIGHWAYS & LINKS (%d · %.1f km)" % [roads.size(), total_km])
		for rid: String in roads:
			if not q.is_empty() and not rid.to_lower().contains(q):
				continue
			var pts: PackedVector2Array = roads[rid]
			var len_m := 0.0
			for i in range(pts.size() - 1):
				len_m += pts[i].distance_to(pts[i + 1])
			var mid := pts[floori(float(pts.size()) * 0.5)] if pts.size() > 0 else Vector2.ZERO
			_add_row_btn(rid.replace("_", " ").capitalize(), "Road", "%.1f km" % (len_m / 1000.0), func():
				_selected_pos = Vector3(mid.x, 0.0, mid.y)
				_has_selected_pos = true
				map_view.focus_world_point(mid, 2.6))
		var bridges := Cfg.get_bridges()
		_add_section_hdr("BRIDGES (%d)" % bridges.size())
		for br: Dictionary in bridges:
			var bname := String(br["name"])
			var rd := String(br["road_id"])
			if not q.is_empty() and not (bname + " " + rd).to_lower().contains(q):
				continue
			var bp: Vector2 = br["center"]
			_add_row_btn(bname, rd.replace("_", " ").capitalize(), "%dm" % roundi(float(br["length"])), func():
				_selected_pos = Vector3(bp.x, float(br["deck_y"]), bp.y)
				_has_selected_pos = true
				map_view.custom_waypoint = bp
				map_view.has_custom_waypoint = true
				map_view.focus_world_point(bp, 4.5)
				if _on_waypoint_pick.is_valid():
					_on_waypoint_pick.call(bp)
				_status_lbl.text = "%s — %d m span (%d, %d m)" % [bname, roundi(float(br["length"])), roundi(bp.x), roundi(bp.y)])
		_add_section_hdr("OFFSHORE ISLANDS (%d)" % Cfg.ISLAND_SPECS.size())
		var ipolys := Cfg.island_polygons()
		for iid: String in Cfg.ISLAND_SPECS:
			var spec: Dictionary = Cfg.ISLAND_SPECS[iid]
			var iname := String(spec["name"])
			if not q.is_empty() and not iname.to_lower().contains(q):
				continue
			var poly: PackedVector2Array = ipolys.get(iid, PackedVector2Array())
			var c := Vector2.ZERO
			for p in poly:
				c += p
			if poly.size() > 0:
				c /= float(poly.size())
			_add_row_btn(iname, String(spec["group"]).capitalize(), "max %dm" % roundi(float(spec["max_h"])), func():
				_selected_pos = Vector3(c.x, 0.0, c.y)
				_has_selected_pos = true
				map_view.custom_waypoint = c
				map_view.has_custom_waypoint = true
				map_view.focus_world_point(c, 5.0)
				if _on_waypoint_pick.is_valid():
					_on_waypoint_pick.call(c))
