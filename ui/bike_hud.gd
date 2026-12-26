extends Control
## Dedicated Apache RTR 160 Cockpit HUD shown while riding the motorcycle.
## Supports customizable UI scaling (+20% mobile default), opacity, steer layout (buttons/stick/swap), and switchgear toggle.

signal action_pressed(action: String)

const UIIcons := preload("res://ui/ui_icons.gd")

const BG_DARK := Color(0.043, 0.067, 0.114, 0.88)
const BG_BTN := Color(0.075, 0.110, 0.176, 0.90)
const BG_BTN_PRESS := Color(0.13, 0.20, 0.30, 0.96)
const BORDER_SUBTLE := Color(1.0, 1.0, 1.0, 0.16)
const CYAN := Color("38bdf8")
const MINT := Color("34d399")
const AMBER := Color("fbbf24")
const RED_ACCENT := Color("fb7185")
const MUTED := Color("94a3b8")
const WHITE := Color("f8fafc")

var bike_speed_kmh := 0
var rpm := 1450.0
var fuel_pct := 94.0

# User-configurable Bike Control settings (adjustable in Settings -> Controls)
var hud_scale := 1.20 # Default 20% enlarged for mobile ergonomics
var hud_opacity := 0.92
var steer_mode := "buttons" # "buttons", "stick", "swap"
var show_switchgear := true

var steer_left_held := false
var steer_right_held := false
var steer_stick_x := 0.0
var gas_held := false
var rev_held := false
var brake_held := false
var horn_held := false
var sport_mode := false

# Cached state to avoid redundant per-frame UI invalidation / GC allocations
var _last_stand := false
var _last_ind := -99
var _last_fast := -1
var _last_kmh := -1
var _last_kmh_hi := -1
var _last_gear := ""
var _last_trip_t := -1
var _last_fuel_i := -1
var _last_rpm_i := -1
var _last_lit := -1
var _last_area := ""
var _last_lean := ""
var _last_beam := -1
var _last_abs := -1
var _last_ind_l := -1
var _last_ind_r := -1

var touch_holds: Dictionary = {}
var hold_boxes: Dictionary = {}
var tap_boxes: Dictionary = {}
var hold_buttons: Dictionary = {}

var _root_margin: MarginContainer
var _area_panel: PanelContainer
var _nav_left_spacer: Control
var _bot_row: HBoxContainer
var _top_right_row: HBoxContainer
var _steer_pad_box: Control
var _drive_pad_box: Control
var steer_pad_panel: PanelContainer
var steer_knob: ColorRect
var sw_panel: PanelContainer

var area_lbl: Label
var lean_lbl: Label
var stand_warn_box: PanelContainer
var park_hint_box: PanelContainer
var park_hint_timer := 0.0

var led_ind_l: Label
var led_beam: Label
var led_mode: Label
var led_stand: Label
var led_abs: Label
var led_ind_r: Label

var speed_lbl: Label
var gear_lbl: Label
var trip_lbl: Label
var fuel_lbl: Label
var rpm_lbl: Label
var rpm_bars: Array[ColorRect] = []

var btn_turn_l: Button
var btn_turn_r: Button
var btn_beam: Button
var btn_horn: Button
var btn_stand: Button
var btn_left: Button
var btn_right: Button
var btn_sport: Button
var btn_zoom_in: Button
var btn_zoom_out: Button
var btn_brake: Button
var btn_rev: Button
var btn_gas: Button
var btn_menu: Button
var btn_map: Button
var btn_park: Button

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()

func apply_settings(cfg: Dictionary) -> void:
	var new_scale := clampf(float(cfg.get("hud_scale", hud_scale)), 0.85, 1.45)
	var new_op := clampf(float(cfg.get("hud_opacity", hud_opacity)), 0.45, 1.0)
	var new_mode := str(cfg.get("steer_mode", steer_mode))
	if new_mode not in ["buttons", "stick", "swap"]:
		new_mode = "buttons"
	var new_sw := bool(cfg.get("show_switchgear", show_switchgear))

	var needs_rebuild := (
		absf(new_scale - hud_scale) > 0.005
		or new_mode != steer_mode
		or new_sw != show_switchgear
	)
	hud_scale = new_scale
	hud_opacity = new_op
	steer_mode = new_mode
	show_switchgear = new_sw

	if not is_inside_tree():
		return
	if needs_rebuild:
		rebuild_ui()
	else:
		_apply_opacity()

func rebuild_ui() -> void:
	clear_holds()
	_reset_caches()
	for ch in get_children():
		remove_child(ch)
		ch.queue_free()
	btn_left = null
	btn_right = null
	steer_pad_panel = null
	steer_knob = null
	hold_boxes.clear()
	tap_boxes.clear()
	rpm_bars.clear()
	_build_ui()

func _reset_caches() -> void:
	_last_stand = false
	_last_ind = -99
	_last_fast = -1
	_last_kmh = -1
	_last_kmh_hi = -1
	_last_gear = ""
	_last_trip_t = -1
	_last_fuel_i = -1
	_last_rpm_i = -1
	_last_lit = -1
	_last_area = ""
	_last_lean = ""
	_last_beam = -1
	_last_abs = -1
	_last_ind_l = -1
	_last_ind_r = -1

