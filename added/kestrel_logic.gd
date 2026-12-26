extends Node3D
## ============================================================
##  KESTREL / 04 — 4-MODE TRANSFORMING VEHICLE CONTROLLER
##  Modes: CAR  |  BIKE  |  BOAT  |  HELICOPTER (Coaxial Rotors)
##  - Seamless skeletal morph animations (CarToBike, BikeToCar,
##    CarToBoat, BoatToCar, CarToHelicopter, HelicopterToCar, RotorLoop)
##  - Realistic mode-specific physics across the 20 km x 20 km India world:
##      * Car:  110 km/h cruise / 164 km/h turbo, road/bridge/terrain slope align
##      * Bike: 103 km/h cruise / 151 km/h turbo, dynamic cornering lean
##      * Boat:  70 km/h cruise / 101 km/h turbo, wave buoyancy & pooled wake foam
##      * Heli: 130 km/h cruise / 191 km/h turbo, 0-180 m altitude vertical flight!
##  - Dedicated KestrelHUD (multi-touch mobile + PC keys 1-4 morph)
##  - Mode-aware procedural audio (electric turbine, rotor thump, servo morph, horn)
## ============================================================

const KESTREL_SCENE: PackedScene = preload("res://added/kestrel/Kestrel.glb")
const KestrelHUD = preload("res://ui/kestrel_hud.gd")

const MODES := ["Car", "Bike", "Boat", "Helicopter"]
const ENTER_KEY := KEY_F
const ENTER_RANGE := 6.8
const WATERLINE_Y := -0.14
const MAX_HELI_ALT := 180.0
const WAKE_COUNT := 36
const VISIBILITY_DIST_SQ := 460.0 * 460.0

var game = null
@export var model_scene_override: PackedScene = null
@export var hull_size_override := Vector3(2.1, 1.35, 4.4)
@export var hull_center_override := Vector3(0.0, 0.72, 0.0)
var _model_root: Node3D = null
var _anim: AnimationPlayer = null
var _body: StaticBody3D = null
var _shape: CollisionShape3D = null
var _button: Button = null
var _hud: Control = null
var _headlight: SpotLight3D = null

# Driving & Transform State
var piloting := false
var active_mode := "Car"
var requested_mode := "Car"
var destination_mode := ""
var speed := 0.0
var vertical_speed := 0.0
var heading := 0.0
var steer := 0.0
var altitude_agl := 0.0
var _pitch_visual := 0.0
var _roll_visual := 0.0
var _wave_phase := 0.0
var _fuel := 99.0
var _turbo_toggle := false
var _beam_level := 0
var _camera_delay := 0.0

# Clean Audio Layers (Morph servo + Horn only; no buzzing continuous hum)
var _morph_sfx: AudioStreamPlayer = null
var _horn_sfx: AudioStreamPlayer = null
static var _wav_morph: AudioStreamWAV = null
static var _wav_horn: AudioStreamWAV = null

# Pooled Wake Foam (Boat mode only, 1 draw call!)
var _wake_mmi: MultiMeshInstance3D = null
var _wake_mm: MultiMesh = null
var _wake_pos: PackedVector3Array = PackedVector3Array()
var _wake_life: PackedFloat32Array = PackedFloat32Array()
var _wake_cursor := 0
var _wake_accum := 0.0
var _wake_active := 0


func _ready() -> void:
	add_to_group("kestrel")
	heading = rotation.y
	_setup_model()
	_setup_collision()
	_setup_lights()
	_setup_audio()


func _setup_model() -> void:
	var scene_to_use: PackedScene = model_scene_override if model_scene_override != null else KESTREL_SCENE
	if scene_to_use == null:
		return
	_model_root = scene_to_use.instantiate() as Node3D
	_model_root.name = "KestrelModel"
	_disable_shadows_on_mobile(_model_root)
	add_child(_model_root)

	var aps := _model_root.find_children("*", "AnimationPlayer", true, false)
	if aps.size() > 0:
		_anim = aps[0] as AnimationPlayer
		if _anim.has_animation("RotorLoop"):
			_anim.get_animation("RotorLoop").loop_mode = Animation.LOOP_LINEAR
		_anim.animation_finished.connect(_on_anim_finished)
		if _anim.has_animation("CarToBike"):
			_anim.play("CarToBike")
			_anim.seek(0.0, true)
			_anim.pause()


func _setup_collision() -> void:
	_body = StaticBody3D.new()
	_body.name = "KestrelCollision"
	_shape = CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = hull_size_override
	_shape.shape = bs
	_shape.position = hull_center_override
	_body.add_child(_shape)
	add_child(_body)


