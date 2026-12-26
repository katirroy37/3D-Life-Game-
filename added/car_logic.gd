extends Node3D
## ============================================================
##  CAR LOGIC  (dono cars ke liye shared controller)
##  ------------------------------------------------------------
##  Silver Car (VANTA E01) -> model_forward_z =  1.0  (+Z nose)
##  Blue Car   (EV)        -> model_forward_z = -1.0  (-Z nose)
##
##  Controls (PC):
##    F        car me baitho / bahar niklo   (E bike ke liye hai)
##    W / Up   accelerate (aage)
##    S / Down reverse
##    A / D    steer (left / right)
##    Space    brake
##    Shift    sport boost
##    L        headlights (OFF / LO / HI)
##    H        horn
##    Mouse    camera orbit  |  Wheel: zoom
##
##  Mobile:
##    Dedicated CarHUD (multi-touch steer, gas, rev, brake, horn, lights, mode, exit)
##    Open screen drag = camera orbit
## ============================================================

const CarHUD = preload("res://ui/car_hud.gd")

@export var car_display_name := "Car"
@export var model_forward_z := 1.0 # +1.0 when mesh nose faces +Z, -1.0 when mesh nose faces -Z
@export var accent_color := Color("38bdf8")
@export var max_speed := 28.0 # ~100 km/h (ECO)
@export var max_speed_sport := 38.0 # ~137 km/h (SPORT / Shift)

const ENTER_KEY := KEY_F
const ENTER_RANGE := 3.8
const WHEELBASE := 2.85
const MAX_REVERSE := 10.0
const GRAVITY := 20.0

var game = null
var _car_body: StaticBody3D = null
var _car_shape: CollisionShape3D = null
var _button: Button = null
var _hud: Control = null

var driving := false
var speed := 0.0 # m/s, negative = reverse
var heading := 0.0 # travel yaw (rad); forward = (sin(heading), 0, cos(heading))
var steer := 0.0 # -1 (left) .. +1 (right)
var vy := 0.0
var _pitch_visual := 0.0
var _roll_visual := 0.0
var _travel := 0.0
var _battery := 98.0
var _sport_toggle := false
var _beam_level := 0
var _camera_delay := 0.0
var _braking := false
var _last_throttle := 0.0
var _prev_floor_shape: Shape3D = null
var _drive_shape := CapsuleShape3D.new()
var _ray := PhysicsRayQueryParameters3D.new()
var _spawn_pos := Vector3.ZERO
var _spawn_rot_y := 0.0

# Procedural EV audio, door animation & lighting
var _hum: AudioStreamPlayer
var _horn: AudioStreamPlayer
var _door_sfx: AudioStreamPlayer
var _headlight_l: SpotLight3D
var _headlight_r: SpotLight3D
var _front_steer_pivots: Array[Node3D] = []
var _wheel_spin_pivots: Array[Dictionary] = [] # {node: Node3D, radius: float}
var _driver_door: Node3D = null
var _car_steering_wheel: Node3D = null
var _door_angle := 0.0 # current door open angle (0 = closed, 1.0 = fully open ~58 deg)
var _door_target := 0.0
var _door_close_delay := 0.0
var _boarding := false
var _board_timer := 0.0
var _board_start_pos := Vector3.ZERO
var _saved_model_xf := Transform3D.IDENTITY
var _has_saved_model_xf := false
var _seat_local_pos := Vector3.ZERO
var _door_stand_local := Vector3.ZERO
var _driver_scale := 0.78

const DOOR_OPEN_RAD := 1.02 # ~58 deg outward swing
const BOARD_DURATION := 0.85

func _ready() -> void:
	_spawn_pos = global_position
	_spawn_rot_y = rotation.y
	_drive_shape.height = 1.72
	_drive_shape.radius = 0.55

	_car_body = get_node_or_null("CarCollision") as StaticBody3D
	if _car_body:
		_car_shape = _car_body.get_node_or_null("CollisionShape3D") as CollisionShape3D

	_setup_wheels()
	_setup_door_and_seat()
	_setup_lights()
	_setup_audio()

func _physics_process(delta: float) -> void:
	_acquire_game()
	if game == null:
		return
	_update_door_anim(delta)
	if _boarding:
		_step_boarding(delta)
	elif driving:
		_drive(delta)
	else:
		_nearby_ui()

