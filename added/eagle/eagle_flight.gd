extends Node3D
## Realistic soaring sky eagle AI for 3D Life City.
## Features:
##   1. Organic thermal soaring (elliptical drift + smooth climb/glide waves)
##   2. Cross-village roaming between sky zones (Aangan, Pond, River, Bridges, Meadows)
##   3. Occasional dramatic swoop/dive over river, pond, or open meadows + pull-up climb
##   4. Live terrain raycast clearance floor (never clips hills, trees, roofs, or water)
##   5. Dynamic Flight / Glide / Flap animation blending + physical turn banking
##   6. Subtle spatial 3D eagle cry when passing nearby (global flock cooldown)
##   7. Auto-LOD switching between Eagle.glb (detail) and Eagle_Far.glb (distant)

const EAGLE_DETAIL_SCENE: PackedScene = preload("res://added/eagle/Eagle.glb")
const EAGLE_FAR_SCENE: PackedScene = preload("res://added/eagle/Eagle_Far.glb")

enum BehaviorState { SOAR, ROAM, SWOOP, RECOVER }

# Shared sky patrol zones across 3D Life City (verified well above ridges & trees)
const SKY_ZONES: Array[Dictionary] = [
	{"name": "Aangan Home", "pos": Vector3(0.0, 27.0, 2.0), "radius": 24.0},
	{"name": "Aangan High Sky", "pos": Vector3(18.0, 46.0, -24.0), "radius": 40.0},
	{"name": "Village Pond", "pos": Vector3(62.0, 34.0, -16.0), "radius": 30.0},
	{"name": "North Ridge", "pos": Vector3(-8.0, 50.0, -68.0), "radius": 32.0},
	{"name": "West Lane", "pos": Vector3(-68.0, 35.0, -8.0), "radius": 32.0},
	{"name": "South Meadow", "pos": Vector3(10.0, 33.0, 68.0), "radius": 30.0},
	{"name": "North River", "pos": Vector3(16.0, 64.0, -175.0), "radius": 46.0},
	{"name": "East Bridge", "pos": Vector3(135.0, 70.0, -75.0), "radius": 44.0},
	{"name": "West Bridge", "pos": Vector3(-150.0, 48.0, -65.0), "radius": 44.0},
	{"name": "South Fields", "pos": Vector3(-24.0, 42.0, 138.0), "radius": 42.0},
	{"name": "Riverside House", "pos": Vector3(26.0, 34.0, -335.0), "radius": 34.0},
	{"name": "Lighthouse Island", "pos": Vector3(220.0, 62.0, -340.0), "radius": 44.0},
	{"name": "Far-Bank Hills", "pos": Vector3(-140.0, 46.0, -365.0), "radius": 48.0},
]

# Safe open swoop targets over flowing river, pond, and flat open meadows
const SWOOP_SPOTS: Array[Dictionary] = [
	{"name": "River Center", "pos": Vector3(12.0, 14.0, -186.0)},
	{"name": "River East", "pos": Vector3(92.0, 14.0, -182.0)},
	{"name": "River West", "pos": Vector3(-108.0, 14.0, -190.0)},
	{"name": "Village Pond", "pos": Vector3(44.0, 13.5, -24.0)},
	{"name": "South Meadow", "pos": Vector3(-16.0, 14.5, 112.0)},
	{"name": "West Meadow", "pos": Vector3(-84.0, 15.5, 18.0)},
	{"name": "East Meadow", "pos": Vector3(76.0, 15.5, 22.0)},
	{"name": "Far Bank Meadow", "pos": Vector3(-55.0, 14.5, -295.0)},
	{"name": "Lighthouse Coast", "pos": Vector3(155.0, 16.0, -295.0)},
]

# Shared procedural eagle cry WAVs and flock-wide cooldown so eagles never spam audio
static var _cry_streams: Array[AudioStreamWAV] = []
static var _next_global_cry_ms: int = 0

@export var zone_label := "Sky"
@export_range(2.0, 40.0, 0.1) var speed_mps := 8.5
@export_range(6.0, 250.0, 0.5) var orbit_radius_m := 34.0
@export_range(0.55, 1.45, 0.05) var orbit_aspect := 0.90
@export_range(0.0, 25.0, 0.5) var wander_amplitude_m := 4.5
@export var turn_right := true
@export_range(0.0, 20.0, 0.1) var altitude_variation_m := 3.2
@export_range(0.0, 360.0, 1.0) var initial_phase_deg := 0.0
@export_range(0.5, 3.0, 0.05) var bird_scale := 1.25
@export var use_distant_model := false
@export var auto_lod := true
@export_range(30.0, 300.0, 5.0) var lod_distance_m := 95.0
@export_range(0.5, 1.8, 0.05) var base_animation_speed := 1.0
@export var cast_ground_shadow := false