func set_nav_hud_layout(compass_on: bool, minimap_top_left: bool, minimap_bottom_y: float) -> void:
	if _root_margin:
		_root_margin.add_theme_constant_override("margin_top", 62 if compass_on else 14)
	if _area_panel:
		_area_panel.visible = not minimap_top_left
	if _nav_left_spacer:
		var top_pad := 62.0 if compass_on else 14.0
		_nav_left_spacer.visible = minimap_top_left
		_nav_left_spacer.custom_minimum_size = Vector2(0, maxf(0.0, minimap_bottom_y - top_pad + 6.0)) if minimap_top_left else Vector2.ZERO

func _apply_opacity() -> void:
	var c := Color(1.0, 1.0, 1.0, hud_opacity)
	if _bot_row:
		_bot_row.modulate = c
	if _top_right_row:
		_top_right_row.modulate = c

func _sz(base: float, use_top: bool = false) -> int:
	var s := lerpf(1.0, hud_scale, 0.65) if use_top else hud_scale
	return maxi(1, roundi(base * s))

func _vsz(w: float, h: float, use_top: bool = false) -> Vector2:
	var s := lerpf(1.0, hud_scale, 0.65) if use_top else hud_scale
	return Vector2(roundi(w * s), roundi(h * s))

func _build_ui() -> void:
	_root_margin = MarginContainer.new()
	_root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root_margin.add_theme_constant_override("margin_left", 18)
	_root_margin.add_theme_constant_override("margin_right", 18)
	_root_margin.add_theme_constant_override("margin_top", 14)
	_root_margin.add_theme_constant_override("margin_bottom", 18)
	add_child(_root_margin)

	var main_col := VBoxContainer.new()
	main_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_root_margin.add_child(main_col)

	_build_top_bar(main_col)

	var center_spacer := Control.new()
	center_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_col.add_child(center_spacer)

	_build_bottom_bar(main_col)
	_apply_opacity()