func _input(event: InputEvent) -> void:
	if game == null:
		return
	if driving:
		if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			game.rotate_view(event.relative * 0.0025)
			_camera_delay = 1.25
		elif event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				game.orbit.change_zoom(-0.55)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				game.orbit.change_zoom(0.55)
		elif event is InputEventKey and not event.echo:
			var k: int = event.physical_keycode if event.physical_keycode else event.keycode
			if k == KEY_H:
				_set_horn(event.pressed)
				get_viewport().set_input_as_handled()
			elif event.pressed and k == KEY_L:
				_cycle_lights()
				get_viewport().set_input_as_handled()
			elif event.pressed and k == ENTER_KEY:
				_try_toggle()
				get_viewport().set_input_as_handled()
			elif event.pressed and (k == KEY_ESCAPE or k == KEY_TAB):
				if game.has_method("set_menu_mode") and game.start_in_menu:
					game.menu_requested.emit()
				else:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
	else:
		if event is InputEventScreenTouch and event.pressed and not event.canceled:
			if _button and _button.visible and _button.get_global_rect().grow(12.0).has_point(event.position):
				_enter_car()
				get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and not event.echo:
			var key: int = event.physical_keycode if event.physical_keycode else event.keycode
			if key == ENTER_KEY and _can_enter():
				_enter_car()
				get_viewport().set_input_as_handled()

func _on_button_pressed() -> void:
	_try_toggle()

func _on_hud_action(action: String) -> void:
	match action:
		"exit":
			_try_toggle()
		"beam":
			_cycle_lights()
		"mode":
			_sport_toggle = not _sport_toggle
		"closer":
			if game: game.orbit.change_zoom(-0.7)
		"farther":
			if game: game.orbit.change_zoom(0.7)

func _on_hud_look(offset: Vector2) -> void:
	if game and driving:
		game.rotate_view(offset)
		_camera_delay = 1.25

# --- setup helpers ---

func _acquire_game() -> void:
	if game != null:
		return
	var n: Node = self
	while n != null:
		if n.has_node("Player") and n.has_method("teleport"):
			game = n
			break
		n = n.get_parent()
	if game != null:
		_ensure_ui()

func _ensure_ui() -> void:
	if game == null:
		return
	var hud_layer: Node = game.get_node_or_null("HUD")
	if hud_layer == null:
		return

	if _button == null:
		_button = Button.new()
		_button.name = "CarEnterBtn_" + name
		_button.custom_minimum_size = Vector2(268, 58)
		_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_button.offset_left = -134
		_button.offset_right = 134
		_button.offset_top = -156
		_button.offset_bottom = -98
		_button.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.043, 0.067, 0.114, 0.92)
		sb.border_color = accent_color
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(14)
		var sb_p := sb.duplicate() as StyleBoxFlat
		sb_p.bg_color = Color(0.09, 0.15, 0.24, 0.96)
		_button.add_theme_stylebox_override("normal", sb)
		_button.add_theme_stylebox_override("hover", sb_p)
		_button.add_theme_stylebox_override("pressed", sb_p)
		_button.add_theme_font_size_override("font_size", 16)
		_button.add_theme_color_override("font_color", Color("f8fafc"))
		_button.visible = false
		_button.pressed.connect(_on_button_pressed)
		hud_layer.add_child(_button)

	if _hud == null:
		_hud = CarHUD.new()
		_hud.name = "CarHUD_" + name
		_hud.visible = false
		_hud.configure(car_display_name.to_upper(), accent_color)
		_hud.action_pressed.connect(_on_hud_action)
		_hud.look_drag.connect(_on_hud_look)
		hud_layer.add_child(_hud)

