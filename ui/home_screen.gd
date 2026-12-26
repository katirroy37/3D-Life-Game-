extends Node3D
## Horizontal icon-dock Home & Pause Screen hosting the live 3D Bihar Village world.

const VILLAGE_SCENE_PATH := "res://environment/VillageEnvironment.tscn"
const HOME_UI_SCALE := 1.30
const UIIcons := preload("res://ui/ui_icons.gd")
const VillageMapView := preload("res://ui/village_map_view.gd")
const IndiaMapAtlasUI := preload("res://ui/india_map_atlas_ui.gd")
const Cfg := preload("res://environment/world_10km_config.gd")

const SPAWNS := Cfg.DESTINATIONS

const PRESETS := {
	"Low-End Mobile": {"shadow": 70.0, "msaa": false, "scale_mobile": 0.56, "scale_desktop": 0.85, "splits": 0, "atlas_mobile": 1024, "atlas_desktop": 1024, "soft": 0},
	"Balanced": {"shadow": 95.0, "msaa": false, "scale_mobile": 0.68, "scale_desktop": 1.00, "splits_mobile": 0, "splits_desktop": 1, "atlas_mobile": 1024, "atlas_desktop": 2048, "soft": 1, "soft_mobile": 0},
	"High": {"shadow": 140.0, "msaa": true, "scale_mobile": 0.85, "scale_desktop": 1.00, "splits": 1, "atlas_mobile": 1536, "atlas_desktop": 2048, "soft": 2},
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
var _loading_backdrop := ColorRect.new()
var _world_loading := false
var _auto_play_on_launch := false
var _load_progress := []
var _box_cache: Dictionary = {}
var _last_icon_sig := ""
var _warmup_holder: Node3D = null
var _warmup_frames := 0

var selected_spawn_id := "aangan"
var pending_spawn_teleport := true
var has_custom_waypoint_target := false
var custom_waypoint_world := Vector3.ZERO
var map_mode_btn: Button
var has_started := false
var active_drawer := ""
var aerial_preview := false
var theme_id := "morning"
var quality_preset := "Low-End Mobile"
var shadow_distance := 70.0
var msaa_enabled := false
var target_fps := 0
var show_fps := false
var bike_hud_scale := 1.20
var bike_hud_opacity := 0.92
var bike_steer_mode := "buttons"
var bike_switchgear := true
var nav_compass_enabled := true
var nav_minimap_enabled := true
var nav_map_shape := "circle"
var nav_map_rotation := "heading"
var nav_auto_zoom := true
var nav_map_size := 144.0
var nav_map_opacity := 0.92
var nav_show_roads := true
var nav_show_waypoint := true
var nav_norm_pos := Vector2(0.015, 0.020)
var sensitivity := 1.0
var master_volume := 1.0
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
var map_atlas: Control
var map_info_lbl: Label
var aerial_btn: Button
var preset_btns := {}
var fps_btns := {}
var tab_btns := {}
var tab_bodies := {}
var shadow_val_lbl: Label
var msaa_check: CheckButton
var show_fps_check: CheckButton
var sens_slider: HSlider
var sens_val_lbl: Label
var touch_check: CheckButton
var bike_scale_slider: HSlider
var bike_scale_val_lbl: Label
var bike_op_slider: HSlider
var bike_op_val_lbl: Label
var bike_mode_btns := {}
var bike_sw_check: CheckButton
var nav_compass_check: CheckButton
var nav_minimap_check: CheckButton
var nav_auto_zoom_check: CheckButton
var nav_roads_check: CheckButton
var nav_wp_check: CheckButton
var nav_shape_btns := {}
var nav_rot_btns := {}
var nav_size_slider: HSlider
var nav_size_val_lbl: Label
var nav_op_slider: HSlider
var nav_op_val_lbl: Label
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
		_auto_play_on_launch = true
	_load_settings()
	_build_ui()
	_apply_theme()
	if _auto_play_on_launch:
		# Clean instant launch on mobile: skip Home UI & Loading % text, drop straight into play!
		for ch in root_ui.get_children():
			if ch != _loading_backdrop:
				ch.visible = false
	_start_async_world_load()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_IN and OS.has_feature("android"):
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)

func _start_async_world_load() -> void:
	# Direct synchronous load avoids threaded loader stalls & removes the slow Loading % screen completely!
	var ps := load(VILLAGE_SCENE_PATH) as PackedScene
	_mount_world_scene(ps)

func _poll_async_world() -> void:
	if not _world_loading:
		return
	var st := ResourceLoader.load_threaded_get_status(VILLAGE_SCENE_PATH, _load_progress)
	if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
		return
	elif st == ResourceLoader.THREAD_LOAD_LOADED:
		_world_loading = false
		var ps := ResourceLoader.load_threaded_get(VILLAGE_SCENE_PATH) as PackedScene
		_mount_world_scene(ps)
	else:
		_world_loading = false
		_mount_world_scene(load(VILLAGE_SCENE_PATH) as PackedScene)

func _ensure_world_ready() -> void:
	if game == null and _world_loading:
		_world_loading = false
		var ps := ResourceLoader.load_threaded_get(VILLAGE_SCENE_PATH) as PackedScene
		if ps == null:
			ps = load(VILLAGE_SCENE_PATH) as PackedScene
		_mount_world_scene(ps)
	elif game == null:
		_mount_world_scene(load(VILLAGE_SCENE_PATH) as PackedScene)

func _mount_world_scene(ps: PackedScene) -> void:
	if ps == null or game != null:
		return
	game = ps.instantiate()
	game.start_in_menu = true
	add_child(game)
	move_child(game, 0)
	if game.has_signal("menu_requested"):
		game.menu_requested.connect(open_menu)
	if game.has_signal("nav_layout_saved"):
		game.nav_layout_saved.connect(func(np: Vector2):
			nav_norm_pos = np
			_save_settings())
	showcase_cam = game.get_node_or_null("SavedViews/02 - Arriving home along the lane") as Camera3D
	if showcase_cam == null:
		showcase_cam = game.get_node_or_null("Overview") as Camera3D
	if showcase_cam != null:
		showcase_base = showcase_cam.transform
	_apply_all_settings()
	_loading_backdrop.visible = false
	for ch in root_ui.get_children():
		if ch != _loading_backdrop:
			ch.visible = true
	_refresh_dock_and_header()
	if _auto_play_on_launch:
		_auto_play_on_launch = false
		start_or_resume_game()
		return
	if DisplayServer.get_name() != "headless" and showcase_cam != null:
		_warmup_world_shaders()

func _warmup_world_shaders() -> void:
	if _warmup_holder != null:
		return
	var mat_paths := [
		"res://environment/assets/p1/mat_soil_near.tres",
		"res://environment/assets/p1/mat_soil_far.tres",
		"res://environment/assets/p1/mat_grass_low.tres",
		"res://environment/assets/p1/trees/mat_tree_mango_a.tres",
		"res://environment/vegetation/materials/mat_field_bund.tres",
		"res://environment/vegetation/materials/mat_irrigation_water.tres",
	]
	_warmup_holder = Node3D.new()
	_warmup_holder.name = "ShaderWarmup"
	showcase_cam.add_child(_warmup_holder)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.0005, 0.0005)
	for i in mat_paths.size():
		if not ResourceLoader.exists(mat_paths[i]):
			continue
		var m := load(mat_paths[i]) as Material
		if m == null:
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3((float(i) - 2.5) * 0.0006, 0.0, -0.35)
		_warmup_holder.add_child(mi)
	_warmup_frames = 2

