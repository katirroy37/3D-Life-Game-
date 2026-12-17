extends Node3D

const SAVE := "user://life_city_plan.cfg"
const PLASTER := "f4dba7"
const BLUE := "277774"
const WOOD := "844333"
const FLOOR := "dba477"
var player := CharacterBody3D.new()
var camera := Camera3D.new()
var light := OmniLight3D.new()
var keys := Label.new()
var prompt := Label.new()
var zone := Label.new()
var edit := LineEdit.new()
var panel := PanelContainer.new()
var message := Label.new()
var scene_body := StaticBody3D.new()
var mats := {}
var quiet := false
var saved := ""
var birds: Array[Node3D] = []
var phase := 0.0
var plan_file := SAVE

func material(hex: String) -> StandardMaterial3D:
	if not mats.has(hex):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(hex)
		m.roughness = 0.94
		mats[hex] = m
	return mats[hex]

func solid(pos: Vector3, size: Vector3, tilt := 0.0):
	var hit := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	hit.shape = box
	scene_body.add_child(hit)
	hit.position = pos
	hit.rotation.x = tilt

func block(pos: Vector3, size: Vector3, color: String, collision := false) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	var mesh := BoxMesh.new()
	mesh.size = size
	o.mesh = mesh
	o.material_override = material(color)
	add_child(o)
	o.position = pos
	if collision:
		solid(pos,size)
	return o

func b(x,y,z,w,h,d,col,hit=false):
	return block(Vector3(x,y,z),Vector3(w,h,d),col,hit)

func crown(pos: Vector3, size: Vector3, col: String):
	var o := MeshInstance3D.new()
	var mesh := SphereMesh.new()
	mesh.radial_segments = 9
	mesh.rings = 4
	o.mesh = mesh
	o.material_override = material(col)
	add_child(o)
	o.position = pos
	o.scale = size

func tree(x: float,z: float,s: float):
	b(x,1.68*s,z,0.52*s,3.36*s,0.52*s,"704633",true)
	for i in 7:
		var a := i*TAU/7
		var dir := Vector3(cos(a),0,sin(a))
		var branch = block(Vector3(x,2.73*s,z)+dir*s*0.62,Vector3(.24,2.3,.24)*s,"795136")
		branch.rotate(Vector3.UP.cross(dir),.67)
		crown(Vector3(x,(4.0+sin(3*a)*0.56)*s,z)+dir*1.68*s,Vector3(3.65,1.39,3.35)*s,["52763c","768c39","436c46","8f9f46"][i%4])
	crown(Vector3(x,5.15*s,z),Vector3(4.55,1.65,4.55)*s,"81993d")