func _build_top_bar(parent: VBoxContainer) -> void:
	var ts := lerpf(1.0, hud_scale, 0.65)
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	top_row.add_theme_constant_override("separation", _sz(12, true))
	parent.add_child(top_row)

	# Top-Left: Area + Lean pill & Stand down warning
	var left_col := VBoxContainer.new()
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_theme_constant_override("separation", 6)
	top_row.add_child(left_col)

	_nav_left_spacer = Control.new()
	_nav_left_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nav_left_spacer.custom_minimum_size = Vector2(0, 0)
	_nav_left_spacer.visible = false
	left_col.add_child(_nav_left_spacer)

	_area_panel = _make_panel(BG_DARK, Color(1, 1, 1, 0.16), _sz(14, true), _sz(12, true), _sz(7, true))
	_area_panel.custom_minimum_size = _vsz(204, 56, true)
	left_col.add_child(_area_panel)

	var area_v := VBoxContainer.new()
	area_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	area_v.add_theme_constant_override("separation", 1)
	_area_panel.add_child(area_v)

	var sub_row := HBoxContainer.new()
	sub_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sub_row.add_theme_constant_override("separation", 8)
	area_v.add_child(sub_row)

	var bike_tag := _make_label("APACHE RTR 160", _sz(11, true), MINT, true)
	sub_row.add_child(bike_tag)
	var sp0 := Control.new()
	sp0.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp0.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_row.add_child(sp0)
	lean_lbl = _make_label("0°", _sz(11, true), CYAN, true)
	sub_row.add_child(lean_lbl)

	area_lbl = _make_label("Starting yard", _sz(16, true), WHITE, true)
	area_v.add_child(area_lbl)

	stand_warn_box = _make_panel(Color(0.24, 0.13, 0.03, 0.92), AMBER, 10, 10, 4)
	stand_warn_box.visible = false
	left_col.add_child(stand_warn_box)
	var warn_lbl := _make_label("SIDE STAND DOWN • LIFT [K]", _sz(11, true), AMBER, true)
	stand_warn_box.add_child(warn_lbl)

	var sp_left := Control.new()
	sp_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp_left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(sp_left)

	# Top-Center: Digital Instrument Cluster + slow-to-park toast
	var center_col := VBoxContainer.new()
	center_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_col.add_theme_constant_override("separation", 6)
	top_row.add_child(center_col)

	var cluster := _make_panel(Color(0.035, 0.055, 0.10, 0.92), Color(0.22, 0.74, 0.97, 0.48), _sz(16, true), _sz(14, true), _sz(8, true))
	cluster.custom_minimum_size = Vector2(_sz(346, true), 0)
	center_col.add_child(cluster)

	var cl_v := VBoxContainer.new()
	cl_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cl_v.add_theme_constant_override("separation", 4)
	cluster.add_child(cl_v)

	# Telltales Row
	var led_row := HBoxContainer.new()
	led_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	led_row.alignment = BoxContainer.ALIGNMENT_CENTER
	led_row.add_theme_constant_override("separation", _sz(11, true))
	cl_v.add_child(led_row)

	led_ind_l = _make_label("◀", _sz(13, true), Color(1, 1, 1, 0.22), true)
	led_beam = _make_label("LO", _sz(10, true), Color(1, 1, 1, 0.30), true)
	led_mode = _make_label("ECO", _sz(10, true), MINT, true)
	led_stand = _make_label("STAND", _sz(10, true), Color(1, 1, 1, 0.22), true)
	led_abs = _make_label("ABS", _sz(10, true), Color(1, 1, 1, 0.25), true)
	led_ind_r = _make_label("▶", _sz(13, true), Color(1, 1, 1, 0.22), true)
	for l: Label in [led_ind_l, led_beam, led_mode, led_stand, led_abs, led_ind_r]:
		led_row.add_child(l)

	# Main Speed + Gear + Telemetry Row
	var main_cl := HBoxContainer.new()
	main_cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_cl.alignment = BoxContainer.ALIGNMENT_CENTER
	main_cl.add_theme_constant_override("separation", _sz(12, true))
	cl_v.add_child(main_cl)

	var spd_box := HBoxContainer.new()
	spd_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spd_box.add_theme_constant_override("separation", 4)
	main_cl.add_child(spd_box)

	speed_lbl = _make_label("000", _sz(34, true), WHITE, true)
	speed_lbl.custom_minimum_size = Vector2(_sz(74, true), 0)
	speed_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	spd_box.add_child(speed_lbl)
	var unit_v := VBoxContainer.new()
	unit_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unit_v.alignment = BoxContainer.ALIGNMENT_END
	spd_box.add_child(unit_v)
	unit_v.add_child(_make_label("km/h", _sz(11, true), MUTED, true))

	var gear_panel := _make_panel(Color(0.08, 0.13, 0.22, 0.95), Color(0.20, 0.83, 0.60, 0.45), 10, 11, 3)
	gear_panel.custom_minimum_size = _vsz(44, 42, true)
	main_cl.add_child(gear_panel)
	gear_lbl = _make_label("N", _sz(22, true), MINT, true)
	gear_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gear_panel.add_child(gear_lbl)

	var meta_col := VBoxContainer.new()
	meta_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	meta_col.add_theme_constant_override("separation", 0)
	main_cl.add_child(meta_col)
	trip_lbl = _make_label("TRIP 0.0 km", _sz(10, true), MUTED, true)
	fuel_lbl = _make_label("FUEL 94%", _sz(10, true), CYAN, true)
	rpm_lbl = _make_label("RPM 1450", _sz(10, true), WHITE, true)
	meta_col.add_child(trip_lbl)
	meta_col.add_child(fuel_lbl)
	meta_col.add_child(rpm_lbl)

	# 12-segment RPM Bar
	var rpm_row := HBoxContainer.new()
	rpm_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rpm_row.alignment = BoxContainer.ALIGNMENT_CENTER
	rpm_row.add_theme_constant_override("separation", 4)
	cl_v.add_child(rpm_row)
	rpm_bars.clear()
	for i in range(12):
		var bar := ColorRect.new()
		bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.custom_minimum_size = Vector2(roundi(22 * ts), roundi(5 * ts))
		bar.color = Color(1, 1, 1, 0.12)
		rpm_row.add_child(bar)
		rpm_bars.append(bar)

	park_hint_box = _make_panel(Color(0.25, 0.07, 0.10, 0.92), RED_ACCENT, 10, 12, 4)
	park_hint_box.visible = false
	center_col.add_child(park_hint_box)
	var ph_lbl := _make_label("SLOW BELOW 16 km/h TO PARK", _sz(11, true), WHITE, true)
	ph_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	park_hint_box.add_child(ph_lbl)

	var sp_right := Control.new()
	sp_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp_right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(sp_right)

	# Top-Right: Menu / Map / Off (Park)
	_top_right_row = HBoxContainer.new()
	_top_right_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_right_row.add_theme_constant_override("separation", _sz(8, true))
	top_row.add_child(_top_right_row)

	btn_menu = _make_action_button("Menu", "menu", _vsz(78, 46, true), BG_BTN, Color(1, 1, 1, 0.16), WHITE, ts)
	btn_map = _make_action_button("Map", "map", _vsz(74, 46, true), BG_BTN, Color(1, 1, 1, 0.16), WHITE, ts)
	btn_park = _make_action_button("Off", "park", _vsz(72, 46, true), Color(0.14, 0.08, 0.10, 0.92), Color(0.98, 0.44, 0.52, 0.55), WHITE, ts)
	_top_right_row.add_child(btn_menu)
	_top_right_row.add_child(btn_map)
	_top_right_row.add_child(btn_park)

	_register_tap(btn_menu, "menu", func(): action_pressed.emit("menu"))
	_register_tap(btn_map, "map", func(): action_pressed.emit("map"))
	_register_tap(btn_park, "bike", func(): action_pressed.emit("bike"))

