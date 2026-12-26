extends Control
## Dedicated EV Car Cockpit HUD for Silver Car (VANTA E01) & Blue Car (EV).
## Matches the dark-glass aesthetic and multi-touch ergonomics of bike_hud.gd.

signal action_pressed(action: String)
signal look_drag(offset: Vector2)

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

var car_title := "CAR"
var accent_color := CYAN
var hud_scale := 1.15
var hud_opacity := 0.92

# Live multi-touch / button hold states read by car_logic.gd every physics frame
var steer_left_held := false
var steer_right_held := false
var gas_held := false
var rev_held := false
var brake_held := false
var horn_held := false
var sport_mode := false

var touch_holds: Dictionary = {}
var hold_boxes: Dictionary = {}
var tap_boxes: Dictionary = {}
var look_fingers: Dictionary = {}

# Dirty-checked display caches
var _last_kmh := -1
var _last_kmh_hi := -1
var _last_gear := ""
var _last_area := ""
var _last_trip_t := -1
var _last_batt_i := -1
var _last_bars := -1
var _last_beam := -1
var _last_sport := -1
var _last_brake := -1
var _last_title := ""
var _park_hint_timer := 0.0
var _show_implement_bar := false
var _energy_label := "BATT"
var _last_impl_key := ""

var _root_margin: MarginContainer
var _area_panel: PanelContainer
var _bot_row: HBoxContainer
var _top_right_row: HBoxContainer
var _steer_box: Control
var _pedal_box: Control
var _impl_row: HBoxContainer
var _farm_badge: PanelContainer
var _farm_lbl: Label

var tag_lbl: Label
var area_lbl: Label
var park_hint_box: PanelContainer
var park_hint_lbl: Label
var speed_lbl: Label
var gear_lbl: Label
var trip_lbl: Label
var batt_lbl: Label
var led_mode: Label
var led_beam: Label
var led_abs: Label
var power_bars: Array[ColorRect] = []
var kb_hint_lbl: Label

var btn_left: Button
var btn_right: Button
var btn_brake: Button
var btn_rev: Button
var btn_gas: Button
var btn_beam: Button
var btn_horn: Button
var btn_mode: Button
var btn_zoom_in: Button
var btn_zoom_out: Button
var btn_exit: Button
var btn_hitch: Button
var btn_lift: Button
var btn_pto: Button

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()

func configure(title: String, accent: Color, cfg: Dictionary = {}) -> void:
	car_title = title
	accent_color = accent
	if cfg.has("hud_scale"):
		hud_scale = clampf(float(cfg["hud_scale"]), 0.85, 1.35)
	if cfg.has("hud_opacity"):
		hud_opacity = clampf(float(cfg["hud_opacity"]), 0.50, 1.0)
	if cfg.has("show_implement_bar"):
		_show_implement_bar = bool(cfg["show_implement_bar"])
		if _impl_row:
			_impl_row.visible = _show_implement_bar
	if cfg.has("energy_label"):
		_energy_label = str(cfg["energy_label"])
		_last_batt_i = -1
	if cfg.has("kb_hint") and kb_hint_lbl:
		kb_hint_lbl.text = str(cfg["kb_hint"])
	if tag_lbl and _last_title != car_title:
		_last_title = car_title
		tag_lbl.text = car_title
		tag_lbl.add_theme_color_override("font_color", accent_color)
	_apply_opacity()

func clear_holds() -> void:
	touch_holds.clear()
	look_fingers.clear()
	steer_left_held = false
	steer_right_held = false
	gas_held = false
	rev_held = false
	brake_held = false
	horn_held = false
	_refresh_button_visuals()

func get_throttle() -> float:
	return (1.0 if gas_held else 0.0) - (1.0 if rev_held else 0.0)

func get_steer() -> float:
	return (1.0 if steer_right_held else 0.0) - (1.0 if steer_left_held else 0.0)