func _setup_lights() -> void:
	_headlight = SpotLight3D.new()
	_headlight.name = "KestrelHeadlight"
	_headlight.light_color = Color("d8f8ff")
	_headlight.position = Vector3(0.0, 0.78, 2.25)
	_headlight.rotation_degrees = Vector3(-7.0, 180.0, 0.0)
	_headlight.spot_range = 52.0
	_headlight.spot_angle = 42.0
	_headlight.light_energy = 0.0
	_headlight.visible = false
	add_child(_headlight)


func _setup_audio() -> void:
	if _wav_morph == null:
		_wav_morph = _synth_morph_wav()
	if _wav_horn == null:
		_wav_horn = _synth_horn_wav()

	_morph_sfx = AudioStreamPlayer.new()
	_morph_sfx.name = "KestrelMorph"
	_morph_sfx.stream = _wav_morph
	_morph_sfx.volume_db = 1.0
	add_child(_morph_sfx)

	_horn_sfx = AudioStreamPlayer.new()
	_horn_sfx.name = "KestrelHorn"
	_horn_sfx.stream = _wav_horn
	_horn_sfx.volume_db = 3.0
	add_child(_horn_sfx)


static func _make_wav(samples: PackedFloat32Array, sr: int, looped: bool) -> AudioStreamWAV:
	var n := samples.size()
	var peak := 0.001
	for s in samples:
		peak = maxf(peak, absf(s))
	var norm := 0.90 / peak
	var data := PackedByteArray()
	data.resize(n * 2)
	for i in range(n):
		data.encode_s16(i * 2, int(clampf(samples[i] * norm, -0.98, 0.98) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = sr
	if looped:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = n
	w.data = data
	return w


static func _synth_turbine_wav() -> AudioStreamWAV:
	# Sleek futuristic electric hypercar/jet-turbine hum (phone-speaker tuned)
	var sr := 22050
	var count := sr
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(sr)
		var f := 148.0
		var s := (
			sin(TAU * f * t) * 0.40
			+ sin(TAU * f * 2.0 * t + 0.4) * 0.34
			+ sin(TAU * f * 3.0 * t + 0.9) * 0.24
			+ sin(TAU * f * 5.0 * t) * 0.14
			+ sin(TAU * 74.0 * t) * 0.25
		)
		var pulse := 0.88 + 0.12 * sin(TAU * 12.0 * t)
		samples[i] = tanh(s * pulse * 1.45)
	return _make_wav(samples, sr, true)


static func _synth_rotor_wav() -> AudioStreamWAV:
	# Coaxial helicopter blade thump ("wop-wop-wop") + turbine air wash
	var sr := 22050
	var count := sr
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4041
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(sr)
		var blade := 0.5 + 0.5 * sin(TAU * 13.0 * t)
		var thump := pow(blade, 2.2)
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.16)
		var low := sin(TAU * 78.0 * t) * 0.48 + sin(TAU * 156.0 * t) * 0.28 + sin(TAU * 234.0 * t) * 0.14
		samples[i] = (low * (0.35 + 0.65 * thump) + lp * (0.45 + 0.75 * thump))
	var fade := int(sr * 0.04)
	for i in range(fade):
		var a := float(i) / float(fade)
		samples[i] = lerpf(samples[count - fade + i], samples[i], a)
	return _make_wav(samples, sr, true)


static func _synth_morph_wav() -> AudioStreamWAV:
	# Mechanical hydraulic servo sweep + lock click (0.75 s one-shot)
	var sr := 22050
	var count := int(sr * 0.75)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var phase := 0.0
	for i in range(count):
		var t := float(i) / float(sr)
		var u := t / 0.75
		var freq := lerpf(190.0, 560.0, sin(PI * u))
		phase += TAU * freq / float(sr)
		var env := sin(PI * u)
		var lock := exp(-absf(t - 0.62) * 90.0) * sin(TAU * 920.0 * t) * 0.7
		samples[i] = (sin(phase) * 0.55 + sin(phase * 2.0) * 0.30) * env + lock
	return _make_wav(samples, sr, false)


static func _synth_horn_wav() -> AudioStreamWAV:
	var sr := 22050
	var count := floori(float(sr) / 2.0)
	var samples := PackedFloat32Array()
	samples.resize(count)
	for i in range(count):
		var t := float(i) / float(sr)
		var s := sin(TAU * 392.0 * t) * 0.5 + sin(TAU * 494.0 * t) * 0.45 + sin(TAU * 784.0 * t) * 0.18
		samples[i] = tanh(s * 1.4)
	return _make_wav(samples, sr, true)


func _physics_process(delta: float) -> void:
	_acquire_game()
	if game == null:
		return

	if piloting:
		visible = true
		_pilot(delta)
		if _wake_active > 0:
			_update_wake(delta)
		return

	var p_pos: Vector3 = game.player.global_position
	var dx := p_pos.x - global_position.x
	var dz := p_pos.z - global_position.z
	var d_sq := dx * dx + dz * dz
	var near_vis := d_sq < VISIBILITY_DIST_SQ
	if visible != near_vis:
		visible = near_vis
	if not near_vis:
		if _button and _button.visible:
			_button.visible = false
		return

	if active_mode == "Boat" and _is_in_water(global_position.x, global_position.z):
		_wave_phase += delta
		var bob := _sample_wave_bob(global_position.x, global_position.z, _wave_phase)
		global_position.y = WATERLINE_Y + bob.x
		rotation = Vector3(bob.y, heading, bob.z)
	if _wake_active > 0:
		_update_wake(delta)
	_nearby_ui(sqrt(d_sq))


func _input(event: InputEvent) -> void:
	if game == null:
		return
	if piloting:
		if event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			game.rotate_view(event.relative * 0.0025)
			_camera_delay = 1.25
		elif event is InputEventMouseButton and event.pressed and event.device != InputEvent.DEVICE_ID_EMULATION:
			if event.button_index == MOUSE_BUTTON_WHEEL_UP:
				game.orbit.change_zoom(-0.65)
			elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
				game.orbit.change_zoom(0.65)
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
			elif event.pressed and k >= KEY_1 and k <= KEY_4:
				request_mode(MODES[k - KEY_1])
				get_viewport().set_input_as_handled()
			elif event.pressed and (k == KEY_ESCAPE or k == KEY_TAB):
				if game.has_method("set_menu_mode") and game.start_in_menu:
					game.menu_requested.emit()
				else:
					Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else Input.MOUSE_MODE_CAPTURED
				get_viewport().set_input_as_handled()
	else:
		if not visible:
			return
		if event is InputEventScreenTouch and event.pressed and not event.canceled:
			if _button and _button.visible and _button.get_global_rect().grow(14.0).has_point(event.position):
				_board()
				get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and not event.echo:
			var key: int = event.physical_keycode if event.physical_keycode else event.keycode
			if key == ENTER_KEY and _can_board():
				_board()
				get_viewport().set_input_as_handled()


# --- Mode Transformation State Machine ---

func request_mode(mode_name: String) -> void:
	if not (mode_name in MODES):
		return
	if mode_name != "Helicopter" and active_mode == "Helicopter" and altitude_agl > 3.5:
		if _hud:
			_hud.show_hint("Descend lower before morphing from Helicopter!")
		return
	if (mode_name == "Car" or mode_name == "Bike") and _is_in_water(global_position.x, global_position.z):
		if _hud:
			_hud.show_hint("Move to land or use BOAT / HELI over water!")
		return
	requested_mode = mode_name
	_advance_morph()


func _advance_morph() -> void:
	if destination_mode != "" or requested_mode == active_mode:
		return
	destination_mode = requested_mode if active_mode == "Car" else "Car"
	var clip := active_mode + "To" + destination_mode
	if _anim != null and _anim.has_animation(clip):
		_anim.speed_scale = 1.35 # Snappy gameplay transform speed
		_anim.play(clip)
		if _morph_sfx:
			_morph_sfx.play()
	else:
		active_mode = destination_mode
		destination_mode = ""
		_advance_morph()


func _on_anim_finished(_clip: StringName) -> void:
	if destination_mode == "":
		return
	active_mode = destination_mode
	destination_mode = ""
	if active_mode == "Helicopter" and requested_mode == "Helicopter":
		if _anim != null and _anim.has_animation("RotorLoop"):
			_anim.speed_scale = 1.0
			_anim.play("RotorLoop")
		if _hud:
			_hud.show_hint("HELICOPTER READY • Hold CLIMB ▲ / Space to take off!")
	elif active_mode == "Boat" and requested_mode == "Boat":
		if _hud:
			_hud.show_hint("AMPHIBIOUS BOAT MODE • Ready for river & ocean!")
	_advance_morph()


# --- Boarding / Exiting ---

func _can_board() -> bool:
	if game == null or game.menu_open or game.riding or game.overview_mode:
		return false
	if game.has_meta("active_car") and game.get_meta("active_car") != null:
		return false
	var d := Vector2(game.player.global_position.x - global_position.x, game.player.global_position.z - global_position.z).length()
	return d < ENTER_RANGE


func _try_toggle() -> void:
	if piloting:
		if active_mode == "Helicopter" and altitude_agl > 2.2:
			if _hud:
				_hud.show_hint("Land Helicopter first to exit")
			return
		if absf(speed) > 3.0:
			if _hud:
				_hud.show_hint("Slow down to exit Kestrel")
			return
		_exit()
	else:
		_board()


func _board() -> void:
	if not _can_board():
		return
	if game.overview_mode and game.has_method("return_to_player"):
		game.return_to_player()
	if game.swimming:
		game.stop_special()

	if "control_session" in game and game.control_session != null:
		if not game.control_session.request_enter(StringName(name), self, game):
			return
	else:
		game.set_meta("active_car", self)
	piloting = true
	speed = 0.0
	vertical_speed = 0.0
	steer = 0.0
	_camera_delay = 0.0
	_turbo_toggle = false
	if game.has_meta("nearby_car") and game.get_meta("nearby_car") == self:
		game.remove_meta("nearby_car")
	_set_collision_enabled(false)

	var player: CharacterBody3D = game.player
	player.velocity = Vector3.ZERO
	player.global_position = global_position + Vector3(0.0, 0.85, 0.0)
	if game.model:
		game.model.visible = false
	game.set_physics_process(false)
	game.controls.clear_input()
	game.controls.mode = "car"
	game.controls.set_process_input(false)
	game.controls.queue_redraw()

	game.orbit.yaw = heading - PI
	game.orbit.zoom = maxf(game.orbit.zoom, 6.8)
	game.orbit.pivot_height = 1.45
	player.reset_physics_interpolation()
	reset_physics_interpolation()

	if _button:
		_button.visible = false
	if _hud:
		_hud.clear_holds()
		_hud.visible = true
		_hud.sync(_build_hud_state(false), 0.0)
		_hud.show_hint("KESTREL 04 • Tap CAR / BIKE / BOAT / HELI to morph!", 3.2)


func _exit() -> void:
	if not piloting:
		return
	piloting = false
	_set_horn(false)

	var player: CharacterBody3D = game.player
	var side := Vector3.RIGHT.rotated(Vector3.UP, heading) * 2.5
	var ex := global_position.x + side.x
	var ez := global_position.z + side.z
	var in_water := _is_in_water(ex, ez)
	if in_water:
		player.global_position = Vector3(ex, -0.9, ez)
	else:
		var gy := _sample_ground_y(ex, ez)
		player.global_position = Vector3(ex, gy + 0.25, ez)

	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	_set_collision_enabled(true)
	if "control_session" in game and game.control_session != null:
		game.control_session.request_exit(StringName(name), game)
	elif game.has_meta("active_car") and game.get_meta("active_car") == self:
		game.remove_meta("active_car")

	speed = 0.0
	vertical_speed = 0.0
	steer = 0.0
	_turbo_toggle = false

	if game.model:
		game.model.visible = true
	if _hud:
		_hud.clear_holds()
		_hud.visible = false

	game.orbit.pivot_height = 1.26
	player.reset_physics_interpolation()
	game.controls.mode = ""
	game.controls.set_process_input(true)
	game.controls.queue_redraw()
	game.set_physics_process(true)
	if in_water and game.has_method("enter_water"):
		game.enter_water()


# --- 4-Mode Physics Loop ---

func _pilot(delta: float) -> void:
	if game.menu_open:
		_exit()
		return
	if game.overview_mode and game.has_method("return_to_player"):
		game.return_to_player()

	var kb_fwd := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var kb_rev := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var kb_left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var kb_right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var kb_brake := Input.is_physical_key_pressed(KEY_SPACE)
	var kb_climb := Input.is_physical_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_SPACE)
	var kb_desc := Input.is_physical_key_pressed(KEY_Q) or Input.is_physical_key_pressed(KEY_CTRL)
	var kb_turbo := Input.is_key_pressed(KEY_SHIFT)
	var kb_horn := Input.is_physical_key_pressed(KEY_H)

	var hud_thr: float = _hud.get_throttle() if _hud else 0.0
	var hud_str: float = _hud.get_steer() if _hud else 0.0
	var hud_vert: float = _hud.get_vertical() if _hud else 0.0
	var hud_brk: bool = _hud.brake_held if _hud else false
	var hud_horn: bool = _hud.horn_held if _hud else false

	var throttle := clampf((1.0 if kb_fwd else 0.0) - (1.0 if kb_rev else 0.0) + hud_thr, -1.0, 1.0)
	var steer_in := clampf((1.0 if kb_right else 0.0) - (1.0 if kb_left else 0.0) + hud_str, -1.0, 1.0)
	var vert_in := clampf((1.0 if kb_climb else 0.0) - (1.0 if kb_desc else 0.0) + hud_vert, -1.0, 1.0)
	var brake_in := kb_brake or hud_brk
	var turbo_in := kb_turbo or _turbo_toggle
	_set_horn(kb_horn or hud_horn)

	steer = lerpf(steer, steer_in, 1.0 - exp(-9.0 * delta))

	if active_mode == "Helicopter":
		_pilot_helicopter(delta, throttle, vert_in, hud_brk, turbo_in)
	elif active_mode == "Boat":
		_pilot_boat(delta, throttle, brake_in, turbo_in)
	else:
		_pilot_ground(delta, throttle, brake_in, turbo_in)

	var forward := Vector3(sin(heading), 0.0, cos(heading))
	var player: CharacterBody3D = game.player
	player.global_position = global_position + Vector3(0.0, 0.85, 0.0)
	player.velocity = Vector3(forward.x * speed, vertical_speed, forward.z * speed)

	if absf(speed) > 0.4 or absf(vertical_speed) > 0.3:
		_fuel = maxf(12.0, _fuel - delta * (0.014 if turbo_in else 0.007))

	_update_audio(delta, throttle, turbo_in)

	# Adaptive camera zoom & follow per mode
	var target_zoom := 10.2 if active_mode == "Helicopter" else (7.8 if active_mode == "Boat" else 6.6)
	game.orbit.zoom = lerpf(game.orbit.zoom, target_zoom, 1.0 - exp(-2.5 * delta))
	game.orbit.pivot_height = lerpf(game.orbit.pivot_height, 2.05 if active_mode == "Helicopter" else 1.42, 1.0 - exp(-3.5 * delta))
	_camera_delay = maxf(0.0, _camera_delay - delta)
	if _camera_delay <= 0.0 and (absf(speed) > 0.6 or active_mode == "Helicopter"):
		game.orbit.yaw = lerp_angle(game.orbit.yaw, heading - PI, 1.0 - exp(-3.8 * delta))
	game.orbit.update(player, game.camera, delta)

	if _hud:
		_hud.sync(_build_hud_state(turbo_in), delta)