# Realistic behavior controls
@export var can_roam := true
@export var can_swoop := true
@export var stay_near_home := false
@export_range(0.0, 600.0, 10.0) var home_roam_radius_m := 0.0
@export_range(0.0, 1.0, 0.05) var roam_chance := 0.45
@export_range(0.0, 1.0, 0.05) var swoop_chance := 0.35
@export_range(8.0, 25.0, 0.5) var swoop_min_clearance_m := 12.0
@export var enable_cry_sound := true
@export_range(40.0, 240.0, 5.0) var cry_trigger_distance_m := 145.0

var bird: Node3D
var player: AnimationPlayer
var heading := Vector3.FORWARD
var state: int = BehaviorState.SOAR

var _bird_near: Node3D = null
var _bird_far: Node3D = null
var _player_near: AnimationPlayer = null
var _player_far: AnimationPlayer = null
var _cam_dist := 0.0
var _dist_timer := 0.0
var _sim_accum := 0.0
var _anim_active := true
var _within_render_cap := true

var _cry_player: AudioStreamPlayer3D
var _rng := RandomNumberGenerator.new()
var _using_far := false
var _home_anchor := Vector3.ZERO
var _current_anchor := Vector3.ZERO
var _current_radius := 34.0
var _target_anchor := Vector3.ZERO
var _target_radius := 34.0
var _swoop_target := Vector3.ZERO
var _swoop_exit_dir := Vector3.FORWARD
var _swoop_timer := 0.0
var _roam_timer := 0.0
var _state_decision_timer := 0.0
var _thermal_time := 0.0
var _turn_dir := 1.0

var _pos := Vector3.ZERO
var _speed := 8.5
var _bank := 0.0
var _yaw_rate := 0.0
var _climb_rate := 0.0
var _safe_floor_y := 0.0
var _ground_check_timer := 0.0

var _current_clip := "Flight"
var _anim_lock_timer := 0.0
var _lod_timer := 0.0
var _cry_check_timer := 0.0
var _local_cry_cooldown := 0.0
var _voice_pitch := 1.0


func _ready() -> void:
	_rng.seed = hash(name) ^ int(initial_phase_deg * 137.0) ^ 0x5EED10
	_home_anchor = global_position
	_current_anchor = _home_anchor
	_current_radius = orbit_radius_m
	_turn_dir = 1.0 if turn_right else -1.0
	_speed = speed_mps
	_voice_pitch = _rng.randf_range(0.92, 1.09)

	var a0 := deg_to_rad(initial_phase_deg)
	_thermal_time = _rng.randf_range(0.0, 25.0)
	_pos = _current_anchor + Vector3(
		cos(a0) * _current_radius,
		sin(a0) * altitude_variation_m * 0.5,
		sin(a0) * _current_radius * orbit_aspect * _turn_dir
	)
	heading = Vector3(
		-sin(a0) * _current_radius,
		0.0,
		cos(a0) * _current_radius * orbit_aspect * _turn_dir
	).normalized()
	_safe_floor_y = _pos.y - 22.0

	# Stagger first behavior decisions so the 10 eagles act organically at different times
	_state_decision_timer = _rng.randf_range(7.0, 22.0)
	_lod_timer = fposmod(initial_phase_deg * 0.013, 0.55)
	_dist_timer = fposmod(initial_phase_deg * 0.007, 0.25)
	_ground_check_timer = _rng.randf_range(0.05, 0.30)
	_cry_check_timer = _rng.randf_range(3.0, 9.0)
	_local_cry_cooldown = _rng.randf_range(6.0, 18.0)

	if enable_cry_sound and DisplayServer.get_name() != "headless":
		_attach_cry_player(self)

	_mount_model(use_distant_model, _current_clip, fposmod(initial_phase_deg * 0.037, 4.0))
	_refresh_cam_distance()
	_apply_bird_transform()