func show_park_hint(msg := "Slow down to exit (F)") -> void:
	_park_hint_timer = 1.6
	if park_hint_lbl:
		park_hint_lbl.text = msg
	if park_hint_box:
		park_hint_box.visible = true

func _sz(base: float, use_top: bool = false) -> int:
	var s := lerpf(1.0, hud_scale, 0.65) if use_top else hud_scale
	return maxi(1, roundi(base * s))

func _vsz(w: float, h: float, use_top: bool = false) -> Vector2:
	var s := lerpf(1.0, hud_scale, 0.65) if use_top else hud_scale
	return Vector2(roundi(w * s), roundi(h * s))

func set_nav_hud_layout(compass_on: bool, minimap_top_left: bool, _minimap_bottom_y: float) -> void:
	if _root_margin:
		_root_margin.add_theme_constant_override("margin_top", 62 if compass_on else 14)
	if _area_panel:
		_area_panel.visible = not minimap_top_left

func _apply_opacity() -> void:
	var c := Color(1.0, 1.0, 1.0, hud_opacity)
	if _bot_row:
		_bot_row.modulate = c
	if _top_right_row:
		_top_right_row.modulate = c
	if _impl_row:
		_impl_row.modulate = c

func _make_panel(bg: Color, border: Color, radius: int, pad_x: int, pad_y: int) -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_x
	sb.content_margin_right = pad_x
	sb.content_margin_top = pad_y
	sb.content_margin_bottom = pad_y
	p.add_theme_stylebox_override("panel", sb)
	return p

func _make_label(txt: String, size_px: int, color: Color, shadow := false) -> Label:
	var l := Label.new()
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.text = txt
	l.add_theme_font_size_override("font_size", size_px)
	l.add_theme_color_override("font_color", color)
	if shadow:
		l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
		l.add_theme_constant_override("shadow_offset_y", 1)
	return l

func _style_button(btn: Button, bg: Color, border: Color, font_px: int, txt_col: Color = WHITE) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	var sb_p := sb.duplicate() as StyleBoxFlat
	sb_p.bg_color = bg.lightened(0.16)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb_p)
	btn.add_theme_stylebox_override("pressed", sb_p)
	btn.add_theme_stylebox_override("focus", sb)
	btn.add_theme_font_size_override("font_size", font_px)
	btn.add_theme_color_override("font_color", txt_col)
	btn.add_theme_color_override("font_hover_color", txt_col)
	btn.add_theme_color_override("font_pressed_color", txt_col)
	btn.focus_mode = Control.FOCUS_NONE

func _make_hold_btn(txt: String, hold_id: String, min_size: Vector2, bg: Color, border: Color, font_px: int, txt_col: Color = WHITE) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = min_size
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	_style_button(b, bg, border, font_px, txt_col)
	b.button_down.connect(func():
		touch_holds["mouse_" + hold_id] = hold_id
		_sync_holds()
	)
	b.button_up.connect(func():
		touch_holds.erase("mouse_" + hold_id)
		_sync_holds()
	)
	hold_boxes[hold_id] = b
	return b

func _make_tap_btn(txt: String, action: String, min_size: Vector2, bg: Color, border: Color, font_px: int, txt_col: Color = WHITE) -> Button:
	var b := Button.new()
	b.text = txt
	b.custom_minimum_size = min_size
	b.mouse_filter = Control.MOUSE_FILTER_STOP
	_style_button(b, bg, border, font_px, txt_col)
	var cb := func(): action_pressed.emit(action)
	b.pressed.connect(cb)
	tap_boxes[action] = {"btn": b, "cb": cb}
	return b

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

	var spacer := Control.new()
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main_col.add_child(spacer)

	_build_bottom_bar(main_col)
	_apply_opacity()

