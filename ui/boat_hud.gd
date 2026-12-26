extends Control
## Dedicated Marine Boat Cockpit HUD for Coral Sprint 84.
## Multi-touch mobile controls (Left/Right rudder, Gas, Reverse, Anchor Brake, Horn, Lights, Turbo, Exit)
## + PC keyboard hints + live speed (km/h & knots), heading, sea/river location & open-screen camera orbit.

signal action_pressed(action: String)
signal look_drag(offset: Vector2)

const BG_DARK := Color(0.035, 0.075, 0.115, 0.88)
const BG_BTN := Color(0.065, 0.125, 0.185, 0.90)
const BORDER_SUBTLE := Color(0.45, 0.92, 1.0, 0.22)
const CYAN := Color("22d3ee")
const TEAL := Color("2dd4bf")
const AMBER := Color("fbbf24")
const RED_ACCENT := Color("fb7185")
const MUTED := Color("94a3b8")
const WHITE := Color("f8fafc")

var boat_title := "CORAL SPRINT 84"
var accent_color := CYAN
var hud_scale := 1.12
var hud_opacity := 0.92

# Live multi-touch / button hold states read by boat_logic.gd every physics frame
var steer_left_held := false
var steer_right_held := false
var gas_held := false
var rev_held := false
var brake_held := false
var horn_held := false

var touch_holds: Dictionary = {}
var hold_boxes: Dictionary = {}
var tap_boxes: Dictionary = {}
var look_fingers: Dictionary = {}

var _last_kmh := -1
var _last_gear := ""
var _last_area := ""
var _last_fuel_i := -1
var _last_bars := -1
var _last_beam := -1
var _last_turbo := -1
var _hint_timer := 0.0

var _bot_row: HBoxContainer
var _top_right_row: HBoxContainer
var tag_lbl: Label
var area_lbl: Label
var hint_box: PanelContainer
var hint_lbl: Label
var speed_lbl: Label
var knots_lbl: Label
var gear_lbl: Label
var fuel_lbl: Label
var led_mode: Label
var led_beam: Label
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


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_ui()


func configure(title: String, accent: Color = CYAN) -> void:
	boat_title = title
	accent_color = accent
	if tag_lbl:
		tag_lbl.text = boat_title
		tag_lbl.add_theme_color_override("font_color", accent_color)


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


func show_hint(msg: String) -> void:
	_hint_timer = 1.8
	if hint_lbl:
		hint_lbl.text = msg
	if hint_box:
		hint_box.visible = true


func _sz(base: float, use_top: bool = false) -> int:
	var s := lerpf(1.0, hud_scale, 0.65) if use_top else hud_scale
	return maxi(1, roundi(base * s))


func _vsz(w: float, h: float, use_top: bool = false) -> Vector2:
	var s := lerpf(1.0, hud_scale, 0.65) if use_top else hud_scale
	return Vector2(roundi(w * s), roundi(h * s))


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