func _setup_wheels() -> void:
	# Group wheel meshes around their own pivot so steering & spinning look clean on both GLBs.
	var model_root: Node3D = null
	for ch in get_children():
		if ch != _car_body and ch is Node3D:
			model_root = ch
			break
	if model_root == null:
		return

	var silver_groups := [
		{"tag": "FL", "steer": true, "radius": 0.355, "spin": ["LOD0_Wheel_FL_Tire", "LOD0_Wheel_FL_Rim", "LOD0_Wheel_FL_Disc"], "fixed": ["LOD0_Wheel_FL_Caliper"]},
		{"tag": "FR", "steer": true, "radius": 0.355, "spin": ["LOD0_Wheel_FR_Tire", "LOD0_Wheel_FR_Rim", "LOD0_Wheel_FR_Disc"], "fixed": ["LOD0_Wheel_FR_Caliper"]},
		{"tag": "RL", "steer": false, "radius": 0.375, "spin": ["LOD0_Wheel_RL_Tire", "LOD0_Wheel_RL_Rim", "LOD0_Wheel_RL_Disc"], "fixed": ["LOD0_Wheel_RL_Caliper"]},
		{"tag": "RR", "steer": false, "radius": 0.375, "spin": ["LOD0_Wheel_RR_Tire", "LOD0_Wheel_RR_Rim", "LOD0_Wheel_RR_Disc"], "fixed": ["LOD0_Wheel_RR_Caliper"]},
	]
	var blue_groups := [
		{"tag": "FL", "steer": true, "radius": 0.345, "spin": ["Wheel_FL"], "fixed": ["Caliper_Wheel_FL"]},
		{"tag": "FR", "steer": true, "radius": 0.345, "spin": ["Wheel_FR"], "fixed": ["Caliper_Wheel_FR"]},
		{"tag": "RL", "steer": false, "radius": 0.360, "spin": ["Wheel_RL"], "fixed": ["Caliper_Wheel_RL"]},
		{"tag": "RR", "steer": false, "radius": 0.360, "spin": ["Wheel_RR"], "fixed": ["Caliper_Wheel_RR"]},
	]
	var groups := silver_groups if model_root.get_node_or_null("LOD0_Wheel_FL_Tire") != null else blue_groups
	for g in groups:
		var first_name: String = g["spin"][0]
		var first_node := model_root.get_node_or_null(first_name) as Node3D
		if first_node == null:
			continue
		var pivot_pos := first_node.position
		var steer_pivot := Node3D.new()
		steer_pivot.name = "WheelSteer_" + str(g["tag"])
		steer_pivot.position = pivot_pos
		model_root.add_child(steer_pivot)

		var spin_pivot := Node3D.new()
		spin_pivot.name = "WheelSpin_" + str(g["tag"])
		steer_pivot.add_child(spin_pivot)

		for m_name: String in g["spin"]:
			var mn := model_root.get_node_or_null(m_name) as Node3D
			if mn:
				var rel := mn.position - pivot_pos
				model_root.remove_child(mn)
				mn.position = rel
				spin_pivot.add_child(mn)
		for f_name: String in g["fixed"]:
			var fn := model_root.get_node_or_null(f_name) as Node3D
			if fn:
				var rel := fn.position - pivot_pos
				model_root.remove_child(fn)
				fn.position = rel
				steer_pivot.add_child(fn)

		if bool(g["steer"]):
			_front_steer_pivots.append(steer_pivot)
		_wheel_spin_pivots.append({"node": spin_pivot, "radius": float(g["radius"])})

func _setup_door_and_seat() -> void:
	_driver_door = find_child("DriverDoorPivot", true, false) as Node3D
	_car_steering_wheel = find_child("SteeringWheelPivot", true, false) as Node3D
	if model_forward_z >= 0.0:
		# Silver Car (VANTA E01): +Z nose, driver on +X side
		_seat_local_pos = Vector3(0.37, 0.00, -0.20)
		_door_stand_local = Vector3(1.48, 0.0, -0.15)
		_driver_scale = 0.68
	else:
		# Blue Car (EV): -Z nose, driver on -X side
		_seat_local_pos = Vector3(-0.33, 0.08, 0.15)
		_door_stand_local = Vector3(-1.48, 0.0, 0.15)
		_driver_scale = 0.70

func _play_door_sfx(pitch: float = 1.0, vol: float = 0.0) -> void:
	if _door_sfx and _door_sfx.stream:
		_door_sfx.pitch_scale = pitch
		_door_sfx.volume_db = vol
		_door_sfx.play()

func _update_door_anim(delta: float) -> void:
	if _driver_door == null:
		return
	if _door_close_delay > 0.0:
		_door_close_delay -= delta
		if _door_close_delay <= 0.0:
			_door_target = 0.0
	var prev := _door_angle
	_door_angle = move_toward(_door_angle, _door_target, 3.4 * delta)
	# Smooth ease-in-out curve for realistic heavy car door swing
	var eased := _door_angle * _door_angle * (3.0 - 2.0 * _door_angle)
	_driver_door.rotation.y = -eased * DOOR_OPEN_RAD
	# Play solid door thud right as door latches shut
	if prev > 0.06 and _door_angle <= 0.06 and _door_target <= 0.0:
		_play_door_sfx(0.95, 1.0)

func _sync_car_driver_seat() -> void:
	if game == null or game.model == null or _driver_door == null:
		return
	# Boy model rest pose faces +Z. If car faces +Z, local yaw=0; if car faces -Z, local yaw=PI.
	# Slight -0.16 rad bucket-seat recline keeps head comfortably inside the sports-car cabin.
	var yaw_local := 0.0 if model_forward_z >= 0.0 else PI
	var seat_basis := global_transform.basis * Basis(Vector3.UP, yaw_local) * Basis(Vector3.RIGHT, -0.16) * Basis.from_scale(Vector3.ONE * _driver_scale)
	var seat_pos := global_transform * _seat_local_pos
	game.model.global_transform = Transform3D(seat_basis, seat_pos)
	game.model.visible = true

