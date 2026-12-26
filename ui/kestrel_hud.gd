extends Control
## Dedicated Kestrel 04 Transforming Vehicle HUD (Car / Bike / Boat / Helicopter)
## Multi-touch mobile cockpit + PC keyboard hints + 4-mode instant transform bar.

signal action_pressed(action: String)
signal mode_selected(mode_name: String)
signal look_drag(offset: Vector2)

const MODES := ["Car", "Bike", "Boat", "Helicopter"]
const MODE_LABELS := {"Car": "CAR", "Bike": "BIKE", "Boat": "BOAT", "Helicopter": "HELI"}
const GOLD := Color("ffbe47")
const CYAN := Color("22d3ee")

var gas_held := false
var rev_held := false
var brake_held := false
var steer_left_held := false
var steer_right_held := false
var climb_held := false
var descend_held := false
var horn_held := false

var _accent := GOLD
var _active_mode := "Car"
var _requested_mode := "Car"
var _transforming := false

var _title_lbl: Label
var _area_lbl: Label
var _speed_lbl: Label
var _sub_metric_lbl: Label
var _gear_lbl: Label
var _fuel_lbl: Label
var _status_lbl: Label
var _hint_lbl: Label
var _pc_hint_lbl: Label
var _bar_cells: Array[ColorRect] = []
var _hint_timer := 0.0

var _mode_btns: Dictionary = {}
var _btn_light: Button
var _btn_horn: Button
var _btn_turbo: Button
var _btn_exit: Button
var _btn_left: Button
var _btn_right: Button
var _btn_brake: Button
var _btn_rev: Button
var _btn_gas: Button
var _btn_climb: Button
var _btn_descend: Button
var _drive_controls_box: Control
var _heli_vert_box: VBoxContainer
var _touch_holds: Dictionary = {}
var _look_touch := -1
var _last_touch_pos := Vector2.ZERO


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build_ui()


func configure(title_text: String, accent: Color = GOLD) -> void:
	_accent = accent
	if _title_lbl:
		_title_lbl.text = title_text


func clear_holds() -> void:
	gas_held = false
	rev_held = false
	brake_held = false
	steer_left_held = false
	steer_right_held = false
	climb_held = false
	descend_held = false
	horn_held = false
	_touch_holds.clear()
	_look_touch = -1
	_refresh_hold_visuals()


func get_throttle() -> float:
	return (1.0 if gas_held else 0.0) - (1.0 if rev_held else 0.0)


func get_steer() -> float:
	return (1.0 if steer_right_held else 0.0) - (1.0 if steer_left_held else 0.0)


func get_vertical() -> float:
	return (1.0 if climb_held else 0.0) - (1.0 if descend_held else 0.0)


func show_hint(msg: String, duration: float = 2.4) -> void:
	if _hint_lbl == null:
		return
	_hint_lbl.text = msg
	_hint_lbl.visible = true
	_hint_timer = duration