func house():
	# A flat roof with a side landing, and an open entrance facing the courtyard.
	b(-.65,3.14,-3,8.1,.32,6.48,PLASTER,true)
	b(-.65,2.95,-3,8.2,.14,6.55,BLUE)
	b(-.65,1.5,-6,7.9,3,.2,PLASTER,true)
	for x in [-4.5,3.2]:
		b(x,1.5,-3,.2,3,6,PLASTER,true)
	for pair in [[-2.65,3.7],[2.0,2.4]]:
		var x = pair[0]
		var w = pair[1]
		b(x,1.5,0,w,3,.2,PLASTER,true)
		b(x,.26,.115,w,.52,.04,BLUE)
	b(0,2.65,0,1.6,.7,.2,PLASTER,true)
	for x in [-.83,.83]:
		b(x,1.17,.12,.12,2.34,.15,WOOD)
	b(0,2.32,.12,1.8,.12,.15,WOOD)
	for x in [-2.65,1.97]:
		b(x,1.57,.16,1.4,1.27,.1,WOOD)
		b(x,1.57,.23,1.25,1.12,.06,"183943")
		for i in 5:
			b(x-.52+i*.26,1.57,.28,.047,1.13,.04,BLUE)
		b(x,2.32,.31,1.75,.11,.63,BLUE)
		b(x,.9,.22,1.55,.11,.24,"bd6942")
	for x in [-4.27,2.97]:
		b(x,1.48,.85,.22,2.96,.22,BLUE,true)
		b(x,.28,.85,.36,.56,.36,"b95e37",true)
	b(-.65,2.85,.71,8.1,.17,1.1,"be633b")
	for i in 22:
		b(-4.33+i*.34,2.65+.07*cos(i*.85),1.23,.125,.16,.12,["ffc14a","dd692d"][i%2])
	# Interior: bed, woven mat, desk, monitor and lamp.
	b(-.65,.006,-3,7.5,.012,5.82,"d9bb91")
	b(-3.1,.25,-4.4,1.9,.5,2.65,WOOD,true)
	b(-3.1,.57,-4.4,1.94,.18,2.66,"419e99",true)
	b(-3.1,.74,-5.26,1.32,.18,.53,"fff2d6")
	for z in [-3.32,-3.55,-3.68]:
		b(-3.1,.67,z,1.95,.025,.07,"f9c859")
	b(-.42,.023,-2.63,2.05,.022,2.65,"b45339")
	for z in [-3.82,-1.45]:
		b(-.42,.04,z,1.9,.01,.08,"ffbd62")
	b(1.4,.81,-5.25,2.35,.12,1.0,WOOD,true)
	for x in [.37,2.43]:
		b(x,.4,-5.25,.13,.8,.78,WOOD,true)
	b(1.4,1.34,-5.48,1.16,.74,.08,"1b3238")
	b(1.4,1.34,-5.43,1.04,.62,.03,"206273")
	b(1.4,.97,-5.48,.12,.27,.08,"263837")
	b(1.4,.91,-5,.84,.07,.26,"273448")
	for i in 5:
		b(1.23,1.52-i*.09,-5.406,.33+.16*cos(i),.027,.02,"a7e5cf")
	add_child(light)
	light.position = Vector3(-.5,2.52,-3.5)
	light.light_color = Color("ffd792")
	light.omni_range = 5.0
	light.light_energy = 2.2
	b(-.5,2.85,-3.5,.44,.22,.44,"ffe59d")
	# Stair steps are visual. One ramp collider keeps walking smooth.
	for i in 18:
		var h := (i+1)*3.3/18
		b(4.36,h/2,4.5-(i+.5)*.36,1.85,h,.36,"d8945f")
		b(4.36,h-.028,4.5-(i+.5)*.36,1.89,.058,.36,"ffe0a6")
	var angle := atan2(3.3,6.48)
	var n := Vector3(0,cos(angle),sin(angle))
	solid(Vector3(4.36,1.65,1.26)-n*.09,Vector3(1.85,.18,Vector2(6.48,3.3).length()),angle)
	b(4.35,1.65,-4,1.98,3.3,4.04,"d79466",true)
	for x in [3.39,5.32]:
		var rail = b(x,2.16,1.26,.12,1.05,7.27,BLUE)
		rail.rotation.x = angle
		solid(rail.position,rail.mesh.size,angle)
	for v in [[-.65,.1,8.05,.18],[.32,-6,9.97,.18],[-4.52,-3,.18,6.1],[5.28,-4,.18,4.1]]:
		b(v[0],3.72,v[1],v[2],.84,v[3],PLASTER,true)
		b(v[0],4.16,v[1],v[2]+.06,.07,v[3]+.06,BLUE)
	b(-3.15,3.35,-4.55,1.55,.1,.52,WOOD,true)
	b(-3.15,3.54,-4.55,1.48,.31,.48,"b96d3a",true)