func _setup_lights() -> void:
	var z_front := 2.15 * model_forward_z
	var yaw_deg := 180.0 if model_forward_z > 0.0 else 0.0
	for side_i in [-1.0, 1.0]:
		var spot := SpotLight3D.new()
		spot.name = "Headlight_" + ("L" if side_i > 0 else "R")
		spot.light_color = Color("eef7ff")
		spot.position = Vector3(side_i * 0.68, 0.62, z_front)
		spot.rotation_degrees = Vector3(-10.0, yaw_deg, 0.0)
		spot.spot_range = 34.0
		spot.spot_angle = 36.0
		spot.light_energy = 0.0
		spot.visible = false
		add_child(spot)
		if side_i > 0:
			_headlight_l = spot
		else:
			_headlight_r = spot

const EV_HUM_WAV: AudioStreamWAV = preload("res://environment/assets/p2/car_ev_hum.res")
const CAR_HORN_WAV: AudioStreamWAV = preload("res://environment/assets/p2/car_horn.res")
const DOOR_CLOSE_WAV: AudioStreamWAV = preload("res://environment/assets/p2/car_door_close.res")

func _setup_audio() -> void:
	_hum = AudioStreamPlayer.new()
	_hum.name = "EVHum"
	_hum.stream = EV_HUM_WAV
	_hum.volume_db = -14.0
	_hum.pitch_scale = 0.7
	add_child(_hum)

	_horn = AudioStreamPlayer.new()
	_horn.name = "CarHorn"
	_horn.stream = CAR_HORN_WAV
	_horn.volume_db = 0.0
	add_child(_horn)

	_door_sfx = AudioStreamPlayer.new()
	_door_sfx.name = "CarDoorSFX"
	_door_sfx.stream = DOOR_CLOSE_WAV
	_door_sfx.volume_db = 0.5
	add_child(_door_sfx)

func _cycle_lights() -> void:
	_beam_level = (_beam_level + 1) % 3
	var on := _beam_level > 0
	var energy := 3.2 if _beam_level == 1 else (6.0 if _beam_level == 2 else 0.0)
	var rng := 32.0 if _beam_level == 1 else 58.0
	var ang := 36.0 if _beam_level == 1 else 46.0
	for s: SpotLight3D in [_headlight_l, _headlight_r]:
		if s:
			s.visible = on
			s.light_energy = energy
			s.spot_range = rng
			s.spot_angle = ang

func _set_horn(on: bool) -> void:
	if _horn == null:
		return
	if on and not _horn.playing:
		_horn.play()
	elif not on and _horn.playing:
		_horn.stop()

func _set_collision_enabled(enabled: bool) -> void:
	if _car_body:
		_car_body.collision_layer = 1 if enabled else 0
	if _car_shape:
		_car_shape.disabled = not enabled