func _build_top_bar(parent: VBoxContainer) -> void:
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", _sz(12, true))
	parent.add_child(top_row)

	# Top-left: Car name + area
	var left_col := VBoxContainer.new()
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_theme_constant_override("separation", 6)
	top_row.add_child(left_col)

	_area_panel = _make_panel(BG_DARK, Color(accent_color.r, accent_color.g, accent_color.b, 0.35), _sz(14, true), _sz(12, true), _sz(7, true))
	_area_panel.custom_minimum_size = _vsz(210, 56, true)
	left_col.add_child(_area_panel)

	var av := VBoxContainer.new()
	av.mouse_filter = Control.MOUSE_FILTER_IGNORE
	av.add_theme_constant_override("separation", 1)
	_area_panel.add_child(av)

	tag_lbl = _make_label(car_title, _sz(11, true), accent_color, true)
	av.add_child(tag_lbl)
	area_lbl = _make_label("Aangan", _sz(16, true), WHITE, true)
	av.add_child(area_lbl)

	var sp_l := Control.new()
	sp_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp_l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(sp_l)

	# Top-center: Digital EV Cluster
	var center_col := VBoxContainer.new()
	center_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center_col.add_theme_constant_override("separation", 6)
	top_row.add_child(center_col)

	var cluster := _make_panel(Color(0.035, 0.055, 0.10, 0.92), Color(0.22, 0.74, 0.97, 0.48), _sz(16, true), _sz(14, true), _sz(8, true))
	cluster.custom_minimum_size = Vector2(_sz(324, true), 0)
	center_col.add_child(cluster)

	var cv := VBoxContainer.new()
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cv.add_theme_constant_override("separation", 4)
	cluster.add_child(cv)

	var leds := HBoxContainer.new()
	leds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	leds.alignment = BoxContainer.ALIGNMENT_CENTER
	leds.add_theme_constant_override("separation", _sz(14, true))
	cv.add_child(leds)

	led_mode = _make_label("ECO", _sz(10, true), MINT, true)
	led_beam = _make_label("OFF", _sz(10, true), Color(1, 1, 1, 0.30), true)
	led_abs = _make_label("BRAKE", _sz(10, true), Color(1, 1, 1, 0.25), true)
	for l: Label in [led_mode, led_beam, led_abs]:
		leds.add_child(l)

	var main_cl := HBoxContainer.new()
	main_cl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_cl.alignment = BoxContainer.ALIGNMENT_CENTER
	main_cl.add_theme_constant_override("separation", _sz(12, true))
	cv.add_child(main_cl)

	var spd_box := HBoxContainer.new()
	spd_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spd_box.add_theme_constant_override("separation", 4)
	main_cl.add_child(spd_box)

	speed_lbl = _make_label("000", _sz(34, true), WHITE, true)
	speed_lbl.custom_minimum_size = Vector2(_sz(76, true), 0)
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
	gear_lbl = _make_label("P", _sz(22, true), MINT, true)
	gear_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gear_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	gear_panel.add_child(gear_lbl)

	var tel_v := VBoxContainer.new()
	tel_v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tel_v.alignment = BoxContainer.ALIGNMENT_CENTER
	tel_v.add_theme_constant_override("separation", 1)
	main_cl.add_child(tel_v)
	batt_lbl = _make_label("BATT 98%", _sz(11, true), CYAN, true)
	trip_lbl = _make_label("TRIP 0.0 km", _sz(11, true), MUTED, true)
	tel_v.add_child(batt_lbl)
	tel_v.add_child(trip_lbl)

	var bar_row := HBoxContainer.new()
	bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_row.alignment = BoxContainer.ALIGNMENT_CENTER
	bar_row.add_theme_constant_override("separation", 4)
	cv.add_child(bar_row)
	power_bars.clear()
	for i in 12:
		var seg := ColorRect.new()
		seg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		seg.custom_minimum_size = Vector2(_sz(20, true), _sz(6, true))
		seg.color = Color(1, 1, 1, 0.12)
		bar_row.add_child(seg)
		power_bars.append(seg)

	park_hint_box = _make_panel(Color(0.24, 0.13, 0.03, 0.92), AMBER, 10, 12, 5)
	park_hint_box.visible = false
	center_col.add_child(park_hint_box)
	park_hint_lbl = _make_label("Slow down to exit (F)", _sz(11, true), AMBER, true)
	park_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	park_hint_box.add_child(park_hint_lbl)

	# Optional Tractor Implement Bar (Rotavator Hitch / Hydraulic Lift / PTO + Jotai Stats)
	_impl_row = HBoxContainer.new()
	_impl_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_impl_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_impl_row.add_theme_constant_override("separation", _sz(8, true))
	_impl_row.visible = _show_implement_bar
	center_col.add_child(_impl_row)

	btn_hitch = _make_tap_btn("HITCH", "hitch", _vsz(84, 42, true), BG_BTN, BORDER_SUBTLE, _sz(12, true), MUTED)
	btn_lift = _make_tap_btn("TILL ↓", "lift", _vsz(84, 42, true), BG_BTN, BORDER_SUBTLE, _sz(12, true), MUTED)
	btn_pto = _make_tap_btn("PTO OFF", "pto", _vsz(86, 42, true), BG_BTN, BORDER_SUBTLE, _sz(12, true), MUTED)
	_farm_badge = _make_panel(Color(0.05, 0.10, 0.07, 0.90), Color(0.20, 0.83, 0.60, 0.45), 10, 10, 6)
	_farm_badge.visible = false
	_farm_lbl = _make_label("JOTAI 0 m² • CROP 0", _sz(11, true), MINT, true)
	_farm_badge.add_child(_farm_lbl)
	_impl_row.add_child(btn_hitch)
	_impl_row.add_child(btn_lift)
	_impl_row.add_child(btn_pto)
	_impl_row.add_child(_farm_badge)

	var sp_r := Control.new()
	sp_r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sp_r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(sp_r)

	# Top-right: Lights, Mode, Zoom, Exit
	_top_right_row = HBoxContainer.new()
	_top_right_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_right_row.add_theme_constant_override("separation", _sz(8, true))
	top_row.add_child(_top_right_row)

	btn_beam = _make_tap_btn("OFF", "beam", _vsz(58, 44, true), BG_BTN, BORDER_SUBTLE, _sz(12, true))
	btn_mode = _make_tap_btn("ECO", "mode", _vsz(68, 44, true), BG_BTN, Color(0.20, 0.83, 0.60, 0.55), _sz(12, true), MINT)
	btn_zoom_out = _make_tap_btn("-", "farther", _vsz(42, 44, true), BG_BTN, BORDER_SUBTLE, _sz(18, true))
	btn_zoom_in = _make_tap_btn("+", "closer", _vsz(42, 44, true), BG_BTN, BORDER_SUBTLE, _sz(18, true))
	btn_exit = _make_tap_btn("EXIT", "exit", _vsz(72, 44, true), Color(0.22, 0.08, 0.11, 0.92), RED_ACCENT, _sz(13, true), RED_ACCENT)
	for b: Button in [btn_beam, btn_mode, btn_zoom_out, btn_zoom_in, btn_exit]:
		b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		_top_right_row.add_child(b)