func _pilot_ground(delta: float, throttle: float, brake_in: bool, turbo_in: bool) -> void:
	var is_bike := active_mode == "Bike"
	var top_spd := (42.0 if turbo_in else 28.5) if is_bike else (45.5 if turbo_in else 30.5)
	var rev_spd := 7.0 if is_bike else 12.0
	var target_spd := 0.0
	if not brake_in:
		if throttle > 0.05:
			target_spd = top_spd * throttle
		elif throttle < -0.05:
			target_spd = rev_spd * throttle

	var accel := 28.0 if brake_in else ((20.0 if turbo_in else 13.5) if absf(throttle) > 0.05 else 6.5)
	speed = move_toward(speed, target_spd, accel * delta)
	vertical_speed = 0.0

	var turn_rate := (2.25 if is_bike else 1.75) * clampf(absf(speed) / 4.5, 0.0, 1.0)
	var dir_sign := -1.0 if speed < -0.2 else 1.0
	heading -= steer * turn_rate * dir_sign * delta

	var forward := Vector3(sin(heading), 0.0, cos(heading))
	var next_x := clampf(global_position.x + forward.x * speed * delta, game.WORLD_MIN_X, game.WORLD_MAX_X)
	var next_z := clampf(global_position.z + forward.z * speed * delta, game.WORLD_MIN_Z, game.WORLD_MAX_Z)

	# Prevent Car/Bike from sinking into deep water
	if World10KmConfig.water_signed_distance(next_x, next_z) < -1.8:
		speed = move_toward(speed, 0.0, 35.0 * delta)
		if _hud:
			_hud.show_hint("Water ahead! Tap BOAT or HELI to cross!", 1.8)
	else:
		global_position.x = next_x
		global_position.z = next_z

	var gy := _sample_ground_y(global_position.x, global_position.z)
	global_position.y = lerpf(global_position.y, gy + 0.02, 1.0 - exp(-18.0 * delta))
	altitude_agl = 0.0

	# Terrain slope pitch + bike/car cornering lean
	var gy_f := _sample_ground_y(global_position.x + forward.x * 1.8, global_position.z + forward.z * 1.8)
	var slope_pitch := -atan2(gy_f - gy, 1.8)
	var lean_max := 0.44 if is_bike else 0.08
	var target_roll := -steer * clampf(absf(speed) / 18.0, 0.0, 1.0) * lean_max
	_pitch_visual = lerpf(_pitch_visual, clampf(slope_pitch, -0.45, 0.45), 1.0 - exp(-10.0 * delta))
	_roll_visual = lerpf(_roll_visual, target_roll, 1.0 - exp(-9.0 * delta))
	rotation = Vector3(_pitch_visual, heading, _roll_visual)