func village():
	b(0,-.14,0,180,.26,180,"a6ad5e",true)
	b(0,-.05,0,23,.1,23,FLOOR)
	for i in 8:
		b(0,.009,1.75+i*1.17,1.86,.018,1.04,"e8bd87")
	for x in [-11,11]:
		b(x,.63,0,.23,1.26,22,"c47953",true)
	for z in [-11,11]:
		b(0,.63,z,22,1.26,.23,"c47953",true)
	tree(-6.3,5.3,1.24)
	b(-4.85,.035,5.25,1.85,.07,1.3,"216a79")
	for z in [4.75,5.75]:
		b(-4.85,.08,z,1.85,.025,.13,"f7c45e")
	for i in 16:
		var a := TAU*i/16
		var pos := Vector3(sin(a),0,cos(a))
		tree(pos.x*18,pos.z*18,.66+.25*sin(i))
		var h := 3.2+sin(i*9.2)*1.6
		var v := pos*27
		b(v.x,h/2,v.z,6,h,5,["dd9e77","a2b8a5","e9c989"][i%3])
		b(v.x,h,v.z,6.26,.15,5.28,"9b5642")
		crown(pos*61-Vector3.UP*4,Vector3(49,23+7*cos(i*2.8),38),["72877a","6a8380","839580"][i%3])
	for i in 5:
		var bird := Node3D.new()
		add_child(bird)
		birds.append(bird)
		for side in [-1,1]:
			var wing = b(0,0,0,.56,.065,.21,"34454b")
			wing.reparent(bird)
			wing.position.x = side*.25

func style_label(label: Label, size: int):
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Nirmala UI","Noto Sans Devanagari","Arial"])
	label.add_theme_font_override("font",font)
	label.add_theme_font_size_override("font_size",size)
	label.add_theme_color_override("font_outline_color",Color("112d33"))
	label.add_theme_constant_override("outline_size",7)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER

func ui():
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(zone)
	zone.position = Vector2(20,12)
	style_label(zone,21)
	layer.add_child(prompt)
	prompt.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	prompt.offset_top = -104
	style_label(prompt,21)
	layer.add_child(keys)
	keys.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	keys.offset_top = -53
	style_label(keys,16)
	keys.text = "WASD  चलें     •     Mouse / ← ↑ ↓ →  देखें     •     Shift  दौड़ें     •     R  घर लौटें     •     Esc  माउस छोड़ें"
	var strip := StyleBoxFlat.new()
	strip.bg_color = Color("0a2638c9")
	keys.add_theme_stylebox_override("normal",strip)
	keys.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	var card := StyleBoxFlat.new()
	card.bg_color = Color("102d39fa")
	card.set_corner_radius_all(12)
	card.set_content_margin_all(22)
	panel.add_theme_stylebox_override("panel",card)
	layer.add_child(panel)
	var box := VBoxContainer.new()
	panel.add_child(box)
	style_label(message,22)
	box.add_child(message)
	box.add_child(edit)
	edit.add_theme_font_override("font",message.get_theme_font("font"))
	edit.add_theme_font_size_override("font_size",22)
	edit.custom_minimum_size.x = 530
	edit.max_length = 110
	edit.placeholder_text = "कल मैं क्या करना चाहता हूँ?"
	edit.text_submitted.connect(save_plan)
	edit.context_menu_enabled = false
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.hide()
	var cfg := ConfigFile.new()
	if cfg.load(plan_file)==OK:
		saved = cfg.get_value("home","plan","")

func save_plan(value: String):
	var cfg := ConfigFile.new()
	cfg.set_value("home","plan",value.strip_edges())
	if cfg.save(plan_file)!=OK:
		message.text = "सेव नहीं हुआ  •  Esc दबाकर वापस जाएँ"
		return
	saved = value.strip_edges()
	close_plan()

func close_plan():
	edit.release_focus()
	panel.hide()
	keys.show()
	prompt.show()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func reset():
	player.position = Vector3(0,.1,9.95)
	player.velocity = Vector3.ZERO
	player.rotation.y = 0
	camera.rotation.x = -.035
	quiet = false