func sync(state: Dictionary, delta: float) -> void:
	if _hint_timer > 0.0:
		_hint_timer -= delta
		if _hint_timer <= 0.0 and _hint_lbl:
			_hint_lbl.visible = false

	var mode := String(state.get("mode", "Car"))
	var req := String(state.get("requested", mode))
	var dest := String(state.get("destination", ""))
	var is_heli := mode == "Helicopter"
	var is_boat := mode == "Boat"
	_active_mode = mode
	_requested_mode = req
	_transforming = dest != ""

	var spd_ms: float = float(state.get("speed", 0.0))
	var max_ms: float = maxf(1.0, float(state.get("max_speed", 30.0)))
	var kmh := int(round(absf(spd_ms) * 3.6))
	var alt_m: float = float(state.get("altitude", 0.0))
	var turbo: bool = bool(state.get("turbo", false))
	var beam: int = int(state.get("beam_level", 0))
	var batt: int = int(round(float(state.get("fuel", 99.0))))
	var area := String(state.get("area", "India"))

	if _title_lbl:
		_title_lbl.text = "KESTREL 04  •  %s" % MODE_LABELS.get(mode, mode.to_upper())
	if _area_lbl:
		_area_lbl.text = area
	if _speed_lbl:
		_speed_lbl.text = str(kmh)
	if _sub_metric_lbl:
		if is_heli:
			_sub_metric_lbl.text = "km/h\nALT %dm" % int(round(maxf(0.0, alt_m)))
		elif is_boat:
			_sub_metric_lbl.text = "km/h\n%d kt" % int(round(absf(spd_ms) * 1.94384))
		else:
			_sub_metric_lbl.text = "km/h\n%s" % ("2WD" if mode == "Bike" else "AWD")
	if _gear_lbl:
		if is_heli:
			_gear_lbl.text = "FLY" if alt_m > 1.2 else "GND"
		else:
			_gear_lbl.text = "R" if spd_ms < -0.4 else ("N" if absf(spd_ms) < 0.35 else "D")
	if _fuel_lbl:
		_fuel_lbl.text = "BAT %d%%" % batt
	if _status_lbl:
		var beam_txt := "LIGHTS OFF" if beam == 0 else ("LOW BEAM" if beam == 1 else "HIGH BEAM")
		var mode_txt := ("MORPH → %s" % MODE_LABELS.get(dest, dest.to_upper())) if _transforming else ("TURBO" if turbo else "READY")
		_status_lbl.text = "%s   %s" % [mode_txt, beam_txt]

	var frac := clampf(absf(spd_ms) / max_ms, 0.0, 1.0)
	var lit := int(round(frac * float(_bar_cells.size())))
	for i in range(_bar_cells.size()):
		var col := _accent if i < 6 else (Color("f59e0b") if i < 9 else Color("f43f5e"))
		_bar_cells[i].color = col if i < lit else Color(0.18, 0.24, 0.32, 0.55)

	if _btn_turbo:
		_style_pill(_btn_turbo, Color(0.28, 0.20, 0.04, 0.96) if turbo else Color(0.05, 0.09, 0.14, 0.88), GOLD if turbo else Color("64748b"), Color("fef08a") if turbo else Color("e2e8f0"))
	if _btn_light:
		var lon := beam > 0
		_style_pill(_btn_light, Color(0.22, 0.18, 0.05, 0.96) if lon else Color(0.05, 0.09, 0.14, 0.88), Color("fde047") if lon else Color("64748b"), Color("fef9c3") if lon else Color("e2e8f0"))

	if _heli_vert_box:
		_heli_vert_box.visible = is_heli
	if _btn_gas:
		_btn_gas.text = "FLY" if is_heli else ("SAIL" if is_boat else "GAS")
	if _btn_brake:
		_btn_brake.text = "HOVER" if is_heli else "STOP"
	if _pc_hint_lbl:
		_pc_hint_lbl.text = "WASD Move • 1-4 Morph • Space/E Climb • Q Descend • Shift Turbo • H Horn • F Exit" if is_heli else "WASD Drive • 1-4 Morph (Car/Bike/Boat/Heli) • Shift Turbo • Space Brake • H Horn • F Exit"

	for m: String in MODES:
		var mb: Button = _mode_btns.get(m)
		if mb == null:
			continue
		var sel := (m == _requested_mode)
		var act := (m == _active_mode)
		var bg := GOLD if sel else (Color(0.12, 0.20, 0.30, 0.92) if act else Color(0.05, 0.09, 0.14, 0.86))
		var bd := GOLD if (sel or act) else Color("475569")
		var fg := Color("0f172a") if sel else Color("f8fafc")
		_style_pill(mb, bg, bd, fg)


func set_nav_hud_layout(_compass_on: bool, minimap_top_left: bool, minimap_bottom_y: float) -> void:
	var card := get_node_or_null("KestrelTelemetryCard") as Control
	if card != null:
		var top_y := maxf(16.0, minimap_bottom_y + 8.0) if minimap_top_left else 16.0
		card.offset_top = top_y
		card.offset_bottom = top_y + 112.0