func _pilot_boat(delta: float, throttle: float, brake_in: bool, turbo_in: bool) -> void:
	var in_water := _is_in_water(global_position.x, global_position.z)
	var top_spd := (28.0 if turbo_in else 19.5) if in_water else 7.5
	var target_spd := 0.0
	if not brake_in:
		if throttle > 0.05:
			target_spd = top_spd * throttle
		elif throttle < -0.05:
			target_spd = 7.0 * throttle

	var accel := 18.0 if brake_in else ((13.0 if turbo_in else 8.8) if absf(throttle) > 0.05 else 3.8)
	speed = move_toward(speed, target_spd, accel * delta)
	vertical_speed = 0.0

	var turn_auth := lerpf(0.85, 1.55, clampf(absf(speed) / 10.0, 0.0, 1.0))
	var dir_sign := -1.0 if speed < -0.2 else 1.0
	heading -= steer * turn_auth * dir_sign * delta

	var forward := Vector3(sin(heading), 0.0, cos(heading))
	global_position.x = clampf(global_position.x + forward.x * speed * delta, game.WORLD_MIN_X, game.WORLD_MAX_X)
	global_position.z = clampf(global_position.z + forward.z * speed * delta, game.WORLD_MIN_Z, game.WORLD_MAX_Z)

	if _is_in_water(global_position.x, global_position.z):
		_wave_phase += delta * (1.0 + absf(speed) * 0.08)
		var bob := _sample_wave_bob(global_position.x, global_position.z, _wave_phase)
		var sf := clampf(speed / 28.0, 0.0, 1.0)
		global_position.y = lerpf(global_position.y, WATERLINE_Y + bob.x + sf * 0.14, 1.0 - exp(-10.0 * delta))
		_pitch_visual = lerpf(_pitch_visual, -sf * 0.11 + bob.y, 1.0 - exp(-6.5 * delta))
		_roll_visual = lerpf(_roll_visual, -steer * clampf(absf(speed) / 14.0, 0.0, 1.0) * 0.24 + bob.z, 1.0 - exp(-7.0 * delta))
		if absf(speed) > 1.5:
			_wake_accum += delta * lerpf(6.0, 20.0, sf)
			while _wake_accum >= 1.0:
				_wake_accum -= 1.0
				_spawn_wake_disc()
	else:
		var gy := _sample_ground_y(global_position.x, global_position.z)
		global_position.y = lerpf(global_position.y, gy + 0.04, 1.0 - exp(-14.0 * delta))
		_pitch_visual = lerpf(_pitch_visual, 0.0, 1.0 - exp(-8.0 * delta))
		_roll_visual = lerpf(_roll_visual, 0.0, 1.0 - exp(-8.0 * delta))
	altitude_agl = 0.0
	rotation = Vector3(_pitch_visual, heading, _roll_visual)


