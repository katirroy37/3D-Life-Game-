extends Node3D

const Motorcycle = preload("res://player/motorcycle.gd")
const OrbitCamera = preload("res://player/orbit_camera.gd")
const Controls = preload("res://controls/explore_controls.gd")
const BikeHUD = preload("res://ui/bike_hud.gd")
const SPAWN := Vector3(1.0, .15, 16.0)
const WALK_SPEED := 2.45
const RUN_SPEED := 6.2
const GRAVITY := 20.0
const JUMP_SPEED := 5.8
const WORLD_MIN_X := -788.0
const WORLD_MAX_X := 788.0
const WORLD_MIN_Z := -818.0
const WORLD_MAX_Z := 558.0

signal menu_requested

@onready var player: CharacterBody3D = $Player
@onready var camera: Camera3D = $Player/Eyes
@onready var overview: Camera3D = $Overview
@onready var model := get_node_or_null("Player/Model")
@onready var orbit := OrbitCamera.new(player)
var controls := Controls.new()
var bike_hud: Control
var start_in_menu := false
var menu_open := false
var overview_mode := false
var camera_sensitivity := 1.0
var jump_buffer := 0.0
var grace := 0.0
var boundary_notice := 0.0

func _ready() -> void:
	setup_bike()
	enable_world_shadows()
	$HUD/Layout.hide()
	controls.menu_open = start_in_menu
	controls.has_menu = start_in_menu
	menu_open = start_in_menu
	bike_hud = BikeHUD.new()
	bike_hud.visible = false
	bike_hud.action_pressed.connect(on_bike_hud_action)
	$HUD.add_child(bike_hud)
	$HUD.add_child(controls)
	controls.bike_hud_active = true
	controls.command.connect(on_command)
	controls.look.connect(rotate_view)
	controls.zoom.connect(orbit.change_zoom)
	if menu_open:
		activate_menu_camera()
	else:
		camera.current = true
	camera.fov = 64
	camera.position = Vector3(0,1.26,0) + Vector3.BACK.rotated(Vector3.RIGHT,orbit.pitch)*orbit.zoom
	camera.rotation.x = orbit.pitch
	if OS.has_feature("web") or OS.has_feature("mobile"):
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		$WarmMorningSun.directional_shadow_max_distance = 70.0

func enable_world_shadows() -> void:
	for group_name: String in ["OakGrove", "RiverAndBridge"]:
		var group := get_node_or_null(group_name)
		if group == null:
			continue
		for child in group.get_children():
			if child is MeshInstance3D and child.mesh:
				var rp: String = child.mesh.resource_path
				if rp.ends_with("Oak_000_LOD1_31.res") or rp.ends_with("GradedLandscape.res"):
					child.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

func clamp_to_world_bounds(dt: float) -> void:
	var p := player.position
	var hit := false
	var cx := clampf(p.x, WORLD_MIN_X, WORLD_MAX_X)
	var cz := clampf(p.z, WORLD_MIN_Z, WORLD_MAX_Z)
	if absf(cx - p.x) > 0.0001:
		if (p.x < WORLD_MIN_X and player.velocity.x < 0.0) or (p.x > WORLD_MAX_X and player.velocity.x > 0.0):
			player.velocity.x = 0.0
		p.x = cx
		hit = true
	if absf(cz - p.z) > 0.0001:
		if (p.z < WORLD_MIN_Z and player.velocity.z < 0.0) or (p.z > WORLD_MAX_Z and player.velocity.z > 0.0):
			player.velocity.z = 0.0
		p.z = cz
		hit = true
	if hit:
		player.position = p
		boundary_notice = 1.2
		if riding and motor:
			var f := Vector3.BACK.rotated(Vector3.UP, motor.heading)
			var out_x := (p.x >= WORLD_MAX_X and f.x * motor.speed > 0.0) or (p.x <= WORLD_MIN_X and f.x * motor.speed < 0.0)
			var out_z := (p.z >= WORLD_MAX_Z and f.z * motor.speed > 0.0) or (p.z <= WORLD_MIN_Z and f.z * motor.speed < 0.0)
			if out_x or out_z:
				motor.speed = 0.0
				motor.blocked = true
			motor.suspension(f, dt)
	else:
		boundary_notice = maxf(0.0, boundary_notice - dt)

func activate_menu_camera() -> void:
	var showcase := get_node_or_null("SavedViews/02 - Arriving home along the lane") as Camera3D
	if showcase == null:
		showcase = overview
	if showcase != null:
		showcase.current = true