func _process(delta: float) -> void:
	if bird == null:
		return
	var dt := minf(delta, 0.06)

	_dist_timer -= dt
	if _dist_timer <= 0.0:
		_dist_timer = 0.25
		_refresh_cam_distance()

	# Distance-tiered simulation throttling (keeps trajectories exact via accumulated step_dt)
	var sim_interval := 0.0
	var max_step := 0.06
	if _cam_dist >= 260.0:
		sim_interval = 0.16
		max_step = 0.20
	elif _cam_dist >= 135.0:
		sim_interval = 0.05
		max_step = 0.12

	_sim_accum += dt
	if sim_interval > 0.0 and _sim_accum < sim_interval:
		if auto_lod:
			_lod_timer -= dt
			if _lod_timer <= 0.0:
				_lod_timer = 0.55
				_check_lod()
		return

	var step_dt := minf(_sim_accum, max_step)
	_sim_accum = 0.0
	_thermal_time += step_dt

	_ground_check_timer -= step_dt
	if _ground_check_timer <= 0.0:
		if _cam_dist >= 260.0:
			_ground_check_timer = 2.4
		elif _cam_dist >= 135.0:
			_ground_check_timer = 1.1
		else:
			_ground_check_timer = 0.28 if (state == BehaviorState.SWOOP or state == BehaviorState.ROAM) else 0.55
		_sample_ground_floor()

	_update_behavior(step_dt)
	_apply_bird_transform()
	if _anim_active:
		_update_animation_state(step_dt)

	if auto_lod:
		_lod_timer -= step_dt
		if _lod_timer <= 0.0:
			_lod_timer = 0.55
			_check_lod()

	if enable_cry_sound:
		_update_cry_audio(step_dt)


func _refresh_cam_distance() -> void:
	var vp := get_viewport()
	if vp == null:
		_cam_dist = 0.0
		_anim_active = true
		_within_render_cap = true
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		_cam_dist = 0.0
		_anim_active = true
		_within_render_cap = true
		return
	_cam_dist = cam.global_position.distance_to(_pos)
	var max_vis := 400.0 if (OS.has_feature("mobile") or OS.has_feature("web")) else 560.0
	_within_render_cap = _cam_dist <= max_vis
	_anim_active = _cam_dist < 185.0
	if bird != null:
		bird.visible = _within_render_cap
	if player != null:
		player.active = _anim_active and _within_render_cap


func _ensure_lod_slot(far: bool) -> void:
	if far and _bird_far != null:
		return
	if not far and _bird_near != null:
		return
	var scene: PackedScene = EAGLE_FAR_SCENE if far else EAGLE_DETAIL_SCENE
	if scene == null:
		push_error("Missing eagle PackedScene (far=%s)" % str(far))
		return
	var inst := scene.instantiate() as Node3D
	inst.name = "EagleFarMesh" if far else "EagleMesh"
	inst.visible = false
	add_child(inst)
	_configure_meshes(inst)

	var anim_p: AnimationPlayer = null
	var players := inst.find_children("*", "AnimationPlayer", true, false)
	if players.size() > 0:
		anim_p = players[0] as AnimationPlayer
		for anim_name: String in ["Flight", "Glide", "Flap"]:
			if anim_p.has_animation(anim_name):
				anim_p.get_animation(anim_name).loop_mode = Animation.LOOP_LINEAR
		anim_p.active = false
	else:
		push_error("Missing AnimationPlayer in eagle model")

	if far:
		_bird_far = inst
		_player_far = anim_p
	else:
		_bird_near = inst
		_player_near = anim_p


func _mount_model(far: bool, clip_name: String, seek_time: float) -> void:
	_ensure_lod_slot(far)
	var target_bird: Node3D = _bird_far if far else _bird_near
	var target_player: AnimationPlayer = _player_far if far else _player_near
	if target_bird == null:
		set_process(false)
		return

	# Hide and deactivate inactive LOD slot without freeing (eliminates mid-flight GC/instantiate spikes)
	var other_bird: Node3D = _bird_near if far else _bird_far
	var other_player: AnimationPlayer = _player_near if far else _player_far
	if other_bird != null:
		other_bird.visible = false
	if other_player != null:
		other_player.active = false

	_using_far = far
	bird = target_bird
	player = target_player
	bird.visible = _within_render_cap

	if player != null:
		var chosen := clip_name if player.has_animation(clip_name) else "Flight"
		if player.has_animation(chosen):
			_current_clip = chosen
			player.active = true
			player.play(chosen)
			player.speed_scale = base_animation_speed
			var anim_len: float = maxf(player.get_animation(chosen).length, 0.01)
			player.seek(fposmod(seek_time, anim_len), true)
			player.active = _anim_active and _within_render_cap


