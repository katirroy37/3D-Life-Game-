extends Node3D

const OrbitCamera = preload("res://player/orbit_camera.gd")
const Controls = preload("res://controls/explore_controls.gd")
const SPAWN := Vector3(1.0, .15, 16.0)
const WALK_SPEED := 2.45
const RUN_SPEED := 6.2
const GRAVITY := 20.0
const JUMP_SPEED := 5.8

@onready var player: CharacterBody3D = $Player
@onready var camera: Camera3D = $Player/Eyes
@onready var overview: Camera3D = $Overview
@onready var model := get_node_or_null("Player/Model")
@onready var orbit := OrbitCamera.new(player)
var controls := Controls.new()
var overview_mode := false
var jump_buffer := 0.0
var grace := 0.0

func _ready() -> void:
	$HUD/Layout.hide()
	$HUD.add_child(controls)
	controls.command.connect(on_command)
	controls.look.connect(rotate_view)
	controls.zoom.connect(orbit.change_zoom)
	camera.current = true
	camera.fov = 64
	camera.position = Vector3(0,1.26,0) + Vector3.BACK.rotated(Vector3.RIGHT,orbit.pitch)*orbit.zoom
	camera.rotation.x = orbit.pitch
	if OS.has_feature("web") or OS.has_feature("mobile"):
		get_viewport().msaa_3d = Viewport.MSAA_DISABLED
		$WarmMorningSun.directional_shadow_max_distance = 38.0

func rotate_view(offset: Vector2) -> void:
	if not overview_mode: orbit.orbit(offset)

func on_command(action: String) -> void:
	match action:
		"home": reset_player()
		"bridge": go_to_bridge()
		"map": show_view("WholeMap")
		"river": show_view("RiverOverview")
		"overview": toggle_overview()
		"back": return_to_player()
		"jump":
			if not overview_mode: jump_buffer = .14
		"closer": orbit.change_zoom(-.65)
		"farther": orbit.change_zoom(.65)

func show_view(path: String) -> void:
	if not has_node(path): return
	if overview_mode and (get_node(path).current or (controls.touch_mode and path == "WholeMap")):
		return_to_player()
		return
	overview_mode = true
	jump_buffer = 0.0
	player.velocity.x = 0
	player.velocity.z = 0
	get_node(path).current = true
	controls.set_view({"WholeMap":"World map","RiverOverview":"River valley","Overview":"Village"}.get(path,path))

func return_to_player() -> void:
	overview_mode = false
	camera.current = true
	controls.set_view("")

func toggle_overview() -> void:
	if overview_mode: return_to_player()
	else: show_view("Overview")

func go_to_bridge() -> void:
	if has_meta("river_bridge_spawn"): teleport(get_meta("river_bridge_spawn"))

func reset_player() -> void:
	teleport(SPAWN)

func teleport(destination: Vector3) -> void:
	return_to_player()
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
	if overview_mode: return
	var axis := controls.move_axis()
	var direction := Vector3(axis.x,0,axis.y).rotated(Vector3.UP,orbit.yaw)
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
	if has_node("RiverAndBridge") and p.y < -.6 and absf(p.z-river_center(p.x)) < 29:
		go_to_bridge()
	elif p.y < -12 or absf(p.x) > 797 or p.z < -827 or p.z > 567:
		reset_player()
	orbit.update(player,camera,delta)
	if model:
		model.visible = orbit.distance > .68
		model.update_motion(player.velocity,player.is_on_floor(),delta)
	controls.update_status(area_name(),orbit.yaw)