func set_nav_hud_layout(_compass_on: bool, minimap_top_left: bool, minimap_bottom_y: float) -> void:
	var sp := find_child("BoatNavSpacer", true, false) as Control
	if sp != null:
		sp.visible = minimap_top_left
		sp.custom_minimum_size = Vector2(0, maxf(0.0, minimap_bottom_y - 14.0 + 8.0)) if minimap_top_left else Vector2.ZERO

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
	sb_p.bg_color = bg.lightened(0.18)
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
	var root_margin := MarginContainer.new()
	root_margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root_margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root_margin.add_theme_constant_override("margin_left", 18)
	root_margin.add_theme_constant_override("margin_right", 18)
	root_margin.add_theme_constant_override("margin_top", 14)
	root_margin.add_theme_constant_override("margin_bottom", 18)
	add_child(root_margin)

	var main_col := VBoxContainer.new()
	main_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	main_col.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_margin.add_child(main_col)

	# --- TOP BAR: Left Marine Telemetry + Right Utility Buttons ---
	var top_row := HBoxContainer.new()
	top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_theme_constant_override("separation", 10)
	main_col.add_child(top_row)

	var left_col := VBoxContainer.new()
	left_col.name = "BoatLeftCol"
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	left_col.add_theme_constant_override("separation", 0)
	top_row.add_child(left_col)

	var nav_spacer := Control.new()
	nav_spacer.name = "BoatNavSpacer"
	nav_spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nav_spacer.visible = false
	left_col.add_child(nav_spacer)

	var left_panel := _make_panel(BG_DARK, BORDER_SUBTLE, 14, 14, 8)
	var lv := VBoxContainer.new()
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lv.add_theme_constant_override("separation", 2)
	left_panel.add_child(lv)

	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_row.add_theme_constant_override("separation", 10)
	tag_lbl = _make_label(boat_title, _sz(12, true), accent_color, true)
	area_lbl = _make_label("River", _sz(12, true), WHITE, true)
	title_row.add_child(tag_lbl)
	title_row.add_child(area_lbl)
	lv.add_child(title_row)

	var spd_row := HBoxContainer.new()
	spd_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spd_row.add_theme_constant_override("separation", 8)
	speed_lbl = _make_label("0", _sz(30, true), WHITE, true)
	var unit_col := VBoxContainer.new()
	unit_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unit_col.add_theme_constant_override("separation", 0)
	unit_col.add_child(_make_label("km/h", _sz(11, true), MUTED))
	knots_lbl = _make_label("0 kt", _sz(11, true), TEAL)
	unit_col.add_child(knots_lbl)
	gear_lbl = _make_label("N", _sz(18, true), CYAN, true)
	fuel_lbl = _make_label("FUEL 100%", _sz(11, true), TEAL)
	spd_row.add_child(speed_lbl)
	spd_row.add_child(unit_col)
	spd_row.add_child(gear_lbl)
	spd_row.add_child(fuel_lbl)
	lv.add_child(spd_row)

	var bar_row := HBoxContainer.new()
	bar_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar_row.add_theme_constant_override("separation", 3)
	for i in range(12):
		var cr := ColorRect.new()
		cr.custom_minimum_size = Vector2(12, 6)
		cr.color = Color(1, 1, 1, 0.14)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar_row.add_child(cr)
		power_bars.append(cr)
	lv.add_child(bar_row)

	var led_row := HBoxContainer.new()
	led_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	led_row.add_theme_constant_override("separation", 10)
	led_mode = _make_label("CRUISE", _sz(11, true), TEAL)
	led_beam = _make_label("LIGHTS OFF", _sz(11, true), MUTED)
	led_row.add_child(led_mode)
	led_row.add_child(led_beam)
	lv.add_child(led_row)
	var boat_left_parent := find_child("BoatLeftCol", true, false)
	if boat_left_parent != null:
		boat_left_parent.add_child(left_panel)
	else:
		top_row.add_child(left_panel)

	var top_sp := Control.new()
	top_sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_sp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_row.add_child(top_sp)

	_top_right_row = HBoxContainer.new()
	_top_right_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_top_right_row.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_top_right_row.add_theme_constant_override("separation", 8)
	_top_right_row.modulate = Color(1, 1, 1, hud_opacity)
	btn_beam = _make_tap_btn("LIGHT", "beam", _vsz(64, 42, true), BG_BTN, BORDER_SUBTLE, _sz(12, true))
	btn_horn = _make_hold_btn("HORN", "horn", _vsz(64, 42, true), BG_BTN, AMBER, _sz(12, true), AMBER)
	btn_mode = _make_tap_btn("TURBO", "mode", _vsz(68, 42, true), BG_BTN, CYAN, _sz(12, true), CYAN)
	btn_zoom_out = _make_tap_btn("−", "farther", _vsz(42, 42, true), BG_BTN, BORDER_SUBTLE, _sz(16, true))
	btn_zoom_in = _make_tap_btn("+", "closer", _vsz(42, 42, true), BG_BTN, BORDER_SUBTLE, _sz(16, true))
	btn_exit = _make_tap_btn("EXIT", "exit", _vsz(68, 42, true), Color(0.28, 0.08, 0.12, 0.92), RED_ACCENT, _sz(12, true), WHITE)
	for b: Button in [btn_beam, btn_horn, btn_mode, btn_zoom_out, btn_zoom_in, btn_exit]:
		_top_right_row.add_child(b)
	top_row.add_child(_top_right_row)

	# --- CENTER SPACER + HINT TOAST ---
	var mid := CenterContainer.new()
	mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main_col.add_child(mid)

	hint_box = _make_panel(BG_DARK, AMBER, 12, 16, 8)
	hint_lbl = _make_label("", _sz(14, true), AMBER, true)
	hint_box.add_child(hint_lbl)
	hint_box.visible = false
	mid.add_child(hint_box)

	# --- BOTTOM CONTROLS: Left Rudder Steer + Center Hint + Right Throttle/Brake ---
	_bot_row = HBoxContainer.new()
	_bot_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bot_row.add_theme_constant_override("separation", 12)
	_bot_row.modulate = Color(1, 1, 1, hud_opacity)
	main_col.add_child(_bot_row)

	var steer_row := HBoxContainer.new()
	steer_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	steer_row.add_theme_constant_override("separation", 12)
	btn_left = _make_hold_btn("◀", "left", _vsz(84, 72), BG_BTN, CYAN, _sz(26), WHITE)
	btn_right = _make_hold_btn("▶", "right", _vsz(84, 72), BG_BTN, CYAN, _sz(26), WHITE)
	steer_row.add_child(btn_left)
	steer_row.add_child(btn_right)
	_bot_row.add_child(steer_row)

	var bot_mid := VBoxContainer.new()
	bot_mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bot_mid.alignment = BoxContainer.ALIGNMENT_END
	bot_mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
	kb_hint_lbl = _make_label("WASD Sail  •  Shift Turbo  •  Space Anchor  •  L Lights  •  H Horn  •  F Exit", 12, Color(0.88, 0.94, 0.98, 0.78), true)
	kb_hint_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kb_hint_lbl.visible = not (OS.has_feature("android") or OS.has_feature("ios") or DisplayServer.is_touchscreen_available())
	bot_mid.add_child(kb_hint_lbl)
	_bot_row.add_child(bot_mid)

	var pedal_row := HBoxContainer.new()
	pedal_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pedal_row.add_theme_constant_override("separation", 10)
	btn_brake = _make_hold_btn("STOP", "brake", _vsz(72, 64), Color(0.24, 0.09, 0.12, 0.90), RED_ACCENT, _sz(13), RED_ACCENT)
	btn_rev = _make_hold_btn("REV", "rev", _vsz(72, 64), BG_BTN, AMBER, _sz(14), AMBER)
	btn_gas = _make_hold_btn("SAIL", "gas", _vsz(86, 84), Color(0.06, 0.24, 0.26, 0.94), TEAL, _sz(16), WHITE)
	pedal_row.add_child(btn_brake)
	pedal_row.add_child(btn_rev)
	pedal_row.add_child(btn_gas)
	_bot_row.add_child(pedal_row)


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		var idx := st.index
		if st.pressed and not st.canceled:
			# Check hold buttons
			for hid: String in hold_boxes:
				var b: Button = hold_boxes[hid]
				if b.visible and b.get_global_rect().grow(10.0).has_point(st.position):
					touch_holds[idx] = hid
					_sync_holds()
					get_viewport().set_input_as_handled()
					return
			# Check tap buttons
			for aid: String in tap_boxes:
				var entry: Dictionary = tap_boxes[aid]
				var b: Button = entry["btn"]
				if b.visible and b.get_global_rect().grow(10.0).has_point(st.position):
					(entry["cb"] as Callable).call()
					get_viewport().set_input_as_handled()
					return
			# Otherwise open screen drag = camera orbit!
			look_fingers[idx] = st.position
		else:
			if touch_holds.has(idx):
				touch_holds.erase(idx)
				_sync_holds()
			look_fingers.erase(idx)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if look_fingers.has(sd.index):
			look_fingers[sd.index] = sd.position
			look_drag.emit(sd.relative * 0.004)
			get_viewport().set_input_as_handled()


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
	for pair in [
		[btn_left, steer_left_held],
		[btn_right, steer_right_held],
		[btn_gas, gas_held],
		[btn_rev, rev_held],
		[btn_brake, brake_held],
		[btn_horn, horn_held],
	]:
		var b: Button = pair[0]
		if b:
			b.modulate = Color(1.22, 1.22, 1.22, 1.0) if bool(pair[1]) else Color.WHITE