func _configure_meshes(root_node: Node) -> void:
	var allow_shadow := cast_ground_shadow and not OS.has_feature("mobile")
	for child in root_node.find_children("*", "MeshInstance3D", true, false):
		var mi := child as MeshInstance3D
		if mi:
			mi.cast_shadow = (
				GeometryInstance3D.SHADOW_CASTING_SETTING_ON
				if allow_shadow
				else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			)
			mi.extra_cull_margin = 1.8


func _sample_ground_floor() -> void:
	var world_3d := get_world_3d()
	if world_3d == null:
		return
	var space := world_3d.direct_space_state
	if space == null:
		return

	# Check beneath the eagle AND 20m & 45m ahead along flight path so it smoothly climbs over ridges in advance
	var max_ground := -20.0
	var horiz_dir := Vector3(heading.x, 0.0, heading.z)
	if horiz_dir.length_squared() > 0.001:
		horiz_dir = horiz_dir.normalized()
	else:
		horiz_dir = Vector3.FORWARD

	# Use single downward ray for distant soaring eagles; 3-ray look-ahead when near or maneuvering
	var use_single := (_cam_dist >= 135.0 and state == BehaviorState.SOAR)
	if use_single:
		var from := Vector3(_pos.x, maxf(_pos.y + 55.0, 110.0), _pos.z)
		var to := Vector3(_pos.x, -25.0, _pos.z)
		var q := PhysicsRayQueryParameters3D.create(from, to)
		var hit := space.intersect_ray(q)
		if hit:
			max_ground = maxf(max_ground, hit.position.y)
	else:
		for offset_dist: float in [0.0, 20.0, 45.0]:
			var probe_xz := _pos + horiz_dir * offset_dist
			var from := Vector3(probe_xz.x, maxf(_pos.y + 55.0, 110.0), probe_xz.z)
			var to := Vector3(probe_xz.x, -25.0, probe_xz.z)
			var q := PhysicsRayQueryParameters3D.create(from, to)
			var hit := space.intersect_ray(q)
			if hit:
				max_ground = maxf(max_ground, hit.position.y)

	if max_ground > -19.0:
		if max_ground > _safe_floor_y:
			_safe_floor_y = lerpf(_safe_floor_y, max_ground, 0.75)
		else:
			_safe_floor_y = lerpf(_safe_floor_y, max_ground, 0.35)


func _query_ground_at(xz_pos: Vector3) -> float:
	var world_3d := get_world_3d()
	if world_3d == null:
		return 0.0
	var space := world_3d.direct_space_state
	if space == null:
		return 0.0
	var q := PhysicsRayQueryParameters3D.create(
		Vector3(xz_pos.x, 120.0, xz_pos.z),
		Vector3(xz_pos.x, -25.0, xz_pos.z)
	)
	var hit := space.intersect_ray(q)
	return hit.position.y if hit else 0.0


