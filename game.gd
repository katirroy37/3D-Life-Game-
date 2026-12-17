extends Node3D

var player := CharacterBody3D.new()
var bot := preload("res://scout.glb").instantiate() as Node3D
var camera := Camera3D.new()
var hud := Label.new()
var gems: Array[MeshInstance3D] = []
var route := [Vector3.ZERO, Vector3(0,0,-6), Vector3(2,0,-12), Vector3(-1,0,-18), Vector3(0,0,-24)]
var score := 0
var won := false
var grace := 0.0
var queued := 0.0

func block(parent: Node3D, pos: Vector3, size: Vector3, color: String) -> MeshInstance3D:
	var obj := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	obj.mesh = box
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(color)
	obj.material_override = mat
	parent.add_child(obj)
	obj.position = pos
	return obj

func _ready():
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("99d9fa")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("e0f3ff")
	env.ambient_light_energy = 0.68
	camera.environment = env
	add_child(camera)
	camera.rotation_degrees.x = -28
	camera.fov = 60
	var sun := DirectionalLight3D.new()
	add_child(sun)
	sun.rotation_degrees = Vector3(-52,-32,0)
	sun.shadow_enabled = true
	for i in route.size():
		var island := StaticBody3D.new()
		add_child(island)
		island.position = route[i]
		var shape := CollisionShape3D.new()
		shape.shape = BoxShape3D.new()
		shape.shape.size = Vector3(5,1,4.6)
		island.add_child(shape)
		shape.position.y = -0.5
		block(island,Vector3(0,-0.65,0),Vector3(4.8,1,4.4),"344464")
		block(island,Vector3(0,-0.12,0),Vector3(5,0.24,4.6),"50d3b0" if i<4 else "ffab40")
		for x in [-2.25,2.25]:
			block(island,Vector3(x,0.01,0),Vector3(0.09,0.02,4.25),"fffada")
		if i>0 and i<4:
			var gem := block(self,route[i]+Vector3.UP,Vector3.ONE*0.61,"ff971c")
			gem.rotation.z = PI/4
			gems.append(gem)
	for x in [-1.6,1.6]:
		block(self,Vector3(x,1.5,-24),Vector3(0.3,3,0.3),"243958")
	block(self,Vector3(0,3,-24),Vector3(3.5,0.35,0.4),"fff2ba")
	for i in 44:
		var pos := Vector3((10+i%7*3)*(-1 if i%2 else 1),-6+i%9,-i*1.4+6)
		block(self,pos,Vector3(4,1.2,3),"eefaff")
		block(self,pos+Vector3.UP*0.7,Vector3(2,1,2),"eefaff")
	add_child(player)
	player.add_child(bot)
	var collider := CollisionShape3D.new()
	collider.shape = CapsuleShape3D.new()
	collider.shape.radius = 0.4
	collider.shape.height = 1.6
	player.add_child(collider)
	collider.position.y = 0.8
	var ui := CanvasLayer.new()
	add_child(ui)
	ui.add_child(hud)
	hud.position = Vector2(24,20)
	hud.add_theme_font_size_override("font_size",22)
	hud.add_theme_color_override("font_color",Color("142946"))
	restart()

func restart():
	player.position = Vector3(0,0.1,1)
	player.velocity = Vector3.ZERO
	score = 0
	won = false
	queued = 0
	grace = 0
	for gem in gems:
		gem.show()

func _input(event):
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_R:
			restart()
		if event.keycode == KEY_SPACE:
			queued = 0.14

func _physics_process(delta):
	if not won:
		var dir := Vector3(int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A)),0,int(Input.is_key_pressed(KEY_S))-int(Input.is_key_pressed(KEY_W))).normalized()
		player.velocity.x = dir.x*7
		player.velocity.z = dir.z*7
		if dir:
			bot.rotation.y = atan2(-dir.x,-dir.z)
		grace = 0.1 if player.is_on_floor() else grace-delta
		player.velocity.y -= 23*delta
		if queued>0 and grace>0:
			player.velocity.y = 10
			grace = 0
			queued = 0
		queued -= delta
		player.move_and_slide()
		if player.position.y < -5:
			restart()
		for gem in gems:
			gem.rotation.y += delta*2
			if gem.visible and gem.position.distance_to(player.position+Vector3.UP)<1.3:
				gem.hide()
				score += 1
		won = score==3 and player.is_on_floor() and player.position.distance_to(route.back())<1.6
	camera.position = Vector3(player.position.x*0.8,5.6,player.position.z+7)
	hud.text = "SKY RUN    /    %d of 3 crystals\nWASD  Move     Space  Jump     R  Restart" % score
	if player.position.z < -22 and score<3:
		hud.text += "\nCollect all 3 crystals to finish!"
	if won:
		hud.text = "LEVEL COMPLETE!    3 / 3\nPress R to play again"