func sync(state: Dictionary, delta: float) -> void:
	if _hint_timer > 0.0:
		_hint_timer -= delta
		if _hint_timer <= 0.0 and hint_box:
			hint_box.visible = false

	var spd: float = float(state.get("speed", 0.0))
	var max_s: float = maxf(1.0, float(state.get("max_speed", 18.0)))
	var kmh := roundi(absf(spd) * 3.6)
	if kmh != _last_kmh:
		_last_kmh = kmh
		if speed_lbl:
			speed_lbl.text = str(kmh)
		if knots_lbl:
			knots_lbl.text = "%d kt" % roundi(absf(spd) * 1.94384)

	var gear := "R" if spd < -0.25 else ("F" if spd > 0.25 else "N")
	if gear != _last_gear:
		_last_gear = gear
		if gear_lbl:
			gear_lbl.text = gear
			gear_lbl.add_theme_color_override("font_color", AMBER if gear == "R" else (TEAL if gear == "F" else MUTED))

	var area: String = String(state.get("area", "Water"))
	if area != _last_area:
		_last_area = area
		if area_lbl:
			area_lbl.text = area

	var fuel_i := roundi(float(state.get("fuel", 100.0)))
	if fuel_i != _last_fuel_i:
		_last_fuel_i = fuel_i
		if fuel_lbl:
			fuel_lbl.text = "FUEL %d%%" % fuel_i

	var bars := clampi(roundi(absf(spd) / max_s * float(power_bars.size())), 0, power_bars.size())
	if bars != _last_bars:
		_last_bars = bars
		for i in range(power_bars.size()):
			if i < bars:
				power_bars[i].color = RED_ACCENT if i >= 10 else (AMBER if i >= 7 else TEAL)
			else:
				power_bars[i].color = Color(1, 1, 1, 0.14)

	var turbo_i := 1 if bool(state.get("turbo", false)) else 0
	if turbo_i != _last_turbo:
		_last_turbo = turbo_i
		if led_mode:
			led_mode.text = "TURBO" if turbo_i == 1 else "CRUISE"
			led_mode.add_theme_color_override("font_color", AMBER if turbo_i == 1 else TEAL)
		if btn_mode:
			btn_mode.text = "TURBO●" if turbo_i == 1 else "TURBO"

	var beam_i := int(state.get("beam_level", 0))
	if beam_i != _last_beam:
		_last_beam = beam_i
		if led_beam:
			led_beam.text = "LIGHTS HI" if beam_i == 2 else ("LIGHTS LO" if beam_i == 1 else "LIGHTS OFF")
			led_beam.add_theme_color_override("font_color", CYAN if beam_i > 0 else MUTED)