func _update_behavior(dt: float) -> void:
	var desired_dir := heading
	var target_speed := speed_mps
	var max_turn_rate := 0.85
	var min_clearance := 18.0

	match state:
		BehaviorState.SOAR:
			desired_dir = _compute_soar_direction()
			target_speed = speed_mps * (1.0 - clampf(_climb_rate * 0.04, -0.12, 0.14))
			max_turn_rate = clampf((speed_mps / maxf(_current_radius, 12.0)) * 2.4, 0.45, 1.15)
			_state_decision_timer -= dt
			if _state_decision_timer <= 0.0:
				_pick_next_behavior()

		BehaviorState.ROAM:
			_roam_timer += dt
			var to_target := _target_anchor - _pos
			var horiz_dist := Vector2(to_target.x, to_target.z).length()
			var target_y := maxf(_target_anchor.y, _safe_floor_y + 22.0)
			# Subtle natural weave during long cross-village flights
			var horiz_to := Vector3(to_target.x, 0.0, to_target.z).normalized() if horiz_dist > 0.1 else Vector3.FORWARD
			var side := horiz_to.cross(Vector3.UP).normalized()
			var weave := side * sin(_thermal_time * 0.45) * 0.14
			var y_step := clampf((target_y - _pos.y) / maxf(horiz_dist, 28.0), -0.22, 0.28)
			desired_dir = (horiz_to + weave + Vector3.UP * y_step).normalized()
			target_speed = speed_mps * 1.18
			max_turn_rate = 0.68

			if horiz_dist <= maxf(_target_radius * 1.12, 24.0) or _roam_timer > 42.0:
				_enter_soar_at_target()

		BehaviorState.SWOOP:
			_swoop_timer += dt
			min_clearance = swoop_min_clearance_m
			var safe_dive_y := maxf(_swoop_target.y, _safe_floor_y + swoop_min_clearance_m)
			var aim_point := Vector3(_swoop_target.x, safe_dive_y, _swoop_target.z)
			var to_dive := aim_point - _pos
			var horiz_dist := Vector2(to_dive.x, to_dive.z).length()
			var horiz_dir := Vector3(to_dive.x, 0.0, to_dive.z).normalized() if horiz_dist > 0.1 else heading

			if horiz_dist > 22.0:
				# Diving down toward river / pond / meadow
				var pitch_slope := clampf((safe_dive_y - _pos.y) / maxf(horiz_dist, 18.0), -0.36, 0.16)
				desired_dir = (horiz_dir + Vector3.UP * pitch_slope).normalized()
				target_speed = speed_mps * 1.48
				max_turn_rate = 0.92
			else:
				# Graceful low skim just above the river / meadow before pulling up
				_swoop_exit_dir = horiz_dir
				var skim_slope := clampf((safe_dive_y + 1.5 - _pos.y) * 0.08, -0.06, 0.18)
				desired_dir = (_swoop_exit_dir + Vector3.UP * skim_slope).normalized()
				target_speed = speed_mps * 1.38
				max_turn_rate = 0.70

			if horiz_dist < 14.0 or _pos.y <= safe_dive_y + 1.2 or _swoop_timer > 11.5:
				state = BehaviorState.RECOVER
				_swoop_timer = 0.0
				_swoop_exit_dir = Vector3(heading.x, 0.0, heading.z).normalized()

		BehaviorState.RECOVER:
			_swoop_timer += dt
			min_clearance = swoop_min_clearance_m
			var climb_goal_y := maxf(_current_anchor.y - 2.0, _safe_floor_y + 22.0)
			# Pull up smoothly in a gentle rising curve back to soaring height
			var turn_vec := _swoop_exit_dir.rotated(Vector3.UP, -_turn_dir * _swoop_timer * 0.22)
			var climb_slope := clampf((climb_goal_y - _pos.y) * 0.045, 0.08, 0.34)
			desired_dir = (turn_vec + Vector3.UP * climb_slope).normalized()
			target_speed = speed_mps * 0.96
			max_turn_rate = 0.72

			if _pos.y >= climb_goal_y - 2.0 or _swoop_timer > 7.5:
				state = BehaviorState.SOAR
				_state_decision_timer = _rng.randf_range(12.0, 24.0)

	# Steer heading smoothly toward desired_dir with physical yaw & pitch limits
	var prev_horiz := Vector3(heading.x, 0.0, heading.z)
	if prev_horiz.length_squared() < 0.0001:
		prev_horiz = Vector3.FORWARD
	prev_horiz = prev_horiz.normalized()

	var des_horiz := Vector3(desired_dir.x, 0.0, desired_dir.z)
	if des_horiz.length_squared() < 0.0001:
		des_horiz = prev_horiz
	des_horiz = des_horiz.normalized()

	var signed_yaw := prev_horiz.signed_angle_to(des_horiz, Vector3.UP)
	var max_step := max_turn_rate * dt
	var applied_yaw := clampf(signed_yaw, -max_step, max_step)
	var new_horiz := prev_horiz.rotated(Vector3.UP, applied_yaw).normalized()

	var prev_pitch := asin(clampf(heading.y, -0.85, 0.85))
	var des_pitch := asin(clampf(desired_dir.y, -0.42, 0.38))
	# Proactive smooth nose-up climb if approaching terrain/ridge clearance floor
	var hard_min_y := _safe_floor_y + min_clearance
	if _pos.y < hard_min_y + 4.0:
		var climb_urgency := clampf((hard_min_y + 4.0 - _pos.y) / 8.0, 0.0, 1.0)
		des_pitch = maxf(des_pitch, lerpf(0.14, 0.42, climb_urgency))
	var new_pitch := lerpf(prev_pitch, des_pitch, 1.0 - exp(-dt * 3.6))

	heading = (new_horiz * cos(new_pitch) + Vector3.UP * sin(new_pitch)).normalized()
	_speed = lerpf(_speed, target_speed, 1.0 - exp(-dt * 2.2))

	var prev_y := _pos.y
	_pos += heading * (_speed * dt)
	_climb_rate = (_pos.y - prev_y) / maxf(dt, 0.001)

	# Coordinated physical wing banking into turns
	# Positive applied_yaw = counter-clockwise (LEFT turn) -> negative bank;
	# Negative applied_yaw = clockwise (RIGHT turn) -> positive bank.
	_yaw_rate = applied_yaw / maxf(dt, 0.001)
	var lat_accel := -_yaw_rate * _speed
	var target_bank := clampf(atan(lat_accel * 1.35 / 9.81), -0.64, 0.64)
	_bank = lerpf(_bank, target_bank, 1.0 - exp(-dt * 4.2))


