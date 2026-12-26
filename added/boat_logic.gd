extends Node3D
## ============================================================
##  CORAL SPRINT 84 — BOAT LOGIC & REALISTIC WATER PHYSICS
##  - Realistic marine propulsion, hydrodynamic drag, planing pitch,
##    turn banking roll & wave buoyancy on river, lakes and oceans
##  - Water-only navigation (stops gently at beaches & riverbanks)
##  - Board from riverbank/beach OR while swimming (F / touch button)
##  - Dedicated BoatHUD (mobile multi-touch + PC keyboard + orbit cam)
##  - Lightweight 1-draw-call pooled wake foam + procedural outboard SFX
## ============================================================

const BoatHUD = preload("res://ui/boat_hud.gd")

@export var boat_display_name := "Coral Boat"
@export var cruise_speed := 18.0   # ~65 km/h (35 knots) realistic fast motorboat
@export var turbo_speed := 25.0    # ~90 km/h (49 knots) open-ocean speedboat
@export var max_reverse := 6.5     # ~23 km/h reverse thrust
@export var accent_color := Color("22d3ee")

const ENTER_KEY := KEY_F
const ENTER_RANGE := 8.0
const WATERLINE_Y := -0.16
const WAKE_COUNT := 44
const VISIBILITY_DIST_SQ := 480.0 * 480.0

var game = null
var _boat_body: StaticBody3D = null
var _boat_shape: CollisionShape3D = null
var _model_pivot: Node3D = null
var _button: Button = null
var _hud: Control = null

var piloting := false
var speed := 0.0      # m/s along heading
var heading := 0.0    # yaw rad, forward = (sin(heading), 0, cos(heading))
var steer := 0.0      # -1 (left) .. +1 (right)
var _pitch_visual := 0.0
var _roll_visual := 0.0
var _wave_phase := 0.0
var _fuel := 99.0
var _turbo_toggle := false
var _beam_level := 0
var _camera_delay := 0.0
var _saved_model_xf := Transform3D.IDENTITY
var _has_saved_model_xf := false
var _spawn_pos := Vector3.ZERO
var _spawn_heading := 0.0

# Headlight & Clean Marine Audio (Water wake + Horn; no buzzing engine drone)
var _bow_light: SpotLight3D = null
var _wake_sfx: AudioStreamPlayer = null
var _horn_sfx: AudioStreamPlayer = null
static var _shared_wake_wav: AudioStreamWAV = null
static var _shared_horn_wav: AudioStreamWAV = null

# Pooled Wake Foam (1 draw call only when moving!)
var _wake_mmi: MultiMeshInstance3D = null
var _wake_mm: MultiMesh = null
var _wake_pos: PackedVector3Array = PackedVector3Array()
var _wake_offshore := PackedFloat32Array()
var _wake_life: PackedFloat32Array = PackedFloat32Array()
var _wake_cursor := 0
var _wake_accum := 0.0
var _wake_active := 0


func _ready() -> void:
	add_to_group("boats")
	_spawn_pos = global_position
	_spawn_heading = rotation.y
	heading = rotation.y
	_wave_phase = fmod(absf(global_position.x * 0.13 + global_position.z * 0.09), TAU)

	_model_pivot = get_node_or_null("ModelPivot") as Node3D
	_boat_body = get_node_or_null("BoatCollision") as StaticBody3D
	if _boat_body:
		_boat_shape = _boat_body.get_node_or_null("CollisionShape3D") as CollisionShape3D

	_setup_lights()
	_setup_audio()


