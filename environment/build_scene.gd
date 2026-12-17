extends SceneTree

var scene: Node3D
var surface_shader = load("res://environment/surface.gdshader")
var shape_cache: Dictionary = {}

func _initialize() -> void:
	build.call_deferred()

func add(node: Node, parent: Node = null) -> void:
	if parent == null: parent = scene
	parent.add_child(node)
	node.owner = scene

func own_recursive(node: Node) -> void:
	node.owner = scene
	for child in node.get_children(): own_recursive(child)

func vec(a: Array) -> Vector3:
	return Vector3(a[0], a[1], a[2])

func shader_mat(color: Color, scale_value: float, amount: float, wind := false) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = surface_shader
	mat.set_shader_parameter("base_color", color)
	mat.set_shader_parameter("texture_scale", scale_value)
	mat.set_shader_parameter("variation", amount)
	mat.set_shader_parameter("grass_wind", wind)
	return mat

func find_mesh(node: Node) -> MeshInstance3D:
	if node is MeshInstance3D: return node
	for child in node.get_children():
		var found := find_mesh(child)
		if found: return found
	return null

func collider(mesh_node: MeshInstance3D) -> void:
	var body := StaticBody3D.new()
	body.name = mesh_node.name + "Collision"
	add(body, mesh_node)
	var shape := CollisionShape3D.new()
	var key := mesh_node.mesh.get_instance_id()
	if not shape_cache.has(key): shape_cache[key] = mesh_node.mesh.create_trimesh_shape()
	shape.shape = shape_cache[key]
	add(shape, body)

func collision_box(name_value: String, center: Vector3, size: Vector3, parent: Node = null) -> void:
	var body := StaticBody3D.new()
	body.name = name_value
	add(body, parent)
	body.position = center
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	shape.shape = box
	add(shape, body)

func ramp(name_value: String, x1: float, x2: float, z_start: float, z_end: float, y_start: float, y_end: float) -> void:
	var body := StaticBody3D.new()
	body.name = name_value
	add(body)
	var collision := CollisionShape3D.new()
	var shape := ConvexPolygonShape3D.new()
	var points := PackedVector3Array()
	for x in [x1,x2]:
		points.append(Vector3(x, y_start-.18, z_start))
		points.append(Vector3(x, y_start, z_start))
		points.append(Vector3(x, y_end-.18, z_end))
		points.append(Vector3(x, y_end, z_end))
	shape.points = points
	collision.shape = shape
	add(collision,body)

