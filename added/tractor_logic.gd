extends "res://added/car_logic.gd"
## ============================================================
##  INDIAN TRACTOR LOGIC (extends car_logic.gd)
##  - Authentic 45-50 HP diesel tractor physics, tight steering,
##    strong hill torque & subtle 3-cylinder idle vibration
##  - Animates built-in GLB pivots: Wheel_FL/FR_Steer,
##    Wheel_FL/FR/RL/RR_Spin (exact front/rear tyre radii),
##    SteeringWheel_Pivot, LiftArm_L/R_Pivot, TopLink_Pivot
##  - Full 3-Point Hitch Rotavator integration:
##      G = Hitch / Detach Rotavator
##      R = Hydraulic Lift Up / Down (auto PTO till)
##      T = Manual PTO ON / OFF
##  - Open-cockpit driver: Boy sits visibly on SeatMount_Humanoid
##  - 3-gear procedural Indian diesel engine ("dug-dug-dug")
##    + deep twin-tone tractor horn
## ============================================================

const TRACTOR_WHEELBASE := 2.05
const TRACTOR_MAX_REV := 6.0
const TRACTOR_TILL_MAX_SPEED := 5.4 # ~19.5 km/h realistic field tilling gear

var _tractor_body: Node3D = null
var _steering_wheel: Node3D = null
var _seat_mount: Node3D = null
var _lift_arm_l: Node3D = null
var _lift_arm_r: Node3D = null
var _top_link: Node3D = null
var _lift_arm_l_base_x := 0.0
var _lift_arm_r_base_x := 0.0
var _top_link_base_x := 0.0

var _body_base_pos := Vector3.ZERO
var _vib_phase := 0.0
var _rpm_norm := 0.0
var _orig_model_transform := Transform3D.IDENTITY

# Attached / nearby Rotavator reference
var attached_rotavator: Node3D = null

static var _shared_diesel: AudioStreamWAV = null
static var _shared_tractor_horn: AudioStreamWAV = null

func _ready() -> void:
	car_display_name = "Indian Tractor"
	model_forward_z = -1.0 # Tractor nose faces -Z in Godot
	accent_color = Color("ef4444")
	max_speed = 11.5 # ~41 km/h normal gear
	max_speed_sport = 15.8 # ~57 km/h high road gear
	super._ready()
	_drive_shape.height = 1.90
	_drive_shape.radius = 0.65

func _ensure_ui() -> void:
	super._ensure_ui()
	if _hud:
		_hud.configure(car_display_name.to_upper(), accent_color, {
			"show_implement_bar": true,
			"energy_label": "FUEL",
			"kb_hint": "WASD Drive  •  G Hitch  •  R Till/Lift  •  T PTO  •  Space Brake  •  L Lights  •  H Horn  •  F Exit",
		})

func _setup_wheels() -> void:
	var model_root: Node3D = null
	for ch in get_children():
		if ch != _car_body and ch is Node3D:
			model_root = ch
			break
	if model_root == null:
		return

	_tractor_body = model_root.find_child("Tractor_Body", true, false) as Node3D
	if _tractor_body:
		_body_base_pos = _tractor_body.position
	_steering_wheel = model_root.find_child("SteeringWheel_Pivot", true, false) as Node3D
	_seat_mount = model_root.find_child("SeatMount_Humanoid", true, false) as Node3D

	# Rear 3-point hydraulic lift pivots
	_lift_arm_l = model_root.find_child("LiftArm_L_Pivot", true, false) as Node3D
	_lift_arm_r = model_root.find_child("LiftArm_R_Pivot", true, false) as Node3D
	_top_link = model_root.find_child("TopLink_Pivot", true, false) as Node3D
	if _lift_arm_l:
		_lift_arm_l_base_x = _lift_arm_l.rotation.x
	if _lift_arm_r:
		_lift_arm_r_base_x = _lift_arm_r.rotation.x
	if _top_link:
		_top_link_base_x = _top_link.rotation.x

	for s_name: String in ["Wheel_FL_Steer", "Wheel_FR_Steer"]:
		var sp := model_root.find_child(s_name, true, false) as Node3D
		if sp:
			_front_steer_pivots.append(sp)

	var spin_specs := [
		{"name": "Wheel_FL_Spin", "radius": 0.425},
		{"name": "Wheel_FR_Spin", "radius": 0.425},
		{"name": "Wheel_RL_Spin", "radius": 0.725},
		{"name": "Wheel_RR_Spin", "radius": 0.725},
	]
	for spec in spin_specs:
		var wn := model_root.find_child(spec["name"], true, false) as Node3D
		if wn:
			_wheel_spin_pivots.append({"node": wn, "radius": float(spec["radius"])})