func _compute_soar_direction() -> Vector3:
	var offset := _pos - _current_anchor
	var offset_xz := Vector3(offset.x, 0.0, offset.z)
	var r := offset_xz.length()
	if r < 0.5:
		offset_xz = Vector3(1.0, 0.0, 0.0)
		r = 1.0
	var radial := offset_xz / r

	# Tangent for clockwise (_turn_dir = +1) or counter-clockwise (_turn_dir = -1) orbit
	var tangent := Vector3(-radial.z * _turn_dir, 0.0, radial.x * _turn_dir)

	# Organic radial wander around the soaring ring
	var dynamic_r := _current_radius + sin(_thermal_time * 0.38) * wander_amplitude_m
	var radial_error := clampf((dynamic_r - r) / maxf(_current_radius * 0.55, 10.0), -0.85, 0.85)
	var steer_xz := (tangent + radial * radial_error).normalized()

	# Gentle thermal height wave well above terrain floor
	var wave_y := altitude_variation_m * (
		0.68 * sin(_thermal_time * 0.32)
		+ 0.32 * sin(_thermal_time * 0.67 + 1.2)
	)
	var desired_y := maxf(_current_anchor.y + wave_y, _safe_floor_y + 20.0)
	var pitch_y := clampf((desired_y - _pos.y) * 0.055, -0.22, 0.24)
	return (steer_xz + Vector3.UP * pitch_y).normalized()


func _pick_next_behavior() -> void:
	var roll := _rng.randf()

	# Try a swoop/dive over a nearby open river, pond, or meadow
	if can_swoop and roll < swoop_chance:
		var spot := _choose_swoop_spot()
		if not spot.is_empty():
			var p: Vector3 = spot["pos"]
			var ground_y := _query_ground_at(p)
			_swoop_target = Vector3(p.x, maxf(p.y, ground_y + swoop_min_clearance_m), p.z)
			state = BehaviorState.SWOOP
			_swoop_timer = 0.0
			# Occasional dramatic eagle cry right as it begins a dive
			if enable_cry_sound and _rng.randf() < 0.55:
				_try_play_cry(true)
			return

	# Try a cross-village roaming flight to another sky zone
	if can_roam and roll < swoop_chance + roam_chance:
		var zone := _choose_roam_zone()
		if not zone.is_empty():
			_target_anchor = zone["pos"]
			_target_radius = float(zone["radius"])
			state = BehaviorState.ROAM
			_roam_timer = 0.0
			return

	# Otherwise stay soaring in a calm thermal, occasionally reversing circle direction
	if _rng.randf() < 0.35:
		_turn_dir = -_turn_dir
	_state_decision_timer = _rng.randf_range(12.0, 24.0)


func _choose_roam_zone() -> Dictionary:
	# Home guardian stays close to Aangan Home / Pond / High Sky so home always has an eagle
	if stay_near_home:
		if _current_anchor.distance_to(_home_anchor) > 30.0:
			return {"name": zone_label, "pos": _home_anchor, "radius": orbit_radius_m}
		var home_options := [SKY_ZONES[0], SKY_ZONES[1], SKY_ZONES[2]]
		return home_options[_rng.randi() % home_options.size()]

	var candidates: Array[Dictionary] = []
	for z in SKY_ZONES:
		var zp: Vector3 = z["pos"]
		var d := _pos.distance_to(zp)
		var within_home := home_roam_radius_m <= 0.0 or _home_anchor.distance_to(zp) <= home_roam_radius_m
		if d > 55.0 and d < 340.0 and within_home:
			candidates.append(z)
	if candidates.is_empty():
		return {"name": zone_label, "pos": _home_anchor, "radius": orbit_radius_m}
	return candidates[_rng.randi() % candidates.size()]


func _choose_swoop_spot() -> Dictionary:
	var candidates: Array[Dictionary] = []
	for s in SWOOP_SPOTS:
		var sp: Vector3 = s["pos"]
		var d := Vector2(_pos.x - sp.x, _pos.z - sp.z).length()
		if stay_near_home:
			if d > 35.0 and d < 120.0:
				candidates.append(s)
		else:
			if d > 45.0 and d < 185.0:
				candidates.append(s)
	if candidates.is_empty():
		return {}
	return candidates[_rng.randi() % candidates.size()]