func _physics_process(delta: float) -> void:
	_acquire_game()
	if game == null:
		return

	if piloting:
		visible = true
		_pilot(delta)
		_update_wake(delta)
		return

	# Distance cull far boats across the 20 km world (0 draw calls & negligible CPU when far!)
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

	# Gentle idle buoyancy bobbing when parked in water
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
				_board_boat()
				get_viewport().set_input_as_handled()
		elif event is InputEventKey and event.pressed and not event.echo:
			var key: int = event.physical_keycode if event.physical_keycode else event.keycode
			if key == ENTER_KEY and _can_board():
				_board_boat()
				get_viewport().set_input_as_handled()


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
		_button.name = "BoatBoardBtn_" + name
		_button.custom_minimum_size = Vector2(268, 58)
		_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
		_button.offset_left = -134
		_button.offset_right = 134
		_button.offset_top = -156
		_button.offset_bottom = -98
		_button.focus_mode = Control.FOCUS_NONE
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.035, 0.085, 0.135, 0.94)
		sb.border_color = accent_color
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(14)
		_button.add_theme_stylebox_override("normal", sb)
		_button.add_theme_stylebox_override("hover", sb)
		_button.add_theme_stylebox_override("pressed", sb)
		_button.add_theme_font_size_override("font_size", 16)
		_button.add_theme_color_override("font_color", Color("f8fafc"))
		_button.visible = false
		_button.pressed.connect(_try_toggle)
		hud_layer.add_child(_button)

	if _hud == null:
		_hud = BoatHUD.new()
		_hud.name = "BoatHUD_" + name
		_hud.visible = false
		_hud.configure(boat_display_name.to_upper(), accent_color)
		_hud.action_pressed.connect(_on_hud_action)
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


func _setup_lights() -> void:
	_bow_light = SpotLight3D.new()
	_bow_light.name = "BowSpotlight"
	_bow_light.light_color = Color("e0f7ff")
	_bow_light.position = Vector3(0.0, 1.38, 4.15)
	_bow_light.rotation_degrees = Vector3(-8.0, 180.0, 0.0)
	_bow_light.spot_range = 46.0
	_bow_light.spot_angle = 40.0
	_bow_light.light_energy = 0.0
	_bow_light.visible = false
	add_child(_bow_light)


func _cycle_lights() -> void:
	_beam_level = (_beam_level + 1) % 3
	if _bow_light:
		_bow_light.visible = _beam_level > 0
		_bow_light.light_energy = 3.5 if _beam_level == 1 else (7.0 if _beam_level == 2 else 0.0)
		_bow_light.spot_range = 42.0 if _beam_level == 1 else 72.0


func _setup_audio() -> void:
	if _shared_wake_wav == null:
		_shared_wake_wav = _synth_water_wake_wav()
	if _shared_horn_wav == null:
		_shared_horn_wav = _synth_marine_horn_wav()

	_wake_sfx = AudioStreamPlayer.new()
	_wake_sfx.name = "WaterWake"
	_wake_sfx.stream = _shared_wake_wav
	_wake_sfx.volume_db = -36.0
	_wake_sfx.pitch_scale = 0.85
	add_child(_wake_sfx)

	_horn_sfx = AudioStreamPlayer.new()
	_horn_sfx.name = "MarineHorn"
	_horn_sfx.stream = _shared_horn_wav
	_horn_sfx.volume_db = 4.0
	add_child(_horn_sfx)


static func _make_wav(samples: PackedFloat32Array, sr: int, looped: bool) -> AudioStreamWAV:
	var n := samples.size()
	var peak := 0.001
	for s in samples:
		var a := absf(s)
		if a > peak:
			peak = a
	var norm := 0.92 / peak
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