func _pilot_helicopter(delta: float, throttle: float, vert_in: float, hover_brake: bool, turbo_in: bool) -> void:
	var top_spd := 53.0 if turbo_in else 36.0
	var target_spd := 0.0
	if not hover_brake:
		if throttle > 0.05:
			target_spd = top_spd * throttle
		elif throttle < -0.05:
			target_spd = 14.0 * throttle

	var h_accel := 22.0 if hover_brake else ((20.0 if turbo_in else 14.0) if absf(throttle) > 0.05 else 6.0)
	speed = move_toward(speed, target_spd, h_accel * delta)

	# Smooth vertical collective climb / descend
	var target_v := 0.0 if hover_brake else (vert_in * (18.0 if turbo_in else 12.5))
	vertical_speed = move_toward(vertical_speed, target_v, 22.0 * delta)

	var yaw_rate := 1.65 if altitude_agl > 1.0 else 0.75
	heading -= steer * yaw_rate * delta

	var forward := Vector3(sin(heading), 0.0, cos(heading))
	global_position.x = clampf(global_position.x + forward.x * speed * delta, game.WORLD_MIN_X, game.WORLD_MAX_X)
	global_position.z = clampf(global_position.z + forward.z * speed * delta, game.WORLD_MIN_Z, game.WORLD_MAX_Z)

	var floor_y := _sample_surface_floor_y(global_position.x, global_position.z)
	var next_y := global_position.y + vertical_speed * delta
	if next_y <= floor_y:
		next_y = floor_y
		vertical_speed = maxf(0.0, vertical_speed)
	elif next_y > floor_y + MAX_HELI_ALT:
		next_y = floor_y + MAX_HELI_ALT
		vertical_speed = minf(0.0, vertical_speed)
	global_position.y = next_y
	altitude_agl = maxf(0.0, global_position.y - floor_y)

	# Realistic helicopter forward cyclic nose-down pitch & turn banking roll
	var airborne := clampf(altitude_agl / 2.0, 0.0, 1.0)
	var target_pitch := clampf(speed / 36.0, -0.35, 1.0) * 0.22 * airborne
	var target_roll := -steer * (0.16 + 0.16 * clampf(absf(speed) / 28.0, 0.0, 1.0)) * airborne
	_pitch_visual = lerpf(_pitch_visual, target_pitch, 1.0 - exp(-5.5 * delta))
	_roll_visual = lerpf(_roll_visual, target_roll, 1.0 - exp(-5.5 * delta))
	rotation = Vector3(_pitch_visual, heading, _roll_visual)

	if _anim != null and destination_mode == "" and _anim.current_animation == "RotorLoop":
		_anim.speed_scale = lerpf(1.15, 2.25, clampf(airborne * 0.6 + absf(speed) / 50.0 * 0.4, 0.0, 1.0))