func _build_ui() -> void:
	# Top-Left Telemetry Card
	var card := PanelContainer.new()
	card.name = "KestrelTelemetryCard"
	card.set_anchors_preset(Control.PRESET_TOP_LEFT)
	card.offset_left = 18
	card.offset_top = 16
	card.offset_right = 292
	card.offset_bottom = 128
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var csb := StyleBoxFlat.new()
	csb.bg_color = Color(0.04, 0.07, 0.11, 0.88)
	csb.border_color = Color(1.0, 0.75, 0.28, 0.72)
	csb.set_border_width_all(1)
	csb.set_corner_radius_all(14)
	csb.content_margin_left = 14
	csb.content_margin_right = 14
	csb.content_margin_top = 8
	csb.content_margin_bottom = 8
	card.add_theme_stylebox_override("panel", csb)
	add_child(card)

	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 3)
	card.add_child(cv)

	var hdr := HBoxContainer.new()
	cv.add_child(hdr)
	_title_lbl = Label.new()
	_title_lbl.text = "KESTREL 04  •  CAR"
	_title_lbl.add_theme_font_size_override("font_size", 12)
	_title_lbl.add_theme_color_override("font_color", GOLD)
	_title_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(_title_lbl)

	_area_lbl = Label.new()
	_area_lbl.text = "Bihar Village"
	_area_lbl.add_theme_font_size_override("font_size", 11)
	_area_lbl.add_theme_color_override("font_color", Color("cbd5e1"))
	hdr.add_child(_area_lbl)

	var mid := HBoxContainer.new()
	mid.add_theme_constant_override("separation", 10)
	cv.add_child(mid)

	_speed_lbl = Label.new()
	_speed_lbl.text = "0"
	_speed_lbl.add_theme_font_size_override("font_size", 32)
	_speed_lbl.add_theme_color_override("font_color", Color("f8fafc"))
	mid.add_child(_speed_lbl)

	_sub_metric_lbl = Label.new()
	_sub_metric_lbl.text = "km/h\nAWD"
	_sub_metric_lbl.add_theme_font_size_override("font_size", 11)
	_sub_metric_lbl.add_theme_color_override("font_color", CYAN)
	mid.add_child(_sub_metric_lbl)

	_gear_lbl = Label.new()
	_gear_lbl.text = "N"
	_gear_lbl.add_theme_font_size_override("font_size", 16)
	_gear_lbl.add_theme_color_override("font_color", GOLD)
	mid.add_child(_gear_lbl)

	_fuel_lbl = Label.new()
	_fuel_lbl.text = "BAT 99%"
	_fuel_lbl.add_theme_font_size_override("font_size", 12)
	_fuel_lbl.add_theme_color_override("font_color", Color("67e8f9"))
	mid.add_child(_fuel_lbl)

	var bars := HBoxContainer.new()
	bars.add_theme_constant_override("separation", 3)
	cv.add_child(bars)
	for _i in range(11):
		var c := ColorRect.new()
		c.custom_minimum_size = Vector2(18, 6)
		c.color = Color(0.18, 0.24, 0.32, 0.55)
		bars.add_child(c)
		_bar_cells.append(c)

	_status_lbl = Label.new()
	_status_lbl.text = "READY   LIGHTS OFF"
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color("94a3b8"))
	cv.add_child(_status_lbl)

	# Top-Center 4-Mode Transform Switcher (CAR | BIKE | BOAT | HELI)
	var mode_bar := HBoxContainer.new()
	mode_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	mode_bar.offset_left = -164
	mode_bar.offset_right = 164
	mode_bar.offset_top = 16
	mode_bar.offset_bottom = 58
	mode_bar.alignment = BoxContainer.ALIGNMENT_CENTER
	mode_bar.add_theme_constant_override("separation", 7)
	add_child(mode_bar)
	for m: String in MODES:
		var mb := Button.new()
		mb.text = MODE_LABELS[m]
		mb.custom_minimum_size = Vector2(74, 42)
		mb.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		mb.focus_mode = Control.FOCUS_NONE
		mb.add_theme_font_size_override("font_size", 13)
		_style_pill(mb, Color(0.05, 0.09, 0.14, 0.88), Color("475569"), Color("f8fafc"))
		mb.pressed.connect(func(): mode_selected.emit(m))
		mode_bar.add_child(mb)
		_mode_btns[m] = mb

	# Top-Right Compact Action Bar (SIZE_SHRINK_BEGIN prevents vertical stretching!)
	var top_r := HBoxContainer.new()
	top_r.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	top_r.offset_left = -404
	top_r.offset_right = -16
	top_r.offset_top = 16
	top_r.offset_bottom = 60
	top_r.alignment = BoxContainer.ALIGNMENT_END
	top_r.add_theme_constant_override("separation", 7)
	add_child(top_r)

	_btn_light = _make_action_btn("LIGHT", 62, Color("64748b"), "beam")
	top_r.add_child(_btn_light)
	_btn_horn = _make_hold_pill("HORN", 62, Color("fbbf24"))
	top_r.add_child(_btn_horn)
	_btn_turbo = _make_action_btn("TURBO", 66, GOLD, "mode")
	top_r.add_child(_btn_turbo)
	top_r.add_child(_make_action_btn("−", 40, Color("64748b"), "closer"))
	top_r.add_child(_make_action_btn("+", 40, Color("64748b"), "farther"))
	_btn_exit = _make_action_btn("EXIT", 64, Color("f43f5e"), "exit")
	_style_pill(_btn_exit, Color(0.32, 0.06, 0.12, 0.94), Color("fb7185"), Color("ffe4e6"))
	top_r.add_child(_btn_exit)

	# Center-Top Transient Hint
	_hint_lbl = Label.new()
	_hint_lbl.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_hint_lbl.offset_left = -220
	_hint_lbl.offset_right = 220
	_hint_lbl.offset_top = 68
	_hint_lbl.offset_bottom = 96
	_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint_lbl.add_theme_font_size_override("font_size", 15)
	_hint_lbl.add_theme_color_override("font_color", Color("fef08a"))
	_hint_lbl.visible = false
	add_child(_hint_lbl)

	# Bottom-Left Steering Controls
	var steer_row := HBoxContainer.new()
	steer_row.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	steer_row.offset_left = 18
	steer_row.offset_top = -108
	steer_row.offset_right = 224
	steer_row.offset_bottom = -18
	steer_row.add_theme_constant_override("separation", 12)
	add_child(steer_row)

	_btn_left = _make_drive_pad("◀", Vector2(92, 86), CYAN)
	_btn_right = _make_drive_pad("▶", Vector2(92, 86), CYAN)
	steer_row.add_child(_btn_left)
	steer_row.add_child(_btn_right)

	# Bottom-Right Throttle & Helicopter Altitude Controls
	var right_col := VBoxContainer.new()
	right_col.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	right_col.offset_left = -316
	right_col.offset_top = -202
	right_col.offset_right = -18
	right_col.offset_bottom = -18
	right_col.alignment = BoxContainer.ALIGNMENT_END
	right_col.add_theme_constant_override("separation", 10)
	add_child(right_col)

	_heli_vert_box = VBoxContainer.new()
	_heli_vert_box.visible = false
	_heli_vert_box.add_theme_constant_override("separation", 8)
	var heli_row := HBoxContainer.new()
	heli_row.alignment = BoxContainer.ALIGNMENT_END
	heli_row.add_theme_constant_override("separation", 10)
	_btn_descend = _make_drive_pad("DESC ▼", Vector2(98, 66), Color("f59e0b"))
	_btn_climb = _make_drive_pad("CLIMB ▲", Vector2(106, 66), Color("34d399"))
	heli_row.add_child(_btn_descend)
	heli_row.add_child(_btn_climb)
	_heli_vert_box.add_child(heli_row)
	right_col.add_child(_heli_vert_box)

	var thr_row := HBoxContainer.new()
	thr_row.alignment = BoxContainer.ALIGNMENT_END
	thr_row.add_theme_constant_override("separation", 10)
	_btn_brake = _make_drive_pad("STOP", Vector2(82, 86), Color("fb7185"))
	_btn_rev = _make_drive_pad("REV", Vector2(82, 86), Color("fbbf24"))
	_btn_gas = _make_drive_pad("GAS", Vector2(98, 86), GOLD)
	thr_row.add_child(_btn_brake)
	thr_row.add_child(_btn_rev)
	thr_row.add_child(_btn_gas)
	right_col.add_child(thr_row)
	_drive_controls_box = right_col

	# PC Keyboard Hint Footer
	_pc_hint_lbl = Label.new()
	_pc_hint_lbl.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_pc_hint_lbl.offset_left = -380
	_pc_hint_lbl.offset_right = 380
	_pc_hint_lbl.offset_top = -30
	_pc_hint_lbl.offset_bottom = -8
	_pc_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_pc_hint_lbl.add_theme_font_size_override("font_size", 12)
	_pc_hint_lbl.add_theme_color_override("font_color", Color(0.88, 0.94, 1.0, 0.78))
	_pc_hint_lbl.visible = not (OS.has_feature("mobile") or OS.has_feature("web"))
	add_child(_pc_hint_lbl)

	_wire_mouse_hold(_btn_left, "left")
	_wire_mouse_hold(_btn_right, "right")
	_wire_mouse_hold(_btn_gas, "gas")
	_wire_mouse_hold(_btn_rev, "rev")
	_wire_mouse_hold(_btn_brake, "brake")
	_wire_mouse_hold(_btn_climb, "climb")
	_wire_mouse_hold(_btn_descend, "descend")
	_wire_mouse_hold(_btn_horn, "horn")