func _process(delta: float) -> void:
	_poll_async_world()
	if _warmup_holder != null:
		_warmup_frames -= 1
		if _warmup_frames <= 0:
			_warmup_holder.queue_free()
			_warmup_holder = null
	if game == null or not game.menu_open:
		return
	# Keep showcase camera completely still (no swaying/panning animation behind Home UI)
	if showcase_cam != null and not aerial_preview and showcase_cam.current:
		showcase_cam.transform = showcase_base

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

static func _s(v: float) -> int:
	return maxi(1, roundi(v * HOME_UI_SCALE))

static func _sv(w: float, h: float) -> Vector2:
	return Vector2(roundi(w * HOME_UI_SCALE), roundi(h * HOME_UI_SCALE))

func _box(color: Color, radius := 14, border_col := Color(1, 1, 1, 0.16), border_w := 1, pad_x := 12, pad_y := 8) -> StyleBoxFlat:
	var sr := _s(radius)
	var spx := _s(pad_x)
	var spy := _s(pad_y)
	var key := "%s|%d|%s|%d|%d|%d" % [color.to_html(), sr, border_col.to_html(), border_w, spx, spy]
	if _box_cache.has(key):
		return _box_cache[key]
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.border_color = border_col
	s.set_border_width_all(border_w)
	s.set_corner_radius_all(sr)
	s.content_margin_left = spx
	s.content_margin_right = spx
	s.content_margin_top = spy
	s.content_margin_bottom = spy
	_box_cache[key] = s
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

	# Instant backdrop shown while VillageEnvironment streams on worker thread
	_loading_backdrop.name = "LoadingBackdrop"
	_loading_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_loading_backdrop.color = Color("13232e")
	_loading_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_loading_backdrop.visible = (game == null)
	root_ui.add_child(_loading_backdrop)

	# Subtle top & bottom gradient scrims (center stays crystal clear)
	top_scrim.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	top_scrim.custom_minimum_size = Vector2(0, _s(108))
	top_scrim.offset_bottom = _s(108)
	top_scrim.color = Color(0.035, 0.08, 0.11, 0.62)
	top_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.add_child(top_scrim)

	bottom_scrim.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bottom_scrim.offset_top = -_s(120)
	bottom_scrim.color = Color(0.035, 0.08, 0.11, 0.72)
	bottom_scrim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_ui.add_child(bottom_scrim)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", _s(24))
	margin.add_theme_constant_override("margin_right", _s(24))
	margin.add_theme_constant_override("margin_top", _s(18))
	margin.add_theme_constant_override("margin_bottom", _s(18))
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
	var vh := maxf(320.0, root_ui.size.y)
	if preset_pill_btn:
		preset_pill_btn.visible = vw >= 860.0
	if drawer_panels.has("spawn"):
		var dp: PanelContainer = drawer_panels["spawn"]
		dp.custom_minimum_size.x = minf(float(_s(680)), vw - 32.0)
		if dp.has_meta("grid"):
			dp.get_meta("grid").columns = 2 if vw < 920.0 else 4
	if drawer_panels.has("map"):
		var mp: PanelContainer = drawer_panels["map"]
		mp.custom_minimum_size.x = minf(float(_s(840)), vw - 32.0)
		if map_view:
			map_view.custom_minimum_size.x = minf(float(_s(460)), vw - 80.0)
		if map_atlas:
			map_atlas.custom_minimum_size.y = minf(float(_s(395)), maxf(260.0, vh - 215.0))
	if drawer_panels.has("settings"):
		var sp: PanelContainer = drawer_panels["settings"]
		sp.custom_minimum_size.x = minf(float(_s(620)), vw - 32.0)
		for k in tab_bodies:
			if tab_bodies[k] is GridContainer:
				tab_bodies[k].columns = 1 if vw < 860.0 else 2
	if drawer_panels.has("controls"):
		var cp: PanelContainer = drawer_panels["controls"]
		cp.custom_minimum_size.x = minf(float(_s(660)), vw - 32.0)
		if cp.has_meta("grid"):
			cp.get_meta("grid").columns = 2 if vw < 900.0 else 3
	if play_btn:
		play_btn.custom_minimum_size.x = minf(float(_s(210)), maxf(180.0, vw * 0.34))
	for id in dock_buttons:
		dock_buttons[id].custom_minimum_size.x = minf(float(_s(96)), maxf(70.0, (vw - 260.0) / 4.6))

func _build_top_bar() -> HBoxContainer:
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 12)

	# Brand left
	var brand := HBoxContainer.new()
	brand.add_theme_constant_override("separation", 12)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(brand)

	header_badge = PanelContainer.new()
	header_badge.custom_minimum_size = _sv(46, 46)
	header_badge_icon = TextureRect.new()
	header_badge_icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	header_badge_icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	header_badge_icon.custom_minimum_size = _sv(26, 26)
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
	game_title.add_theme_font_size_override("font_size", _s(22))
	game_title.add_theme_color_override("font_color", Color.WHITE)
	game_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.7))
	game_title.add_theme_constant_override("shadow_offset_y", 2)
	title_row.add_child(game_title)

	bihar_badge = Label.new()
	bihar_badge.text = "  India Open World  "
	bihar_badge.add_theme_font_size_override("font_size", _s(12))
	title_row.add_child(bihar_badge)

	var sub := Label.new()
	sub.text = "Open-World Life Simulator • v1.4.0"
	sub.add_theme_font_size_override("font_size", _s(12))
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
	top_loc_icon.custom_minimum_size = _sv(18, 18)
	status_label = Label.new()
	status_label.text = "Aangan Home"
	status_label.add_theme_font_size_override("font_size", _s(13))
	status_label.add_theme_color_override("font_color", Color.WHITE)
	loc_row.add_child(top_loc_icon)
	loc_row.add_child(status_label)
	top_loc_pill.add_child(loc_row)
	pills.add_child(top_loc_pill)

	preset_pill_btn = Button.new()
	preset_pill_btn.name = "PresetQuickBtn"
	preset_pill_btn.text = quality_preset
	preset_pill_btn.add_theme_font_size_override("font_size", _s(12))
	preset_pill_btn.pressed.connect(func():
		open_drawer("settings")
		set_settings_tab("gfx"))
	pills.add_child(preset_pill_btn)

	theme_btn = Button.new()
	theme_btn.name = "ThemeToggleBtn"
	theme_btn.text = "Morning Glass"
	theme_btn.add_theme_font_size_override("font_size", _s(12))
	theme_btn.pressed.connect(toggle_theme)
	pills.add_child(theme_btn)

	mute_btn = Button.new()
	mute_btn.name = "MuteToggleBtn"
	mute_btn.custom_minimum_size = _sv(38, 36)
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
	t.add_theme_font_size_override("font_size", _s(16))
	t.add_theme_color_override("font_color", Color.WHITE)
	tbox.add_child(t)
	if not subtitle.is_empty():
		var s := Label.new()
		s.text = "— " + subtitle
		s.add_theme_font_size_override("font_size", _s(12))
		s.add_theme_color_override("font_color", Color("cbd5e1"))
		tbox.add_child(s)
	h.add_child(tbox)
	var close := Button.new()
	close.text = "✕ Close"
	close.add_theme_font_size_override("font_size", _s(12))
	_style_button(close, Color(1, 1, 1, 0.10), Color(1, 1, 1, 0.22), Color.WHITE, 8, Color(1, 1, 1, 0.15), 10, 4)
	close.pressed.connect(close_drawers)
	h.add_child(close)
	return h