static func _synth_outboard_wav() -> AudioStreamWAV:
	# Realistic throaty 4-stroke marine outboard motor loop (22.05 kHz, 2.0 s seamless)
	# Tuned with strong mid-harmonics (190-1200 Hz) so mobile phone speakers sound full & loud!
	var sr := 22050
	var count := sr * 2
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8401
	var lp := 0.0
	var bp := 0.0
	var prev_noise := 0.0
	# Integer cycles over 2.0 s => zero click/pop at loop seam
	var f_fund := 68.0 # 136 cycles in 2 s
	var f_pulse := 17.0 # 34 cylinder-group pulses in 2 s
	for i in range(count):
		var t := float(i) / float(sr)
		var ph := TAU * f_fund * t
		# Rich firing harmonics + subtle detuned exhaust resonance
		var raw := (
			sin(ph) * 0.34
			+ sin(ph * 2.0 + 0.3) * 0.42
			+ sin(ph * 3.0 + 0.8) * 0.36
			+ sin(ph * 4.0 + 1.2) * 0.28
			+ sin(ph * 5.0 + 0.4) * 0.20
			+ sin(ph * 6.0 + 1.9) * 0.16
			+ sin(ph * 8.0 + 0.7) * 0.11
			+ sin(ph * 11.0 + 2.1) * 0.07
		)
		# Soft asymmetric outboard exhaust saturation
		var saturated := tanh((raw + 0.14 * sin(TAU * (f_fund * 1.5) * t)) * 1.85)
		# Authentic rhythmic chug/burble firing envelope
		var chug := 0.62 + 0.38 * (0.5 + 0.5 * sin(TAU * f_pulse * t))
		var sub_burble := 0.86 + 0.14 * sin(TAU * 8.5 * t + sin(TAU * 3.0 * t) * 0.4)
		# Filtered broadband exhaust/water-cooled sputter noise
		var n := rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, n, 0.20)
		var hp := n - prev_noise
		prev_noise = n
		bp = lerpf(bp, lp * 0.75 + hp * 0.15, 0.28)
		var exhaust_grit := bp * (0.34 + 0.30 * chug)
		samples[i] = saturated * chug * sub_burble * 0.82 + exhaust_grit * 0.35
	# Smooth 40 ms crossfade wrap at loop boundary for noise component
	var fade := int(sr * 0.04)
	for i in range(fade):
		var a := float(i) / float(fade)
		samples[i] = lerpf(samples[count - fade + i], samples[i], a)
	return _make_wav(samples, sr, true)


static func _synth_water_wake_wav() -> AudioStreamWAV:
	# Realistic rushing water hull-slice, spray & propeller froth loop (22.05 kHz, 2.0 s)
	var sr := 22050
	var count := sr * 2
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8402
	var b0 := 0.0
	var b1 := 0.0
	var b2 := 0.0
	var hiss_lp := 0.0
	for i in range(count):
		var t := float(i) / float(sr)
		var white := rng.randf_range(-1.0, 1.0)
		# Pink-ish foaming wake body
		b0 = 0.996 * b0 + white * 0.032
		b1 = 0.960 * b1 + white * 0.11
		b2 = 0.780 * b2 + white * 0.24
		var pink := (b0 + b1 + b2) * 0.85
		# Crisp bow spray sizzle
		hiss_lp = lerpf(hiss_lp, white, 0.42)
		var spray := white - hiss_lp
		# Rhythmic wave-slap hull modulation (integer cycles in 2.0 s)
		var slap := 0.68 + 0.24 * sin(TAU * 1.5 * t) + 0.14 * sin(TAU * 3.5 * t + 0.9)
		var bubble := 0.82 + 0.18 * sin(TAU * 11.0 * t + sin(TAU * 2.5 * t) * 1.2)
		samples[i] = (pink * 0.95 + spray * 0.34) * slap * bubble
	var fade := int(sr * 0.08)
	for i in range(fade):
		var a := float(i) / float(fade)
		samples[i] = lerpf(samples[count - fade + i], samples[i], a)
	return _make_wav(samples, sr, true)


static func _synth_startup_wav() -> AudioStreamWAV:
	# Realistic outboard starter crank + ignition catch bark rev (0.95 s one-shot)
	var sr := 22050
	var count := int(sr * 0.95)
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8403
	var phase := 0.0
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(sr)
		var freq := 0.0
		var amp := 0.0
		if t < 0.28:
			# Electric starter cranking pulse
			freq = lerpf(190.0, 250.0, t / 0.28)
			amp = (0.35 + 0.30 * sin(TAU * 16.0 * t)) * smoothstep(0.0, 0.03, t)
		else:
			# Engine catches with a throaty rev bark settling into idle
			var kt := t - 0.28
			var rev := exp(-kt * 4.8)
			freq = lerpf(56.0, 142.0, rev)
			amp = lerpf(0.55, 1.0, rev) * smoothstep(0.95, 0.72, t)
		phase += TAU * freq / float(sr)
		var core := tanh((sin(phase) * 0.55 + sin(phase * 2.0) * 0.45 + sin(phase * 3.0) * 0.32 + sin(phase * 5.0) * 0.18) * 1.6)
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.22)
		samples[i] = (core * 0.8 + lp * 0.25) * amp
	return _make_wav(samples, sr, false)