func _build_steer_cluster() -> VBoxContainer:
	var align_end := (steer_mode == "swap")
	var steer_pad := VBoxContainer.new()
	steer_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	steer_pad.alignment = BoxContainer.ALIGNMENT_END
	steer_pad.add_theme_constant_override("separation", _sz(10))

	sw_panel = _make_panel(BG_DARK, Color(1, 1, 1, 0.16), _sz(14), _sz(8), _sz(6))
	sw_panel.visible = show_switchgear
	steer_pad.add_child(sw_panel)
	var sw_row := HBoxContainer.new()
	sw_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sw_row.alignment = BoxContainer.ALIGNMENT_END if align_end else BoxContainer.ALIGNMENT_BEGIN
	sw_row.add_theme_constant_override("separation", _sz(6))
	sw_panel.add_child(sw_row)

	btn_turn_l = _make_icon_chip("turn_l", "L", _vsz(46, 38), AMBER)
	btn_turn_r = _make_icon_chip("turn_r", "R", _vsz(46, 38), AMBER)
	btn_beam = _make_icon_chip("beam", "LO", _vsz(54, 38), CYAN)
	btn_horn = _make_icon_chip("horn", "HRN", _vsz(54, 38), WHITE)
	btn_stand = _make_icon_chip("stand", "STD", _vsz(54, 38), MINT)
	for b: Button in [btn_turn_l, btn_turn_r, btn_beam, btn_horn, btn_stand]:
		sw_row.add_child(b)

	if show_switchgear:
		_register_tap(btn_turn_l, "turn_l", func(): action_pressed.emit("turn_l"))
		_register_tap(btn_turn_r, "turn_r", func(): action_pressed.emit("turn_r"))
		_register_tap(btn_beam, "beam", func(): action_pressed.emit("beam"))
		_register_hold(btn_horn, "horn")
		_register_tap(btn_stand, "stand", func(): action_pressed.emit("stand"))

	var steer_row := HBoxContainer.new()
	steer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	steer_row.alignment = BoxContainer.ALIGNMENT_END if align_end else BoxContainer.ALIGNMENT_BEGIN
	steer_row.add_theme_constant_override("separation", _sz(12))
	steer_pad.add_child(steer_row)

	if steer_mode == "stick":
		steer_pad_panel = _make_panel(BG_BTN, Color(0.22, 0.74, 0.97, 0.55), _sz(20), 10, 8)
		steer_pad_panel.mouse_filter = Control.MOUSE_FILTER_STOP
		steer_pad_panel.custom_minimum_size = _vsz(200, 82)
		steer_row.add_child(steer_pad_panel)

		var track := Control.new()
		track.mouse_filter = Control.MOUSE_FILTER_IGNORE
		track.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		steer_pad_panel.add_child(track)

		var lbl_h := HBoxContainer.new()
		lbl_h.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl_h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		lbl_h.alignment = BoxContainer.ALIGNMENT_CENTER
		track.add_child(lbl_h)
		var l_hint := _make_label("◀   SLIDE TO STEER   ▶", _sz(11), CYAN, true)
		l_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl_h.add_child(l_hint)

		steer_knob = ColorRect.new()
		steer_knob.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var kw := _sz(46)
		var kh := _sz(56)
		steer_knob.size = Vector2(kw, kh)
		steer_knob.color = Color(0.22, 0.74, 0.97, 0.36)
		steer_knob.position = Vector2((steer_pad_panel.custom_minimum_size.x - kw) * 0.5, 6)
		track.add_child(steer_knob)

		steer_pad_panel.gui_input.connect(func(ev: InputEvent):
			if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
				if ev.pressed:
					hold_buttons["mouse_stick"] = true
					_update_steer_stick(steer_pad_panel.get_global_rect().position.x + ev.position.x)
				else:
					hold_buttons.erase("mouse_stick")
					_reset_steer_stick()
			elif ev is InputEventMouseMotion and hold_buttons.has("mouse_stick"):
				_update_steer_stick(steer_pad_panel.get_global_rect().position.x + ev.position.x)
		)
	else:
		btn_left = _make_pad_button("LEFT", "A", "steer_l", _vsz(94, 78), BG_BTN, Color(0.22, 0.74, 0.97, 0.42), CYAN)
		btn_right = _make_pad_button("RIGHT", "D", "steer_r", _vsz(94, 78), BG_BTN, Color(0.22, 0.74, 0.97, 0.42), CYAN)
		steer_row.add_child(btn_left)
		steer_row.add_child(btn_right)
		_register_hold(btn_left, "left")
		_register_hold(btn_right, "right")

	return steer_pad