func _build_spawn_drawer() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "DrawerSpawn"
	p.custom_minimum_size = Vector2(_s(680), 0)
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

	for id in ["aangan", "east_bridge", "pond", "riverside", "patna_ganga", "kashmir_valley", "thar_desert", "goa_coast", "kanyakumari", "north_pass", "east_mandi", "south_bazaar", "assam_hills"]:
		var info: Dictionary = SPAWNS[id]
		var card := Button.new()
		card.name = "SpawnCard_" + id
		card.custom_minimum_size = _sv(154, 58)
		card.alignment = HORIZONTAL_ALIGNMENT_LEFT
		card.text = "%s\n%s" % [info["title"], info["desc"]]
		card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_theme_font_size_override("font_size", _s(12))
		card.pressed.connect(func(): select_spawn(id, false))
		spawn_cards[id] = card
		grid.add_child(card)

	var foot := HBoxContainer.new()
	foot.alignment = BoxContainer.ALIGNMENT_END
	var go := Button.new()
	go.text = "Spawn & Play ▶"
	go.add_theme_font_size_override("font_size", _s(13))
	go.pressed.connect(func(): select_spawn(selected_spawn_id, true))
	foot.add_child(go)
	v.add_child(foot)
	p.set_meta("cta_btn", go)
	return p

func _build_map_drawer() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "DrawerMap"
	p.custom_minimum_size = Vector2(_s(680), 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)

	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	v.add_child(top)
	var title_box := VBoxContainer.new()
	title_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var mt := Label.new()
	mt.text = "Realistic India Open-World Map (50 km × 50 km • 2,500 km²)"
	mt.add_theme_font_size_override("font_size", _s(15))
	mt.add_theme_color_override("font_color", Color.WHITE)
	map_info_lbl = Label.new()
	map_info_lbl.text = "Click any landmark or terrain to teleport (scroll/pinch to zoom)"
	map_info_lbl.add_theme_font_size_override("font_size", _s(12))
	title_box.add_child(mt)
	title_box.add_child(map_info_lbl)
	top.add_child(title_box)

	map_mode_btn = Button.new()
	map_mode_btn.name = "MapZoomModeBtn"
	map_mode_btn.text = "Village Zoom"
	map_mode_btn.add_theme_font_size_override("font_size", _s(12))
	map_mode_btn.pressed.connect(func():
		if map_view:
			var m: String = map_view.toggle_view_mode()
			map_mode_btn.text = "50 km Map" if m == "village" else "Village Zoom")
	top.add_child(map_mode_btn)

	aerial_btn = Button.new()
	aerial_btn.name = "MapAerialBtn"
	aerial_btn.text = "3D Aerial View"
	aerial_btn.add_theme_font_size_override("font_size", _s(12))
	aerial_btn.pressed.connect(toggle_aerial_preview)
	top.add_child(aerial_btn)

	var spawn_here := Button.new()
	spawn_here.name = "MapSpawnHereBtn"
	spawn_here.text = "Spawn Here ▶"
	spawn_here.add_theme_font_size_override("font_size", _s(12))
	spawn_here.pressed.connect(func():
		if has_custom_waypoint_target:
			pending_spawn_teleport = true
			start_or_resume_game()
		else:
			select_spawn(selected_spawn_id, true))
	top.add_child(spawn_here)
	p.set_meta("cta_btn", spawn_here)

	var close := Button.new()
	close.text = "✕"
	close.add_theme_font_size_override("font_size", _s(12))
	_style_button(close, Color(1, 1, 1, 0.10), Color(1, 1, 1, 0.22), Color.WHITE, 8, Color(1, 1, 1, 0.15), 10, 4)
	close.pressed.connect(close_drawers)
	top.add_child(close)

	map_view = VillageMapView.new()
	map_view.custom_minimum_size = _sv(460, 250)
	map_view.landmark_selected.connect(func(id: String): select_spawn(id, false))
	var on_wp := func(wxz: Vector2):
		has_custom_waypoint_target = true
		custom_waypoint_world = Vector3(wxz.x, 0.0, wxz.y)
		pending_spawn_teleport = true
		var bname := Cfg.area_name_at(Vector3(wxz.x, 0.0, wxz.y))
		if map_info_lbl:
			map_info_lbl.text = "Waypoint: %s (X: %d m, Z: %d m)" % [bname, roundi(wxz.x), roundi(wxz.y)]
	map_view.waypoint_selected.connect(on_wp)

	map_atlas = IndiaMapAtlasUI.new()
	map_atlas.custom_minimum_size = Vector2(0, _s(316))
	map_atlas.setup(
		map_view,
		func(id: String): select_spawn(id, false),
		on_wp,
		func(msg: String):
			if map_info_lbl:
				map_info_lbl.text = msg,
		true
	)
	v.add_child(map_atlas)
	return p

