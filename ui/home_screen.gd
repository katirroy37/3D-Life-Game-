extends Node3D
## Horizontal icon-dock Home & Pause Screen hosting the live 3D Bihar Village world.

const VILLAGE_SCENE := preload("res://environment/VillageEnvironment.tscn")
const UIIcons := preload("res://ui/ui_icons.gd")
const VillageMapView := preload("res://ui/village_map_view.gd")

const SPAWNS := {
	"aangan": {"title": "Aangan Home", "desc": "Courtyard, stairs & parked bike", "pos": Vector3(1.0, 0.15, 16.0)},
	"east_bridge": {"title": "East Bridge", "desc": "62m concrete river bridge", "pos": Vector3(140.0, 3.5, -159.3)},
	"pond": {"title": "Village Pond", "desc": "Shaded oak grove & pond banks", "pos": Vector3(43.0, 0.35, -15.9)},
	"riverside": {"title": "Riverside House", "desc": "Red-roofed far-bank cottage", "pos": Vector3(24.9, 0.90, -332.4)},
	"west_bridge": {"title": "West Bridge", "desc": "West bridge crossing", "pos": Vector3(-230.0, 3.5, -165.0)},
}

const PRESETS := {
	"Low-End Mobile": {"shadow": 70.0, "msaa": false},
	"Balanced": {"shadow": 95.0, "msaa": false},
	"High": {"shadow": 140.0, "msaa": true},
}

const THEMES := {
	"morning": {
		"label": "Morning Glass",
		"panel": Color("11202be0"),
		"card": Color("ffffff12"),
		"card_hover": Color("ffffff24"),
		"border": Color("ffffff2e"),
		"accent": Color("82f3ce"),
		"accent_hex": "#82f3ce",
		"accent_text": Color("0c1a22"),
		"text": Color("f6fafb"),
		"muted": Color("cbd5e1"),
	},
	"terracotta": {
		"label": "Warm Terracotta",
		"panel": Color("24150ee8"),
		"card": Color("ffffff12"),
		"card_hover": Color("ffffff24"),
		"border": Color("e6b89645"),
		"accent": Color("ffbe6b"),
		"accent_hex": "#ffbe6b",
		"accent_text": Color("24150e"),
		"text": Color("fff7ed"),
		"muted": Color("e2c7b3"),
	},
}

var game: Node3D
var ui_layer := CanvasLayer.new()
var root_ui := Control.new()
var top_scrim := ColorRect.new()
var bottom_scrim := ColorRect.new()

var selected_spawn_id := "aangan"
var pending_spawn_teleport := true
var has_started := false
var active_drawer := ""
var aerial_preview := false
var theme_id := "morning"
var quality_preset := "Low-End Mobile"
var shadow_distance := 70.0
var msaa_enabled := false
var sensitivity := 1.0
var master_volume := 0.8
var muted := false
var settings_path := "user://settings.cfg"

var showcase_cam: Camera3D
var showcase_base := Transform3D.IDENTITY
var pan_time := 0.0

# UI references updated dynamically
var dock_panel: PanelContainer
var dock_buttons := {}
var spawn_cards := {}
var drawer_panels := {}
var status_label: Label
var preset_pill_btn: Button
var theme_btn: Button
var mute_btn: Button
var play_btn: Button
var play_title_lbl: Label
var play_sub_lbl: Label
var map_view: Control
var map_info_lbl: Label
var aerial_btn: Button
var preset_btns := {}
var tab_btns := {}
var tab_bodies := {}
var shadow_val_lbl: Label
var msaa_check: CheckButton
var sens_slider: HSlider
var sens_val_lbl: Label
var touch_check: CheckButton
var vol_slider: HSlider
var vol_val_lbl: Label
var header_badge: PanelContainer
var header_badge_icon: TextureRect
var bihar_badge: Label
var top_loc_pill: PanelContainer
var top_loc_icon: TextureRect