func _build_drive_cluster() -> VBoxContainer:
	var align_left := (steer_mode == "swap")
	var drive_pad := VBoxContainer.new()
	drive_pad.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drive_pad.alignment = BoxContainer.ALIGNMENT_END
	drive_pad.add_theme_constant_override("separation", _sz(10))

	var util_row := HBoxContainer.new()
	util_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	util_row.alignment = BoxContainer.ALIGNMENT_BEGIN if align_left else BoxContainer.ALIGNMENT_END
	util_row.add_theme_constant_override("separation", _sz(8))
	drive_pad.add_child(util_row)

	btn_sport = _make_action_button("ECO", "sport", _vsz(86, 40), BG_BTN, Color(0.20, 0.83, 0.60, 0.55), MINT, hud_scale)
	btn_zoom_out = _make_text_button("−", _vsz(42, 40), BG_BTN, Color(1, 1, 1, 0.16), WHITE)
	btn_zoom_in = _make_text_button("+", _vsz(42, 40), BG_BTN, Color(1, 1, 1, 0.16), WHITE)
	util_row.add_child(btn_sport)
	util_row.add_child(btn_zoom_out)
	util_row.add_child(btn_zoom_in)

	_register_tap(btn_sport, "sport", func():
		sport_mode = not sport_mode
		action_pressed.emit("sport")
	)
	_register_tap(btn_zoom_out, "farther", func(): action_pressed.emit("farther"))
	_register_tap(btn_zoom_in, "closer", func(): action_pressed.emit("closer"))

	var drive_row := HBoxContainer.new()
	drive_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drive_row.alignment = BoxContainer.ALIGNMENT_BEGIN if align_left else BoxContainer.ALIGNMENT_END
	drive_row.add_theme_constant_override("separation", _sz(10))
	drive_pad.add_child(drive_row)

	var brake_col := VBoxContainer.new()
	brake_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	brake_col.alignment = BoxContainer.ALIGNMENT_END
	brake_col.add_theme_constant_override("separation", _sz(8))

	btn_brake = _make_pad_button("BRAKE", "SPC", "brake", _vsz(92, 74), Color(0.24, 0.06, 0.09, 0.90), Color(0.98, 0.44, 0.52, 0.68), RED_ACCENT)
	btn_rev = _make_pad_button("REV", "S", "rev", _vsz(92, 56), BG_BTN, Color(1, 1, 1, 0.16), MUTED)
	brake_col.add_child(btn_brake)
	brake_col.add_child(btn_rev)

	btn_gas = _make_pad_button("RACE", "W", "gas", _vsz(92, 138), Color(0.05, 0.20, 0.16, 0.92), Color(0.20, 0.83, 0.60, 0.72), MINT)

	if align_left:
		drive_row.add_child(btn_gas)
		drive_row.add_child(brake_col)
	else:
		drive_row.add_child(brake_col)
		drive_row.add_child(btn_gas)

	_register_hold(btn_brake, "brake")
	_register_hold(btn_rev, "rev")
	_register_hold(btn_gas, "gas")
	return drive_pad

func _build_bottom_bar(parent: VBoxContainer) -> void:
	_bot_row = HBoxContainer.new()
	_bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	parent.add_child(_bot_row)

	var steer_pad := _build_steer_cluster()
	var mid_sp := Control.new()
	mid_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var drive_pad := _build_drive_cluster()
	_steer_pad_box = steer_pad
	_drive_pad_box = drive_pad

	if steer_mode == "swap":
		_bot_row.add_child(drive_pad)
		_bot_row.add_child(mid_sp)
		_bot_row.add_child(steer_pad)
	else:
		_bot_row.add_child(steer_pad)
		_bot_row.add_child(mid_sp)
		_bot_row.add_child(drive_pad)

func _update_steer_stick(global_x: float) -> void:
	if steer_pad_panel == null:
		return
	var r := steer_pad_panel.get_global_rect()
	var half_w := maxf(24.0, r.size.x * 0.40)
	var center_x := r.position.x + r.size.x * 0.5
	var raw := (global_x - center_x) / half_w
	if absf(raw) < 0.08:
		steer_stick_x = 0.0
	else:
		steer_stick_x = clampf(raw, -1.0, 1.0)
	if steer_knob:
		var travel := (r.size.x - steer_knob.size.x - 16.0) * 0.5
		steer_knob.position.x = (r.size.x - steer_knob.size.x) * 0.5 + steer_stick_x * maxf(10.0, travel) - 8.0

func _reset_steer_stick() -> void:
	steer_stick_x = 0.0
	if steer_knob and steer_pad_panel:
		var r := steer_pad_panel.get_global_rect()
		steer_knob.position.x = (r.size.x - steer_knob.size.x) * 0.5 - 8.0