func _build_bottom_bar(parent: VBoxContainer) -> void:
	_bot_row = HBoxContainer.new()
	_bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_row.alignment = BoxContainer.ALIGNMENT_END
	_bot_row.add_theme_constant_override("separation", 12)
	parent.add_child(_bot_row)

	# Bottom-Left: Steering controls
	_steer_box = HBoxContainer.new()
	_steer_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(_steer_box as HBoxContainer).add_theme_constant_override("separation", _sz(12))
	_bot_row.add_child(_steer_box)

	btn_left = _make_hold_btn("◀", "left", _vsz(84, 78), BG_BTN, Color(0.22, 0.74, 0.97, 0.48), _sz(26))
	btn_right = _make_hold_btn("▶", "right", _vsz(84, 78), BG_BTN, Color(0.22, 0.74, 0.97, 0.48), _sz(26))
	_steer_box.add_child(btn_left)
	_steer_box.add_child(btn_right)

	# Center keyboard hint (hidden on touch devices)
	var mid_col := VBoxContainer.new()
	mid_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mid_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid_col.alignment = BoxContainer.ALIGNMENT_END
	_bot_row.add_child(mid_col)

	kb_hint_lbl = _make_label("WASD Drive  •  Space Brake  •  Shift Sport  •  L Lights  •  H Horn  •  F Exit", 12, Color(0.95, 0.98, 1.0, 0.78), true)
	kb_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kb_hint_lbl.visible = not (OS.has_feature("android") or OS.has_feature("ios") or DisplayServer.is_touchscreen_available())
	mid_col.add_child(kb_hint_lbl)

	# Bottom-Right: Horn, Brake, Reverse, Gas pedals
	_pedal_box = HBoxContainer.new()
	_pedal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	(_pedal_box as HBoxContainer).add_theme_constant_override("separation", _sz(10))
	_bot_row.add_child(_pedal_box)

	var side_col := VBoxContainer.new()
	side_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	side_col.alignment = BoxContainer.ALIGNMENT_END
	side_col.add_theme_constant_override("separation", _sz(8))
	_pedal_box.add_child(side_col)

	btn_horn = _make_hold_btn("HORN", "horn", _vsz(72, 46), BG_BTN, Color(0.98, 0.75, 0.14, 0.45), _sz(12), AMBER)
	btn_rev = _make_hold_btn("REV", "rev", _vsz(72, 62), Color(0.18, 0.10, 0.10, 0.92), Color(0.98, 0.44, 0.52, 0.55), _sz(14), RED_ACCENT)
	side_col.add_child(btn_horn)
	side_col.add_child(btn_rev)

	btn_brake = _make_hold_btn("BRAKE", "brake", _vsz(76, 86), Color(0.24, 0.08, 0.10, 0.92), RED_ACCENT, _sz(14), RED_ACCENT)
	btn_gas = _make_hold_btn("GAS", "gas", _vsz(84, 114), Color(0.06, 0.22, 0.16, 0.94), MINT, _sz(16), MINT)
	_pedal_box.add_child(btn_brake)
	_pedal_box.add_child(btn_gas)