func set_menu_mode(open: bool) -> void:
	menu_open = open
	controls.set_menu_open(open)
	if riding:
		motor.engine.stream_paused = open
		if motor.horn: motor.horn.stream_paused = open
	_sync_bike_hud()
	if open:
		overview_mode = false
		jump_buffer = 0.0
		player.velocity.x = 0.0
		player.velocity.z = 0.0
		activate_menu_camera()
	else:
		overview_mode = false
		camera.current = true

func apply_graphics(msaa: bool, max_shadow: float) -> void:
	get_viewport().msaa_3d = Viewport.MSAA_2X if msaa else Viewport.MSAA_DISABLED
	if has_node("WarmMorningSun"):
		$WarmMorningSun.directional_shadow_max_distance = max_shadow

func set_camera_sensitivity(mult: float) -> void:
	camera_sensitivity = clampf(mult, 0.2, 2.5)

func rotate_view(offset: Vector2) -> void:
	if not overview_mode and not menu_open:
		orbit.orbit(offset * camera_sensitivity)
		if riding: motor.camera_delay = 1.25

func on_command(action: String) -> void:
	if overview_mode and action in ["bike","sit","jump","samba","ymca"]: return
	if riding or swimming:
		if action in ["sit","samba","ymca"]: return
		if action == "jump":
			if riding: motor.braking = true
			return
	match action:
		"bike": toggle_bike()
		"bank": teleport(Vector3(105,2,river_center(105)+30))
		"home": reset_player()
		"bridge": go_to_bridge()
		"map": show_view("WholeMap")
		"river": show_view("RiverOverview")
		"overview": toggle_overview()
		"menu": menu_requested.emit()
		"back": return_to_player()
		"jump":
			if not overview_mode: jump_buffer = .14
		"closer": orbit.change_zoom(-.65)
		"farther": orbit.change_zoom(.65)
		"sit":
			if model and player.is_on_floor():
				model.toggle_sit()
				controls.sitting = model.sitting
		"samba":
			if model and player.is_on_floor():
				model.play_emote("samba")
				controls.sitting = false
		"ymca":
			if model and player.is_on_floor():
				model.play_emote("ymca")
				controls.sitting = false

func show_view(path: String) -> void:
	if not has_node(path): return
	if overview_mode and (get_node(path).current or (controls.touch_mode and path == "WholeMap")):
		return_to_player()
		return
	if riding:
		motor.engine.stream_paused = true
		if motor.horn: motor.horn.stream_paused = true
	overview_mode = true
	jump_buffer = 0.0
	player.velocity.x = 0
	player.velocity.z = 0
	get_node(path).current = true
	controls.set_view({"WholeMap":"World map","RiverOverview":"River valley","Overview":"Village"}.get(path,path))
	_sync_bike_hud()

func return_to_player() -> void:
	if riding:
		motor.engine.stream_paused = false
		if motor.horn: motor.horn.stream_paused = false
	overview_mode = false
	camera.current = true
	controls.set_view("")
	_sync_bike_hud()

func toggle_overview() -> void:
	if overview_mode: return_to_player()
	else: show_view("Overview")

func go_to_bridge() -> void:
	if has_meta("river_bridge_spawn"): teleport(get_meta("river_bridge_spawn"))

func reset_player() -> void:
	teleport(SPAWN)

func teleport(destination: Vector3) -> void:
	if not menu_open:
		return_to_player()
	stop_special()
	player.position = destination
	player.velocity = Vector3.ZERO
	player.rotation.y = 0
	orbit.reset()
	grace = 0.0
	jump_buffer = 0.0
	if model: model.rotation.y = PI
	player.reset_physics_interpolation()

func area_name() -> String:
	var p := player.position
	if absf(p.z-river_center(p.x)) < 32.0:
		if absf(p.x-140.0)<4.0: return "East bridge"
		if absf(p.x+230.0)<4.0: return "West bridge"
		return "Riverbank"
	if p.z < river_center(p.x): return "Far meadow"
	if p.y > 9.0: return "Hill road"
	if p.distance_to(SPAWN) < 70: return "Aangan"
	return "Countryside"

func river_center(x: float) -> float:
	return -186.0 + 7.0*sin(x*.014) + 3.0*sin(x*.031)