func _update_audio(_delta: float, _throttle: float, _turbo_in: bool) -> void:
	pass


func _sample_ground_y(wx: float, wz: float) -> float:
	var gy: float = game.sector_streamer.sample_height(wx, wz) if (game and game.sector_streamer) else 0.0
	var space := get_world_3d().direct_space_state
	if space != null:
		# Start ray modestly above terrain height and EXCLUDE both Kestrel & player bodies
		# (otherwise player's hidden capsule head causes Kestrel to ratchet upward into the sky!).
		var ray_top := maxf(gy + 12.0, minf(global_position.y + 4.0, gy + 32.0))
		var q := PhysicsRayQueryParameters3D.create(Vector3(wx, ray_top, wz), Vector3(wx, gy - 8.0, wz))
		q.collision_mask = 1
		var excl: Array[RID] = []
		if _body:
			excl.append(_body.get_rid())
		if game != null and game.get("player") != null:
			var pl := game.player as CollisionObject3D
			if pl != null:
				excl.append(pl.get_rid())
		q.exclude = excl
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			var hy := float((hit["position"] as Vector3).y)
			# Accept real solid decks/bridges/hills without letting vehicles or roofs launch Kestrel upward
			if hy <= gy + 16.0:
				gy = maxf(gy, hy)
	return gy