static func _synth_marine_horn_wav() -> AudioStreamWAV:
	# Bold twin-trumpet nautical brass air horn (D4 + F#4 chord, rich brass harmonics)
	var sr := 22050
	var count := sr # 1.0 s loop
	var samples := PackedFloat32Array()
	samples.resize(count)
	var rng := RandomNumberGenerator.new()
	rng.seed = 8404
	var lp := 0.0
	for i in range(count):
		var t := float(i) / float(sr)
		var f1 := 294.0 # D4 (exact integer cycles in 1.0 s)
		var f2 := 370.0 # F#4 (exact integer cycles in 1.0 s)
		var h1 := sin(TAU * f1 * t) * 0.45 + sin(TAU * f1 * 2.0 * t) * 0.34 + sin(TAU * f1 * 3.0 * t) * 0.24 + sin(TAU * f1 * 4.0 * t) * 0.15 + sin(TAU * f1 * 5.0 * t) * 0.09
		var h2 := sin(TAU * f2 * t) * 0.40 + sin(TAU * f2 * 2.0 * t) * 0.30 + sin(TAU * f2 * 3.0 * t) * 0.20 + sin(TAU * f2 * 4.0 * t) * 0.12
		lp = lerpf(lp, rng.randf_range(-1.0, 1.0), 0.15)
		samples[i] = tanh((h1 + h2 + lp * 0.08) * 1.35)
	return _make_wav(samples, sr, true)


func _set_horn(on: bool) -> void:
	if _horn_sfx == null:
		return
	if on and not _horn_sfx.playing:
		_horn_sfx.play()
	elif not on and _horn_sfx.playing:
		_horn_sfx.stop()


func _set_collision_enabled(enabled: bool) -> void:
	if _boat_body:
		_boat_body.collision_layer = 1 if enabled else 0
	if _boat_shape:
		_boat_shape.disabled = not enabled


func _can_board() -> bool:
	if game == null or game.menu_open or game.riding or game.overview_mode:
		return false
	if game.has_meta("active_car") and game.get_meta("active_car") != null:
		return false
	var d := Vector2(game.player.global_position.x - global_position.x, game.player.global_position.z - global_position.z).length()
	return d < ENTER_RANGE


func _try_toggle() -> void:
	if piloting:
		if absf(speed) > 2.5:
			if _hud:
				_hud.show_hint("Slow down to exit boat")
			return
		_exit_boat()
	else:
		_board_boat()


func _board_boat() -> void:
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
	steer = 0.0
	_pitch_visual = 0.0
	_roll_visual = 0.0
	_camera_delay = 0.0
	_turbo_toggle = false
	if game.has_meta("nearby_car") and game.get_meta("nearby_car") == self:
		game.remove_meta("nearby_car")
	_set_collision_enabled(false)

	var player: CharacterBody3D = game.player
	player.velocity = Vector3.ZERO
	player.global_position = global_position + Vector3(0.0, 0.75, 0.0)
	player.rotation.y = 0.0
	game.set_physics_process(false)
	game.controls.clear_input()
	game.controls.mode = "car"
	game.controls.set_process_input(false)
	game.controls.queue_redraw()

	game.orbit.yaw = heading - PI
	game.orbit.zoom = maxf(game.orbit.zoom, 7.6)
	game.orbit.pivot_height = 1.65
	player.reset_physics_interpolation()
	reset_physics_interpolation()

	if game.model:
		_saved_model_xf = game.model.transform
		_has_saved_model_xf = true
		game.model.visible = true
		if game.model.has_method("special_pose"):
			game.model.special_pose("sit", 1.0)
		_sync_captain_seat()

	if _button:
		_button.visible = false
	if _hud:
		_hud.clear_holds()
		_hud.visible = true
		_hud.sync(_build_hud_state(false), 0.0)
	if _wake_sfx:
		_wake_sfx.volume_db = -36.0
		_wake_sfx.pitch_scale = 0.82
		_wake_sfx.play()