func _make_action_btn(label: String, min_w: float, border: Color, action: String) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(min_w, 42)
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	_style_pill(b, Color(0.05, 0.09, 0.14, 0.88), border, Color("f8fafc"))
	b.pressed.connect(func(): action_pressed.emit(action))
	return b


func _make_hold_pill(label: String, min_w: float, border: Color) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = Vector2(min_w, 42)
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	_style_pill(b, Color(0.05, 0.09, 0.14, 0.88), border, Color("f8fafc"))
	return b


func _make_drive_pad(label: String, sz: Vector2, border: Color) -> Button:
	var b := Button.new()
	b.text = label
	b.custom_minimum_size = sz
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 17 if label.length() <= 2 else 14)
	_style_pill(b, Color(0.05, 0.09, 0.14, 0.84), border, Color("f8fafc"))
	return b


static func _style_pill(btn: Button, bg: Color, border: Color, fg: Color) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(13)
	btn.add_theme_stylebox_override("normal", sb)
	btn.add_theme_stylebox_override("hover", sb)
	btn.add_theme_stylebox_override("pressed", sb)
	btn.add_theme_color_override("font_color", fg)
	btn.add_theme_color_override("font_hover_color", fg)
	btn.add_theme_color_override("font_pressed_color", fg)


func _wire_mouse_hold(btn: Button, key: String) -> void:
	if btn == null:
		return
	btn.button_down.connect(func(): _set_hold(key, true))
	btn.button_up.connect(func(): _set_hold(key, false))


