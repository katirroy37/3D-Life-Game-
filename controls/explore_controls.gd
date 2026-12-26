extends Control
## All input goes through this layer. Touches keep their own roles until release.
signal command(action: String)
signal look(offset: Vector2)
signal zoom(amount: float)

const INK := Color("11202be0")
const GLASS := Color("11202ba6")
const MINT := Color("82f3ce")
const WHITE := Color("f6fafb")
var mode := ""
const KEYS := {KEY_E:"bike", KEY_Z:"bank", KEY_SPACE:"jump", KEY_B:"bridge", KEY_R:"home", KEY_M:"map",
	KEY_F:"overview", KEY_V:"river", KEY_C:"sit", KEY_1:"samba", KEY_2:"ymca",
	KEY_EQUAL:"closer", KEY_MINUS:"farther"}
const STICK_RADIUS := 78.0
var touch_mode := OS.has_feature("android") or OS.has_feature("ios") or DisplayServer.is_touchscreen_available()
var stick := Vector2.ZERO
var turn_key := 0.0
var turn_time := 0.0
var stick_center := Vector2.ZERO
var sprint := false
var sitting := false
var menu_open := false
var has_menu := false
var view := ""
var location := "Aangan"
var heading := 0
var fingers := {}
var buttons := {}
var show_help := true
var mouse_held := false
var focused := true
var bike_axis := Vector2.ZERO
var bike_brake := false
var bike_hud_active := false
var show_legacy_compass := true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(layout_controls)
	layout_controls()
	if not menu_open and not touch_mode and not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func set_menu_open(open: bool) -> void:
	menu_open = open
	clear_input()
	if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
		if open or touch_mode:
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		else:
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	queue_redraw()

func set_touch_preview(enabled: bool) -> void:
	touch_mode = enabled
	clear_input()
	if not menu_open and DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if enabled else Input.MOUSE_MODE_CAPTURED
	queue_redraw()

func layout_controls() -> void:
	stick_center = Vector2(152, size.y-147)
	buttons = {"bike":size-Vector2(334,205),"bank":Vector2(316,65),"home":Vector2(size.x-274,65), "bridge":Vector2(size.x-168,65),
		"map":Vector2(size.x-62,65), "jump":size-Vector2(110,116),
		"run":size-Vector2(244,102), "sit":size-Vector2(196,216),
		"closer":size-Vector2(66,320), "farther":size-Vector2(66,232)}
	if has_menu:
		buttons["menu"] = Vector2(size.x-380,65)
	queue_redraw()

func clear_input() -> void:
	fingers.clear()
	turn_key = 0
	turn_time = 0
	stick = Vector2.ZERO
	sprint = false
	mouse_held = false
	bike_axis = Vector2.ZERO
	bike_brake = false
	queue_redraw()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		focused = false
		clear_input()
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		focused = true

func set_view(title: String) -> void:
	view = title
	clear_input()

func update_status(place: String, yaw: float) -> void:
	var degrees := posmod(roundi(-rad_to_deg(yaw)),360)
	if place != location or absi(degrees - heading) >= 3:
		location = place
		heading = degrees
		queue_redraw()

func move_axis(dt: float) -> Vector2:
	if menu_open or not focused or not view.is_empty() or mode == "car": return Vector2.ZERO
	if mode == "bike" and bike_axis != Vector2.ZERO:
		return Vector2(clampf(bike_axis.x, -1.0, 1.0), clampf(bike_axis.y, -1.0, 1.0))
	if stick != Vector2.ZERO:
		turn_key = 0
		return stick
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT) or bike_axis.x > 0.5
	if mode == "bike": right = right or Input.is_physical_key_pressed(KEY_B)
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT) or bike_axis.x < -0.5
	var back := Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN) or bike_axis.y > 0.5
	var fwd := Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP) or bike_axis.y < -0.5
	var keys := Vector2(
		float(right) - float(left),
		float(back) - float(fwd))
	if mode == "bike":
		# A tap corrects the line. A held key builds steering and eases the throttle.
		if keys.x != turn_key: turn_time = 0
		turn_key = keys.x
		if turn_key != 0: turn_time += dt
		var strength := smoothstep(.045,.30,turn_time) if turn_key != 0 else 0.0
		keys.x *= lerpf(.54,.74,strength)
		if keys.y < 0: keys.y *= lerpf(1.0,.76,strength)
		return keys
	return keys.limit_length()

func running() -> bool:
	return sprint or Input.is_key_pressed(KEY_SHIFT)

func handle_touch(index: int, pos: Vector2, pressed: bool) -> void:
	if mode == "car" and view.is_empty():
		return
	if not touch_mode:
		touch_mode = true
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		queue_redraw()
	if not pressed:
		if fingers.get(index) == "move": stick = Vector2.ZERO
		fingers.erase(index)
		queue_redraw()
		return
	for action in buttons:
		if not view.is_empty() and action != "map": continue
		if skip_button(action): continue
		var radius := 69.0 if action == "jump" else 45.0
		if pos.distance_to(buttons[action]) > radius: continue
		if action == "run":
			sprint = not sprint
		else:
			if action == "jump" and mode == "bike": fingers[index] = "brake"
			command.emit(action)
		queue_redraw()
		return
	if not view.is_empty(): return
	if pos.distance_to(stick_center) <= 132.0 and not fingers.values().has("move"):
		fingers[index] = "move"
		set_stick(pos)
	elif pos.x > size.x*.33 and not fingers.values().has("look"):
		fingers[index] = "look"