func _enter_soar_at_target() -> void:
	_current_anchor = _target_anchor
	_current_radius = _target_radius
	# Pick clockwise/CCW turn matching arrival tangent so entry into orbit has zero jerk
	var offset_xz := Vector3(_pos.x - _current_anchor.x, 0.0, _pos.z - _current_anchor.z)
	var heading_xz := Vector3(heading.x, 0.0, heading.z)
	if offset_xz.length_squared() > 1.0 and heading_xz.length_squared() > 0.01:
		var cross_y := offset_xz.cross(heading_xz).y
		_turn_dir = -1.0 if cross_y > 0.0 else 1.0
	state = BehaviorState.SOAR
	_state_decision_timer = _rng.randf_range(14.0, 28.0)


func _apply_bird_transform() -> void:
	if bird == null:
		return
	var rot_basis := Basis.looking_at(heading, Vector3.UP, true) * Basis(Vector3.BACK, _bank)
	bird.global_transform = Transform3D(rot_basis.scaled_local(Vector3.ONE * bird_scale), _pos)
	if _cry_player != null:
		_cry_player.global_position = _pos


func _update_animation_state(dt: float) -> void:
	if player == null:
		return

	_anim_lock_timer = maxf(0.0, _anim_lock_timer - dt)

	var desired := "Flight"
	var force_switch := false

	if state == BehaviorState.SWOOP:
		desired = "Glide"
		force_switch = true
	elif state == BehaviorState.RECOVER:
		desired = "Flap"
		force_switch = true
	elif _climb_rate > 0.36:
		desired = "Flap"
	elif _climb_rate < -0.14 or (absf(_bank) > 0.22 and _climb_rate <= 0.14):
		desired = "Glide"
	elif state == BehaviorState.ROAM:
		desired = "Flight"
	else:
		desired = "Flight"

	if (force_switch or _anim_lock_timer <= 0.0) and desired != _current_clip and player.has_animation(desired):
		_current_clip = desired
		player.play(desired, 0.35 if force_switch else 0.48)
		_anim_lock_timer = 1.6 if force_switch else (2.2 if desired == "Flap" else 3.6)

	if _current_clip == "Flap":
		var climb_boost := clampf(0.96 + maxf(_climb_rate, 0.0) * 0.18, 0.92, 1.32)
		player.speed_scale = base_animation_speed * climb_boost
	else:
		player.speed_scale = base_animation_speed


func _check_lod() -> void:
	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return
	var dist := cam.global_position.distance_to(_pos)
	_cam_dist = dist
	var thresh := minf(lod_distance_m, 60.0) if OS.has_feature("mobile") else lod_distance_m
	var want_far := _using_far
	if _using_far and dist < thresh - 14.0:
		want_far = false
	elif not _using_far and dist > thresh + 18.0:
		want_far = true

	if want_far != _using_far:
		var prev_pos := player.current_animation_position if player != null else 0.0
		_mount_model(want_far, _current_clip, prev_pos)
		_apply_bird_transform()


# --- Procedural Distant 3D Eagle Cry Audio ---

func _attach_cry_player(parent_node: Node3D) -> void:
	if _cry_streams.is_empty():
		_build_cry_streams()
	_cry_player = AudioStreamPlayer3D.new()
	_cry_player.name = "EagleCry3D"
	_cry_player.unit_size = 26.0
	_cry_player.max_distance = 175.0
	_cry_player.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	_cry_player.volume_db = -13.5
	_cry_player.max_db = -9.0
	parent_node.add_child(_cry_player)


func _update_cry_audio(dt: float) -> void:
	if _cry_player == null:
		return
	_local_cry_cooldown = maxf(0.0, _local_cry_cooldown - dt)
	_cry_check_timer -= dt
	if _cry_check_timer > 0.0:
		return
	_cry_check_timer = _rng.randf_range(3.5, 7.5)
	if _local_cry_cooldown > 0.0:
		return
	_try_play_cry(false)