func _sample_surface_floor_y(wx: float, wz: float) -> float:
	if _is_in_water(wx, wz):
		return 0.65 # Safe skids clearance above water surface
	return _sample_ground_y(wx, wz) + 0.02


static func _is_in_water(wx: float, wz: float) -> bool:
	return World10KmConfig.water_signed_distance(wx, wz) < -0.8


static func _sample_wave_bob(wx: float, wz: float, t: float) -> Vector3:
	var oc := World10KmConfig.ocean_signed_distance(wx, wz)
	var amp := lerpf(0.38, 1.0, smoothstep(0.0, -85.0, oc))
	return Vector3(
		(sin(t * 1.85 + wx * 0.04) * 0.055 + cos(t * 1.25 + wz * 0.035) * 0.035) * amp,
		sin(t * 1.45 + wz * 0.05) * 0.028 * amp,
		cos(t * 1.65 + wx * 0.05) * 0.036 * amp
	)


func _build_hud_state(turbo_on: bool) -> Dictionary:
	var max_s := 53.0 if active_mode == "Helicopter" else (28.0 if active_mode == "Boat" else (42.0 if active_mode == "Bike" else 45.5))
	return {
		"mode": active_mode,
		"requested": requested_mode,
		"destination": destination_mode,
		"area": World10KmConfig.area_name_at(global_position),
		"speed": speed,
		"max_speed": max_s,
		"altitude": altitude_agl,
		"turbo": turbo_on,
		"fuel": _fuel,
		"beam_level": _beam_level,
	}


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
		_ensure_wake_pool()


func _ensure_ui() -> void:
	if game == null:
		return
	var hud_layer: Node = game.get_node_or_null("HUD")
	if hud_layer == null:
		return
	if _button == null:
		_button = Button.new()
		_button.name = "KestrelBoardBtn"
		_button.custom_minimum_size = Vector2(276, 58)
		_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_button.offset_left = -138
		_button.offset_right = 138
		_button.offset_top = -156
		_button.offset_bottom = -98
		_button.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.08, 0.07, 0.04, 0.94)
		sb.border_color = Color("ffbe47")
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(14)
		_button.add_theme_stylebox_override("normal", sb)
		_button.add_theme_stylebox_override("hover", sb)
		_button.add_theme_stylebox_override("pressed", sb)
		_button.add_theme_font_size_override("font_size", 16)
		_button.add_theme_color_override("font_color", Color("fef3c7"))
		_button.visible = false
		_button.pressed.connect(_try_toggle)
		hud_layer.add_child(_button)

	if _hud == null:
		_hud = KestrelHUD.new()
		_hud.name = "KestrelHUD"
		_hud.visible = false
		_hud.configure("KESTREL 04  •  CAR", Color("ffbe47"))
		_hud.action_pressed.connect(_on_hud_action)
		_hud.mode_selected.connect(request_mode)
		_hud.look_drag.connect(_on_hud_look)
		hud_layer.add_child(_hud)


func _on_hud_action(action: String) -> void:
	match action:
		"exit": _try_toggle()
		"beam": _cycle_lights()
		"mode": _turbo_toggle = not _turbo_toggle
		"closer":
			if game: game.orbit.change_zoom(-0.8)
		"farther":
			if game: game.orbit.change_zoom(0.8)