func _physics_process(delta: float) -> void:
	if menu_open and (riding or swimming): return
	if menu_open:
		player.velocity.x = 0.0
		player.velocity.z = 0.0
		if not player.is_on_floor():
			player.velocity.y -= GRAVITY * delta
		player.move_and_slide()
		if model:
			model.visible = true
			model.update_motion(player.velocity, player.is_on_floor(), delta, Vector2.ZERO, orbit.yaw)
		return
	if overview_mode: return
	if riding and bike_hud and bike_hud.visible:
		controls.bike_axis = bike_hud.get_axis_override()
		controls.bike_brake = bike_hud.brake_held
		if motor:
			motor.set_horn(bike_hud.horn_held)
	else:
		controls.bike_axis = Vector2.ZERO
		controls.bike_brake = false
		if motor and not riding:
			motor.set_horn(false)
	var axis := controls.move_axis(delta)
	var direction := Vector3(axis.x,0,axis.y).rotated(Vector3.UP,orbit.yaw)
	if riding:
		drive(axis,delta)
		return
	if swimming:
		swim(direction,delta)
		return
	var target := direction * (RUN_SPEED if controls.running() else WALK_SPEED)
	var planar := Vector2(player.velocity.x, player.velocity.z)
	var accel := 23.0 if player.is_on_floor() else 9.0
	planar = planar.move_toward(Vector2(target.x,target.z), accel*delta)
	player.velocity.x = planar.x
	player.velocity.z = planar.y
	if player.is_on_floor():
		grace = .09
	else:
		grace = maxf(0, grace-delta)
		player.velocity.y -= GRAVITY*delta
	if jump_buffer > 0 and grace > 0:
		player.velocity.y = JUMP_SPEED
		grace = 0
		jump_buffer = 0
	jump_buffer = maxf(0, jump_buffer-delta)
	player.move_and_slide()
	var p := player.position
	if has_node("RiverAndBridge") and p.y < -.85 and absf(p.z-river_center(p.x)) < 29:
		enter_water()
		return
	elif p.y < -15.0:
		reset_player()
	clamp_to_world_bounds(delta)
	orbit.update(player,camera,delta)
	if model:
		model.visible = orbit.distance > .68
		model.update_motion(player.velocity,player.is_on_floor(),delta,axis,orbit.yaw)
		controls.sitting = model.sitting
	controls.update_status("Map boundary" if boundary_notice > 0.0 else area_name(),orbit.yaw)

@onready var bike := get_node_or_null("EnvironmentMeshes/ApacheBike") as Node3D
var motor: Motorcycle
var parked: StaticBody3D
var riding := false
var swimming := false
var speed: float:
	get: return motor.speed if motor else 0.0
var heading: float:
	get: return motor.heading if motor else PI
var stroke := 0.0
var ripples: Array[MeshInstance3D] = []

func setup_bike():
	if not bike: return
	motor = Motorcycle.new(player,bike)
	parked = $ParkedBikeCollision
	parked.reparent(bike)
	parked.position = Vector3(0,.62,0)
	parked.rotation.y = PI/2
	for i in 3:
		var ring := MeshInstance3D.new()
		var torus := TorusMesh.new()
		torus.outer_radius = 1
		torus.inner_radius = .967
		torus.rings = 32
		torus.ring_segments = 5
		ring.mesh = torus
		var mat := StandardMaterial3D.new()
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ring.material_override = mat
		ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(ring)
		ring.hide()
		ripples.append(ring)

func stop_special():
	if riding:
		parked.collision_layer = 1
		motor.stop()
		model.leave_bike()
		controls.clear_input()
	riding = false
	swimming = false
	orbit.pivot_height = 1.26
	jump_buffer = 0
	_sync_bike_hud()
	grace = 0
	player.velocity = Vector3.ZERO
	player.floor_snap_length = .36
	controls.mode = ""
	controls.sprint = false
	controls.queue_redraw()
	for ring in ripples: ring.hide()
	if model:
		model.position = Vector3.ZERO
		model.rotation = Vector3(0,model.rotation.y,0)
		model.clear_actions()

func toggle_bike():
	if swimming or not parked or not player.is_on_floor(): return
	if riding:
		if absf(speed) > 1.0:
			motor.braking = true
			return
		for side in [1,-1]:
			var offset: Vector3 = Vector3.RIGHT.rotated(Vector3.UP,heading)*side*1.05
			if not player.test_move(player.global_transform.translated(Vector3.UP*.15),offset):
				player.position += offset + Vector3.UP*.15
				stop_special()
				return
		return
	if player.position.y < -.1 and absf(player.position.z-river_center(player.position.x)) < 29: return
	stop_special()
	parked.collision_layer = 0
	riding = true
	# Face along the lane on the default home start, clear of the house wall.
	if player.position.distance_to(SPAWN) < 1.3 and absf(orbit.yaw) < .25:
		orbit.yaw = -1.34
	motor.start(orbit.yaw+PI)
	controls.mode = "bike"
	controls.sitting = false
	orbit.zoom = maxf(orbit.zoom,4.6)
	orbit.pivot_height = 1.08
	pose_rider()
	_sync_bike_hud()
	if bike_hud and bike_hud.visible:
		bike_hud.sync(motor, area_name(), controls.running(), 0.0)