func _make_panel(bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(1)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_x
	s.content_margin_right = pad_x
	s.content_margin_top = pad_y
	s.content_margin_bottom = pad_y
	p.add_theme_stylebox_override("panel", s)
	return p

func _make_label(text: String, px: int, color: Color, shadow := false) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = text
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	if shadow:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
		l.add_theme_constant_override("shadow_offset_y", 1)
	return l

func _style_button(btn: Button, bg: Color, border: Color, radius: int) -> void:
	for state: String in ["normal", "hover", "pressed", "focus"]:
		var s := StyleBoxFlat.new()
		s.bg_color = BG_BTN_PRESS if state == "pressed" else (bg.lightened(0.08) if state == "hover" else bg)
		s.border_color = border.lightened(0.18) if state == "pressed" else border
		s.set_border_width_all(1)
		s.set_corner_radius_all(radius)
		s.content_margin_left = 8
		s.content_margin_right = 8
		s.content_margin_top = 4
		s.content_margin_bottom = 4
		btn.add_theme_stylebox_override(state, s)
	btn.focus_mode = Control.FOCUS_NONE
	btn.mouse_filter = Control.MOUSE_FILTER_STOP

func _make_action_button(text: String, icon_name: String, min_size: Vector2, bg: Color, border: Color, icon_col: Color, sc := 1.0) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.text = text
	b.icon = UIIcons.make_icon(icon_name, "#" + icon_col.to_html(false), 1.4 * sc)
	b.add_theme_font_size_override("font_size", maxi(11, roundi(13 * sc)))
	b.add_theme_color_override("font_color", WHITE)
	_style_button(b, bg, border, roundi(14 * sc))
	return b

func _make_text_button(text: String, min_size: Vector2, bg: Color, border: Color, txt_col: Color) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.text = text
	b.add_theme_font_size_override("font_size", _sz(18))
	b.add_theme_color_override("font_color", txt_col)
	_style_button(b, bg, border, _sz(12))
	return b

func _make_icon_chip(icon_name: String, short_lbl: String, min_size: Vector2, col: Color) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	b.text = short_lbl
	b.icon = UIIcons.make_icon(icon_name, "#" + col.to_html(false), 1.2 * hud_scale)
	b.add_theme_font_size_override("font_size", _sz(10))
	b.add_theme_color_override("font_color", WHITE)
	_style_button(b, Color(0.08, 0.12, 0.20, 0.92), Color(1, 1, 1, 0.16), _sz(10))
	return b

func _make_pad_button(title: String, key_hint: String, icon_name: String, min_size: Vector2, bg: Color, border: Color, col: Color) -> Button:
	var b := Button.new()
	b.custom_minimum_size = min_size
	_style_button(b, bg, border, _sz(16))
	var v := VBoxContainer.new()
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0 if min_size.y < 85 * hud_scale else 2)
	b.add_child(v)

	var ic := TextureRect.new()
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic_scale := (1.25 if min_size.y < 65 * hud_scale else (1.45 if min_size.y < 85 * hud_scale else 1.7)) * hud_scale
	ic.texture = UIIcons.make_icon(icon_name, "#" + col.to_html(false), ic_scale)
	ic.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	v.add_child(ic)

	var t := _make_label(title, _sz(11 if min_size.y < 65 * hud_scale else 12), WHITE, true)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)

	var kh := _make_label(key_hint, _sz(9), MUTED, false)
	kh.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(kh)
	return b

func _register_hold(btn: Button, hold_name: String) -> void:
	hold_boxes[hold_name] = btn
	btn.button_down.connect(func():
		hold_buttons[hold_name] = true
		_sync_holds()
	)
	btn.button_up.connect(func():
		hold_buttons.erase(hold_name)
		_sync_holds()
	)
	btn.mouse_exited.connect(func():
		if hold_buttons.has(hold_name):
			hold_buttons.erase(hold_name)
			_sync_holds()
	)

func _register_tap(btn: Button, tap_name: String, cb: Callable) -> void:
	tap_boxes[tap_name] = {"btn": btn, "cb": cb}
	btn.pressed.connect(cb)

func has_active_controls() -> bool:
	return gas_held or rev_held or brake_held or steer_left_held or steer_right_held or horn_held or absf(steer_stick_x) > 0.02

func _sync_holds() -> void:
	steer_left_held = hold_buttons.has("left") or touch_holds.values().has("left")
	steer_right_held = hold_buttons.has("right") or touch_holds.values().has("right")
	gas_held = hold_buttons.has("gas") or touch_holds.values().has("gas")
	rev_held = hold_buttons.has("rev") or touch_holds.values().has("rev")
	brake_held = hold_buttons.has("brake") or touch_holds.values().has("brake")
	horn_held = hold_buttons.has("horn") or touch_holds.values().has("horn")
	if btn_left: btn_left.modulate = Color(1.22, 1.22, 1.22, 1.0) if steer_left_held else Color.WHITE
	if btn_right: btn_right.modulate = Color(1.22, 1.22, 1.22, 1.0) if steer_right_held else Color.WHITE
	if btn_gas: btn_gas.modulate = Color(1.22, 1.22, 1.22, 1.0) if gas_held else Color.WHITE
	if btn_rev: btn_rev.modulate = Color(1.22, 1.22, 1.22, 1.0) if rev_held else Color.WHITE
	if btn_brake: btn_brake.modulate = Color(1.22, 1.22, 1.22, 1.0) if brake_held else Color.WHITE
	if btn_horn: btn_horn.modulate = Color(1.22, 1.22, 1.22, 1.0) if horn_held else Color.WHITE

func clear_holds() -> void:
	touch_holds.clear()
	hold_buttons.clear()
	_reset_steer_stick()
	_sync_holds()