func _try_play_cry(is_swoop_call: bool) -> void:
	if _cry_player == null or _cry_streams.is_empty() or _cry_player.playing:
		return
	var now_ms := Time.get_ticks_msec()
	if now_ms < _next_global_cry_ms:
		return

	var vp := get_viewport()
	if vp == null:
		return
	var cam := vp.get_camera_3d()
	if cam == null:
		return
	var dist := cam.global_position.distance_to(_pos)
	if dist > cry_trigger_distance_m:
		return

	# Higher probability when close overhead or diving
	var chance := 0.55 if is_swoop_call else (0.38 if dist < 75.0 else 0.18)
	if _rng.randf() > chance:
		return

	_cry_player.global_position = _pos
	_cry_player.stream = _cry_streams[_rng.randi() % _cry_streams.size()]
	_cry_player.pitch_scale = _voice_pitch * _rng.randf_range(0.97, 1.04)
	_cry_player.volume_db = -12.0 if is_swoop_call else -14.5
	_cry_player.play()

	_local_cry_cooldown = _rng.randf_range(24.0, 42.0)
	_next_global_cry_ms = now_ms + _rng.randi_range(14000, 26000)


static func _build_cry_streams() -> void:
	# Load pre-baked soaring raptor calls (eliminates startup sin/pow synthesis overhead)
	var p0 := "res://environment/assets/p2/eagle_cry_0.res"
	var p1 := "res://environment/assets/p2/eagle_cry_1.res"
	if ResourceLoader.exists(p0) and ResourceLoader.exists(p1):
		var s0 := load(p0) as AudioStreamWAV
		var s1 := load(p1) as AudioStreamWAV
		if s0 != null and s1 != null:
			_cry_streams.append(s0)
			_cry_streams.append(s1)
			return
	_cry_streams.append(_synth_eagle_call(1.18, false))
	_cry_streams.append(_synth_eagle_call(1.06, true))


static func _synth_eagle_call(duration_s: float, double_chirp: bool) -> AudioStreamWAV:
	const RATE := 22050
	var count := int(RATE * duration_s)
	var samples := PackedFloat32Array()
	samples.resize(count)

	var phase1 := 0.0
	var phase2 := 0.0
	var noise_state := 1234567
	var lp := 0.0

	for i in count:
		var t := float(i) / float(RATE)
		var u := t / duration_s
		var env := 0.0
		var freq := 2350.0

		if not double_chirp:
			# Long soaring sky cry: gentle rise then graceful descending whistle ("keeeee-ah")
			if u < 0.78:
				var k := u / 0.78
				var attack := smoothstep(0.0, 0.14, k)
				var release := 1.0 - smoothstep(0.68, 1.0, k)
				env = attack * release
				freq = 2520.0 + 260.0 * sin(k * PI) - 620.0 * pow(k, 1.45)
				freq += 42.0 * sin(TAU * 19.0 * t) * (0.4 + 0.6 * k)
		else:
			# Two shorter airy calls ("klee... kleeee")
			if u < 0.34:
				var k1 := u / 0.34
				env = smoothstep(0.0, 0.18, k1) * (1.0 - smoothstep(0.65, 1.0, k1)) * 0.85
				freq = 2640.0 + 180.0 * sin(k1 * PI) - 440.0 * k1
				freq += 36.0 * sin(TAU * 22.0 * t)
			elif u >= 0.44 and u < 0.84:
				var k2 := (u - 0.44) / 0.40
				env = smoothstep(0.0, 0.16, k2) * (1.0 - smoothstep(0.65, 1.0, k2))
				freq = 2780.0 + 200.0 * sin(k2 * PI) - 660.0 * pow(k2, 1.35)
				freq += 45.0 * sin(TAU * 18.0 * t)

		phase1 += TAU * freq / float(RATE)
		phase2 += TAU * (freq * 2.01) / float(RATE)

		# Subtle breathy air noise (xorshift)
		noise_state = (noise_state * 1103515245 + 12345) & 0x7fffffff
		var breath := (float(noise_state) / 1073741824.0 - 1.0) * 0.065

		var raw := (sin(phase1) * 0.78 + sin(phase2) * 0.16 + breath) * env
		# Gentle single-pole low-pass to keep the whistle silky & distant rather than harsh
		lp = lp * 0.42 + raw * 0.58
		samples[i] = lp

	# Add subtle open-sky distance echo (+175ms at 22% amplitude)
	var delay_samples := int(0.175 * float(RATE))
	var buf := PackedByteArray()
	buf.resize(count * 2)
	for i in count:
		var s := samples[i]
		if i >= delay_samples:
			s += samples[i - delay_samples] * 0.22
		buf.encode_s16(i * 2, int(clampf(s, -0.92, 0.92) * 14500.0))

	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.loop_mode = AudioStreamWAV.LOOP_DISABLED
	wav.data = buf
	return wav
