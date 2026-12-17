extends Control
## All input goes through this layer. Touches keep their own roles until release.
signal command(action: String)
signal look(offset: Vector2)
signal zoom(amount: float)

const INK := Color("11202be0")
const GLASS := Color("11202ba6")
const MINT := Color("82f3ce")
const WHITE := Color("f6fafb")
const KEYS := {KEY_SPACE:"jump", KEY_B:"bridge", KEY_R:"home", KEY_M:"map",
	KEY_F:"overview", KEY_V:"river", KEY_EQUAL:"closer", KEY_MINUS:"farther"}
const STICK_RADIUS := 78.0
var touch_mode := OS.has_feature("android") or OS.has_feature("ios") or DisplayServer.is_touchscreen_available()
var stick := Vector2.ZERO
var stick_center := Vector2.ZERO
var sprint := false
var view := ""
var location := "Aangan"
var heading := 0
var fingers := {}
var buttons := {}
var show_help := true
var mouse_held := false
var focused := true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	resized.connect(layout_controls)
	layout_controls()
	if not touch_mode and not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func layout_controls() -> void:
	stick_center = Vector2(152, size.y-147)
	buttons = {"home":Vector2(size.x-274,65), "bridge":Vector2(size.x-168,65),
		"map":Vector2(size.x-62,65), "jump":size-Vector2(110,116),
		"run":size-Vector2(244,102), "closer":size-Vector2(66,320),
		"farther":size-Vector2(66,232)}
	queue_redraw()

func clear_input() -> void:
	fingers.clear()
	stick = Vector2.ZERO
	sprint = false
	mouse_held = false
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
	if place != location or degrees != heading:
		location = place
		heading = degrees
		queue_redraw()

func move_axis() -> Vector2:
	if not focused or not view.is_empty(): return Vector2.ZERO
	if stick != Vector2.ZERO: return stick
	var keys := Vector2(
		float(Input.is_physical_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_physical_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP)))
	return keys.limit_length()

func running() -> bool:
	return sprint or Input.is_key_pressed(KEY_SHIFT)

func handle_touch(index: int, pos: Vector2, pressed: bool) -> void:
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
		var radius := 69.0 if action == "jump" else 45.0
		if pos.distance_to(buttons[action]) > radius: continue
		if action == "run":
			sprint = not sprint
		else:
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
			else:
				Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
		elif key == KEY_H:
			show_help = not show_help
		elif KEYS.has(key):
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

func _draw() -> void:
	var title := location if view.is_empty() else view
	var base := Vector2(57,58)
	panel(Rect2(22,25,235,66),INK,17)
	draw_arc(base,20,0,TAU,40,Color("64818b"),1.5,true)
	var north := Vector2.UP.rotated(-deg_to_rad(heading)) if view.is_empty() else Vector2.UP
	var side := north.orthogonal()*6
	draw_colored_polygon([base+north*15,base+side-north*7,base-north*3,base-side-north*7],MINT)
	var font := ThemeDB.fallback_font
	draw_string(font,Vector2(91,51),"3D LIFE CITY",HORIZONTAL_ALIGNMENT_LEFT,-1,12,MINT)
	draw_string(font,Vector2(90,75),title,HORIZONTAL_ALIGNMENT_LEFT,-1,19,WHITE)
	if touch_mode:
		for action in buttons:
			if not view.is_empty() and action != "map": continue
			var pos: Vector2 = buttons[action]
			var active: bool = action=="run" and sprint
			var r := 60.0 if action=="jump" else 38.0
			draw_circle(pos,r,MINT if active else GLASS,true,-1,true)
			draw_arc(pos,r-1,0,TAU,64,Color(1,1,1,.63),2,true)
			var text := str(action).capitalize()
			if action=="map" and not view.is_empty(): text="Back"
			if action=="closer": text="+"
			if action=="farther": text="−"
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
		var hints := ["WASD  Move","Shift  Run","Space  Jump","Mouse  Look","Scroll  Zoom","M  Map","B  Bridge","R  Home","H  Hide"]
		var per_row := 5 if size.x < 1040 else 9
		for row in range(ceili(float(hints.size())/per_row)):
			var items := hints.slice(row*per_row,(row+1)*per_row)
			var line := "      ".join(items)
			var width := font.get_string_size(line,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x+42
			var center := Vector2(size.x*.5,size.y-46-row*50)
			panel(Rect2(center-Vector2(width*.5,21),Vector2(width,42)),INK,13)
			label(line,center,16)