func _setup_lights() -> void:
	# Warm halogen headlights mounted on front tractor grille/fenders (-Z nose)
	for side_i in [-1.0, 1.0]:
		var spot := SpotLight3D.new()
		spot.name = "Headlight_" + ("L" if side_i > 0 else "R")
		spot.light_color = Color("ffefc2")
		spot.position = Vector3(side_i * 0.56, 1.08, -1.55)
		spot.rotation_degrees = Vector3(-11.0, 0.0, 0.0)
		spot.spot_range = 36.0
		spot.spot_angle = 40.0
		spot.light_energy = 0.0
		spot.visible = false
		add_child(spot)
		if side_i > 0:
			_headlight_l = spot
		else:
			_headlight_r = spot

const TRACTOR_DIESEL_WAV: AudioStreamWAV = preload("res://environment/assets/p2/tractor_diesel.res")
const TRACTOR_HORN_WAV: AudioStreamWAV = preload("res://environment/assets/p2/tractor_horn.res")

func _setup_audio() -> void:
	_hum = AudioStreamPlayer.new()
	_hum.name = "TractorDiesel"
	_hum.stream = TRACTOR_DIESEL_WAV
	_hum.volume_db = -4.0
	_hum.pitch_scale = 0.78
	add_child(_hum)

	_horn = AudioStreamPlayer.new()
	_horn.name = "TractorHorn"
	_horn.stream = TRACTOR_HORN_WAV
	_horn.volume_db = 1.5
	add_child(_horn)

# --- Rotavator 3-Point Hitch Controls ---

func _find_nearby_rotavator() -> Node3D:
	for n in get_tree().get_nodes_in_group("rotavators"):
		if n is Node3D and n.has_method("can_attach_to") and n.can_attach_to(self):
			return n as Node3D
	return null

func toggle_hitch_rotavator() -> void:
	if attached_rotavator != null and is_instance_valid(attached_rotavator):
		if absf(speed) > 2.2:
			if _hud:
				_hud.show_park_hint("Slow down to detach Rotavator")
			return
		attached_rotavator.detach()
		attached_rotavator = null
		if _hud:
			_hud.show_park_hint("Rotavator Detached")
		return
	var cand := _find_nearby_rotavator()
	if cand != null:
		cand.attach_to(self)
		attached_rotavator = cand
		if _hud:
			_hud.show_park_hint("Rotavator Hitched! Press R / TILL to plough")
	elif _hud:
		_hud.show_park_hint("Move near Rotavator to Hitch")

func toggle_rotavator_lift() -> void:
	if attached_rotavator != null and is_instance_valid(attached_rotavator):
		attached_rotavator.toggle_lift()
		if _hud:
			_hud.show_park_hint("Hydraulic Raised (Road)" if attached_rotavator.lift_up else "Rotavator Lowered • Jotai Active!")

func toggle_rotavator_pto() -> void:
	if attached_rotavator != null and is_instance_valid(attached_rotavator):
		attached_rotavator.toggle_pto()

func _input(event: InputEvent) -> void:
	if driving and event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode if event.physical_keycode else event.keycode
		if k == KEY_G:
			toggle_hitch_rotavator()
			get_viewport().set_input_as_handled()
			return
		elif k == KEY_R:
			toggle_rotavator_lift()
			get_viewport().set_input_as_handled()
			return
		elif k == KEY_T:
			toggle_rotavator_pto()
			get_viewport().set_input_as_handled()
			return
	super._input(event)