func _input(event: InputEvent) -> void:
	if not visible: return
	if event is InputEventScreenTouch:
		var idx: int = event.index
		if not event.pressed or event.canceled:
			if touch_holds.has(idx):
				var was_stick: bool = (str(touch_holds[idx]) == "steer_stick")
				touch_holds.erase(idx)
				if was_stick:
					_reset_steer_stick()
				_sync_holds()
				get_viewport().set_input_as_handled()
			return
		if steer_mode == "stick" and steer_pad_panel and steer_pad_panel.get_global_rect().grow(8.0).has_point(event.position):
			touch_holds[idx] = "steer_stick"
			_update_steer_stick(event.position.x)
			get_viewport().set_input_as_handled()
			return
		for h_name: String in hold_boxes:
			var btn: Button = hold_boxes[h_name]
			if btn and btn.visible and btn.get_global_rect().grow(8.0).has_point(event.position):
				touch_holds[idx] = h_name
				_sync_holds()
				get_viewport().set_input_as_handled()
				return
		for t_name: String in tap_boxes:
			var entry: Dictionary = tap_boxes[t_name]
			var btn: Button = entry["btn"]
			if btn and btn.visible and btn.get_global_rect().grow(6.0).has_point(event.position):
				var cb: Callable = entry["cb"]
				cb.call()
				get_viewport().set_input_as_handled()
				return
		# Consume touches in HUD cluster margins so hidden walking controls never capture them
		for box: Control in [_steer_pad_box, _drive_pad_box, _top_right_row, sw_panel]:
			if box and box.visible and box.get_global_rect().grow(10.0).has_point(event.position):
				get_viewport().set_input_as_handled()
				return
	elif event is InputEventScreenDrag:
		var cur_hold: String = str(touch_holds.get(event.index, ""))
		if cur_hold == "steer_stick":
			_update_steer_stick(event.position.x)
			get_viewport().set_input_as_handled()
		elif cur_hold == "left" or cur_hold == "right":
			if btn_left and btn_left.get_global_rect().grow(8.0).has_point(event.position):
				touch_holds[event.index] = "left"
				_sync_holds()
			elif btn_right and btn_right.get_global_rect().grow(8.0).has_point(event.position):
				touch_holds[event.index] = "right"
				_sync_holds()
			get_viewport().set_input_as_handled()
		elif not cur_hold.is_empty():
			get_viewport().set_input_as_handled()
	elif event is InputEventKey and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode else event.keycode
		if key == KEY_H:
			if event.pressed:
				hold_buttons["horn_key"] = true
			else:
				hold_buttons.erase("horn_key")
			horn_held = hold_buttons.has("horn") or hold_buttons.has("horn_key") or touch_holds.values().has("horn")
			get_viewport().set_input_as_handled()
		elif event.pressed:
			if key == KEY_L:
				action_pressed.emit("beam")
				get_viewport().set_input_as_handled()
			elif key == KEY_BRACKETLEFT:
				action_pressed.emit("turn_l")
				get_viewport().set_input_as_handled()
			elif key == KEY_BRACKETRIGHT:
				action_pressed.emit("turn_r")
				get_viewport().set_input_as_handled()
			elif key == KEY_K:
				action_pressed.emit("stand")
				get_viewport().set_input_as_handled()

func show_park_hint() -> void:
	park_hint_timer = 1.6
	if park_hint_box:
		park_hint_box.visible = true

func get_axis_override() -> Vector2:
	var kb_x := (1.0 if steer_right_held else 0.0) - (1.0 if steer_left_held else 0.0)
	var x := clampf(kb_x + steer_stick_x, -1.0, 1.0)
	var y := (1.0 if rev_held else 0.0) - (1.0 if gas_held else 0.0)
	return Vector2(x, y)