func set_stick(pos: Vector2) -> void:
	var axis := (pos-stick_center)/STICK_RADIUS
	stick = axis.normalized()*clampf((axis.length()-.13)/.87,0.,1.)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if menu_open: return
	if event is InputEventScreenTouch:
		handle_touch(event.index,event.position,event.pressed and not event.canceled)
	elif event is InputEventScreenDrag:
		match fingers.get(event.index,""):
			"move": set_stick(event.position)
			"look": look.emit(event.relative * .004)
	elif event is InputEventKey and event.pressed and not event.echo:
		var key: int = event.physical_keycode if event.physical_keycode else event.keycode
		if key in [KEY_ESCAPE,KEY_TAB]:
			if not view.is_empty():
				command.emit("back")
				get_viewport().set_input_as_handled()
			elif has_menu:
				command.emit("menu")
				get_viewport().set_input_as_handled()
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		elif key == KEY_H and mode != "bike":
			show_help = not show_help
		elif KEYS.has(key) and not (key == KEY_B and mode == "bike"):
			command.emit(KEYS[key])
		queue_redraw()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.button_index == MOUSE_BUTTON_LEFT:
			mouse_held = event.pressed
			if event.pressed and not touch_mode:
				Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
		elif event.pressed and event.button_index in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
			zoom.emit(-.5 if event.button_index == MOUSE_BUTTON_WHEEL_UP else .5)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED or mouse_held:
			look.emit(event.relative * .0025)

func panel(rect: Rect2, color: Color, radius: int) -> void:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(radius)
	draw_style_box(box,rect)

func label(text: String, center: Vector2, px: int, color := WHITE) -> void:
	var font := ThemeDB.fallback_font
	var width := font.get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,px).x
	draw_string(font,center+Vector2(-width*.5,px*.35),text,HORIZONTAL_ALIGNMENT_LEFT,-1,px,color)

func skip_button(action: String) -> bool:
	if mode == "car" and view.is_empty():
		return true
	if mode == "swim" and action in ["bike", "sit", "jump"]:
		return true
	if mode == "bike":
		if bike_hud_active and view.is_empty():
			return action in ["bank", "home", "bridge", "map", "closer", "farther", "run", "sit", "menu"]
		return action == "sit"
	return false

func _draw() -> void:
	if menu_open or (bike_hud_active and mode == "bike" and view.is_empty()) or (mode == "car" and view.is_empty()): return
	if show_legacy_compass or not view.is_empty():
		var title := location if view.is_empty() else view
		var base := Vector2(57,58)
		panel(Rect2(22,25,235,66),INK,17)
		draw_arc(base,20,0,TAU,40,Color("64818b"),1.5,true)
		var north := Vector2.UP.rotated(-deg_to_rad(heading)) if view.is_empty() else Vector2.UP
		var side := north.orthogonal()*6
		draw_colored_polygon([base+north*15,base+side-north*7,base-north*3,base-side-north*7],MINT)
		var font_top := ThemeDB.fallback_font
		draw_string(font_top,Vector2(91,51),"3D LIFE CITY",HORIZONTAL_ALIGNMENT_LEFT,-1,12,MINT)
		draw_string(font_top,Vector2(90,75),title,HORIZONTAL_ALIGNMENT_LEFT,-1,19,WHITE)
	var font := ThemeDB.fallback_font
	if touch_mode:
		for action in buttons:
			if not view.is_empty() and action != "map": continue
			if skip_button(action): continue
			var pos: Vector2 = buttons[action]
			var active: bool = (action=="run" and sprint) or (action=="sit" and sitting)
			var r := 60.0 if action=="jump" else (32.0 if action=="sit" else 38.0)
			draw_circle(pos,r,MINT if active else GLASS,true,-1,true)
			draw_arc(pos,r-1,0,TAU,64,Color(1,1,1,.63),2,true)
			var text := str(action).capitalize()
			if action=="map" and not view.is_empty(): text="Back"
			if action=="closer": text="+"
			if action=="farther": text="−"
			if mode == "bike":
				text = {"bike":"Off","jump":"Brake","run":"Fast"}.get(action,text)
			elif mode == "swim" and action == "run": text = "Fast"
			if action == "bank": text = "River"
			label(text,pos,32 if text.length()==1 else 18,INK if active else WHITE)
		if view.is_empty():
			draw_circle(stick_center,STICK_RADIUS+12,GLASS,true,-1,true)
			draw_arc(stick_center,STICK_RADIUS,0,TAU,64,Color(1,1,1,.48),2,true)
			for i in 4:
				var dir := Vector2.UP.rotated(i*PI/2)
				draw_line(stick_center+dir*61,stick_center+dir*70,WHITE,3,true)
			draw_circle(stick_center+stick*56,32,MINT if stick.length()>.05 else WHITE,true,-1,true)
	elif not view.is_empty():
		panel(Rect2(size.x*.5-120,size.y-69,240,46),INK,14)
		label("F   /   Return to player",Vector2(size.x*.5,size.y-46),17)
	elif show_help:
		var hints := ["WASD  Move","Shift  Run","Space  Jump","C  Sit","E  Bike","Z  River","Mouse  Look","M  Map","B  Bridge","R  Home","H  Hide"]
		if mode == "bike": hints = ["W/S  Drive / Reverse","A  Left","D or B  Right","Space  Brake","Shift  Fast","E  Get off","M  Map"]
		if mode == "swim": hints = ["WASD  Swim","Shift  Fast","Mouse  Look","B  Bridge","R  Home"]
		if has_menu: hints.append("Esc  Menu")
		var per_row := 6 if size.x < 1200 else 12
		for row in range(ceili(float(hints.size())/per_row)):
			var items := hints.slice(row*per_row,(row+1)*per_row)
			var line := "      ".join(items)
			var width := font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+42
			var center := Vector2(size.x*.5,size.y-46-row*50)
			panel(Rect2(center-Vector2(width*.5,21),Vector2(width,42)),INK,13)
			label(line,center,16)