func _ready():
	add_child(scene_body)
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var paint := ProceduralSkyMaterial.new()
	paint.sky_top_color = Color("4d95bf")
	paint.sky_horizon_color = Color("ffdcaa")
	paint.sky_curve = .25
	sky.sky_material = paint
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff5ed")
	env.ambient_light_energy = .42
	camera.environment = env
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-34,40,0)
	sun.light_color = Color("ffdfb0")
	sun.light_energy = .57
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 32
	house()
	village()
	add_child(player)
	player.floor_snap_length = .36
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.height = 1.78
	cap.radius = .30
	shape.shape = cap
	player.add_child(shape)
	shape.position.y = .89
	player.add_child(camera)
	camera.position.y = 1.59
	camera.fov = 72
	ui()
	reset()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func activity() -> String:
	var p := player.position
	if p.y > 3.2 and p.x < 3.27:
		return "roof"
	if p.y>3.2: return "landing"
	if Vector2(p.x+4.85,p.z-5.25).length()<1.8:
		return "tree"
	if p.z<-.35 and p.z> -5.92 and p.x> -4.4 and p.x<3.1:
		return "inside"
	return "yard"

func interact():
	match activity():
		"tree": quiet = not quiet
		"inside": light.visible = not light.visible
		"roof":
			panel.show()
			keys.hide()
			prompt.hide()
			message.text = "कल का प्लान  •  Enter से सेव करें  •  Esc से लौटें"
			edit.text = saved
			panel.reset_size()
			panel.position = (get_viewport().get_visible_rect().size-panel.size)/2
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
			edit.grab_focus()
			edit.caret_column = edit.text.length()

func look(delta: Vector2):
	player.rotate_y(-delta.x)
	camera.rotation.x = clampf(camera.rotation.x-delta.y,-1.32,1.32)

func _input(e: InputEvent):
	if e.is_action_pressed("ui_cancel"):
		if panel.visible: close_plan()
		elif quiet: quiet = false
		else: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		get_viewport().set_input_as_handled()
		return
	if panel.visible: return
	if e is InputEventMouseButton and e.pressed:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if e is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(e.relative*.0025)
	if e is InputEventKey and e.pressed and not e.echo:
		if e.keycode==KEY_R: reset()
		if e.keycode==KEY_E:
			interact()
			get_viewport().set_input_as_handled()

func _physics_process(dt):
	phase += dt
	for i in birds.size():
		var a := phase*.18+i*.15
		birds[i].position = Vector3(sin(a)*28,11+sin(a*4+i),-cos(a)*28)
		birds[i].rotation.y = -a
		for j in 2:
			birds[i].get_child(j).rotation.z = sin(phase*6+i)*.5*(1 if j else -1)
	if panel.visible: return
	look(Input.get_vector("ui_left","ui_right","ui_up","ui_down")*dt*1.8)
	var direction := Vector3(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),0,int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W)))
	if quiet: direction = Vector3.ZERO
	var v := player.basis*direction.normalized()*(5.8 if Input.is_key_pressed(KEY_SHIFT) else 3.7)
	player.velocity = Vector3(v.x,player.velocity.y-20*dt,v.z)
	player.move_and_slide()
	camera.position.y = move_toward(camera.position.y,.94 if quiet else 1.59,dt*2)
	if player.position.y < -5: reset()
	var state := activity()
	zone.text = "3D LIFE CITY    /    "+str({"landing":"सीढ़ियाँ","roof":"छत","tree":"पेड़ की छाँव","inside":"मेरा कमरा","yard":"आँगन"}[state])
	match state:
		"landing": prompt.text = "छत पर जाने के लिए घर की तरफ मुड़ें"
		"roof": prompt.text = "E   कल का प्लान लिखें" if saved.is_empty() else "E   कल का प्लान देखें या बदलें"
		"inside": prompt.text = "E   बत्ती बंद करें" if light.visible else "E   बत्ती जलाएँ"
		"tree": prompt.text = "धीरे साँस लें...    E   उठें" if quiet else "E   बैठकर ध्यान करें"
		_: prompt.text = "बाईं ओर पेड़   •   सामने घर   •   दाईं ओर छत की सीढ़ियाँ" if player.position.z>6 else "पेड़ के नीचे चटाई, कमरे या छत पर जाएँ"