func _on_hud_action(action: String) -> void:
	match action:
		"hitch":
			toggle_hitch_rotavator()
			return
		"lift":
			toggle_rotavator_lift()
			return
		"pto":
			toggle_rotavator_pto()
			return
	super._on_hud_action(action)

func _enter_car() -> void:
	var was_driving := driving
	if game and game.model:
		_orig_model_transform = game.model.transform
	super._enter_car()
	if not driving or was_driving:
		return
	_rpm_norm = 0.0
	_vib_phase = 0.0
	game.orbit.zoom = maxf(game.orbit.zoom, 6.2)
	game.orbit.pivot_height = 1.55
	# Seat the Boy visibly in the open tractor driver seat
	if game.model:
		game.model.visible = true
		if game.model.has_method("special_pose"):
			game.model.special_pose("sit", 1.0)
		_sync_driver_seat()
	if _hum and _hum.stream:
		_hum.pitch_scale = 0.78
		_hum.volume_db = -4.0
		if not _hum.playing:
			_hum.play()

func _exit_car() -> void:
	if not driving:
		return
	# Safely disengage PTO blades when driver steps off the tractor
	if attached_rotavator != null and is_instance_valid(attached_rotavator):
		attached_rotavator.pto_on = false
	if _tractor_body:
		_tractor_body.position = _body_base_pos
	var model_ref: Node3D = game.model if game else null
	super._exit_car()
	if model_ref:
		model_ref.transform = _orig_model_transform
		model_ref.visible = true
		if model_ref.has_method("special_pose"):
			model_ref.special_pose("idle", 1.0)

func _update_hydraulic_arms() -> void:
	var lift_f := 0.0
	if attached_rotavator != null and is_instance_valid(attached_rotavator):
		lift_f = float(attached_rotavator.get_lift_fraction())
	var eased := lift_f * lift_f * (3.0 - 2.0 * lift_f)
	# Positive local X rotation raises the +Z rear hydraulic lift arms cleanly upward!
	if _lift_arm_l:
		_lift_arm_l.rotation.x = _lift_arm_l_base_x + eased * 0.48
	if _lift_arm_r:
		_lift_arm_r.rotation.x = _lift_arm_r_base_x + eased * 0.48
	if _top_link:
		_top_link.rotation.x = _top_link_base_x + eased * 0.36