func _exit_boat() -> void:
	if not piloting:
		return
	piloting = false
	_set_horn(false)
	if _wake_sfx:
		_wake_sfx.stop()

	var player: CharacterBody3D = game.player
	# Look for nearby dry shore (within 3.0..6.5 m) so exiting at riverbank/beach lands on dry land!
	var placed_dry := false
	for dist: float in [3.2, 4.8, 6.2]:
		for k in range(8):
			var ang := heading + float(k) * (TAU / 8.0)
			var tx := global_position.x + cos(ang) * dist
			var tz := global_position.z + sin(ang) * dist
			if World10KmConfig.water_signed_distance(tx, tz) > 1.8:
				var gy: float = game.sector_streamer.sample_height(tx, tz) if game.sector_streamer else 0.5
				if gy > 0.15:
					player.global_position = Vector3(tx, gy + 0.25, tz)
					placed_dry = true
					break
		if placed_dry:
			break

	if not placed_dry:
		var side := Vector3.RIGHT.rotated(Vector3.UP, heading) * 2.4
		player.global_position = Vector3(global_position.x + side.x, -0.95, global_position.z + side.z)

	player.velocity = Vector3.ZERO
	player.rotation.y = 0.0
	_set_collision_enabled(true)
	if "control_session" in game and game.control_session != null:
		game.control_session.request_exit(StringName(name), game)
	elif game.has_meta("active_car") and game.get_meta("active_car") == self:
		game.remove_meta("active_car")

	speed = 0.0
	steer = 0.0
	_turbo_toggle = false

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
	if not placed_dry and game.has_method("enter_water"):
		game.enter_water()


func _sync_captain_seat() -> void:
	if game == null or game.model == null:
		return
	# Starboard helm seat in boat local (+Z bow) coordinates: behind the Coral Sprint steering wheel!
	var seat_local := Vector3(0.46, 0.36, -0.66)
	var seat_basis := global_transform.basis * Basis.from_scale(Vector3.ONE * 0.86)
	game.model.global_transform = Transform3D(seat_basis, global_transform * seat_local)
	game.model.visible = true


func _sample_wave_bob(wx: float, wz: float, t: float) -> Vector3:
	# Returns Vector3(heave_y, pitch_rad, roll_rad); calmer on rivers/lakes, livelier on open ocean!
	var oc := World10KmConfig.ocean_signed_distance(wx, wz)
	if oc < 0.0 and game != null:
		# Sample bow/stern and port/starboard in the same wave field as the swimmer.
		var sea = game.ocean
		var p := Vector2(wx,wz)
		var bow := Vector2(sin(heading), cos(heading)) * 3.6
		var side := Vector2(cos(heading),-sin(heading)) * 1.3
		var dy: float = sea.height_at(p+bow) - sea.height_at(p-bow)
		var dx: float = sea.height_at(p+side) - sea.height_at(p-side)
		return Vector3(sea.height_at(p,-oc), -atan(dy/7.2), atan(dx/2.6))
	var amp := lerpf(0.38, 1.0, smoothstep(0.0, -85.0, oc))
	var heave := (sin(t * 1.85 + wx * 0.04) * 0.055 + cos(t * 1.25 + wz * 0.035) * 0.035) * amp
	var pitch := sin(t * 1.45 + wz * 0.05) * 0.028 * amp
	var roll := cos(t * 1.65 + wx * 0.05) * 0.036 * amp
	return Vector3(heave, pitch, roll)