func _flat_distance(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()

func _can_enter() -> bool:
	if game == null or game.menu_open or game.riding or game.swimming or _boarding:
		return false
	if game.has_meta("active_car") and game.get_meta("active_car") != null:
		return false
	if not game.player.is_on_floor():
		return false
	return _flat_distance(game.player.global_position, global_position) < ENTER_RANGE

func _try_toggle() -> void:
	if _boarding:
		return
	if driving:
		if absf(speed) > 1.5:
			if _hud:
				var is_touch: bool = game != null and game.controls != null and game.controls.touch_mode
				_hud.show_park_hint("Slow down to exit" if is_touch else "Slow down to exit (F)")
			return
		_exit_car()
	else:
		_enter_car()

func _enter_car() -> void:
	if not _can_enter():
		return
	if game.overview_mode and game.has_method("return_to_player"):
		game.return_to_player()

	# If car has a rigged DriverDoorPivot, run the smooth Door Open -> Sit -> Door Close animation!
	if _driver_door != null:
		_start_boarding()
		return
	_finish_enter_car()

func _start_boarding() -> void:
	_boarding = true
	_board_timer = 0.0
	_door_close_delay = 0.0
	_door_target = 1.0
	_play_door_sfx(1.35, -2.5) # crisp latch open click
	heading = rotation.y if model_forward_z >= 0.0 else rotation.y + PI

	game.set_meta("active_car", self)
	if game.has_meta("nearby_car") and game.get_meta("nearby_car") == self:
		game.remove_meta("nearby_car")
	if _button:
		_button.visible = false
	_set_collision_enabled(false)

	var player: CharacterBody3D = game.player
	_board_start_pos = player.global_position
	if game.model:
		_saved_model_xf = game.model.transform
		_has_saved_model_xf = true
		game.model.visible = true
		if game.model.has_method("special_pose"):
			game.model.special_pose("walk", 1.2)
	game.set_physics_process(false)
	game.controls.clear_input()
	game.controls.mode = "car"
	game.controls.set_process_input(false)
	game.controls.queue_redraw()
	game.orbit.zoom = maxf(game.orbit.zoom, 5.6)

func _step_boarding(delta: float) -> void:
	_board_timer += delta
	var t := clampf(_board_timer / BOARD_DURATION, 0.0, 1.0)
	var stand_world := global_transform * _door_stand_local
	var seat_world := global_transform * _seat_local_pos
	var yaw_local := 0.0 if model_forward_z >= 0.0 else PI
	var seat_basis := global_transform.basis * Basis(Vector3.UP, yaw_local) * Basis(Vector3.RIGHT, -0.16) * Basis.from_scale(Vector3.ONE * _driver_scale)

	if t < 0.38:
		# Phase 1: Door opens while Boy steps to the open door threshold
		var p := smoothstep(0.0, 0.38, t)
		var pos := _board_start_pos.lerp(stand_world, p)
		game.player.global_position = pos
		if game.model:
			var to_seat := seat_world - pos
			to_seat.y = 0.0
			var face_yaw := atan2(to_seat.x, to_seat.z) if to_seat.length_squared() > 0.01 else heading
			game.model.global_transform = Transform3D(Basis(Vector3.UP, face_yaw), pos)
	elif t < 0.68:
		# Phase 2: Boy slides into driver seat and takes sit pose
		var p := smoothstep(0.38, 0.68, t)
		if game.model:
			if game.model.has_method("special_pose"):
				game.model.special_pose("sit", 1.0)
			var cur_pos := stand_world.lerp(seat_world, p)
			var cur_scale := lerpf(1.0, _driver_scale, p)
			var cur_recline := lerpf(0.0, -0.16, p)
			var target_basis := global_transform.basis * Basis(Vector3.UP, yaw_local) * Basis(Vector3.RIGHT, cur_recline) * Basis.from_scale(Vector3.ONE * cur_scale)
			game.model.global_transform = Transform3D(target_basis, cur_pos)
	else:
		# Phase 3: Boy seated, driver door swings smoothly shut!
		_door_target = 0.0
		if game.model:
			game.model.global_transform = Transform3D(seat_basis, seat_world)

	game.orbit.yaw = lerp_angle(game.orbit.yaw, heading - PI, 1.0 - exp(-4.0 * delta))
	game.orbit.update(game.player, game.camera, delta)

	if _board_timer >= BOARD_DURATION:
		_boarding = false
		_finish_enter_car()

func _finish_enter_car() -> void:
	if "control_session" in game and game.control_session != null:
		if not game.control_session.request_enter(StringName(name), self, game):
			return
	else:
		game.set_meta("active_car", self)
	driving = true
	speed = 0.0
	steer = 0.0
	vy = 0.0
	_pitch_visual = 0.0
	_roll_visual = 0.0
	_camera_delay = 0.0
	_sport_toggle = false
	_braking = false
	# Align travel heading to the car mesh's actual facing direction (handles -Z Blue EV vs +Z Silver).
	heading = rotation.y if model_forward_z >= 0.0 else rotation.y + PI
	if game.has_meta("nearby_car") and game.get_meta("nearby_car") == self:
		game.remove_meta("nearby_car")

	_set_collision_enabled(false)

	var player: CharacterBody3D = game.player
	var col := player.get_node_or_null("Body") as CollisionShape3D
	if col:
		_prev_floor_shape = col.shape
		col.shape = _drive_shape
	player.velocity = Vector3.ZERO
	player.floor_snap_length = 0.45
	player.floor_block_on_wall = false
	player.wall_min_slide_angle = 0.0
	player.max_slides = 8
	player.global_position = Vector3(global_position.x, global_position.y + 0.08, global_position.z)
	player.rotation.y = 0.0
	if _car_body:
		player.add_collision_exception_with(_car_body)

	# Pause walk/bike loop; car_logic drives player + camera now.
	game.set_physics_process(false)
	game.controls.clear_input()
	game.controls.mode = "car"
	game.controls.set_process_input(false)
	game.controls.queue_redraw()
	game.orbit.yaw = heading - PI
	game.orbit.zoom = maxf(game.orbit.zoom, 6.2)
	game.orbit.pivot_height = 1.20
	player.reset_physics_interpolation()
	reset_physics_interpolation()
	if game.model:
		if _driver_door != null:
			if not _has_saved_model_xf:
				_saved_model_xf = game.model.transform
				_has_saved_model_xf = true
			if game.model.has_method("special_pose"):
				game.model.special_pose("sit", 1.0)
			_sync_car_driver_seat()
		else:
			game.model.visible = false
	if _button:
		_button.visible = false
	if _hud:
		_hud.clear_holds()
		_hud.visible = true
		_hud.sync(_build_hud_state(), 0.0)
	if _hum:
		_hum.volume_db = -13.0
		_hum.pitch_scale = 0.72
		_hum.play()

func _exit_car() -> void:
	if not driving and not _boarding:
		return
	_boarding = false
	driving = false
	_set_horn(false)
	if _hum:
		_hum.stop()

	var player: CharacterBody3D = game.player
	var col := player.get_node_or_null("Body") as CollisionShape3D
	if col and _prev_floor_shape != null:
		col.shape = _prev_floor_shape
	player.floor_snap_length = 0.36
	player.floor_block_on_wall = true
	player.wall_min_slide_angle = deg_to_rad(15.0)
	player.max_slides = 6

	# If car has a driver door, open it smoothly, place Boy beside the open door, then auto-close!
	var placed := false
	if _driver_door != null:
		_door_target = 1.0
		_door_close_delay = 0.45
		_play_door_sfx(1.35, -2.5)
		var stand_world := global_transform * _door_stand_local
		var off := stand_world - player.global_position
		off.y = 0.0
		if not player.test_move(player.global_transform.translated(Vector3.UP * 0.25), off):
			player.global_position = Vector3(stand_world.x, global_position.y + 0.12, stand_world.z)
			placed = true

	if not placed:
		var right_dir := Vector3.RIGHT.rotated(Vector3.UP, heading)
		var fwd_dir := Vector3(sin(heading), 0.0, cos(heading))
		var offsets := [right_dir * 2.1, -right_dir * 2.1, -fwd_dir * 3.1, fwd_dir * 3.1]
		for off: Vector3 in offsets:
			var test_from := player.global_transform.translated(Vector3.UP * 0.25)
			if not player.test_move(test_from, off):
				player.global_position = Vector3(global_position.x + off.x, global_position.y + 0.20, global_position.z + off.z)
				placed = true
				break
		if not placed:
			player.global_position = Vector3(global_position.x + right_dir.x * 2.2, global_position.y + 0.35, global_position.z + right_dir.z * 2.2)

	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	if _car_body:
		player.remove_collision_exception_with(_car_body)
	_set_collision_enabled(true)

	if "control_session" in game and game.control_session != null:
		game.control_session.request_exit(StringName(name), game)
	elif game.has_meta("active_car") and game.get_meta("active_car") == self:
		game.remove_meta("active_car")

	speed = 0.0
	steer = 0.0
	vy = 0.0
	_braking = false
	_sport_toggle = false
	rotation.x = 0.0
	rotation.z = 0.0

	if game.model:
		if _has_saved_model_xf:
			game.model.transform = _saved_model_xf
			_has_saved_model_xf = false
		game.model.visible = true
		if game.model.has_method("special_pose"):
			game.model.special_pose("idle", 1.0)
	if _hud:
		_hud.clear_holds()
		_hud.visible = false
	game.orbit.pivot_height = 1.26
	player.reset_physics_interpolation()
	game.controls.mode = ""
	game.controls.set_process_input(true)
	game.controls.queue_redraw()
	game.set_physics_process(true)
	_nearby_ui()

func _reset_to_spawn() -> void:
	_exit_car()
	global_position = _spawn_pos
	rotation = Vector3(0.0, _spawn_rot_y, 0.0)
	reset_physics_interpolation()
	_pitch_visual = 0.0
	_roll_visual = 0.0

func _drive(delta: float) -> void:
	var player: CharacterBody3D = game.player
	if game.menu_open:
		_exit_car()
		return
	if player.global_position.distance_to(global_position) > 6.0:
		_exit_car()
		return
	if game.overview_mode and game.has_method("return_to_player"):
		game.return_to_player()

	var kb_fwd := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var kb_rev := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var kb_left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var kb_right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var kb_brake := Input.is_physical_key_pressed(KEY_SPACE)
	var kb_sport := Input.is_key_pressed(KEY_SHIFT)
	var kb_horn := Input.is_physical_key_pressed(KEY_H)

	var hud_thr: float = _hud.get_throttle() if _hud else 0.0
	var hud_str: float = _hud.get_steer() if _hud else 0.0
	var hud_brk: bool = _hud.brake_held if _hud else false
	var hud_horn: bool = _hud.horn_held if _hud else false

	var throttle := clampf((1.0 if kb_fwd else 0.0) - (1.0 if kb_rev else 0.0) + hud_thr, -1.0, 1.0)
	var steer_in := clampf((1.0 if kb_right else 0.0) - (1.0 if kb_left else 0.0) + hud_str, -1.0, 1.0)
	var brake_in := kb_brake or hud_brk
	var sport_in := kb_sport or _sport_toggle
	_braking = brake_in
	_last_throttle = throttle
	_set_horn(kb_horn or hud_horn)

	steer = lerpf(steer, steer_in, 1.0 - exp(-11.0 * delta))
	var top_fwd := max_speed_sport if sport_in else max_speed
	var target_spd := 0.0
	if not brake_in:
		if throttle > 0.05:
			target_spd = top_fwd * throttle
		elif throttle < -0.05:
			target_spd = MAX_REVERSE * throttle

	var opposing := (throttle > 0.05 and speed < -0.2) or (throttle < -0.05 and speed > 0.2)
	var accel := 32.0 if brake_in else (22.0 if opposing else ((15.5 if sport_in else 11.5) if absf(throttle) > 0.05 else 6.0))
	speed = move_toward(speed, target_spd, accel * delta)

	# Correct right-handed Godot yaw steering: +heading turns LEFT (+Z -> +X), -heading turns RIGHT (+Z -> -X).
	var speed_frac := clampf(absf(speed) / max_speed, 0.0, 1.0)
	var steer_angle := -steer * lerpf(0.56, 0.14, speed_frac)
	if absf(speed) > 0.06:
		heading += speed * tan(steer_angle) / WHEELBASE * delta

	var forward := Vector3(sin(heading), 0.0, cos(heading))
	var prev_pos := player.global_position
	var was_on_floor := player.is_on_floor()

	player.velocity.x = forward.x * speed
	player.velocity.z = forward.z * speed
	if was_on_floor:
		vy = -2.0 # keeps car firmly planted on slopes and ramps
	else:
		vy = clampf(vy - GRAVITY * delta, -35.0, 12.0)
	player.velocity.y = vy
	player.move_and_slide()

	# Preserve natural ramp launch velocity when leaving a ramp, capped so it never skyrockets.
	if was_on_floor and not player.is_on_floor():
		vy = clampf(player.get_real_velocity().y, -6.0, 9.5)

	# Clamp inside playable world bounds (same bounds as explore.gd).
	var px := clampf(player.global_position.x, game.WORLD_MIN_X, game.WORLD_MAX_X)
	var pz := clampf(player.global_position.z, game.WORLD_MIN_Z, game.WORLD_MAX_Z)
	if absf(px - player.global_position.x) > 0.001 or absf(pz - player.global_position.z) > 0.001:
		player.global_position = Vector3(px, player.global_position.y, pz)
		speed = 0.0

	# River / lake / canal fall safety reset
	var in_water_car: bool = game.is_in_water(player.global_position, -0.55) if game.has_method("is_in_water") else (player.global_position.y < -0.55 and absf(player.global_position.z - game.river_center(player.global_position.x)) < 29.0)
	if in_water_car:
		_reset_to_spawn()
		return
	if player.global_position.y < -15.0:
		_reset_to_spawn()
		return

	# Wall collision check (fixed for reverse too!)
	var moved_along := Vector2(player.global_position.x - prev_pos.x, player.global_position.z - prev_pos.z).dot(Vector2(forward.x, forward.z)) * (1.0 if speed >= 0.0 else -1.0)
	if absf(speed) > 0.6 and moved_along < absf(speed * delta) * 0.25 and player.is_on_wall():
		speed = 0.0

	_travel += absf(moved_along)
	if absf(speed) > 0.2:
		_battery = maxf(12.0, _battery - delta * (0.022 if sport_in else 0.011))

	# Smoothly align car pitch/roll to ground normal below front/rear/side axles.
	_update_ground_tilt(forward, delta)

	# Sync visual car holder to player capsule ground point (CarCollision is disabled while driving).
	global_position = Vector3(player.global_position.x, player.global_position.y, player.global_position.z)
	var visual_yaw := heading if model_forward_z >= 0.0 else heading + PI
	rotation = Vector3(_pitch_visual * model_forward_z, visual_yaw, _roll_visual * model_forward_z)

	# Animate wheels (steer front pivots + spin all 4).
	_update_wheels(delta)

	# EV motor hum pitch & volume follow speed.
	if _hum:
		var frac := clampf(absf(speed) / max_speed_sport, 0.0, 1.0)
		_hum.pitch_scale = lerpf(0.70, 2.05, frac)
		_hum.volume_db = lerpf(-14.0, -2.5, frac)

	# Keep chase camera smoothly behind the car even while reversing (never flip 180°).
	_camera_delay = maxf(0.0, _camera_delay - delta)
	if _camera_delay <= 0.0 and absf(speed) > 0.6:
		game.orbit.yaw = lerp_angle(game.orbit.yaw, heading - PI, 1.0 - exp(-3.8 * delta))
	game.orbit.update(player, game.camera, delta)
	if game.model:
		if _driver_door != null:
			_sync_car_driver_seat()
		else:
			game.model.visible = false
	if _hud:
		_hud.sync(_build_hud_state(sport_in), delta)

func _update_ground_tilt(forward: Vector3, delta: float) -> void:
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var excl: Array[RID] = [game.player.get_rid()]
	if _car_body:
		excl.append(_car_body.get_rid())
	_ray.exclude = excl
	_ray.collision_mask = game.player.collision_mask

	var right := Vector3.RIGHT.rotated(Vector3.UP, heading)
	var base: Vector3 = game.player.global_position + Vector3.UP * 1.1

	_ray.from = base + forward * 1.35
	_ray.to = base + forward * 1.35 + Vector3.DOWN * 2.6
	var h_f := space.intersect_ray(_ray)

	_ray.from = base - forward * 1.35
	_ray.to = base - forward * 1.35 + Vector3.DOWN * 2.6
	var h_b := space.intersect_ray(_ray)

	var target_pitch := 0.0
	if h_f and h_b:
		var dy: float = float(h_f["position"].y) - float(h_b["position"].y)
		target_pitch = clampf(-atan2(dy, 2.7), -0.45, 0.45)

	_ray.from = base + right * 0.85
	_ray.to = base + right * 0.85 + Vector3.DOWN * 2.6
	var h_r := space.intersect_ray(_ray)

	_ray.from = base - right * 0.85
	_ray.to = base - right * 0.85 + Vector3.DOWN * 2.6
	var h_l := space.intersect_ray(_ray)

	var target_roll := 0.0
	if h_r and h_l:
		var dy_r: float = float(h_r["position"].y) - float(h_l["position"].y)
		target_roll = clampf(atan2(dy_r, 1.7), -0.30, 0.30)

	var k := 1.0 - exp(-10.0 * delta)
	_pitch_visual = lerpf(_pitch_visual, target_pitch, k)
	_roll_visual = lerpf(_roll_visual, target_roll, k)

func _update_wheels(delta: float) -> void:
	for sp: Node3D in _front_steer_pivots:
		sp.rotation.y = -steer * 0.48
	if _car_steering_wheel:
		_car_steering_wheel.rotation.z = steer * 1.2 * model_forward_z
	for entry: Dictionary in _wheel_spin_pivots:
		var w: Node3D = entry["node"]
		var r: float = maxf(0.2, float(entry["radius"]))
		w.rotation.x += (speed * model_forward_z / r) * delta

func _build_hud_state(sport_on := false) -> Dictionary:
	return {
		"area": game.area_name() if game and game.has_method("area_name") else "Aangan",
		"speed": speed,
		"max_speed": max_speed_sport if sport_on else max_speed,
		"sport": sport_on or _sport_toggle,
		"braking": _braking,
		"travel": _travel,
		"battery": _battery,
		"beam_level": _beam_level,
	}

func _nearby_ui() -> void:
	if _button == null or game == null:
		return
	var near := _can_enter()
	if near:
		# If standing between both cars, only show the prompt for the closer one.
		var cur_near = game.get_meta("nearby_car") if game.has_meta("nearby_car") else null
		if cur_near != null and cur_near != self and is_instance_valid(cur_near):
			var d_self := _flat_distance(game.player.global_position, global_position)
			var d_other := _flat_distance(game.player.global_position, cur_near.global_position)
			if d_other + 0.05 < d_self:
				_button.visible = false
				return
		game.set_meta("nearby_car", self)
		_button.visible = true
		var is_touch: bool = game.controls != null and game.controls.touch_mode
		_button.text = ("DRIVE  •  %s" % car_display_name) if is_touch else ("%s  •  Drive (F)" % car_display_name)
	else:
		if game.has_meta("nearby_car") and game.get_meta("nearby_car") == self:
			game.remove_meta("nearby_car")
		_button.visible = false