func sync(motor, area_name: String, fast_running: bool, dt: float) -> void:
	if park_hint_timer > 0.0:
		park_hint_timer = maxf(0.0, park_hint_timer - dt)
		if park_hint_box:
			park_hint_box.visible = park_hint_timer > 0.0

	if area_lbl and area_name != _last_area:
		_last_area = area_name
		area_lbl.text = area_name
	if motor == null:
		return

	sport_mode = fast_running
	var kmh := roundi(absf(motor.speed) * 3.6)
	bike_speed_kmh = kmh
	if kmh > 0:
		fuel_pct = maxf(18.0, fuel_pct - dt * 0.018)

	if lean_lbl:
		var deg := roundi(rad_to_deg(absf(motor.lean)))
		var side := "" if deg < 2 else (" L" if motor.lean > 0.0 else " R")
		var lean_s := "%d°%s" % [deg, side]
		if lean_s != _last_lean:
			_last_lean = lean_s
			lean_lbl.text = lean_s
	if stand_warn_box and stand_warn_box.visible != motor.stand_down:
		stand_warn_box.visible = motor.stand_down

	if speed_lbl:
		if kmh != _last_kmh:
			_last_kmh = kmh
			speed_lbl.text = "%03d" % kmh
		var hi := 1 if kmh >= 100 else 0
		if hi != _last_kmh_hi:
			_last_kmh_hi = hi
			speed_lbl.add_theme_color_override("font_color", AMBER if hi == 1 else WHITE)
	if gear_lbl:
		var g_str := ""
		var g_col := MINT
		if motor.speed < -0.25:
			g_str = "R"
			g_col = RED_ACCENT
		elif absf(motor.speed) < 0.25 and absf(motor.last_throttle) < 0.05:
			g_str = "N"
			g_col = MINT
		else:
			g_str = str(clampi(motor.gear + 1, 1, 5))
			g_col = CYAN
		if g_str != _last_gear:
			_last_gear = g_str
			gear_lbl.text = g_str
			gear_lbl.add_theme_color_override("font_color", g_col)

	var trip_t := roundi((motor.travel / 1000.0) * 10.0)
	if trip_lbl and trip_t != _last_trip_t:
		_last_trip_t = trip_t
		trip_lbl.text = "TRIP %.1f km" % (float(trip_t) * 0.1)
	var fuel_i := roundi(fuel_pct)
	if fuel_lbl and fuel_i != _last_fuel_i:
		_last_fuel_i = fuel_i
		fuel_lbl.text = "FUEL %d%%" % fuel_i
	rpm = motor.rpm
	var rpm_i := roundi(rpm / 25.0) * 25
	if rpm_lbl and rpm_i != _last_rpm_i:
		_last_rpm_i = rpm_i
		rpm_lbl.text = "RPM %d" % rpm_i

	var lit_count := clampi(roundi(((rpm - 1450.0) / 7750.0) * 12.0), 1, 12)
	if lit_count != _last_lit:
		_last_lit = lit_count
		for i in range(rpm_bars.size()):
			if i < lit_count:
				rpm_bars[i].color = MINT if i < 6 else (AMBER if i < 9 else RED_ACCENT)
			else:
				rpm_bars[i].color = Color(1, 1, 1, 0.12)

	# Telltales & switchgear highlights (dirty-checked)
	var on_l := 1 if (motor.indicator == -1 and motor.blink_on) else 0
	if led_ind_l and on_l != _last_ind_l:
		_last_ind_l = on_l
		led_ind_l.add_theme_color_override("font_color", AMBER if on_l == 1 else Color(1, 1, 1, 0.20))
	var on_r := 1 if (motor.indicator == 1 and motor.blink_on) else 0
	if led_ind_r and on_r != _last_ind_r:
		_last_ind_r = on_r
		led_ind_r.add_theme_color_override("font_color", AMBER if on_r == 1 else Color(1, 1, 1, 0.20))
	if motor.beam_level != _last_beam:
		_last_beam = motor.beam_level
		var bl := clampi(motor.beam_level, 0, 2)
		var bt: String = ["OFF", "LO", "HI"][bl]
		if led_beam:
			led_beam.text = bt
			var b_col := Color(1, 1, 1, 0.28) if bl == 0 else (CYAN if bl == 1 else Color("60a5fa"))
			led_beam.add_theme_color_override("font_color", b_col)
		if btn_beam:
			btn_beam.text = bt

	var fast_i := 1 if fast_running else 0
	if fast_i != _last_fast:
		_last_fast = fast_i
		if led_mode:
			led_mode.text = "SPORT" if fast_running else "ECO"
			led_mode.add_theme_color_override("font_color", AMBER if fast_running else MINT)
		if btn_sport:
			btn_sport.text = "SPORT" if fast_running else "ECO"
			_style_button(btn_sport, Color(0.24, 0.12, 0.04, 0.92) if fast_running else BG_BTN, AMBER if fast_running else Color(0.20, 0.83, 0.60, 0.55), _sz(14))

	if _last_stand != motor.stand_down:
		_last_stand = motor.stand_down
		if led_stand:
			led_stand.add_theme_color_override("font_color", AMBER if motor.stand_down else Color(1, 1, 1, 0.18))
		if btn_stand:
			btn_stand.text = "UP" if motor.stand_down else "STD"
			_style_button(btn_stand, Color(0.26, 0.14, 0.04, 0.92) if motor.stand_down else Color(0.08, 0.12, 0.20, 0.92), AMBER if motor.stand_down else Color(1, 1, 1, 0.16), _sz(10))

	var abs_i := 1 if motor.braking else 0
	if led_abs and abs_i != _last_abs:
		_last_abs = abs_i
		led_abs.add_theme_color_override("font_color", RED_ACCENT if motor.braking else Color(1, 1, 1, 0.22))

	if _last_ind != motor.indicator:
		_last_ind = motor.indicator
		if btn_turn_l:
			_style_button(btn_turn_l, Color(0.24, 0.16, 0.04, 0.92) if motor.indicator == -1 else Color(0.08, 0.12, 0.20, 0.92), AMBER if motor.indicator == -1 else Color(1, 1, 1, 0.16), _sz(10))
		if btn_turn_r:
			_style_button(btn_turn_r, Color(0.24, 0.16, 0.04, 0.92) if motor.indicator == 1 else Color(0.08, 0.12, 0.20, 0.92), AMBER if motor.indicator == 1 else Color(1, 1, 1, 0.16), _sz(10))