func _ready() -> void:
	if OS.has_feature("android"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
	_load_settings()
	_setup_world()
	_build_ui()
	_apply_all_settings()
	_apply_theme()
	_refresh_dock_and_header()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and OS.has_feature("android"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _setup_world() -> void:
	game = VILLAGE_SCENE.instantiate()
	game.start_in_menu = true
	add_child(game)
	move_child(game, 0)
	if game.has_signal("menu_requested"):
		game.menu_requested.connect(open_menu)
	showcase_cam = game.get_node_or_null("SavedViews/02 - Arriving home along the lane") as Camera3D
	if showcase_cam == null:
		showcase_cam = game.get_node_or_null("Overview") as Camera3D
	if showcase_cam != null:
		showcase_base = showcase_cam.transform

func _process(delta: float) -> void:
	if game == null or not game.menu_open:
		return
	if showcase_cam != null and not aerial_preview and showcase_cam.current:
		pan_time += delta
		var offset := Vector3(sin(pan_time * 0.22) * 0.55, sin(pan_time * 0.16) * 0.15, (cos(pan_time * 0.18) - 1.0) * 0.30)
		showcase_cam.transform = showcase_base
		showcase_cam.translate_object_local(offset)
		showcase_cam.rotate_y(sin(pan_time * 0.14) * 0.022)

func _unhandled_input(event: InputEvent) -> void:
	if game == null or not game.menu_open:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode else event.keycode
		if key in [KEY_ESCAPE, KEY_TAB]:
			if not active_drawer.is_empty():
				close_drawers()
				get_viewport().set_input_as_handled()
			elif has_started:
				start_or_resume_game()
				get_viewport().set_input_as_handled()

# --- Style helpers ---

func _box(color: Color, radius := 14, border_col := Color(1, 1, 1, 0.16), border_w := 1, pad_x := 12, pad_y := 8) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border_col
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	return s

func _style_button(btn: Button, bg: Color, hover_bg: Color, fg: Color, radius := 12, border_col := Color(1, 1, 1, 0.14), pad_x := 12, pad_y := 8) -> void:
	btn.add_theme_stylebox_override("normal", _box(bg, radius, border_col, 1, pad_x, pad_y))
	btn.add_theme_stylebox_override("hover", _box(hover_bg, radius, border_col, 1, pad_x, pad_y))
	btn.add_theme_stylebox_override("pressed", _box(hover_bg, radius, border_col, 1, pad_x, pad_y))
	btn.add_theme_stylebox_override("focus", _box(hover_bg, radius, border_col, 1, pad_x, pad_y))
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)
	btn.add_theme_color_override("font_focus_color", fg)

# --- Build HUD ---

func _build_ui() -> void:
	ui_layer.layer = 10
	ui_layer.name = "HomeScreenHUD"
	add_child(ui_layer)

	root_ui.name = "Layout"
	root_ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_ui.mouse_filter = Control.MOUSE_FILTER_STOP
	ui_layer.add_child(root_ui)

	# Subtle top & bottom gradient scrims (center stays crystal clear)
	top_scrim.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_scrim.custom_minimum_size = Vector2(0, 108)
	top_scrim.offset_bottom = 108
	top_scrim.color = Color(0.035, 0.08, 0.11, 0.56)
	top_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.add_child(top_scrim)

	bottom_scrim.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_scrim.offset_top = -120
	bottom_scrim.color = Color(0.035, 0.08, 0.11, 0.68)
	bottom_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.add_child(bottom_scrim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	margin.mouse_filter = Control.MOUSE_FILTER_PASS
	root_ui.add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	vbox.mouse_filter = Control.MOUSE_FILTER_PASS
	margin.add_child(vbox)

	vbox.add_child(_build_top_bar())

	var mid := CenterContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_PASS
	vbox.add_child(mid)
	_build_drawers(mid)

	vbox.add_child(_build_bottom_dock())
	root_ui.resized.connect(_update_responsive)
	_update_responsive()

func _update_responsive() -> void:
	var vw := maxf(320.0, root_ui.size.x)
	if preset_pill_btn:
		preset_pill_btn.visible = vw >= 720.0
	if drawer_panels.has("spawn"):
		var dp: PanelContainer = drawer_panels["spawn"]
		dp.custom_minimum_size.x = minf(680.0, vw - 40.0)
		if dp.has_meta("grid"):
			dp.get_meta("grid").columns = 2 if vw < 720.0 else 4
	if drawer_panels.has("map"):
		var mp: PanelContainer = drawer_panels["map"]
		mp.custom_minimum_size.x = minf(660.0, vw - 40.0)
		if map_view:
			map_view.custom_minimum_size.x = minf(560.0, vw - 80.0)
	if drawer_panels.has("settings"):
		var sp: PanelContainer = drawer_panels["settings"]
		sp.custom_minimum_size.x = minf(620.0, vw - 40.0)
		for k in tab_bodies:
			if tab_bodies[k] is GridContainer:
				tab_bodies[k].columns = 1 if vw < 680.0 else 2
	if drawer_panels.has("controls"):
		var cp: PanelContainer = drawer_panels["controls"]
		cp.custom_minimum_size.x = minf(660.0, vw - 40.0)
		if cp.has_meta("grid"):
			cp.get_meta("grid").columns = 2 if vw < 700.0 else 3
	if play_btn:
		play_btn.custom_minimum_size.x = 165.0 if vw < 640.0 else 210.0
	for id in dock_buttons:
		dock_buttons[id].custom_minimum_size.x = 70.0 if vw < 640.0 else 96.0

func _build_top_bar() -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)

	# Brand left
	var brand := HBoxContainer.new()
	brand.add_theme_constant_override("separation", 12)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(brand)

	header_badge = PanelContainer.new()
	header_badge.custom_minimum_size = Vector2(46, 46)
	header_badge_icon = TextureRect.new()
	header_badge_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	header_badge_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header_badge_icon.custom_minimum_size = Vector2(26, 26)
	header_badge.add_child(header_badge_icon)
	brand.add_child(header_badge)

	var title_col := VBoxContainer.new()
	title_col.add_theme_constant_override("separation", 1)
	brand.add_child(title_col)

	var title_row := HBoxContainer.new()
	title_row.add_theme_constant_override("separation", 8)
	title_col.add_child(title_row)

	var game_title := Label.new()
	game_title.text = "3D LIFE CITY"
	game_title.add_theme_font_size_override("font_size", 22)
	game_title.add_theme_color_override("font_color", Color.WHITE)
	game_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	game_title.add_theme_constant_override("shadow_offset_y", 2)
	title_row.add_child(game_title)

	bihar_badge = Label.new()
	bihar_badge.text = "  Bihar Village  "
	bihar_badge.add_theme_font_size_override("font_size", 12)
	title_row.add_child(bihar_badge)

	var sub := Label.new()
	sub.text = "Open-World Life Simulator • v1.3.1"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", Color(0.92, 0.96, 0.98, 0.85))
	title_col.add_child(sub)

	# Right horizontal status/action pills
	var pills := HBoxContainer.new()
	pills.add_theme_constant_override("separation", 8)
	pills.alignment = BoxContainer.ALIGNMENT_END
	bar.add_child(pills)

	top_loc_pill = PanelContainer.new()
	var loc_row := HBoxContainer.new()
	loc_row.add_theme_constant_override("separation", 6)
	top_loc_icon = TextureRect.new()
	top_loc_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	top_loc_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	top_loc_icon.custom_minimum_size = Vector2(18, 18)
	status_label = Label.new()
	status_label.text = "Aangan Home"
	status_label.add_theme_font_size_override("font_size", 13)
	status_label.add_theme_color_override("font_color", Color.WHITE)
	loc_row.add_child(top_loc_icon)
	loc_row.add_child(status_label)
	top_loc_pill.add_child(loc_row)
	pills.add_child(top_loc_pill)

	preset_pill_btn = Button.new()
	preset_pill_btn.name = "PresetQuickBtn"
	preset_pill_btn.text = quality_preset
	preset_pill_btn.add_theme_font_size_override("font_size", 12)
	preset_pill_btn.pressed.connect(func():
		open_drawer("settings")
		set_settings_tab("gfx"))
	pills.add_child(preset_pill_btn)

	theme_btn = Button.new()
	theme_btn.name = "ThemeToggleBtn"
	theme_btn.text = "Morning Glass"
	theme_btn.add_theme_font_size_override("font_size", 12)
	theme_btn.pressed.connect(toggle_theme)
	pills.add_child(theme_btn)

	mute_btn = Button.new()
	mute_btn.name = "MuteToggleBtn"
	mute_btn.custom_minimum_size = Vector2(38, 36)
	mute_btn.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mute_btn.tooltip_text = "Mute / Unmute Sound"
	mute_btn.pressed.connect(toggle_mute)
	pills.add_child(mute_btn)

	return bar

func _build_drawers(parent: CenterContainer) -> void:
	drawer_panels["spawn"] = _build_spawn_drawer()
	drawer_panels["map"] = _build_map_drawer()
	drawer_panels["settings"] = _build_settings_drawer()
	drawer_panels["controls"] = _build_controls_drawer()
	for id in drawer_panels:
		var d: PanelContainer = drawer_panels[id]
		d.visible = false
		parent.add_child(d)

func _drawer_header(title: String, subtitle: String) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	var tbox := HBoxContainer.new()
	tbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tbox.add_theme_constant_override("separation", 8)
	var t := Label.new()
	t.text = title
	t.add_theme_font_size_override("font_size", 16)
	t.add_theme_color_override("font_color", Color.WHITE)
	tbox.add_child(t)
	if not subtitle.is_empty():
		var s := Label.new()
		s.text = "— " + subtitle
		s.add_theme_font_size_override("font_size", 12)
		s.add_theme_color_override("font_color", Color("cbd5e1"))
		tbox.add_child(s)
	h.add_child(tbox)
	var close := Button.new()
	close.text = "✕ Close"
	close.add_theme_font_size_override("font_size", 12)
	_style_button(close, Color(1, 1, 1, 0.10), Color(1, 1, 1, 0.22), Color.WHITE, 8, Color(1, 1, 1, 0.15), 10, 4)
	close.pressed.connect(close_drawers)
	h.add_child(close)
	return h

func _build_spawn_drawer() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "DrawerSpawn"
	p.custom_minimum_size = Vector2(680, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)
	v.add_child(_drawer_header("Choose Spawn Point", "Kahan se start karein?"))

	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	p.set_meta("grid", grid)

	for id in ["aangan", "east_bridge", "pond", "riverside"]:
		var info: Dictionary = SPAWNS[id]
		var card := Button.new()
		card.name = "SpawnCard_" + id
		card.custom_minimum_size = Vector2(165, 76)
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.text = "%s\n%s" % [info["title"], info["desc"]]
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_theme_font_size_override("font_size", 13)
		card.pressed.connect(func(): select_spawn(id, false))
		spawn_cards[id] = card
		grid.add_child(card)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	var go := Button.new()
	go.text = "Spawn & Play ▶"
	go.add_theme_font_size_override("font_size", 13)
	go.pressed.connect(func(): select_spawn(selected_spawn_id, true))
	foot.add_child(go)
	v.add_child(foot)
	p.set_meta("cta_btn", go)
	return p

func _build_map_drawer() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "DrawerMap"
	p.custom_minimum_size = Vector2(680, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mt := Label.new()
	mt.text = "Village Map (1600 × 1400m)"
	mt.add_theme_font_size_override("font_size", 15)
	mt.add_theme_color_override("font_color", Color.WHITE)
	map_info_lbl = Label.new()
	map_info_lbl.text = "Kisi bhi landmark dot par click karke target chunein"
	map_info_lbl.add_theme_font_size_override("font_size", 12)
	title_box.add_child(mt)
	title_box.add_child(map_info_lbl)
	top.add_child(title_box)

	aerial_btn = Button.new()
	aerial_btn.name = "MapAerialBtn"
	aerial_btn.text = "3D Aerial View"
	aerial_btn.add_theme_font_size_override("font_size", 12)
	aerial_btn.pressed.connect(toggle_aerial_preview)
	top.add_child(aerial_btn)

	var spawn_here := Button.new()
	spawn_here.name = "MapSpawnHereBtn"
	spawn_here.text = "Spawn Here ▶"
	spawn_here.add_theme_font_size_override("font_size", 12)
	spawn_here.pressed.connect(func(): select_spawn(selected_spawn_id, true))
	top.add_child(spawn_here)
	p.set_meta("cta_btn", spawn_here)

	var close := Button.new()
	close.text = "✕"
	close.add_theme_font_size_override("font_size", 12)
	_style_button(close, Color(1, 1, 1, 0.10), Color(1, 1, 1, 0.22), Color.WHITE, 8, Color(1, 1, 1, 0.15), 10, 4)
	close.pressed.connect(close_drawers)
	top.add_child(close)

	map_view = VillageMapView.new()
	map_view.custom_minimum_size = Vector2(560, 225)
	map_view.landmark_selected.connect(func(id: String): select_spawn(id, false))
	v.add_child(map_view)
	return p

func _build_settings_drawer() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "DrawerSettings"
	p.custom_minimum_size = Vector2(620, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	var st := Label.new()
	st.text = "Settings"
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st.add_theme_font_size_override("font_size", 16)
	st.add_theme_color_override("font_color", Color.WHITE)
	hdr.add_child(st)
	for pair in [["gfx", "Graphics"], ["ctrl", "Controls"], ["audio", "Audio"]]:
		var tb := Button.new()
		tb.name = "Tab_" + pair[0]
		tb.text = pair[1]
		tb.add_theme_font_size_override("font_size", 12)
		var key: String = pair[0]
		tb.pressed.connect(func(): set_settings_tab(key))
		tab_btns[key] = tb
		hdr.add_child(tb)
	var close := Button.new()
	close.text = "✕"
	close.add_theme_font_size_override("font_size", 12)
	_style_button(close, Color(1, 1, 1, 0.10), Color(1, 1, 1, 0.22), Color.WHITE, 8, Color(1, 1, 1, 0.15), 10, 4)
	close.pressed.connect(close_drawers)
	hdr.add_child(close)
	v.add_child(hdr)

	# Graphics Tab
	var gfx := GridContainer.new()
	gfx.columns = 2
	gfx.add_theme_constant_override("h_separation", 12)
	var g_left := PanelContainer.new()
	var g_lv := VBoxContainer.new()
	g_lv.add_theme_constant_override("separation", 8)
	var ql := Label.new()
	ql.text = "Quality Preset"
	ql.add_theme_font_size_override("font_size", 13)
	g_lv.add_child(ql)
	var pr := HBoxContainer.new()
	pr.add_theme_constant_override("separation", 6)
	for name in ["Low-End Mobile", "Balanced", "High"]:
		var pb := Button.new()
		pb.name = "Preset_" + name.replace(" ", "_")
		pb.text = name
		pb.add_theme_font_size_override("font_size", 12)
		pb.pressed.connect(func(): set_quality_preset(name))
		preset_btns[name] = pb
		pr.add_child(pb)
	g_lv.add_child(pr)
	g_left.add_child(g_lv)
	gfx.add_child(g_left)

	var g_right := PanelContainer.new()
	var g_rv := VBoxContainer.new()
	g_rv.add_theme_constant_override("separation", 8)
	var sh_row := HBoxContainer.new()
	var sh_t := Label.new()
	sh_t.text = "Shadow Distance"
	sh_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh_t.add_theme_font_size_override("font_size", 13)
	shadow_val_lbl = Label.new()
	shadow_val_lbl.text = "70m"
	shadow_val_lbl.add_theme_font_size_override("font_size", 13)
	sh_row.add_child(sh_t)
	sh_row.add_child(shadow_val_lbl)
	g_rv.add_child(sh_row)
	msaa_check = CheckButton.new()
	msaa_check.name = "MsaaToggle"
	msaa_check.text = "2x MSAA Anti-Aliasing"
	msaa_check.add_theme_font_size_override("font_size", 13)
	msaa_check.toggled.connect(func(on: bool):
		msaa_enabled = on
		_apply_all_settings()
		_save_settings()
		_refresh_settings_ui())
	g_rv.add_child(msaa_check)
	g_right.add_child(g_rv)
	gfx.add_child(g_right)
	gfx.set_meta("cards", [g_left, g_right])
	tab_bodies["gfx"] = gfx
	v.add_child(gfx)

	# Controls Tab
	var ctrl := GridContainer.new()
	ctrl.columns = 2
	ctrl.add_theme_constant_override("h_separation", 12)
	ctrl.visible = false
	var c_left := PanelContainer.new()
	var c_lh := HBoxContainer.new()
	c_lh.add_theme_constant_override("separation", 8)
	var sl_lbl := Label.new()
	sl_lbl.text = "Sensitivity"
	sl_lbl.add_theme_font_size_override("font_size", 13)
	sens_slider = HSlider.new()
	sens_slider.min_value = 0.4
	sens_slider.max_value = 2.0
	sens_slider.step = 0.1
	sens_slider.value = sensitivity
	sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sens_val_lbl = Label.new()
	sens_val_lbl.text = "%.1fx" % sensitivity
	sens_val_lbl.add_theme_font_size_override("font_size", 13)
	sens_slider.value_changed.connect(func(val: float):
		sensitivity = val
		sens_val_lbl.text = "%.1fx" % val
		_apply_all_settings()
		_save_settings())
	c_lh.add_child(sl_lbl)
	c_lh.add_child(sens_slider)
	c_lh.add_child(sens_val_lbl)
	c_left.add_child(c_lh)
	ctrl.add_child(c_left)

	var c_right := PanelContainer.new()
	touch_check = CheckButton.new()
	touch_check.name = "TouchHudToggle"
	touch_check.text = "Mobile Touch HUD"
	touch_check.add_theme_font_size_override("font_size", 13)
	touch_check.button_pressed = game.controls.touch_mode if game else false
	touch_check.toggled.connect(func(on: bool):
		if game and game.controls:
			game.controls.set_touch_preview(on))
	c_right.add_child(touch_check)
	ctrl.add_child(c_right)
	ctrl.set_meta("cards", [c_left, c_right])
	tab_bodies["ctrl"] = ctrl
	v.add_child(ctrl)

	# Audio Tab
	var audio := GridContainer.new()
	audio.columns = 2
	audio.add_theme_constant_override("h_separation", 12)
	audio.visible = false
	var a_left := PanelContainer.new()
	var a_lh := HBoxContainer.new()
	a_lh.add_theme_constant_override("separation", 8)
	var vl := Label.new()
	vl.text = "Master Volume"
	vl.add_theme_font_size_override("font_size", 13)
	vol_slider = HSlider.new()
	vol_slider.min_value = 0.0
	vol_slider.max_value = 1.0
	vol_slider.step = 0.05
	vol_slider.value = master_volume
	vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vol_val_lbl = Label.new()
	vol_val_lbl.text = "%d%%" % roundi(master_volume * 100.0)
	vol_val_lbl.add_theme_font_size_override("font_size", 13)
	vol_slider.value_changed.connect(func(val: float):
		master_volume = val
		vol_val_lbl.text = "%d%%" % roundi(val * 100.0)
		_apply_all_settings()
		_save_settings())
	a_lh.add_child(vl)
	a_lh.add_child(vol_slider)
	a_lh.add_child(vol_val_lbl)
	a_left.add_child(a_lh)
	audio.add_child(a_left)

	var a_right := PanelContainer.new()
	var mbtn := Button.new()
	mbtn.text = "Toggle Sound Mute"
	mbtn.add_theme_font_size_override("font_size", 13)
	mbtn.pressed.connect(toggle_mute)
	a_right.add_child(mbtn)
	audio.add_child(a_right)
	audio.set_meta("cards", [a_left, a_right])
	tab_bodies["audio"] = audio
	v.add_child(audio)

	set_settings_tab("gfx")
	return p

func _build_controls_drawer() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "DrawerControls"
	p.custom_minimum_size = Vector2(680, 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	v.add_child(_drawer_header("Player Controls & Animations", "PC & Mobile"))

	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 10)
	v.add_child(grid)
	p.set_meta("grid", grid)

	var items := [
		["WASD / Stick", "Turn with A and D or B • Shift for speed"],
		["Z / River", "Enter water to swim • Shift for speed"],
		["E / Bike", "Ride or dismount • Space brakes"],
		["Space / Jump", "Jump & Sprint Jump"],
		["C / Sit", "Sit & Stand Up"],
		["1 / 2 Keys", "Samba & YMCA Dance"],
	]
	var cards := []
	for item in items:
		var c := PanelContainer.new()
		c.custom_minimum_size = Vector2(200, 56)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		var k := Label.new()
		k.text = item[0]
		k.add_theme_font_size_override("font_size", 13)
		var desc := Label.new()
		desc.text = item[1]
		desc.add_theme_font_size_override("font_size", 12)
		desc.add_theme_color_override("font_color", Color("cbd5e1"))
		cv.add_child(k)
		cv.add_child(desc)
		c.add_child(cv)
		c.set_meta("key_lbl", k)
		cards.append(c)
		grid.add_child(c)
	p.set_meta("control_cards", cards)
	return p

func _build_bottom_dock() -> CenterContainer:
	var wrap := CenterContainer.new()
	dock_panel = PanelContainer.new()
	dock_panel.name = "BottomDock"
	wrap.add_child(dock_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	dock_panel.add_child(row)

	# 1. Primary Play / Resume Button
	play_btn = Button.new()
	play_btn.name = "BtnPlayResume"
	play_btn.custom_minimum_size = Vector2(210, 62)
	play_btn.pressed.connect(start_or_resume_game)
	var ph := HBoxContainer.new()
	ph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_theme_constant_override("separation", 10)
	var picon_wrap := PanelContainer.new()
	picon_wrap.custom_minimum_size = Vector2(38, 38)
	picon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picon_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var picon := TextureRect.new()
	picon.name = "PlayIcon"
	picon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picon.custom_minimum_size = Vector2(22, 22)
	picon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picon_wrap.add_child(picon)
	var pm := MarginContainer.new()
	pm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pm.add_theme_constant_override("margin_left", 12)
	pm.add_theme_constant_override("margin_right", 14)
	pm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pm.add_child(ph)
	ph.add_child(picon_wrap)
	var ptxt := VBoxContainer.new()
	ptxt.alignment = BoxContainer.ALIGNMENT_CENTER
	ptxt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ptxt.add_theme_constant_override("separation", 0)
	play_title_lbl = Label.new()
	play_title_lbl.text = "Play Game"
	play_title_lbl.add_theme_font_size_override("font_size", 15)
	play_sub_lbl = Label.new()
	play_sub_lbl.text = "Aangan Home"
	play_sub_lbl.add_theme_font_size_override("font_size", 12)
	ptxt.add_child(play_title_lbl)
	ptxt.add_child(play_sub_lbl)
	ph.add_child(ptxt)
	play_btn.add_child(pm)
	play_btn.set_meta("icon_box", picon_wrap)
	play_btn.set_meta("icon_tex", picon)
	row.add_child(play_btn)

	# 2..5 Horizontal Icon Buttons
	for item in [["spawn", "Spawn"], ["map", "Map"], ["settings", "Settings"], ["controls", "Controls"]]:
		var id: String = item[0]
		var lbl_text: String = item[1]
		var btn := Button.new()
		btn.name = "Dock_" + id
		btn.custom_minimum_size = Vector2(96, 62)
		btn.pressed.connect(func(): toggle_drawer(id))
		var bv := VBoxContainer.new()
		bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bv.alignment = BoxContainer.ALIGNMENT_CENTER
		bv.add_theme_constant_override("separation", 2)
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := TextureRect.new()
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(22, 22)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tl := Label.new()
		tl.text = lbl_text
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.add_theme_font_size_override("font_size", 12)
		tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bv.add_child(ic)
		bv.add_child(tl)
		btn.add_child(bv)
		btn.set_meta("icon_tex", ic)
		btn.set_meta("label_node", tl)
		dock_buttons[id] = btn
		row.add_child(btn)

	return wrap

# --- Actions & State ---

func open_menu() -> void:
	if game == null:
		return
	pending_spawn_teleport = false
	aerial_preview = false
	if aerial_btn:
		aerial_btn.text = "3D Aerial View"
	close_drawers()
	if showcase_cam != null:
		showcase_cam.transform = showcase_base
	pan_time = 0.0
	if map_view:
		map_view.set_player_position(game.player.position)
	game.set_menu_mode(true)
	ui_layer.visible = true
	_refresh_dock_and_header()

func start_or_resume_game() -> void:
	if game == null:
		return
	aerial_preview = false
	if aerial_btn:
		aerial_btn.text = "3D Aerial View"
	close_drawers()
	if not has_started or pending_spawn_teleport:
		var target_pos: Vector3 = SPAWNS[selected_spawn_id]["pos"]
		game.teleport(target_pos)
	has_started = true
	pending_spawn_teleport = false
	ui_layer.visible = false
	game.set_menu_mode(false)
	_refresh_dock_and_header()

func toggle_drawer(id: String) -> void:
	if active_drawer == id:
		close_drawers()
	else:
		open_drawer(id)

func open_drawer(id: String) -> void:
	active_drawer = id
	for key in drawer_panels:
		drawer_panels[key].visible = (key == id)
	if id == "map" and map_view and game:
		map_view.set_player_position(game.player.position)
	_refresh_dock_and_header()
	_apply_theme()

func close_drawers() -> void:
	active_drawer = ""
	aerial_preview = false
	if aerial_btn:
		aerial_btn.text = "3D Aerial View"
	if game and game.menu_open:
		game.activate_menu_camera()
	for key in drawer_panels:
		drawer_panels[key].visible = false
	_apply_theme()

func select_spawn(id: String, launch_now := false) -> void:
	if not SPAWNS.has(id):
		return
	selected_spawn_id = id
	pending_spawn_teleport = true
	if map_view:
		map_view.set_selected_landmark(id)
	if map_info_lbl:
		map_info_lbl.text = "%s — %s" % [SPAWNS[id]["title"], SPAWNS[id]["desc"]]
	_refresh_dock_and_header()
	_apply_theme()
	if launch_now:
		start_or_resume_game()

func toggle_aerial_preview() -> void:
	if game == null:
		return
	aerial_preview = not aerial_preview
	if aerial_preview and game.has_node("WholeMap"):
		game.get_node("WholeMap").current = true
		aerial_btn.text = "Courtyard View"
	else:
		aerial_preview = false
		game.activate_menu_camera()
		aerial_btn.text = "3D Aerial View"

func set_settings_tab(tab_id: String) -> void:
	for k in tab_bodies:
		tab_bodies[k].visible = (k == tab_id)
	_refresh_settings_ui()

func set_quality_preset(preset_name: String) -> void:
	if not PRESETS.has(preset_name):
		return
	quality_preset = preset_name
	shadow_distance = float(PRESETS[preset_name]["shadow"])
	msaa_enabled = bool(PRESETS[preset_name]["msaa"])
	_apply_all_settings()
	_save_settings()
	_refresh_settings_ui()

func toggle_mute() -> void:
	muted = not muted
	_apply_all_settings()
	_save_settings()
	_refresh_theme_icons()

func toggle_theme() -> void:
	theme_id = "terracotta" if theme_id == "morning" else "morning"
	_save_settings()
	_apply_theme()

func _refresh_dock_and_header() -> void:
	var spawn_title: String = SPAWNS[selected_spawn_id]["title"]
	if status_label:
		if has_started and not pending_spawn_teleport and game:
			status_label.text = game.area_name()
		else:
			status_label.text = spawn_title
	if play_title_lbl:
		if not has_started:
			play_title_lbl.text = "Play Game"
		elif pending_spawn_teleport:
			play_title_lbl.text = "Spawn & Play"
		else:
			play_title_lbl.text = "Resume Game"
	if play_sub_lbl:
		if has_started and not pending_spawn_teleport and game:
			play_sub_lbl.text = game.area_name()
		else:
			play_sub_lbl.text = spawn_title
	if preset_pill_btn:
		preset_pill_btn.text = "%s%s" % [quality_preset, " (2x)" if msaa_enabled else ""]

func _refresh_settings_ui() -> void:
	var pal: Dictionary = THEMES[theme_id]
	for k: String in tab_btns:
		var tb: Button = tab_btns[k]
		var on: bool = tab_bodies[k].visible
		_style_button(tb, pal["accent"] if on else pal["card"], pal["accent"] if on else pal["card_hover"], pal["accent_text"] if on else pal["text"], 8, pal["border"], 10, 5)
	for pname: String in preset_btns:
		var pb: Button = preset_btns[pname]
		var on: bool = (pname == quality_preset)
		_style_button(pb, pal["accent"] if on else pal["card"], pal["accent"] if on else pal["card_hover"], pal["accent_text"] if on else pal["text"], 8, pal["border"], 10, 5)
	if shadow_val_lbl:
		shadow_val_lbl.text = "%dm" % roundi(shadow_distance)
		shadow_val_lbl.add_theme_color_override("font_color", pal["accent"])
	if msaa_check:
		msaa_check.set_pressed_no_signal(msaa_enabled)
	if preset_pill_btn:
		preset_pill_btn.text = "%s%s" % [quality_preset, " (2x)" if msaa_enabled else ""]

func _refresh_theme_icons() -> void:
	var pal: Dictionary = THEMES[theme_id]
	var ahex: String = pal["accent_hex"]
	if header_badge_icon:
		header_badge_icon.texture = UIIcons.make_icon("home", ahex, 2.0)
	if top_loc_icon:
		top_loc_icon.texture = UIIcons.make_icon("spawn", ahex, 1.5)
	if preset_pill_btn:
		preset_pill_btn.icon = UIIcons.make_icon("settings", ahex, 0.85)
	if theme_btn:
		theme_btn.icon = UIIcons.make_icon("palette", ahex, 0.85)
		theme_btn.text = pal["label"]
	if mute_btn:
		mute_btn.icon = UIIcons.make_icon("sound_off" if muted else "sound_on", ahex, 0.9)
	if play_btn and play_btn.has_meta("icon_tex"):
		var dark_hex := "#0c1a22" if theme_id == "morning" else "#24150e"
		play_btn.get_meta("icon_tex").texture = UIIcons.make_icon("play", dark_hex, 1.8)
	for id in dock_buttons:
		var btn: Button = dock_buttons[id]
		btn.get_meta("icon_tex").texture = UIIcons.make_icon(id, ahex, 1.8)

func _apply_theme() -> void:
	var pal: Dictionary = THEMES[theme_id]
	dock_panel.add_theme_stylebox_override("panel", _box(pal["panel"], 18, pal["border"], 1, 10, 10))
	for id in drawer_panels:
		var dp: PanelContainer = drawer_panels[id]
		dp.add_theme_stylebox_override("panel", _box(pal["panel"], 18, pal["border"], 1, 18, 16))
		if dp.has_meta("cta_btn"):
			_style_button(dp.get_meta("cta_btn"), pal["accent"], pal["accent"].lightened(0.08), pal["accent_text"], 10, pal["accent"], 14, 7)
		if dp.has_meta("control_cards"):
			for cc in dp.get_meta("control_cards"):
				cc.add_theme_stylebox_override("panel", _box(pal["card"], 12, pal["border"], 1, 12, 8))
				cc.get_meta("key_lbl").add_theme_color_override("font_color", pal["accent"])

	for tab_id in tab_bodies:
		var tb: Control = tab_bodies[tab_id]
		if tb.has_meta("cards"):
			for c in tb.get_meta("cards"):
				c.add_theme_stylebox_override("panel", _box(pal["card"], 12, pal["border"], 1, 12, 10))

	header_badge.add_theme_stylebox_override("panel", _box(Color(pal["accent"].r, pal["accent"].g, pal["accent"].b, 0.2), 12, pal["accent"], 1, 6, 6))
	bihar_badge.add_theme_stylebox_override("normal", _box(Color(pal["accent"].r, pal["accent"].g, pal["accent"].b, 0.18), 10, Color(pal["accent"].r, pal["accent"].g, pal["accent"].b, 0.45), 1, 8, 2))
	bihar_badge.add_theme_color_override("font_color", pal["accent"])
	top_loc_pill.add_theme_stylebox_override("panel", _box(pal["panel"], 20, pal["border"], 1, 12, 6))

	_style_button(preset_pill_btn, pal["panel"], pal["card_hover"], pal["text"], 20, pal["border"], 12, 6)
	_style_button(theme_btn, pal["panel"], pal["card_hover"], pal["text"], 20, pal["border"], 12, 6)
	_style_button(mute_btn, pal["panel"], pal["card_hover"], pal["text"], 20, pal["border"], 8, 6)
	if aerial_btn:
		_style_button(aerial_btn, pal["card"], pal["card_hover"], pal["text"], 10, pal["border"], 12, 7)

	# Play button & Dock icon buttons
	_style_button(play_btn, pal["accent"], pal["accent"].lightened(0.08), pal["accent_text"], 14, pal["accent"], 8, 6)
	play_title_lbl.add_theme_color_override("font_color", pal["accent_text"])
	play_sub_lbl.add_theme_color_override("font_color", Color(pal["accent_text"].r, pal["accent_text"].g, pal["accent_text"].b, 0.78))
	if play_btn.has_meta("icon_box"):
		play_btn.get_meta("icon_box").add_theme_stylebox_override("panel", _box(Color(pal["accent_text"].r, pal["accent_text"].g, pal["accent_text"].b, 0.14), 10, Color.TRANSPARENT, 0, 4, 4))

	for id: String in dock_buttons:
		var b: Button = dock_buttons[id]
		var on: bool = (id == active_drawer)
		var bg: Color = Color(pal["accent"].r, pal["accent"].g, pal["accent"].b, 0.22) if on else pal["card"]
		var brd: Color = pal["accent"] if on else Color(1, 1, 1, 0.10)
		_style_button(b, bg, pal["card_hover"], pal["text"], 14, brd, 8, 6)
		b.get_meta("label_node").add_theme_color_override("font_color", pal["accent"] if on else pal["text"])

	for id: String in spawn_cards:
		var sc: Button = spawn_cards[id]
		var on: bool = (id == selected_spawn_id)
		var sbg: Color = Color(pal["accent"].r, pal["accent"].g, pal["accent"].b, 0.22) if on else pal["card"]
		var sbrd: Color = pal["accent"] if on else pal["border"]
		_style_button(sc, sbg, pal["card_hover"], pal["text"], 12, sbrd, 12, 10)

	if map_info_lbl:
		map_info_lbl.add_theme_color_override("font_color", pal["accent"])
	if map_view:
		map_view.set_accent(pal["accent"])

	_refresh_settings_ui()
	_refresh_theme_icons()

# --- Settings apply & persistence ---

func _apply_all_settings() -> void:
	if game != null:
		game.apply_graphics(msaa_enabled, shadow_distance)
		game.set_camera_sensitivity(sensitivity)
	var bus := AudioServer.get_bus_index("Master")
	if bus >= 0:
		AudioServer.set_bus_mute(bus, muted)
		AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(0.001, master_volume)))

func _load_settings() -> void:
	var default_preset := "Low-End Mobile" if (OS.has_feature("web") or OS.has_feature("mobile")) else "Balanced"
	quality_preset = default_preset
	shadow_distance = float(PRESETS[default_preset]["shadow"])
	msaa_enabled = bool(PRESETS[default_preset]["msaa"])
	var cfg := ConfigFile.new()
	if cfg.load(settings_path) != OK:
		return
	quality_preset = str(cfg.get_value("graphics", "preset", default_preset))
	if not PRESETS.has(quality_preset):
		quality_preset = default_preset
	shadow_distance = float(cfg.get_value("graphics", "shadow_distance", PRESETS[quality_preset]["shadow"]))
	shadow_distance = maxf(shadow_distance, float(PRESETS[quality_preset]["shadow"]))
	msaa_enabled = bool(cfg.get_value("graphics", "msaa", PRESETS[quality_preset]["msaa"]))
	sensitivity = clampf(float(cfg.get_value("controls", "sensitivity", 1.0)), 0.4, 2.0)
	master_volume = clampf(float(cfg.get_value("audio", "master_volume", 0.8)), 0.0, 1.0)
	muted = bool(cfg.get_value("audio", "muted", false))
	var saved_theme := str(cfg.get_value("ui", "theme", "morning"))
	if THEMES.has(saved_theme):
		theme_id = saved_theme

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "preset", quality_preset)
	cfg.set_value("graphics", "shadow_distance", shadow_distance)
	cfg.set_value("graphics", "msaa", msaa_enabled)
	cfg.set_value("controls", "sensitivity", sensitivity)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("ui", "theme", theme_id)
	cfg.save(settings_path)