func _pilot(delta: float) -> void:
	if game.menu_open:
		_exit_boat()
		return
	if game.overview_mode and game.has_method("return_to_player"):
		game.return_to_player()

	var kb_fwd := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var kb_rev := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var kb_left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var kb_right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	var kb_brake := Input.is_physical_key_pressed(KEY_SPACE)
	var kb_turbo := Input.is_key_pressed(KEY_SHIFT)
	var kb_horn := Input.is_physical_key_pressed(KEY_H)

	var hud_thr: float = _hud.get_throttle() if _hud else 0.0
	var hud_str: float = _hud.get_steer() if _hud else 0.0
	var hud_brk: bool = _hud.brake_held if _hud else false
	var hud_horn: bool = _hud.horn_held if _hud else false

	var throttle := clampf((1.0 if kb_fwd else 0.0) - (1.0 if kb_rev else 0.0) + hud_thr, -1.0, 1.0)
	var steer_in := clampf((1.0 if kb_right else 0.0) - (1.0 if kb_left else 0.0) + hud_str, -1.0, 1.0)
	var brake_in := kb_brake or hud_brk
	var turbo_in := kb_turbo or _turbo_toggle
	_set_horn(kb_horn or hud_horn)

	steer = lerpf(steer, steer_in, 1.0 - exp(-7.5 * delta))
	var top_spd := turbo_speed if turbo_in else cruise_speed
	var target_spd := 0.0
	if not brake_in:
		if throttle > 0.05:
			target_spd = top_spd * throttle
		elif throttle < -0.05:
			target_spd = max_reverse * throttle

	# Realistic water propulsion & hydrodynamic drag
	var accel := 16.0 if brake_in else ((11.5 if turbo_in else 7.8) if absf(throttle) > 0.05 else 3.2)
	speed = move_toward(speed, target_spd, accel * delta)

	# Realistic rudder turning (responsive at cruise + gentle low-speed dock thruster)
	var turn_authority := lerpf(0.72, 1.35, clampf(absf(speed) / 10.0, 0.0, 1.0))
	var dir_sign := -1.0 if speed < -0.2 else 1.0
	heading -= steer * turn_authority * dir_sign * delta

	var forward := Vector3(sin(heading), 0.0, cos(heading))
	var step := forward * (speed * delta)
	var next_x := clampf(global_position.x + step.x, game.WORLD_MIN_X, game.WORLD_MAX_X)
	var next_z := clampf(global_position.z + step.z, game.WORLD_MIN_Z, game.WORLD_MAX_Z)

	# Water-only boundary check (bow & stern probes stay in navigable water!)
	var probe_dir := forward * (3.6 if speed >= 0.0 else -3.6)
	var cur_wd := World10KmConfig.water_signed_distance(global_position.x, global_position.z)
	var next_wd := World10KmConfig.water_signed_distance(next_x + probe_dir.x, next_z + probe_dir.z)
	if next_wd < -1.4 or next_wd < cur_wd:
		global_position.x = next_x
		global_position.z = next_z
	else:
		# Smoothly slide along shoreline if angled, otherwise gently ground-stop
		var slide_x := World10KmConfig.water_signed_distance(next_x + probe_dir.x, global_position.z + probe_dir.z)
		var slide_z := World10KmConfig.water_signed_distance(global_position.x + probe_dir.x, next_z + probe_dir.z)
		if slide_x < -1.4:
			global_position.x = next_x
			speed *= 0.85
		elif slide_z < -1.4:
			global_position.z = next_z
			speed *= 0.85
		else:
			speed = move_toward(speed, 0.0, 26.0 * delta)

	# Wave buoyancy + planing bow rise + inward carve roll
	_wave_phase += delta * (1.0 + absf(speed) * 0.08)
	var bob := _sample_wave_bob(global_position.x, global_position.z, _wave_phase)
	var speed_frac := clampf(speed / turbo_speed, -0.3, 1.0)
	var target_pitch := -clampf(speed_frac, 0.0, 1.0) * 0.095 + bob.y
	var target_roll := -steer * clampf(absf(speed) / 14.0, 0.0, 1.0) * 0.20 + bob.z
	_pitch_visual = lerpf(_pitch_visual, target_pitch, 1.0 - exp(-6.0 * delta))
	_roll_visual = lerpf(_roll_visual, target_roll, 1.0 - exp(-6.5 * delta))

	global_position.y = WATERLINE_Y + bob.x + maxf(0.0, speed_frac) * 0.14
	rotation = Vector3(_pitch_visual, heading, _roll_visual)

	# Sync player body & chase camera
	var player: CharacterBody3D = game.player
	player.global_position = global_position + Vector3(0.0, 0.75, 0.0)
	player.velocity = Vector3(forward.x * speed, 0.0, forward.z * speed)

	if absf(speed) > 0.3:
		_fuel = maxf(10.0, _fuel - delta * (0.018 if turbo_in else 0.009))

	if _wake_sfx:
		var wf := clampf(absf(speed) / turbo_speed, 0.0, 1.0)
		_wake_sfx.pitch_scale = lerpf(0.78, 1.32, wf)
		_wake_sfx.volume_db = -42.0 if wf < 0.04 else lerpf(-22.0, 1.5, pow(wf, 0.7))

	# Spawn trailing wake foam discs behind propeller
	if absf(speed) > 1.4:
		_wake_accum += delta * lerpf(6.0, 22.0, clampf(absf(speed) / turbo_speed, 0.0, 1.0))
		while _wake_accum >= 1.0:
			_wake_accum -= 1.0
			_spawn_wake_disc()

	_camera_delay = maxf(0.0, _camera_delay - delta)
	if _camera_delay <= 0.0 and absf(speed) > 0.6:
		game.orbit.yaw = lerp_angle(game.orbit.yaw, heading - PI, 1.0 - exp(-3.4 * delta))
	game.orbit.update(player, game.camera, delta)
	_sync_captain_seat()
	if _hud:
		_hud.sync(_build_hud_state(turbo_in), delta)