func build() -> void:
	scene = Node3D.new()
	scene.name = "VillageEnvironment"
	root.add_child(scene)
	scene.set_script(load("res://environment/explore.gd"))
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://environment/assets/placements.json"))
	var model = load("res://environment/assets/village.glb").instantiate()
	model.name = "EnvironmentMeshes"
	model.scene_file_path = ""
	add(model)
	own_recursive(model)
	var collision_names := ["Terrain", "RoadAndParking", "HouseSite", "HouseWalls", "HouseWindows", "HouseRoof", "HouseFurniture", "HouseGate", "NeighbourPlots"]
	for ob in model.find_children("*", "MeshInstance3D", true, false):
		var m := ob as MeshInstance3D
		if m.name in collision_names: collider(m)
		if m.name == "Terrain":
			m.material_override = shader_mat(Color("56633f"), .7, .32)
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if m.name == "MeadowGrass":
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			m.visibility_range_end = 95
			for i in m.mesh.get_surface_count():
				var original = m.mesh.surface_get_material(i)
				if original is StandardMaterial3D:
					m.set_surface_override_material(i,shader_mat(original.albedo_color,1.7,.21,true))
		if m.name == "RoadAndParking":
			for i in m.mesh.get_surface_count():
				var original = m.mesh.surface_get_material(i)
				if original is StandardMaterial3D and "asphalt" in original.resource_name:
					m.set_surface_override_material(i,shader_mat(Color("454943"),1.5,.14))
		if m.name == "Pond":
			for i in m.mesh.get_surface_count():
				var original = m.mesh.surface_get_material(i)
				if original is StandardMaterial3D and "water" in original.resource_name:
					var water := original.duplicate() as StandardMaterial3D
					water.albedo_color = Color("456b65")
					water.roughness=.22
					water.metallic=.25
					m.set_surface_override_material(i,water)
	# Continuous stair ramps let CharacterBody3D climb the model's individual treads.
	ramp("FrontStepRamp",-1.76,.56,2.84,2.09,.035,.38)
	ramp("TerraceStairRamp",3.75,5.23,2.17,-3.90,.035,3.68)
	collision_box("StairLanding",Vector3(4.4575,1.82,-4.61),Vector3(1.56,3.66,1.48))
	collision_box("StairOuterGuard",Vector3(5.2,2.6,-.9),Vector3(.10,4.8,6.2))
	collision_box("ParkedBikeCollision",Vector3(8.9,.65,6.65),Vector3(1.9,1.25,.85))

	var trees := Node3D.new()
	trees.name="OakGrove"
	add(trees)
	var oak_scene=load("res://environment/assets/oak.glb").instantiate()
	var distant_scene=load("res://environment/assets/oak_distant.glb").instantiate()
	var oak_mesh := find_mesh(oak_scene).mesh
	var distant_mesh := find_mesh(distant_scene).mesh
	var clusters: Dictionary={}
	for item in data.trees:
		var pos := vec(item.position)
		var key := Vector2i(floori(pos.x/28),floori(pos.z/28))
		if not clusters.has(key):clusters[key]=[]
		clusters[key].append(item)
	# Explicit transforms survive both headless export and editor reload; meshes remain shared.
	for index in data.trees.size():
		var item: Dictionary=data.trees[index]
		for lod in 2:
			var inst := MeshInstance3D.new()
			inst.name="Oak_%03d_LOD%d" % [index,lod]
			inst.mesh=oak_mesh if lod==0 else distant_mesh
			add(inst,trees)
			inst.position=vec(item.position)
			inst.rotation.y=item.rotation_y
			var scale3 := vec(item.scale)
			inst.scale=Vector3(scale3.x,scale3.z,scale3.y)
			inst.visibility_range_begin=0 if lod==0 else 46
			inst.visibility_range_end=46 if lod==0 else 230
			if lod==1:inst.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for item in data.trees:
		var p := vec(item.position)
		if Vector2(p.x,p.z).length()>85:continue
		var body:=StaticBody3D.new()
		body.name="OakTrunk"
		add(body,trees)
		body.position=p+Vector3.UP*2
		var shape:=CollisionShape3D.new()
		var cylinder:=CylinderShape3D.new()
		cylinder.radius=.30*item.scale[0]
		cylinder.height=4
		shape.shape=cylinder
		add(shape,body)
	oak_scene.free()
	distant_scene.free()

	var homes:=Node3D.new()
	homes.name="NeighbourHomes"
	add(homes)
	for item in data.houses:
		var house=load("res://environment/assets/neighbour_house.glb").instantiate()
		house.name=item.name
		house.scene_file_path=""
		add(house,homes)
		own_recursive(house)
		house.position=vec(item.position)
		house.rotation.y=item.rotation_y
		collider(find_mesh(house))

	var world:=WorldEnvironment.new()
	world.name="MorningAtmosphere"
	var env:=Environment.new()
	env.background_mode=Environment.BG_SKY
	var sky:=Sky.new()
	var sky_mat:=ProceduralSkyMaterial.new()
	sky_mat.sky_top_color=Color("5d92b3")
	sky_mat.sky_horizon_color=Color("c9d4cf")
	sky_mat.ground_bottom_color=Color("59644a")
	sky_mat.ground_horizon_color=Color("c9d4cf")
	sky_mat.sky_curve=.19
	sky.sky_material=sky_mat
	env.sky=sky
	env.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color=Color("b4c8d3")
	env.ambient_light_energy=.35
	env.tonemap_mode=Environment.TONE_MAPPER_LINEAR
	env.fog_enabled=true
	env.fog_light_color=Color("bdc9bd")
	env.fog_density=.0014
	env.fog_sky_affect=.12
	world.environment=env
	add(world)
	var sun:=DirectionalLight3D.new()
	sun.name="WarmMorningSun"
	add(sun)
	sun.rotation_degrees=Vector3(-37,-42,0)
	sun.light_color=Color("ffe3b9")
	sun.light_energy=.65
	sun.shadow_enabled=true
	sun.directional_shadow_max_distance=70
	sun.directional_shadow_mode=DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.shadow_bias=.12
	sun.shadow_normal_bias=2.0

	var player:=CharacterBody3D.new()
	player.name="Player"
	add(player)
	player.position=Vector3(1,.15,16)
	player.floor_snap_length=.36
	player.floor_max_angle=deg_to_rad(48)
	var capsule:=CapsuleShape3D.new()
	capsule.radius=.26
	capsule.height=1.72
	var hit:=CollisionShape3D.new()
	hit.name="Body"
	hit.shape=capsule
	add(hit,player)
	hit.position.y=.86
	var camera:=Camera3D.new()
	camera.name="Eyes"
	add(camera,player)
	camera.position.y=1.60
	camera.fov=73
	camera.near=.06
	camera.far=350
	camera.current=true
	var overview:=Camera3D.new()
	overview.name="Overview"
	add(overview)
	var shot: Dictionary=data.cameras[0]
	overview.position=vec(shot.position)
	overview.look_at(vec(shot.target))
	overview.fov=shot.fov
	overview.far=450
	var shots:=Node3D.new()
	shots.name="SavedViews"
	add(shots)
	for info in data.cameras:
		var c:=Camera3D.new()
		c.name=info.name.replace("|","-")
		add(c,shots)
		c.position=vec(info.position)
		c.look_at(vec(info.target))
		c.fov=info.fov
		c.far=450

	var hud:=CanvasLayer.new()
	hud.name="HUD"
	add(hud)
	var layout:=Control.new()
	layout.name="Layout"
	add(layout,hud)
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.mouse_filter=Control.MOUSE_FILTER_IGNORE
	var title:=Label.new()
	title.text="3D LIFE CITY"
	title.position=Vector2(24,18)
	title.add_theme_font_size_override("font_size",23)
	title.add_theme_color_override("font_shadow_color",Color(0,0,0,.8))
	title.add_theme_constant_override("shadow_offset_y",2)
	add(title,layout)
	var mode:=Label.new()
	mode.name="Mode"
	mode.text="AANGAN NEIGHBOURHOOD  /  Explore on foot"
	mode.position=Vector2(25,49)
	mode.add_theme_font_size_override("font_size",13)
	mode.add_theme_color_override("font_shadow_color",Color.BLACK)
	mode.add_theme_constant_override("shadow_offset_y",2)
	add(mode,layout)
	var controls:=Label.new()
	controls.text="WASD  Walk    Shift  Run    Space  Jump    F  Overview    R  Home    Esc  Mouse"
	controls.add_theme_font_size_override("font_size",14)
	controls.add_theme_color_override("font_shadow_color",Color.BLACK)
	controls.add_theme_constant_override("shadow_offset_y",2)
	add(controls,layout)
	controls.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	controls.position=Vector2(24,-36)
	# Save binary mesh/collision resources once; keep the editable scene text compact.
	DirAccess.make_dir_recursive_absolute("res://environment/assets/runtime")
	var saved: Dictionary = {}
	for node in scene.find_children("*", "", true, false):
		var resource: Resource
		if node is MeshInstance3D: resource=node.mesh
		elif node is MultiMeshInstance3D: resource=node.multimesh.mesh
		elif node is CollisionShape3D: resource=node.shape
		else: continue
		if not resource or saved.has(resource.get_instance_id()): continue
		var file_name := str(node.name).validate_filename()+"_"+str(saved.size())+".res"
		var path := "res://environment/assets/runtime/"+file_name
		assert(ResourceSaver.save(resource,path,ResourceSaver.FLAG_COMPRESS)==OK)
		resource.take_over_path(path)
		saved[resource.get_instance_id()]=true
	var packed:=PackedScene.new()
	assert(packed.pack(scene)==OK)
	var error:=ResourceSaver.save(packed,"res://environment/VillageEnvironment.tscn")
	assert(error==OK)
	print("VILLAGE_SCENE_READY trees=",data.trees.size()," houses=",data.houses.size()," tree_clusters=",clusters.size())
	quit()