func _build_settings_drawer() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "DrawerSettings"
	p.custom_minimum_size = Vector2(_s(620), 0)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	p.add_child(v)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	var st := Label.new()
	st.text = "Settings"
	st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	st.add_theme_font_size_override("font_size", _s(16))
	st.add_theme_color_override("font_color", Color.WHITE)
	hdr.add_child(st)
	for pair in [["gfx", "Graphics"], ["ctrl", "Controls"], ["nav", "Map HUD"], ["audio", "Audio"], ["lic", "Licenses"]]:
		var tb := Button.new()
		tb.name = "Tab_" + pair[0]
		tb.text = pair[1]
		tb.add_theme_font_size_override("font_size", _s(12))
		var key: String = pair[0]
		tb.pressed.connect(func(): set_settings_tab(key))
		tab_btns[key] = tb
		hdr.add_child(tb)
	var close := Button.new()
	close.text = "✕"
	close.add_theme_font_size_override("font_size", _s(12))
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
	ql.add_theme_font_size_override("font_size", _s(13))
	g_lv.add_child(ql)
	var pr := HBoxContainer.new()
	pr.add_theme_constant_override("separation", 6)
	for preset_name in ["Low-End Mobile", "Balanced", "High"]:
		var pb := Button.new()
		pb.name = "Preset_" + preset_name.replace(" ", "_")
		pb.text = preset_name
		pb.add_theme_font_size_override("font_size", _s(12))
		pb.pressed.connect(func(): set_quality_preset(preset_name))
		preset_btns[preset_name] = pb
		pr.add_child(pb)
	g_lv.add_child(pr)

	var fl := Label.new()
	fl.text = "FPS Target"
	fl.add_theme_font_size_override("font_size", _s(13))
	g_lv.add_child(fl)
	var fr := HBoxContainer.new()
	fr.add_theme_constant_override("separation", 6)
	for pair in [[30, "30 FPS"], [60, "60 FPS"], [0, "Max"]]:
		var fval: int = int(pair[0])
		var fb := Button.new()
		fb.name = "Fps_" + str(fval)
		fb.text = pair[1]
		fb.add_theme_font_size_override("font_size", _s(12))
		fb.pressed.connect(func(): set_target_fps(fval))
		fps_btns[fval] = fb
		fr.add_child(fb)
	g_lv.add_child(fr)
	g_left.add_child(g_lv)
	gfx.add_child(g_left)

	var g_right := PanelContainer.new()
	var g_rv := VBoxContainer.new()
	g_rv.add_theme_constant_override("separation", 6)
	var sh_row := HBoxContainer.new()
	var sh_t := Label.new()
	sh_t.text = "Shadow Distance"
	sh_t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sh_t.add_theme_font_size_override("font_size", _s(13))
	shadow_val_lbl = Label.new()
	shadow_val_lbl.text = "70m"
	shadow_val_lbl.add_theme_font_size_override("font_size", _s(13))
	sh_row.add_child(sh_t)
	sh_row.add_child(shadow_val_lbl)
	g_rv.add_child(sh_row)
	msaa_check = CheckButton.new()
	msaa_check.name = "MsaaToggle"
	msaa_check.text = "2x MSAA Anti-Aliasing"
	msaa_check.add_theme_font_size_override("font_size", _s(13))
	msaa_check.toggled.connect(func(on: bool):
		msaa_enabled = on
		_apply_all_settings()
		_save_settings()
		_refresh_settings_ui())
	g_rv.add_child(msaa_check)
	show_fps_check = CheckButton.new()
	show_fps_check.name = "ShowFpsToggle"
	show_fps_check.text = "Show Live FPS"
	show_fps_check.add_theme_font_size_override("font_size", _s(13))
	show_fps_check.button_pressed = show_fps
	show_fps_check.toggled.connect(func(on: bool):
		show_fps = on
		_apply_all_settings()
		_save_settings())
	g_rv.add_child(show_fps_check)
	g_right.add_child(g_rv)
	gfx.add_child(g_right)
	gfx.set_meta("cards", [g_left, g_right])
	tab_bodies["gfx"] = gfx
	v.add_child(gfx)

	# Controls Tab (Camera + Touch + Bike Icons Customization)
	var ctrl := GridContainer.new()
	ctrl.columns = 2
	ctrl.add_theme_constant_override("h_separation", 12)
	ctrl.add_theme_constant_override("v_separation", 10)
	ctrl.visible = false

	var c_cam := PanelContainer.new()
	var c_cam_v := VBoxContainer.new()
	c_cam_v.add_theme_constant_override("separation", 6)
	var c_lh := HBoxContainer.new()
	c_lh.add_theme_constant_override("separation", 8)
	var sl_lbl := Label.new()
	sl_lbl.text = "Sensitivity"
	sl_lbl.add_theme_font_size_override("font_size", _s(13))
	sens_slider = HSlider.new()
	sens_slider.min_value = 0.4
	sens_slider.max_value = 2.0
	sens_slider.step = 0.1
	sens_slider.value = sensitivity
	sens_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sens_val_lbl = Label.new()
	sens_val_lbl.text = "%.1fx" % sensitivity
	sens_val_lbl.add_theme_font_size_override("font_size", _s(13))
	sens_slider.value_changed.connect(func(val: float):
		sensitivity = val
		sens_val_lbl.text = "%.1fx" % val
		_apply_all_settings()
		_save_settings())
	c_lh.add_child(sl_lbl)
	c_lh.add_child(sens_slider)
	c_lh.add_child(sens_val_lbl)
	c_cam_v.add_child(c_lh)
	touch_check = CheckButton.new()
	touch_check.name = "TouchHudToggle"
	touch_check.text = "Mobile Touch HUD"
	touch_check.add_theme_font_size_override("font_size", _s(13))
	touch_check.button_pressed = game.controls.touch_mode if game else false
	touch_check.toggled.connect(func(on: bool):
		if game and game.controls:
			game.controls.set_touch_preview(on))
	c_cam_v.add_child(touch_check)
	c_cam.add_child(c_cam_v)
	ctrl.add_child(c_cam)

	var c_bike_sz := PanelContainer.new()
	var c_sz_v := VBoxContainer.new()
	c_sz_v.add_theme_constant_override("separation", 6)
	var bs_h := HBoxContainer.new()
	bs_h.add_theme_constant_override("separation", 8)
	var bs_lbl := Label.new()
	bs_lbl.text = "Bike UI Size"
	bs_lbl.add_theme_font_size_override("font_size", _s(13))
	bike_scale_slider = HSlider.new()
	bike_scale_slider.name = "BikeSizeSlider"
	bike_scale_slider.min_value = 0.85
	bike_scale_slider.max_value = 1.45
	bike_scale_slider.step = 0.05
	bike_scale_slider.value = bike_hud_scale
	bike_scale_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bike_scale_val_lbl = Label.new()
	bike_scale_val_lbl.text = "%d%%" % roundi(bike_hud_scale * 100.0)
	bike_scale_val_lbl.add_theme_font_size_override("font_size", _s(13))
	bike_scale_slider.value_changed.connect(func(val: float):
		bike_hud_scale = val
		bike_scale_val_lbl.text = "%d%%" % roundi(val * 100.0)
		_apply_all_settings()
		_save_settings())
	bs_h.add_child(bs_lbl)
	bs_h.add_child(bike_scale_slider)
	bs_h.add_child(bike_scale_val_lbl)
	c_sz_v.add_child(bs_h)

	var bo_h := HBoxContainer.new()
	bo_h.add_theme_constant_override("separation", 8)
	var bo_lbl := Label.new()
	bo_lbl.text = "Icon Opacity"
	bo_lbl.add_theme_font_size_override("font_size", _s(13))
	bike_op_slider = HSlider.new()
	bike_op_slider.name = "BikeOpacitySlider"
	bike_op_slider.min_value = 0.50
	bike_op_slider.max_value = 1.00
	bike_op_slider.step = 0.05
	bike_op_slider.value = bike_hud_opacity
	bike_op_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bike_op_val_lbl = Label.new()
	bike_op_val_lbl.text = "%d%%" % roundi(bike_hud_opacity * 100.0)
	bike_op_val_lbl.add_theme_font_size_override("font_size", _s(13))
	bike_op_slider.value_changed.connect(func(val: float):
		bike_hud_opacity = val
		bike_op_val_lbl.text = "%d%%" % roundi(val * 100.0)
		_apply_all_settings()
		_save_settings())
	bo_h.add_child(bo_lbl)
	bo_h.add_child(bike_op_slider)
	bo_h.add_child(bike_op_val_lbl)
	c_sz_v.add_child(bo_h)
	c_bike_sz.add_child(c_sz_v)
	ctrl.add_child(c_bike_sz)

	var c_bike_mode := PanelContainer.new()
	var c_bm_v := VBoxContainer.new()
	c_bm_v.add_theme_constant_override("separation", 6)
	var bm_lbl := Label.new()
	bm_lbl.text = "Bike Steer Controls"
	bm_lbl.add_theme_font_size_override("font_size", _s(13))
	c_bm_v.add_child(bm_lbl)
	var bm_row := HBoxContainer.new()
	bm_row.add_theme_constant_override("separation", 6)
	for mpair in [["buttons", "Arrows L/R"], ["stick", "Steer Stick"], ["swap", "Swap Sides"]]:
		var mid: String = mpair[0]
		var mb := Button.new()
		mb.name = "BikeMode_" + mid
		mb.text = mpair[1]
		mb.add_theme_font_size_override("font_size", _s(11))
		mb.pressed.connect(func(): set_bike_steer_mode(mid))
		bike_mode_btns[mid] = mb
		bm_row.add_child(mb)
	c_bm_v.add_child(bm_row)
	c_bike_mode.add_child(c_bm_v)
	ctrl.add_child(c_bike_mode)

	var c_bike_sw := PanelContainer.new()
	var c_sw_v := VBoxContainer.new()
	c_sw_v.add_theme_constant_override("separation", 6)
	bike_sw_check = CheckButton.new()
	bike_sw_check.name = "BikeSwitchgearToggle"
	bike_sw_check.text = "Show Light / Horn / Stand"
	bike_sw_check.add_theme_font_size_override("font_size", _s(13))
	bike_sw_check.button_pressed = bike_switchgear
	bike_sw_check.toggled.connect(func(on: bool):
		bike_switchgear = on
		_apply_all_settings()
		_save_settings())
	c_sw_v.add_child(bike_sw_check)
	var rst_btn := Button.new()
	rst_btn.name = "BikeResetBtn"
	rst_btn.text = "Reset Bike UI (120%)"
	rst_btn.add_theme_font_size_override("font_size", _s(12))
	rst_btn.pressed.connect(func():
		bike_hud_scale = 1.20
		bike_hud_opacity = 0.92
		bike_steer_mode = "buttons"
		bike_switchgear = true
		_apply_all_settings()
		_save_settings()
		_refresh_settings_ui())
	c_sw_v.add_child(rst_btn)
	c_bike_sw.add_child(c_sw_v)
	c_bike_sw.set_meta("reset_btn", rst_btn)
	ctrl.add_child(c_bike_sw)

	ctrl.set_meta("cards", [c_cam, c_bike_sz, c_bike_mode, c_bike_sw])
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
	vl.add_theme_font_size_override("font_size", _s(13))
	vol_slider = HSlider.new()
	vol_slider.min_value = 0.0
	vol_slider.max_value = 1.0
	vol_slider.step = 0.05
	vol_slider.value = master_volume
	vol_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vol_val_lbl = Label.new()
	vol_val_lbl.text = "%d%%" % roundi(master_volume * 100.0)
	vol_val_lbl.add_theme_font_size_override("font_size", _s(13))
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
	mbtn.add_theme_font_size_override("font_size", _s(13))
	mbtn.pressed.connect(toggle_mute)
	a_right.add_child(mbtn)
	audio.add_child(a_right)
	audio.set_meta("cards", [a_left, a_right])
	tab_bodies["audio"] = audio
	v.add_child(audio)

	# Map HUD Tab (360 Compass + Draggable Desh Nav-Radar)
	var nav := GridContainer.new()
	nav.columns = 2
	nav.add_theme_constant_override("h_separation", 12)
	nav.add_theme_constant_override("v_separation", 10)
	nav.visible = false

	var n_toggles := PanelContainer.new()
	var n_tv := VBoxContainer.new()
	n_tv.add_theme_constant_override("separation", 4)
	nav_compass_check = CheckButton.new()
	nav_compass_check.name = "NavCompassToggle"
	nav_compass_check.text = "360° Compass Strip"
	nav_compass_check.add_theme_font_size_override("font_size", _s(12))
	nav_compass_check.button_pressed = nav_compass_enabled
	nav_compass_check.toggled.connect(func(on: bool):
		nav_compass_enabled = on
		_apply_all_settings()
		_save_settings())
	n_tv.add_child(nav_compass_check)
	nav_minimap_check = CheckButton.new()
	nav_minimap_check.name = "NavMiniMapToggle"
	nav_minimap_check.text = "Live Mini-Map Radar"
	nav_minimap_check.add_theme_font_size_override("font_size", _s(12))
	nav_minimap_check.button_pressed = nav_minimap_enabled
	nav_minimap_check.toggled.connect(func(on: bool):
		nav_minimap_enabled = on
		_apply_all_settings()
		_save_settings())
	n_tv.add_child(nav_minimap_check)
	nav_auto_zoom_check = CheckButton.new()
	nav_auto_zoom_check.name = "NavAutoZoomToggle"
	nav_auto_zoom_check.text = "Smart Auto-Zoom (Walk/Car/Fly)"
	nav_auto_zoom_check.add_theme_font_size_override("font_size", _s(12))
	nav_auto_zoom_check.button_pressed = nav_auto_zoom
	nav_auto_zoom_check.toggled.connect(func(on: bool):
		nav_auto_zoom = on
		_apply_all_settings()
		_save_settings())
	n_tv.add_child(nav_auto_zoom_check)
	n_toggles.add_child(n_tv)
	nav.add_child(n_toggles)

	var n_style := PanelContainer.new()
	var n_sv := VBoxContainer.new()
	n_sv.add_theme_constant_override("separation", 6)
	var sh_lbl := Label.new()
	sh_lbl.text = "Shape & Rotation"
	sh_lbl.add_theme_font_size_override("font_size", _s(12))
	n_sv.add_child(sh_lbl)
	var sh_row2 := HBoxContainer.new()
	sh_row2.add_theme_constant_override("separation", 6)
	for spair in [["circle", "Circle"], ["square", "Square"]]:
		var sid: String = spair[0]
		var sb := Button.new()
		sb.name = "NavShape_" + sid
		sb.text = spair[1]
		sb.add_theme_font_size_override("font_size", _s(11))
		sb.pressed.connect(func():
			nav_map_shape = sid
			_apply_all_settings()
			_save_settings()
			_refresh_settings_ui())
		nav_shape_btns[sid] = sb
		sh_row2.add_child(sb)
	for rpair in [["heading", "Heading-Up"], ["north", "North-Up"]]:
		var rid: String = rpair[0]
		var rb := Button.new()
		rb.name = "NavRot_" + rid
		rb.text = rpair[1]
		rb.add_theme_font_size_override("font_size", _s(11))
		rb.pressed.connect(func():
			nav_map_rotation = rid
			_apply_all_settings()
			_save_settings()
			_refresh_settings_ui())
		nav_rot_btns[rid] = rb
		sh_row2.add_child(rb)
	n_sv.add_child(sh_row2)
	nav_roads_check = CheckButton.new()
	nav_roads_check.text = "Show Roads / Rivers / Bridges"
	nav_roads_check.add_theme_font_size_override("font_size", _s(12))
	nav_roads_check.button_pressed = nav_show_roads
	nav_roads_check.toggled.connect(func(on: bool):
		nav_show_roads = on
		_apply_all_settings()
		_save_settings())
	n_sv.add_child(nav_roads_check)
	nav_wp_check = CheckButton.new()
	nav_wp_check.text = "Show Waypoint Beacon Line"
	nav_wp_check.add_theme_font_size_override("font_size", _s(12))
	nav_wp_check.button_pressed = nav_show_waypoint
	nav_wp_check.toggled.connect(func(on: bool):
		nav_show_waypoint = on
		_apply_all_settings()
		_save_settings())
	n_sv.add_child(nav_wp_check)
	n_style.add_child(n_sv)
	nav.add_child(n_style)

	var n_sz := PanelContainer.new()
	var n_szv := VBoxContainer.new()
	n_szv.add_theme_constant_override("separation", 6)
	var ns_h := HBoxContainer.new()
	ns_h.add_theme_constant_override("separation", 8)
	var ns_t := Label.new()
	ns_t.text = "Map Size"
	ns_t.add_theme_font_size_override("font_size", _s(12))
	nav_size_slider = HSlider.new()
	nav_size_slider.min_value = 110.0
	nav_size_slider.max_value = 210.0
	nav_size_slider.step = 2.0
	nav_size_slider.value = nav_map_size
	nav_size_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_size_val_lbl = Label.new()
	nav_size_val_lbl.text = "%dpx" % roundi(nav_map_size)
	nav_size_val_lbl.add_theme_font_size_override("font_size", _s(12))
	nav_size_slider.value_changed.connect(func(val: float):
		nav_map_size = val
		nav_size_val_lbl.text = "%dpx" % roundi(val)
		_apply_all_settings()
		_save_settings())
	ns_h.add_child(ns_t)
	ns_h.add_child(nav_size_slider)
	ns_h.add_child(nav_size_val_lbl)
	n_szv.add_child(ns_h)

	var no_h := HBoxContainer.new()
	no_h.add_theme_constant_override("separation", 8)
	var no_t := Label.new()
	no_t.text = "Opacity"
	no_t.add_theme_font_size_override("font_size", _s(12))
	nav_op_slider = HSlider.new()
	nav_op_slider.min_value = 0.50
	nav_op_slider.max_value = 1.00
	nav_op_slider.step = 0.05
	nav_op_slider.value = nav_map_opacity
	nav_op_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nav_op_val_lbl = Label.new()
	nav_op_val_lbl.text = "%d%%" % roundi(nav_map_opacity * 100.0)
	nav_op_val_lbl.add_theme_font_size_override("font_size", _s(12))
	nav_op_slider.value_changed.connect(func(val: float):
		nav_map_opacity = val
		nav_op_val_lbl.text = "%d%%" % roundi(val * 100.0)
		_apply_all_settings()
		_save_settings())
	no_h.add_child(no_t)
	no_h.add_child(nav_op_slider)
	no_h.add_child(nav_op_val_lbl)
	n_szv.add_child(no_h)
	n_sz.add_child(n_szv)
	nav.add_child(n_sz)

	var n_act := PanelContainer.new()
	var n_av := VBoxContainer.new()
	n_av.add_theme_constant_override("separation", 6)
	var move_btn := Button.new()
	move_btn.name = "NavDragModeBtn"
	move_btn.text = "Move Map (Drag Mode)"
	move_btn.add_theme_font_size_override("font_size", _s(12))
	move_btn.pressed.connect(func():
		_ensure_world_ready()
		if game:
			start_or_resume_game()
			if game.has_method("set_hud_edit_mode"):
				game.set_hud_edit_mode(true))
	n_av.add_child(move_btn)
	var nav_rst_btn := Button.new()
	nav_rst_btn.name = "NavResetBtn"
	nav_rst_btn.text = "Reset Map Layout"
	nav_rst_btn.add_theme_font_size_override("font_size", _s(12))
	nav_rst_btn.pressed.connect(func():
		nav_compass_enabled = true
		nav_minimap_enabled = true
		nav_map_shape = "circle"
		nav_map_rotation = "heading"
		nav_auto_zoom = true
		nav_map_size = 144.0
		nav_map_opacity = 0.92
		nav_show_roads = true
		nav_show_waypoint = true
		nav_norm_pos = Vector2(0.015, 0.020)
		_apply_all_settings()
		_save_settings()
		_refresh_settings_ui())
	n_av.add_child(nav_rst_btn)
	n_act.add_child(n_av)
	n_act.set_meta("move_btn", move_btn)
	n_act.set_meta("reset_btn", nav_rst_btn)
	nav.add_child(n_act)

	nav.set_meta("cards", [n_toggles, n_style, n_sz, n_act])
	tab_bodies["nav"] = nav
	v.add_child(nav)

	# Licenses Tab (Godot Engine & TreeGen Studio / ProcThreeTree MIT Notices)
	var lic := VBoxContainer.new()
	lic.add_theme_constant_override("separation", 8)
	var lic_card := PanelContainer.new()
	var lic_scroll := ScrollContainer.new()
	lic_scroll.custom_minimum_size = Vector2(0, _s(220))
	lic_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var lic_lbl := Label.new()
	lic_lbl.name = "ThirdPartyLicensesText"
	lic_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lic_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lic_lbl.add_theme_font_size_override("font_size", _s(11))
	lic_lbl.add_theme_color_override("font_color", Color(0.88, 0.92, 0.96))
	lic_lbl.text = (
		"1. GODOT ENGINE (MIT License)\n"
		+ "https://godotengine.org\n"
		+ "Copyright (c) 2014-present Godot Engine contributors (see AUTHORS.md).\n"
		+ "Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur.\n\n"
		+ "Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the \"Software\"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:\n\n"
		+ "The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.\n\n"
		+ "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.\n\n"
		+ "------------------------------------------------------------\n\n"
		+ "2. TREEGEN STUDIO / ProcThreeTree (MIT License)\n"
		+ "https://github.com/SamG-Coder/ProcThreeTree\n"
		+ "Copyright (c) 2026 SamG-Coder and contributors\n\n"
		+ "Permission is hereby granted, free of charge, to any person obtaining a copy of this software and associated documentation files (the \"Software\"), to deal in the Software without restriction, including without limitation the rights to use, copy, modify, merge, publish, distribute, sublicense, and/or sell copies of the Software, and to permit persons to whom the Software is furnished to do so, subject to the following conditions:\n\n"
		+ "The above copyright notice and this permission notice shall be included in all copies or substantial portions of the Software.\n\n"
		+ "THE SOFTWARE IS PROVIDED \"AS IS\", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE SOFTWARE.\n\n"
		+ "------------------------------------------------------------\n\n"
		+ "3. INDIA STATES BOUNDARY DATA (india-in-data/india-states-2019)\n"
		+ "https://github.com/india-in-data/india-states-2019\n"
		+ "Copyright (c) 2020 Shriphani Palakodety\n"
		+ "Simplified and adapted to the 50 km x 50 km game outline (merged DN/DD).\n\n"
		+ "------------------------------------------------------------\n\n"
		+ "4. JOLT PHYSICS (MIT License)\n"
		+ "https://github.com/jrouwe/JoltPhysics\n"
		+ "Copyright (c) 2021 Jorrit Rouwe\n\n"
		+ "Note: See THIRD_PARTY_LICENSES.md in the project root. Godot bundled notices are available via Engine.get_license_text()."
	)
	lic_scroll.add_child(lic_lbl)
	lic_card.add_child(lic_scroll)
	lic.add_child(lic_card)
	lic.set_meta("cards", [lic_card])
	tab_bodies["lic"] = lic
	v.add_child(lic)

	set_settings_tab("gfx")
	return p