func _build_hud_state(turbo_on: bool) -> Dictionary:
	return {
		"area": World10KmConfig.area_name_at(global_position),
		"speed": speed,
		"max_speed": turbo_speed if turbo_on else cruise_speed,
		"turbo": turbo_on,
		"fuel": _fuel,
		"beam_level": _beam_level,
	}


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
		_button.text = ("BOARD  •  %s" % boat_display_name) if is_touch else ("%s  •  Board (F)" % boat_display_name)
	else:
		if game.has_meta("nearby_car") and game.get_meta("nearby_car") == self:
			game.remove_meta("nearby_car")
		_button.visible = false


# --- Lightweight Pooled Wake Foam (1 Draw Call!) ---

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
	mat.render_priority = 1
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.material = mat
	_wake_mm.mesh = dm
	_wake_mm.instance_count = WAKE_COUNT

	_wake_pos.resize(WAKE_COUNT)
	_wake_offshore.resize(WAKE_COUNT)
	_wake_life.resize(WAKE_COUNT)
	var hide_xf := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -50, 0))
	for i in range(WAKE_COUNT):
		_wake_life[i] = 0.0
		_wake_mm.set_instance_transform(i, hide_xf)

	_wake_mmi = MultiMeshInstance3D.new()
	_wake_mmi.name = "BoatWake_" + name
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
	var stern := global_transform * Vector3(0.0, 0.0, -4.45)
	_wake_pos[i] = Vector3(stern.x, 0.03, stern.z)
	_wake_offshore[i] = -World10KmConfig.ocean_signed_distance(stern.x,stern.z)
	if _wake_life[i] <= 0.0:
		_wake_active += 1
	_wake_life[i] = 1.6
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
		var age := 1.0 - (lf / 1.6)
		var sc := lerpf(0.85, 3.1, age) * (1.0 - age * 0.45)
		var pos := _wake_pos[i]
		if _wake_offshore[i] > 0.0:
			pos.y += game.ocean.height_at(Vector2(pos.x,pos.z),_wake_offshore[i])
		_wake_mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(sc, 1.0, sc)), pos))
	if _wake_active <= 0 and _wake_mmi and _wake_mmi.visible:
		_wake_mmi.visible = false