func _on_hud_look(offset: Vector2) -> void:
	if game and piloting:
		game.rotate_view(offset)
		_camera_delay = 1.25


func _cycle_lights() -> void:
	_beam_level = (_beam_level + 1) % 3
	if _headlight:
		_headlight.visible = _beam_level > 0
		_headlight.light_energy = 4.0 if _beam_level == 1 else (8.0 if _beam_level == 2 else 0.0)
		_headlight.spot_range = 48.0 if _beam_level == 1 else 82.0


func _set_horn(on: bool) -> void:
	if _horn_sfx == null:
		return
	if on and not _horn_sfx.playing:
		_horn_sfx.play()
	elif not on and _horn_sfx.playing:
		_horn_sfx.stop()


func _set_collision_enabled(enabled: bool) -> void:
	if _body:
		_body.collision_layer = 1 if enabled else 0
	if _shape:
		_shape.disabled = not enabled


func _nearby_ui(dist: float) -> void:
	if _button == null or game == null:
		return
	var near := dist < ENTER_RANGE and _can_board()
	if near:
		var cur_near = game.get_meta("nearby_car") if game.has_meta("nearby_car") else null
		if cur_near != null and cur_near != self and is_instance_valid(cur_near):
			var d_other := Vector2(game.player.global_position.x - cur_near.global_position.x, game.player.global_position.z - cur_near.global_position.z).length()
			if d_other + 0.05 < dist:
				_button.visible = false
				return
		game.set_meta("nearby_car", self)
		_button.visible = true
		var is_touch: bool = game.controls != null and game.controls.touch_mode
		_button.text = "BOARD  •  Kestrel 04" if is_touch else "Kestrel 04  •  Board (F)"
	else:
		if game.has_meta("nearby_car") and game.get_meta("nearby_car") == self:
			game.remove_meta("nearby_car")
		_button.visible = false


# --- Lightweight Pooled Boat Wake Foam (1 Draw Call) ---

func _ensure_wake_pool() -> void:
	if game == null or _wake_mmi != null:
		return
	_wake_mm = MultiMesh.new()
	_wake_mm.transform_format = MultiMesh.TRANSFORM_3D
	var dm := CylinderMesh.new()
	dm.top_radius = 1.0
	dm.bottom_radius = 1.0
	dm.height = 0.04
	dm.radial_segments = 10
	dm.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.88, 0.96, 1.0, 0.55)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.material = mat
	_wake_mm.mesh = dm
	_wake_mm.instance_count = WAKE_COUNT
	_wake_pos.resize(WAKE_COUNT)
	_wake_life.resize(WAKE_COUNT)
	var hide_xf := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -50, 0))
	for i in range(WAKE_COUNT):
		_wake_life[i] = 0.0
		_wake_mm.set_instance_transform(i, hide_xf)
	_wake_mmi = MultiMeshInstance3D.new()
	_wake_mmi.name = "KestrelWake"
	_wake_mmi.multimesh = _wake_mm
	_wake_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_wake_mmi.extra_cull_margin = 600.0
	_wake_mmi.visible = false
	game.add_child(_wake_mmi)


func _spawn_wake_disc() -> void:
	if _wake_mm == null:
		return
	var i := _wake_cursor
	_wake_cursor = (_wake_cursor + 1) % WAKE_COUNT
	var stern := global_transform * Vector3(0.0, 0.0, -2.5)
	_wake_pos[i] = Vector3(stern.x, 0.03, stern.z)
	if _wake_life[i] <= 0.0:
		_wake_active += 1
	_wake_life[i] = 1.4
	if _wake_mmi and not _wake_mmi.visible:
		_wake_mmi.visible = true


func _update_wake(delta: float) -> void:
	if _wake_mm == null or _wake_active <= 0:
		return
	var hide_xf := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -50, 0))
	for i in range(WAKE_COUNT):
		var lf := _wake_life[i]
		if lf <= 0.0:
			continue
		lf -= delta
		_wake_life[i] = lf
		if lf <= 0.0:
			_wake_mm.set_instance_transform(i, hide_xf)
			_wake_active = maxi(0, _wake_active - 1)
			continue
		var age := 1.0 - (lf / 1.4)
		var sc := lerpf(0.75, 2.7, age) * (1.0 - age * 0.45)
		_wake_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sc, 1.0, sc)), _wake_pos[i]))
	if _wake_active <= 0 and _wake_mmi and _wake_mmi.visible:
		_wake_mmi.visible = false


static func _disable_shadows_on_mobile(node: Node) -> void:
	if not (OS.has_feature("mobile") or OS.has_feature("web")):
		return
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for ch in node.get_children():
		_disable_shadows_on_mobile(ch)