func _build_controls_drawer() -> PanelContainer:
	var p := PanelContainer.new()
	p.name = "DrawerControls"
	p.custom_minimum_size = Vector2(_s(680), 0)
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
		c.custom_minimum_size = _sv(200, 56)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		var k := Label.new()
		k.text = item[0]
		k.add_theme_font_size_override("font_size", _s(13))
		var desc := Label.new()
		desc.text = item[1]
		desc.add_theme_font_size_override("font_size", _s(12))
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
	var dock_container := CenterContainer.new()
	dock_panel = PanelContainer.new()
	dock_panel.name = "BottomDock"
	dock_container.add_child(dock_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", _s(8))
	dock_panel.add_child(row)

	# 1. Primary Play / Resume Button
	play_btn = Button.new()
	play_btn.name = "BtnPlayResume"
	play_btn.custom_minimum_size = _sv(210, 62)
	play_btn.pressed.connect(start_or_resume_game)
	var ph := HBoxContainer.new()
	ph.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ph.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ph.add_theme_constant_override("separation", 10)
	var picon_wrap := PanelContainer.new()
	picon_wrap.custom_minimum_size = _sv(38, 38)
	picon_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picon_wrap.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var picon := TextureRect.new()
	picon.name = "PlayIcon"
	picon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	picon.custom_minimum_size = _sv(22, 22)
	picon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picon_wrap.add_child(picon)
	var pm := MarginContainer.new()
	pm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	pm.add_theme_constant_override("margin_left", _s(12))
	pm.add_theme_constant_override("margin_right", _s(14))
	pm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pm.add_child(ph)
	ph.add_child(picon_wrap)
	var ptxt := VBoxContainer.new()
	ptxt.alignment = BoxContainer.ALIGNMENT_CENTER
	ptxt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ptxt.add_theme_constant_override("separation", 0)
	play_title_lbl = Label.new()
	play_title_lbl.text = "Play Game"
	play_title_lbl.add_theme_font_size_override("font_size", _s(15))
	play_sub_lbl = Label.new()
	play_sub_lbl.text = "Aangan Home"
	play_sub_lbl.add_theme_font_size_override("font_size", _s(12))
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
		btn.custom_minimum_size = _sv(96, 62)
		btn.pressed.connect(func(): toggle_drawer(id))
		var bv := VBoxContainer.new()
		bv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bv.alignment = BoxContainer.ALIGNMENT_CENTER
		bv.add_theme_constant_override("separation", 2)
		bv.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var ic := TextureRect.new()
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = _sv(22, 22)
		ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var tl := Label.new()
		tl.text = lbl_text
		tl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tl.add_theme_font_size_override("font_size", _s(12))
		tl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bv.add_child(ic)
		bv.add_child(tl)
		btn.add_child(bv)
		btn.set_meta("icon_tex", ic)
		btn.set_meta("label_node", tl)
		dock_buttons[id] = btn
		row.add_child(btn)

	return dock_container

# --- Actions & State ---

func open_menu() -> void:
	_ensure_world_ready()
	if game == null:
		return
	if game.sector_streamer != null and game.sector_streamer.world_10km != null:
		game.sector_streamer.world_10km.save_persistent_state()
	pending_spawn_teleport = false
	has_custom_waypoint_target = false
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
	_ensure_world_ready()
	if game == null:
		return
	aerial_preview = false
	if aerial_btn:
		aerial_btn.text = "3D Aerial View"
	close_drawers()
	if not has_started or pending_spawn_teleport:
		var target_pos: Vector3 = custom_waypoint_world if has_custom_waypoint_target else SPAWNS[selected_spawn_id]["pos"]
		game.teleport(target_pos)
	has_started = true
	pending_spawn_teleport = false
	has_custom_waypoint_target = false
	ui_layer.visible = false
	game.set_menu_mode(false)
	_refresh_dock_and_header()

func toggle_drawer(id: String) -> void:
	if active_drawer == id:
		close_drawers()
	else:
		open_drawer(id)

func open_drawer(id: String) -> void:
	_ensure_world_ready()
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
	has_custom_waypoint_target = false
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
	_ensure_world_ready()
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
	_ensure_world_ready()
	if not PRESETS.has(preset_name):
		return
	quality_preset = preset_name
	shadow_distance = float(PRESETS[preset_name]["shadow"])
	msaa_enabled = bool(PRESETS[preset_name]["msaa"])
	_apply_all_settings()
	_save_settings()
	_refresh_settings_ui()

func set_target_fps(fps_val: int) -> void:
	target_fps = fps_val
	_apply_all_settings()
	_save_settings()
	_refresh_settings_ui()

func set_bike_steer_mode(mode: String) -> void:
	if mode not in ["buttons", "stick", "swap"]:
		return
	bike_steer_mode = mode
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
	for fval in fps_btns:
		var fb: Button = fps_btns[fval]
		var on: bool = (int(fval) == target_fps)
		_style_button(fb, pal["accent"] if on else pal["card"], pal["accent"] if on else pal["card_hover"], pal["accent_text"] if on else pal["text"], 8, pal["border"], 10, 4)
	for mid: String in bike_mode_btns:
		var mb: Button = bike_mode_btns[mid]
		var on: bool = (mid == bike_steer_mode)
		_style_button(mb, pal["accent"] if on else pal["card"], pal["accent"] if on else pal["card_hover"], pal["accent_text"] if on else pal["text"], 8, pal["border"], 8, 5)
	for sid: String in nav_shape_btns:
		var sb: Button = nav_shape_btns[sid]
		var on: bool = (sid == nav_map_shape)
		_style_button(sb, pal["accent"] if on else pal["card"], pal["accent"] if on else pal["card_hover"], pal["accent_text"] if on else pal["text"], 8, pal["border"], 8, 4)
	for rid: String in nav_rot_btns:
		var rb: Button = nav_rot_btns[rid]
		var on: bool = (rid == nav_map_rotation)
		_style_button(rb, pal["accent"] if on else pal["card"], pal["accent"] if on else pal["card_hover"], pal["accent_text"] if on else pal["text"], 8, pal["border"], 8, 4)
	if tab_bodies.has("nav"):
		for nc in tab_bodies["nav"].get_meta("cards", []):
			if nc.has_meta("move_btn"):
				_style_button(nc.get_meta("move_btn"), pal["accent"], pal["accent"], pal["accent_text"], 8, pal["accent"], 10, 5)
			if nc.has_meta("reset_btn"):
				_style_button(nc.get_meta("reset_btn"), pal["card"], pal["card_hover"], pal["accent"], 8, pal["border"], 10, 5)
	if nav_compass_check:
		nav_compass_check.set_pressed_no_signal(nav_compass_enabled)
	if nav_minimap_check:
		nav_minimap_check.set_pressed_no_signal(nav_minimap_enabled)
	if nav_auto_zoom_check:
		nav_auto_zoom_check.set_pressed_no_signal(nav_auto_zoom)
	if nav_roads_check:
		nav_roads_check.set_pressed_no_signal(nav_show_roads)
	if nav_wp_check:
		nav_wp_check.set_pressed_no_signal(nav_show_waypoint)
	if nav_size_slider:
		nav_size_slider.set_value_no_signal(nav_map_size)
	if nav_size_val_lbl:
		nav_size_val_lbl.text = "%dpx" % roundi(nav_map_size)
	if nav_op_slider:
		nav_op_slider.set_value_no_signal(nav_map_opacity)
	if nav_op_val_lbl:
		nav_op_val_lbl.text = "%d%%" % roundi(nav_map_opacity * 100.0)
	if tab_bodies.has("ctrl"):
		var ctrl_cards = tab_bodies["ctrl"].get_meta("cards", [])
		for cc in ctrl_cards:
			if cc.has_meta("reset_btn"):
				_style_button(cc.get_meta("reset_btn"), pal["card"], pal["card_hover"], pal["accent"], 8, pal["border"], 10, 5)
	if shadow_val_lbl:
		shadow_val_lbl.text = "%dm" % roundi(shadow_distance)
		shadow_val_lbl.add_theme_color_override("font_color", pal["accent"])
	if msaa_check:
		msaa_check.set_pressed_no_signal(msaa_enabled)
	if show_fps_check:
		show_fps_check.set_pressed_no_signal(show_fps)
	if bike_scale_slider:
		bike_scale_slider.set_value_no_signal(bike_hud_scale)
	if bike_scale_val_lbl:
		bike_scale_val_lbl.text = "%d%%" % roundi(bike_hud_scale * 100.0)
	if bike_op_slider:
		bike_op_slider.set_value_no_signal(bike_hud_opacity)
	if bike_op_val_lbl:
		bike_op_val_lbl.text = "%d%%" % roundi(bike_hud_opacity * 100.0)
	if bike_sw_check:
		bike_sw_check.set_pressed_no_signal(bike_switchgear)
	if preset_pill_btn:
		preset_pill_btn.text = "%s%s" % [quality_preset, " (2x)" if msaa_enabled else ""]

func _refresh_theme_icons() -> void:
	var pal: Dictionary = THEMES[theme_id]
	var sig := "%s|%s" % [theme_id, str(muted)]
	if sig == _last_icon_sig:
		if theme_btn:
			theme_btn.text = pal["label"]
		return
	_last_icon_sig = sig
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
	if map_mode_btn:
		_style_button(map_mode_btn, pal["card"], pal["card_hover"], pal["text"], 10, pal["border"], 10, 7)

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
	if map_atlas:
		map_atlas.set_accent(pal["accent"])
	if game and game.has_method("set_nav_theme_colors"):
		game.set_nav_theme_colors(pal["accent"], pal["panel"])

	_refresh_settings_ui()
	_refresh_theme_icons()

# --- Settings apply & persistence ---

func _apply_all_settings() -> void:
	if game != null:
		var p: Dictionary = PRESETS.get(quality_preset, PRESETS["Low-End Mobile"])
		var is_mob := OS.has_feature("web") or OS.has_feature("mobile")
		var r_scale := float(p.get("scale_mobile" if is_mob else "scale_desktop", 1.0))
		var s_splits := int(p.get("splits_mobile" if is_mob else "splits_desktop", p.get("splits", 0)))
		var s_atlas := int(p.get("atlas_mobile" if is_mob else "atlas_desktop", p.get("atlas", 2048)))
		var s_soft := int(p.get("soft_mobile" if is_mob else "soft", p.get("soft", 1)))
		game.apply_graphics(msaa_enabled, shadow_distance, r_scale, s_splits, s_atlas, s_soft, target_fps, show_fps)
		game.set_camera_sensitivity(sensitivity)
		if game.has_method("apply_bike_controls"):
			game.apply_bike_controls({
				"hud_scale": bike_hud_scale,
				"hud_opacity": bike_hud_opacity,
				"steer_mode": bike_steer_mode,
				"show_switchgear": bike_switchgear,
			})
		if game.has_method("apply_nav_hud_settings"):
			game.apply_nav_hud_settings({
				"show_compass": nav_compass_enabled,
				"show_minimap": nav_minimap_enabled,
				"shape": nav_map_shape,
				"rotation_mode": nav_map_rotation,
				"auto_zoom": nav_auto_zoom,
				"map_size": nav_map_size,
				"opacity": nav_map_opacity,
				"show_roads": nav_show_roads,
				"show_waypoint": nav_show_waypoint,
				"norm_x": nav_norm_pos.x,
				"norm_y": nav_norm_pos.y,
			})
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
	var cfg_ver := int(cfg.get_value("graphics", "settings_version", 1))
	if OS.has_feature("mobile") and cfg_ver < 2:
		# One-time clean migration so existing phones get Low-End Mobile 45-60 FPS & unmuted audio!
		quality_preset = "Low-End Mobile"
		shadow_distance = float(PRESETS[quality_preset]["shadow"])
		msaa_enabled = false
		target_fps = 60
		show_fps = bool(cfg.get_value("graphics", "show_fps", true))
		master_volume = 1.0
		muted = false
		_save_settings()
		return
	quality_preset = str(cfg.get_value("graphics", "preset", default_preset))
	if not PRESETS.has(quality_preset):
		quality_preset = default_preset
	shadow_distance = float(cfg.get_value("graphics", "shadow_distance", PRESETS[quality_preset]["shadow"]))
	shadow_distance = maxf(shadow_distance, float(PRESETS[quality_preset]["shadow"]))
	msaa_enabled = bool(cfg.get_value("graphics", "msaa", PRESETS[quality_preset]["msaa"]))
	target_fps = int(cfg.get_value("graphics", "target_fps", 0))
	show_fps = bool(cfg.get_value("graphics", "show_fps", false))
	bike_hud_scale = clampf(float(cfg.get_value("bike_controls", "hud_scale", 1.20)), 0.85, 1.45)
	bike_hud_opacity = clampf(float(cfg.get_value("bike_controls", "hud_opacity", 0.92)), 0.50, 1.00)
	bike_steer_mode = str(cfg.get_value("bike_controls", "steer_mode", "buttons"))
	if bike_steer_mode not in ["buttons", "stick", "swap"]:
		bike_steer_mode = "buttons"
	bike_switchgear = bool(cfg.get_value("bike_controls", "show_switchgear", true))
	nav_compass_enabled = bool(cfg.get_value("nav_hud", "show_compass", true))
	nav_minimap_enabled = bool(cfg.get_value("nav_hud", "show_minimap", true))
	nav_map_shape = str(cfg.get_value("nav_hud", "shape", "circle"))
	if nav_map_shape not in ["circle", "square"]:
		nav_map_shape = "circle"
	nav_map_rotation = str(cfg.get_value("nav_hud", "rotation_mode", "heading"))
	if nav_map_rotation not in ["heading", "north"]:
		nav_map_rotation = "heading"
	nav_auto_zoom = bool(cfg.get_value("nav_hud", "auto_zoom", true))
	nav_map_size = clampf(float(cfg.get_value("nav_hud", "map_size", 144.0)), 110.0, 210.0)
	nav_map_opacity = clampf(float(cfg.get_value("nav_hud", "opacity", 0.92)), 0.50, 1.00)
	nav_show_roads = bool(cfg.get_value("nav_hud", "show_roads", true))
	nav_show_waypoint = bool(cfg.get_value("nav_hud", "show_waypoint", true))
	nav_norm_pos = Vector2(
		clampf(float(cfg.get_value("nav_hud", "norm_x", 0.015)), 0.0, 1.0),
		clampf(float(cfg.get_value("nav_hud", "norm_y", 0.020)), 0.0, 1.0)
	)
	sensitivity = clampf(float(cfg.get_value("controls", "sensitivity", 1.0)), 0.4, 2.0)
	master_volume = clampf(float(cfg.get_value("audio", "master_volume", 1.0)), 0.0, 1.0)
	if master_volume < 0.05:
		master_volume = 1.0
	# Never boot silently stuck muted from an earlier session; user can still mute in-game anytime.
	muted = false
	var saved_theme := str(cfg.get_value("ui", "theme", "morning"))
	if THEMES.has(saved_theme):
		theme_id = saved_theme

func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("graphics", "settings_version", 2)
	cfg.set_value("graphics", "preset", quality_preset)
	cfg.set_value("graphics", "shadow_distance", shadow_distance)
	cfg.set_value("graphics", "msaa", msaa_enabled)
	cfg.set_value("graphics", "target_fps", target_fps)
	cfg.set_value("graphics", "show_fps", show_fps)
	cfg.set_value("bike_controls", "hud_scale", bike_hud_scale)
	cfg.set_value("bike_controls", "hud_opacity", bike_hud_opacity)
	cfg.set_value("bike_controls", "steer_mode", bike_steer_mode)
	cfg.set_value("bike_controls", "show_switchgear", bike_switchgear)
	cfg.set_value("nav_hud", "show_compass", nav_compass_enabled)
	cfg.set_value("nav_hud", "show_minimap", nav_minimap_enabled)
	cfg.set_value("nav_hud", "shape", nav_map_shape)
	cfg.set_value("nav_hud", "rotation_mode", nav_map_rotation)
	cfg.set_value("nav_hud", "auto_zoom", nav_auto_zoom)
	cfg.set_value("nav_hud", "map_size", nav_map_size)
	cfg.set_value("nav_hud", "opacity", nav_map_opacity)
	cfg.set_value("nav_hud", "show_roads", nav_show_roads)
	cfg.set_value("nav_hud", "show_waypoint", nav_show_waypoint)
	cfg.set_value("nav_hud", "norm_x", nav_norm_pos.x)
	cfg.set_value("nav_hud", "norm_y", nav_norm_pos.y)
	cfg.set_value("controls", "sensitivity", sensitivity)
	cfg.set_value("audio", "master_volume", master_volume)
	cfg.set_value("audio", "muted", muted)
	cfg.set_value("ui", "theme", theme_id)
	cfg.save(settings_path)