func _sync_holds() -> void:
	var vals := touch_holds.values()
	steer_left_held = vals.has("left")
	steer_right_held = vals.has("right")
	gas_held = vals.has("gas")
	rev_held = vals.has("rev")
	brake_held = vals.has("brake")
	horn_held = vals.has("horn")
	_refresh_button_visuals()

func _refresh_button_visuals() -> void:
	if btn_left:
		_style_button(btn_left, BG_BTN_PRESS if steer_left_held else BG_BTN, CYAN if steer_left_held else Color(0.22, 0.74, 0.97, 0.48), _sz(26))
	if btn_right:
		_style_button(btn_right, BG_BTN_PRESS if steer_right_held else BG_BTN, CYAN if steer_right_held else Color(0.22, 0.74, 0.97, 0.48), _sz(26))
	if btn_gas:
		_style_button(btn_gas, Color(0.11, 0.36, 0.25, 0.98) if gas_held else Color(0.06, 0.22, 0.16, 0.94), MINT, _sz(16), WHITE if gas_held else MINT)
	if btn_rev:
		_style_button(btn_rev, Color(0.32, 0.13, 0.16, 0.98) if rev_held else Color(0.18, 0.10, 0.10, 0.92), RED_ACCENT, _sz(14), WHITE if rev_held else RED_ACCENT)
	if btn_brake:
		_style_button(btn_brake, Color(0.42, 0.12, 0.16, 0.98) if brake_held else Color(0.24, 0.08, 0.10, 0.92), RED_ACCENT, _sz(14), WHITE if brake_held else RED_ACCENT)
	if btn_horn:
		_style_button(btn_horn, Color(0.32, 0.22, 0.05, 0.96) if horn_held else BG_BTN, AMBER, _sz(12), WHITE if horn_held else AMBER)

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if kb_hint_lbl and kb_hint_lbl.visible:
			kb_hint_lbl.visible = false
		var idx: int = event.index
		if not event.pressed or event.canceled:
			var changed := touch_holds.erase(idx)
			look_fingers.erase(idx)
			if changed:
				_sync_holds()
			return
		# Check hold buttons first (steer, pedals, horn)
		for h_name: String in hold_boxes:
			var b: Button = hold_boxes[h_name]
			if b and b.visible and b.get_global_rect().grow(10.0).has_point(event.position):
				touch_holds[idx] = h_name
				_sync_holds()
				get_viewport().set_input_as_handled()
				return
		# Check tap buttons (lights, mode, zoom, exit)
		for a_name: String in tap_boxes:
			var entry: Dictionary = tap_boxes[a_name]
			var b: Button = entry["btn"]
			if b and b.visible and b.get_global_rect().grow(8.0).has_point(event.position):
				var cb: Callable = entry["cb"]
				cb.call()
				get_viewport().set_input_as_handled()
				return
		# Open screen area = camera orbit drag
		look_fingers[idx] = true
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var idx: int = event.index
		var cur_hold: String = str(touch_holds.get(idx, ""))
		if cur_hold == "left" or cur_hold == "right":
			if btn_left and btn_left.get_global_rect().grow(10.0).has_point(event.position):
				touch_holds[idx] = "left"
				_sync_holds()
			elif btn_right and btn_right.get_global_rect().grow(10.0).has_point(event.position):
				touch_holds[idx] = "right"
				_sync_holds()
			get_viewport().set_input_as_handled()
		elif look_fingers.has(idx):
			look_drag.emit(event.relative * 0.004)
			get_viewport().set_input_as_handled()
		elif not cur_hold.is_empty():
			get_viewport().set_input_as_handled()