func _drive(delta: float) -> void:
	var prev_speed := speed
	super._drive(delta)
	if not driving:
		return

	# Clamp reverse speed to realistic tractor reverse gear
	if speed < -TRACTOR_MAX_REV:
		speed = -TRACTOR_MAX_REV

	# Realistic soil tilling resistance when Rotavator blades are digging into the field
	var till_load := 0.0
	if attached_rotavator != null and is_instance_valid(attached_rotavator):
		till_load = float(attached_rotavator.get_tilling_drag_factor())
		if attached_rotavator.is_ground_engaged():
			var cap := 5.8 if attached_rotavator.pto_on else 3.4 # ~21 km/h active tilling gear
			if speed > cap:
				speed = minf(cap, move_toward(speed, cap, 16.0 * delta))
			elif speed < -2.8:
				speed = maxf(-2.8, move_toward(speed, -2.8, 16.0 * delta))

	# Sync real 3-point hydraulic arms with rotavator height
	_update_hydraulic_arms()

	# Realistic 3-gear diesel RPM simulation + heavy PTO/tilling load growl
	var abs_spd := absf(speed)
	var gear_rpm := 0.0
	if abs_spd < 4.5:
		gear_rpm = abs_spd / 4.5
	elif abs_spd < 9.5:
		gear_rpm = 0.32 + (abs_spd - 4.5) / 5.0 * 0.68
	else:
		gear_rpm = 0.42 + clampf((abs_spd - 9.5) / maxf(1.0, max_speed_sport - 9.5), 0.0, 1.0) * 0.58

	var throttle_load := absf(_last_throttle)
	var pto_load := 0.28 if (attached_rotavator != null and attached_rotavator.pto_on) else 0.0
	var target_rpm := clampf(gear_rpm * 0.78 + throttle_load * 0.24 + till_load * 0.22 + pto_load, 0.0, 1.12)
	_rpm_norm = lerpf(_rpm_norm, target_rpm, 1.0 - exp(-6.5 * delta))

	if _hum and _hum.stream:
		# Idle = 0.78 (~650 RPM slow dug-dug-dug), full tilling load = 1.66 heavy diesel roar
		_hum.pitch_scale = lerpf(0.78, 1.66, clampf(_rpm_norm, 0.0, 1.05))
		_hum.volume_db = lerpf(-4.5, 2.5, clampf(_rpm_norm * 0.68 + throttle_load * 0.4 + till_load * 0.25, 0.0, 1.0))

	# Subtle 3-cylinder diesel engine vibration + extra field tilling rumble on Tractor_Body
	_vib_phase += delta * lerpf(48.0, 98.0, clampf(_rpm_norm, 0.0, 1.0))
	if _tractor_body:
		var vib_amp := lerpf(0.0045, 0.0022, clampf(abs_spd / 8.0, 0.0, 1.0)) + till_load * 0.0028
		var field_bump := sin(_travel * 3.4) * (0.008 + till_load * 0.006) * clampf(abs_spd / 5.0, 0.0, 1.0)
		_tractor_body.position = _body_base_pos + Vector3(
			sin(_vib_phase * 0.5) * vib_amp * 0.5,
			sin(_vib_phase) * vib_amp + field_bump,
			0.0
		)
	# Subtle acceleration squat / brake nose-dive feel
	var accel_g := clampf((speed - prev_speed) / maxf(delta, 0.001), -12.0, 12.0)
	_pitch_visual = clampf(_pitch_visual - accel_g * 0.0018, -0.48, 0.48)

	# Keep Boy visibly seated in the open tractor seat
	if game.model:
		game.model.visible = true
		_sync_driver_seat()

func _build_hud_state(sport_on := false) -> Dictionary:
	var st := super._build_hud_state(sport_on)
	var att := attached_rotavator != null and is_instance_valid(attached_rotavator)
	st["rotavator_attached"] = att
	st["rotavator_in_range"] = false if att else (_find_nearby_rotavator() != null)
	if att:
		st["rotavator_lift_up"] = bool(attached_rotavator.lift_up)
		st["rotavator_pto"] = bool(attached_rotavator.pto_on)
		st["tilled_m2"] = float(attached_rotavator.tilled_area_m2)
		st["crops_cut"] = int(attached_rotavator.crops_cut)
	else:
		st["rotavator_lift_up"] = true
		st["rotavator_pto"] = false
		st["tilled_m2"] = 0.0
		st["crops_cut"] = 0
	return st

func _sync_driver_seat() -> void:
	if game == null or game.model == null:
		return
	var seat_xf: Transform3D
	if _seat_mount:
		seat_xf = _seat_mount.global_transform
	else:
		seat_xf = global_transform * Transform3D(Basis.IDENTITY, Vector3(0.0, 1.21, 0.80))
	# Boy model rest pose faces +Z; tractor faces -Z -> rotate Y by PI so Boy faces forward
	var driver_basis := seat_xf.basis * Basis(Vector3.UP, PI)
	# Lower slightly so seated hips rest squarely on the seat cushion
	var driver_pos := seat_xf.origin - seat_xf.basis.y * 0.58 + seat_xf.basis.z * 0.06
	game.model.global_transform = Transform3D(driver_basis, driver_pos)

func _update_wheels(delta: float) -> void:
	# Tighter tractor front-wheel steering angle (±35°) + live spinning steering wheel
	for sp: Node3D in _front_steer_pivots:
		sp.rotation.y = -steer * 0.60
	if _steering_wheel:
		_steering_wheel.rotation.y = -steer * 1.9
	for entry: Dictionary in _wheel_spin_pivots:
		var w: Node3D = entry["node"]
		var r: float = maxf(0.2, float(entry["radius"]))
		w.rotation.x += (speed * model_forward_z / r) * delta