func _set_hold(key: String, on: bool) -> void:
	match key:
		"left": steer_left_held = on
		"right": steer_right_held = on
		"gas": gas_held = on
		"rev": rev_held = on
		"brake": brake_held = on
		"climb": climb_held = on
		"descend": descend_held = on
		"horn": horn_held = on
	_refresh_hold_visuals()


func _refresh_hold_visuals() -> void:
	var pairs := [
		[_btn_left, steer_left_held, CYAN],
		[_btn_right, steer_right_held, CYAN],
		[_btn_gas, gas_held, GOLD],
		[_btn_rev, rev_held, Color("fbbf24")],
		[_btn_brake, brake_held, Color("fb7185")],
		[_btn_climb, climb_held, Color("34d399")],
		[_btn_descend, descend_held, Color("f59e0b")],
		[_btn_horn, horn_held, Color("fbbf24")],
	]
	for p: Array in pairs:
		var b: Button = p[0]
		if b == null:
			continue
		var on: bool = p[1]
		var col: Color = p[2]
		_style_pill(b, Color(col.r * 0.35, col.g * 0.35, col.b * 0.35, 0.94) if on else Color(0.05, 0.09, 0.14, 0.84), col, Color("ffffff"))


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var idx: int = event.index
		if event.pressed and not event.canceled:
			var hit_key := _hit_hold_button(event.position)
			if hit_key != "":
				_touch_holds[idx] = hit_key
				_set_hold(hit_key, true)
				get_viewport().set_input_as_handled()
				return
			if _hit_any_clickable(event.position):
				return
			if _look_touch == -1:
				_look_touch = idx
				_last_touch_pos = event.position
		else:
			if _touch_holds.has(idx):
				var old_key: String = _touch_holds[idx]
				_touch_holds.erase(idx)
				if not _touch_holds.values().has(old_key):
					_set_hold(old_key, false)
				get_viewport().set_input_as_handled()
			if idx == _look_touch:
				_look_touch = -1
	elif event is InputEventScreenDrag:
		if event.index == _look_touch:
			var d: Vector2 = event.position - _last_touch_pos
			_last_touch_pos = event.position
			look_drag.emit(d * 0.0055)
			get_viewport().set_input_as_handled()


func _hit_hold_button(pos: Vector2) -> String:
	var checks := [
		["left", _btn_left], ["right", _btn_right],
		["gas", _btn_gas], ["rev", _btn_rev], ["brake", _btn_brake],
		["climb", _btn_climb], ["descend", _btn_descend], ["horn", _btn_horn],
	]
	for c: Array in checks:
		var b: Button = c[1]
		if b != null and b.is_visible_in_tree() and b.get_global_rect().grow(8.0).has_point(pos):
			return String(c[0])
	return ""


func _hit_any_clickable(pos: Vector2) -> bool:
	for b: Button in _mode_btns.values():
		if b != null and b.is_visible_in_tree() and b.get_global_rect().grow(6.0).has_point(pos):
			return true
	for b: Button in [_btn_light, _btn_turbo, _btn_exit]:
		if b != null and b.is_visible_in_tree() and b.get_global_rect().grow(6.0).has_point(pos):
			return true
	return false