func sync(state: Dictionary, dt: float) -> void:
	if _park_hint_timer > 0.0:
		_park_hint_timer = maxf(0.0, _park_hint_timer - dt)
		if park_hint_box:
			park_hint_box.visible = _park_hint_timer > 0.0

	var area_s := str(state.get("area", "Aangan"))
	if area_lbl and area_s != _last_area:
		_last_area = area_s
		area_lbl.text = area_s

	var spd: float = float(state.get("speed", 0.0))
	var kmh := roundi(absf(spd) * 3.6)
	if speed_lbl and kmh != _last_kmh:
		_last_kmh = kmh
		speed_lbl.text = "%03d" % kmh
	var hi := 1 if kmh >= 100 else 0
	if speed_lbl and hi != _last_kmh_hi:
		_last_kmh_hi = hi
		speed_lbl.add_theme_color_override("font_color", AMBER if hi == 1 else WHITE)

	var is_sport := bool(state.get("sport", false))
	var is_brake := bool(state.get("braking", false))
	var g_str := "P"
	var g_col := MINT
	if spd < -0.2:
		g_str = "R"
		g_col = RED_ACCENT
	elif spd > 0.2:
		g_str = "S" if is_sport else "D"
		g_col = AMBER if is_sport else CYAN
	if gear_lbl and g_str != _last_gear:
		_last_gear = g_str
		gear_lbl.text = g_str
		gear_lbl.add_theme_color_override("font_color", g_col)

	var trip_t := roundi((float(state.get("travel", 0.0)) / 1000.0) * 10.0)
	if trip_lbl and trip_t != _last_trip_t:
		_last_trip_t = trip_t
		trip_lbl.text = "TRIP %.1f km" % (float(trip_t) * 0.1)

	var batt_i := roundi(float(state.get("battery", 98.0)))
	if batt_lbl and batt_i != _last_batt_i:
		_last_batt_i = batt_i
		batt_lbl.text = "%s %d%%" % [_energy_label, batt_i]

	var max_spd: float = maxf(1.0, float(state.get("max_speed", 38.0)))
	var lit := clampi(roundi((absf(spd) / max_spd) * 12.0), 0, 12)
	if lit != _last_bars:
		_last_bars = lit
		for i in range(power_bars.size()):
			if i < lit:
				power_bars[i].color = MINT if i < 6 else (AMBER if i < 10 else RED_ACCENT)
			else:
				power_bars[i].color = Color(1, 1, 1, 0.12)

	var beam := clampi(int(state.get("beam_level", 0)), 0, 2)
	if beam != _last_beam:
		_last_beam = beam
		var bt: String = ["OFF", "LO", "HI"][beam]
		var bc := Color(1, 1, 1, 0.28) if beam == 0 else (CYAN if beam == 1 else Color("60a5fa"))
		if led_beam:
			led_beam.text = bt
			led_beam.add_theme_color_override("font_color", bc)
		if btn_beam:
			btn_beam.text = bt
			_style_button(btn_beam, Color(0.08, 0.17, 0.26, 0.94) if beam > 0 else BG_BTN, CYAN if beam > 0 else BORDER_SUBTLE, _sz(12, true))

	var sp_i := 1 if is_sport else 0
	if sp_i != _last_sport:
		_last_sport = sp_i
		sport_mode = is_sport
		if led_mode:
			led_mode.text = "SPORT" if is_sport else "ECO"
			led_mode.add_theme_color_override("font_color", AMBER if is_sport else MINT)
		if btn_mode:
			btn_mode.text = "SPORT" if is_sport else "ECO"
			_style_button(btn_mode, Color(0.24, 0.12, 0.04, 0.92) if is_sport else BG_BTN, AMBER if is_sport else Color(0.20, 0.83, 0.60, 0.55), _sz(12, true), AMBER if is_sport else MINT)

	var br_i := 1 if is_brake else 0
	if br_i != _last_brake:
		_last_brake = br_i
		if led_abs:
			led_abs.add_theme_color_override("font_color", RED_ACCENT if is_brake else Color(1, 1, 1, 0.22))

	if _show_implement_bar and _impl_row:
		var att := bool(state.get("rotavator_attached", false))
		var near_r := bool(state.get("rotavator_in_range", false))
		var lift_up := bool(state.get("rotavator_lift_up", true))
		var pto_on := bool(state.get("rotavator_pto", false))
		var m2 := roundi(float(state.get("tilled_m2", 0.0)))
		var cuts := int(state.get("crops_cut", 0))
		var key := "%d_%d_%d_%d_%d_%d" % [1 if att else 0, 1 if near_r else 0, 1 if lift_up else 0, 1 if pto_on else 0, m2, cuts]
		if key != _last_impl_key:
			_last_impl_key = key
			if btn_hitch:
				if att:
					btn_hitch.text = "DETACH"
					_style_button(btn_hitch, Color(0.24, 0.10, 0.08, 0.94), AMBER, _sz(12, true), AMBER)
				elif near_r:
					btn_hitch.text = "HITCH"
					_style_button(btn_hitch, Color(0.06, 0.24, 0.16, 0.96), MINT, _sz(12, true), MINT)
				else:
					btn_hitch.text = "HITCH"
					_style_button(btn_hitch, BG_BTN, BORDER_SUBTLE, _sz(12, true), MUTED)
			if btn_lift:
				btn_lift.visible = att
				if att:
					if lift_up:
						btn_lift.text = "TILL ↓"
						_style_button(btn_lift, BG_BTN, CYAN, _sz(12, true), CYAN)
					else:
						btn_lift.text = "LIFT ↑"
						_style_button(btn_lift, Color(0.08, 0.26, 0.15, 0.96), MINT, _sz(12, true), WHITE)
			if btn_pto:
				btn_pto.visible = att
				if att:
					btn_pto.text = "PTO ON" if pto_on else "PTO OFF"
					_style_button(btn_pto, Color(0.28, 0.18, 0.04, 0.96) if pto_on else BG_BTN, AMBER if pto_on else BORDER_SUBTLE, _sz(12, true), WHITE if pto_on else MUTED)
			if _farm_badge and _farm_lbl:
				_farm_badge.visible = att
				if att:
					_farm_lbl.text = "JOTAI %d m² • CROP %d" % [m2, cuts]