func _sync_bike_hud() -> void:
	if bike_hud == null: return
	var active := riding and not menu_open and not overview_mode and controls.view.is_empty()
	bike_hud.visible = active
	if not active:
		bike_hud.clear_holds()
		controls.bike_axis = Vector2.ZERO
		controls.bike_brake = false
		if motor: motor.set_horn(false)

func on_bike_hud_action(action: String) -> void:
	match action:
		"turn_l":
			if motor: motor.set_indicator(-1 if motor.indicator != -1 else 0)
		"turn_r":
			if motor: motor.set_indicator(1 if motor.indicator != 1 else 0)
		"beam":
			if motor: motor.set_beam((motor.beam_level + 1) % 3)
		"stand":
			if motor: motor.toggle_stand()
		"sport":
			controls.sprint = not controls.sprint
		"bike":
			if riding and absf(speed) > 1.0:
				if bike_hud: bike_hud.show_park_hint()
			on_command("bike")
		_:
			on_command(action)

func pose_rider():
	model.global_transform = bike.global_transform * Transform3D(Basis.IDENTITY,model.RIDER_OFFSET)
	model.ride_pose(motor.fork.transform,motor.tuck,motor.foot_down)
	model.visible = orbit.distance > .68

func drive(axis: Vector2,dt: float):
	var prev := heading
	var braking_input := Input.is_key_pressed(KEY_SPACE) or controls.fingers.values().has("brake") or controls.bike_brake
	motor.update(axis,controls.running(),braking_input,dt)
	var p := player.position
	if p.y < -.35 and absf(p.z-river_center(p.x)) < 29:
		bike.position = Vector3(8.9,.035,6.65)
		bike.rotation = Vector3(0,deg_to_rad(60),0)
		stop_special()
		return
	if p.y < -15.0:
		reset_player()
		return
	clamp_to_world_bounds(dt)
	motor.camera_delay = maxf(0,motor.camera_delay-dt)
	orbit.yaw += angle_difference(prev,heading)
	if motor.camera_delay == 0 and absf(speed) > 1:
		orbit.yaw = lerp_angle(orbit.yaw,heading-PI,1-exp(-3.4*dt))
	orbit.update(player,camera,dt)
	pose_rider()
	var status := "Bike  %d km/h" % roundi(absf(speed)*3.6)
	if boundary_notice > 0.0: status = "Map boundary"
	elif motor.blocked: status = "Turn / Reverse"
	elif speed < -.05: status = "R  %d km/h" % roundi(absf(speed)*3.6)
	controls.update_status(status,orbit.yaw)
	if bike_hud and bike_hud.visible:
		var place := "Map boundary" if boundary_notice > 0.0 else area_name()
		bike_hud.sync(motor, place, controls.running(), dt)

func enter_water():
	stop_special()
	swimming = true
	player.floor_snap_length = 0
	controls.mode = "swim"
	controls.sitting = false
	stroke = 0

func swim(direction: Vector3,dt: float):
	stroke += dt
	var p := player.position
	var current := Vector3(.52,0,.52*(river_center(p.x+1)-river_center(p.x)))
	var wish := direction*(3.8 if controls.running() else 2.25) + current
	wish.y = clampf((-.98-p.y)*9,-2,4)
	player.velocity = player.velocity.move_toward(wish,dt*12)
	player.move_and_slide()
	clamp_to_world_bounds(dt)
	p = player.position
	if p.y > -.7 or absf(p.z-river_center(p.x))>29:
		stop_special()
		return
	if direction.length()>.1:
		model.rotation.y = lerp_angle(model.rotation.y,atan2(direction.x,direction.z),1-exp(-9*dt))
	model.special_pose("swim",.58+direction.length()*(1.0 if controls.running() else .54))
	model.position.y = -.18 + .032*sin(stroke*6)
	model.visible = true
	for i in ripples.size():
		var ring := ripples[i]
		var t := fmod(stroke+i*.5,1.5)/1.5
		if not ring.visible or t < .025:
			ring.position = Vector3(p.x,.021,p.z)
			ring.show()
		ring.scale = Vector3.ONE*(.28+t*1.35)
		ring.material_override.albedo_color = Color(.76,.98,1,.58*(1-t))
	orbit.pitch = minf(orbit.pitch,0)
	orbit.update(player,camera,dt)
	controls.update_status("Map boundary" if boundary_notice > 0.0 else "Swimming",orbit.yaw)
