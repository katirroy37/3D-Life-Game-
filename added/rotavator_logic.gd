extends Node3D
## ============================================================
##  INDIAN ROTAVATOR LOGIC (3-Point Hitch + Jotai + Crop Cutting)
##  - Attaches / detaches cleanly to Indian Tractor (TractorHolder)
##  - Animates Rotavator_lowpoly.glb pivots:
##      Rotor_Spin (48 curved L-blades), PTO_Spin, Leveller_Pivot
##  - Lays realistic 3D furrowed dark tilled-soil strips (1 draw call)
##  - Real-time crop cutting (FarmlandLayer: paddy, wheat, mustard)
##    + grass clearing (NaturalGrassLayer, GrassLayer)
##  - Pooled 3D soil clod + golden/green cut-crop chaff particles (1 draw call)
##  - Realistic PTO gear & churning earth SFX + hitch clank SFX
## ============================================================

const HITCH_RANGE := 6.0
const HITCH_LOCAL_Z := 2.325      # Exact mount offset behind Tractor_Root (+Z is rear)
const LIFT_HEIGHT_M := 0.34       # Raised transport ground clearance
const TILL_DEPTH_Y := -0.025      # Slight blade engagement into topsoil
const FURROW_SPACING := 0.45      # Distance between stamped furrow strips
const MAX_FURROW_STRIPS := 1400   # ~630 m of continuous ploughed furrows (1 draw call!)
const PARTICLE_COUNT := 96        # Pooled soil clods + cut crop chaff (1 draw call!)
const BLADE_HALF_WIDTH := 0.80    # 1.60 m swath matches 1.48 m rotor + side disc
const BLADE_HALF_DEPTH := 0.56

var game = null
var attached_tractor = null
var _body_col: StaticBody3D = null
var _col_shape: CollisionShape3D = null

# Built-in Rotavator_lowpoly.glb animated pivots
var _rotor_spin: Node3D = null
var _pto_spin: Node3D = null
var _leveller_pivot: Node3D = null

# Hitch / Hydraulic / PTO state
var is_attached := false
var lift_up := true               # true = raised transport, false = lowered tilling
var _lift_t := 1.0                # 0.0 = ground-engaged, 1.0 = fully raised
var pto_on := false
var _attach_blend := 1.0
var _attach_from_xf := Transform3D.IDENTITY
var _last_furrow_pos := Vector3(1e9, 0.0, 1e9)
var _leveller_phase := 0.0
var _cut_scan_accum := 0.0
var _particle_accum := 0.0

# Gameplay farm telemetry
var tilled_area_m2 := 0.0
var crops_cut := 0
var grass_cleared := 0
var _recently_cut_crop := 0.0

# World-space pooled MultiMeshes (1 draw call each!)
var _furrow_mmi: MultiMeshInstance3D = null
var _furrow_mm: MultiMesh = null
var _furrow_cursor := 0
var _furrow_used := 0

var _part_mmi: MultiMeshInstance3D = null
var _part_mm: MultiMesh = null
var _part_pos: PackedVector3Array = PackedVector3Array()
var _part_vel: PackedVector3Array = PackedVector3Array()
var _part_rot: PackedVector3Array = PackedVector3Array()
var _part_life: PackedFloat32Array = PackedFloat32Array()
var _part_max_life: PackedFloat32Array = PackedFloat32Array()
var _part_scale: PackedFloat32Array = PackedFloat32Array()
var _part_cursor := 0
var _active_particles := 0
var _rng := RandomNumberGenerator.new()

# Cached XZ positions of active flora/crop MultiMeshes for fast <0.05ms cutting
var _mm_cache: Dictionary = {} # instance_id -> {mmi, is_crop, xz: PackedVector2Array, cut: PackedByteArray, world_aabb: AABB}
var _ray := PhysicsRayQueryParameters3D.new()

# Audio
var _till_sfx: AudioStreamPlayer = null
var _clank_sfx: AudioStreamPlayer = null

func _ready() -> void:
	add_to_group("rotavators")
	_rng.seed = 202648
	_body_col = get_node_or_null("RotavatorCollision") as StaticBody3D
	if _body_col:
		_col_shape = _body_col.get_node_or_null("CollisionShape3D") as CollisionShape3D

	_rotor_spin = find_child("Rotor_Spin", true, false) as Node3D
	_pto_spin = find_child("PTO_Spin", true, false) as Node3D
	_leveller_pivot = find_child("Leveller_Pivot", true, false) as Node3D

	_setup_audio()

const ROTA_TILL_WAV: AudioStreamWAV = preload("res://environment/assets/p2/rotavator_till.res")
const ROTA_CLANK_WAV: AudioStreamWAV = preload("res://environment/assets/p2/hitch_clank.res")

func _setup_audio() -> void:
	_till_sfx = AudioStreamPlayer.new()
	_till_sfx.name = "RotavatorTillSFX"
	_till_sfx.stream = ROTA_TILL_WAV
	_till_sfx.volume_db = -6.0
	add_child(_till_sfx)

	_clank_sfx = AudioStreamPlayer.new()
	_clank_sfx.name = "RotavatorClankSFX"
	_clank_sfx.stream = ROTA_CLANK_WAV
	_clank_sfx.volume_db = 1.0
	add_child(_clank_sfx)

func _play_clank(pitch := 1.0, vol := 1.0) -> void:
	if _clank_sfx and _clank_sfx.stream:
		_clank_sfx.pitch_scale = pitch
		_clank_sfx.volume_db = vol
		_clank_sfx.play()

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
		_ensure_world_pools()

func _set_collision_enabled(enabled: bool) -> void:
	if _body_col:
		_body_col.collision_layer = 1 if enabled else 0
	if _col_shape:
		_col_shape.disabled = not enabled

# --- Public API called by tractor_logic.gd ---

func can_attach_to(tractor: Node3D) -> bool:
	if is_attached or tractor == null:
		return false
	var hitch_world := tractor.global_transform * Vector3(0.0, 0.4, HITCH_LOCAL_Z)
	var d := Vector2(global_position.x - hitch_world.x, global_position.z - hitch_world.z).length()
	var d_center := Vector2(global_position.x - tractor.global_position.x, global_position.z - tractor.global_position.z).length()
	return d <= HITCH_RANGE or d_center <= HITCH_RANGE + 1.5

func attach_to(tractor: Node3D) -> void:
	if is_attached or tractor == null:
		return
	_acquire_game()
	attached_tractor = tractor
	is_attached = true
	lift_up = true
	_lift_t = 1.0
	pto_on = false
	_attach_from_xf = global_transform
	_attach_blend = 0.0
	_last_furrow_pos = Vector3(1e9, 0.0, 1e9)
	_set_collision_enabled(false)
	_play_clank(1.0, 1.5)

func detach() -> void:
	if not is_attached:
		return
	is_attached = false
	pto_on = false
	lift_up = false
	_lift_t = 0.0
	if _till_sfx and _till_sfx.playing:
		_till_sfx.stop()
	# Settle cleanly onto ground right where the rotavator is
	var gx := global_position.x
	var gz := global_position.z
	var gy := _sample_ground_y(Vector3(gx, global_position.y + 1.2, gz), global_position.y)
	global_position = Vector3(gx, gy, gz)
	rotation = Vector3(0.0, rotation.y, 0.0)
	if _leveller_pivot:
		_leveller_pivot.rotation.x = 0.0
	attached_tractor = null
	_set_collision_enabled(true)
	_play_clank(0.84, 0.5)

func toggle_lift() -> void:
	if not is_attached:
		return
	lift_up = not lift_up
	# Intuitive farming UX: lowering auto-engages PTO blades; raising disengages PTO!
	pto_on = not lift_up
	_play_clank(1.18 if lift_up else 0.92, -1.0)

func toggle_pto() -> void:
	if not is_attached:
		return
	pto_on = not pto_on
	_play_clank(1.30 if pto_on else 0.88, -1.5)

func get_lift_fraction() -> float:
	return _lift_t

func is_ground_engaged() -> bool:
	return is_attached and _lift_t < 0.28 and _attach_blend >= 0.95

func is_actively_tilling() -> bool:
	return is_ground_engaged() and pto_on

func get_tilling_drag_factor() -> float:
	if not is_attached:
		return 0.0
	if is_actively_tilling():
		return 1.0 # Full soil & crop tilling load
	if is_ground_engaged():
		return 0.65 # Dragging unpowered blades in dirt
	return 0.08 # Light carried implement weight in transport mode

# --- Per-frame physics update ---

func _physics_process(delta: float) -> void:
	if not is_attached and _active_particles <= 0:
		if _till_sfx and _till_sfx.playing:
			_till_sfx.stop()
		return
	_acquire_game()
	if _part_mmi != null and _active_particles > 0:
		_update_particles(delta)
	if _recently_cut_crop > 0.0:
		_recently_cut_crop = maxf(0.0, _recently_cut_crop - delta)

	if not is_attached or attached_tractor == null or not is_instance_valid(attached_tractor):
		if _till_sfx and _till_sfx.playing:
			_till_sfx.stop()
		return

	# Smoothly raise/lower hydraulic 3-point hitch
	var target_lift := 1.0 if lift_up else 0.0
	_lift_t = move_toward(_lift_t, target_lift, 2.3 * delta)
	var eased_lift := _lift_t * _lift_t * (3.0 - 2.0 * _lift_t)

	# Compute exact hitched world transform behind Tractor
	var local_y := lerpf(TILL_DEPTH_Y, LIFT_HEIGHT_M, eased_lift)
	var local_pitch := -deg_to_rad(6.5) * eased_lift # Tilts rear trailing flap cleanly upward in transport
	var local_xf := Transform3D(Basis(Vector3.RIGHT, local_pitch), Vector3(0.0, local_y, HITCH_LOCAL_Z))
	var target_xf: Transform3D = attached_tractor.global_transform * local_xf

	if _attach_blend < 1.0:
		_attach_blend = minf(1.0, _attach_blend + delta * 3.1)
		var s := _attach_blend * _attach_blend * (3.0 - 2.0 * _attach_blend)
		global_transform = _attach_from_xf.interpolate_with(target_xf, s)
	else:
		global_transform = target_xf

	var tractor_speed: float = absf(float(attached_tractor.get("speed"))) if attached_tractor.get("speed") != null else 0.0
	var active_till := is_actively_tilling()
	var moving := tractor_speed > 0.30

	# Spin 48 curved L-blades + yellow PTO shaft
	if pto_on:
		var blade_omega := 23.0 if active_till else 18.0
		if _rotor_spin:
			_rotor_spin.rotation.x += blade_omega * delta
		if _pto_spin:
			_pto_spin.rotation.z += 30.0 * delta

	# Trailing leveller flap bounces smoothly over freshly turned soil clods
	if _leveller_pivot:
		var target_flap := 0.0
		if active_till and moving:
			_leveller_phase += delta * (14.0 + tractor_speed * 2.5)
			target_flap = -0.14 - 0.055 * sin(_leveller_phase) - 0.03 * cos(_leveller_phase * 2.1)
		elif is_ground_engaged():
			target_flap = -0.07
		_leveller_pivot.rotation.x = lerpf(_leveller_pivot.rotation.x, target_flap, 1.0 - exp(-12.0 * delta))

	# Dynamic PTO / Soil-Churning Audio
	_update_sfx(active_till, moving, tractor_speed)

	# Real-time soil tilling (furrows) + crop/grass cutting + soil clod/chaff particles!
	if active_till and moving:
		_step_tilling_and_cutting(delta, tractor_speed)
	elif active_till and _part_mmi != null:
		# Stationary spinning blades in soil still kick up occasional soil clods!
		_particle_accum += delta * 10.0
		while _particle_accum >= 1.0:
			_particle_accum -= 1.0
			_spawn_till_particle(false, 0.55)

func _update_sfx(active_till: bool, moving: bool, spd: float) -> void:
	if _till_sfx == null or _till_sfx.stream == null:
		return
	if pto_on:
		if not _till_sfx.playing:
			_till_sfx.play()
		if active_till and moving:
			var spd_f := clampf(spd / 5.5, 0.0, 1.0)
			var crop_boost := 1.5 if _recently_cut_crop > 0.0 else 0.0
			_till_sfx.volume_db = lerpf(-2.0, 2.5, spd_f) + crop_boost
			_till_sfx.pitch_scale = lerpf(0.86, 1.16, spd_f)
		elif active_till:
			_till_sfx.volume_db = -4.0
			_till_sfx.pitch_scale = 0.84
		else:
			# Raised PTO spinning freely in air
			_till_sfx.volume_db = -8.5
			_till_sfx.pitch_scale = 1.08
	else:
		if _till_sfx.playing:
			_till_sfx.stop()

# --- Furrowed Tilled Soil Strips + Real Crop/Grass Cutting ---

func _step_tilling_and_cutting(delta: float, tractor_speed: float) -> void:
	var blade_world := global_transform * Vector3(0.0, 0.08, 0.0)

	# 1. Cut overlapping crops (FarmlandLayer) & grass (NaturalGrassLayer / GrassLayer)
	_cut_scan_accum += delta
	if _cut_scan_accum >= 0.045: # ~22 Hz scan (super responsive & <0.05 ms CPU)
		_cut_scan_accum = 0.0
		var cut_res := _cut_vegetation_under_blades(blade_world)
		var c_crop: int = int(cut_res[0])
		var c_grass: int = int(cut_res[1])
		if c_crop > 0:
			crops_cut += c_crop
			_recently_cut_crop = 0.45
			for _i in mini(c_crop * 2, 10):
				_spawn_till_particle(true, clampf(tractor_speed / 4.5, 0.7, 1.4))
		if c_grass > 0:
			grass_cleared += c_grass
			for _i in mini(c_grass, 5):
				_spawn_till_particle(false, clampf(tractor_speed / 4.5, 0.6, 1.2))

	# 2. Stamp continuous dark 3D furrowed earth strips along travel path
	var dist_sq := Vector2(blade_world.x - _last_furrow_pos.x, blade_world.z - _last_furrow_pos.z).length_squared()
	if dist_sq >= FURROW_SPACING * FURROW_SPACING:
		if _try_stamp_furrow(blade_world):
			_last_furrow_pos = blade_world
			tilled_area_m2 += FURROW_SPACING * 1.46

	# 3. Continuous churning soil clod + dust spray behind the blades
	var rate := lerpf(16.0, 48.0, clampf(tractor_speed / 5.5, 0.0, 1.0))
	_particle_accum += delta * rate
	while _particle_accum >= 1.0:
		_particle_accum -= 1.0
		_spawn_till_particle(_recently_cut_crop > 0.0 and _rng.randf() < 0.35, clampf(tractor_speed / 4.5, 0.6, 1.4))

func _can_till_collider(col: Object, hit_pos: Vector3) -> bool:
	if hit_pos.y < 0.02 and game != null and game.has_method("river_center"):
		if absf(hit_pos.z - float(game.river_center(hit_pos.x))) < 27.5:
			return false
	if col is Node:
		var n: Node = col as Node
		var check_name := (String(n.name) + "/" + (String(n.get_parent().name) if n.get_parent() else "")).to_lower()
		if check_name.contains("bridge") or check_name.contains("house") or check_name.contains("ramp") or check_name.contains("car"):
			return false
	return true

func _try_stamp_furrow(blade_world: Vector3) -> bool:
	if _furrow_mm == null:
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return false

	var excl: Array[RID] = []
	if game and game.player:
		excl.append(game.player.get_rid())
	if _body_col:
		excl.append(_body_col.get_rid())
	if attached_tractor and attached_tractor.get("_car_body") != null:
		excl.append(attached_tractor._car_body.get_rid())
	_ray.exclude = excl
	_ray.collision_mask = 1

	var right_dir := global_transform.basis.x
	right_dir.y = 0.0
	if right_dir.length_squared() < 1e-4:
		right_dir = Vector3.RIGHT
	else:
		right_dir = right_dir.normalized()

	var fwd_dir := -global_transform.basis.z # Rotavator front is -Z (toward Tractor)
	fwd_dir.y = 0.0
	if fwd_dir.length_squared() < 1e-4:
		fwd_dir = Vector3.FORWARD
	else:
		fwd_dir = fwd_dir.normalized()

	# Probe center, left, right, front for exact terrain height & slope conformation
	var p_c := blade_world
	_ray.from = Vector3(p_c.x, p_c.y + 1.5, p_c.z)
	_ray.to = Vector3(p_c.x, p_c.y - 2.0, p_c.z)
	var hc := space.intersect_ray(_ray)
	if not hc or not _can_till_collider(hc["collider"], hc["position"]):
		return false

	var pos_c: Vector3 = hc["position"]
	var nrm: Vector3 = hc["normal"]
	if nrm.y < 0.55:
		return false # Too steep cliff/wall

	# Build ground-hugging orthonormal basis aligned with rotavator travel direction
	var up_v := nrm.normalized()
	var x_v := right_dir - up_v * right_dir.dot(up_v)
	if x_v.length_squared() < 1e-4:
		x_v = Vector3.RIGHT
	else:
		x_v = x_v.normalized()
	var z_v := x_v.cross(up_v).normalized()
	var ground_basis := Basis(x_v, up_v, z_v)

	# Stamp 3D furrowed earth strip cleanly +2.2 cm above ground (zero z-fighting!)
	var xf := Transform3D(ground_basis, pos_c + up_v * 0.022)
	_furrow_mm.set_instance_transform(_furrow_cursor, xf)
	_furrow_cursor = (_furrow_cursor + 1) % MAX_FURROW_STRIPS
	_furrow_used = mini(_furrow_used + 1, MAX_FURROW_STRIPS)
	_furrow_mm.visible_instance_count = _furrow_used
	if _furrow_mmi and not _furrow_mmi.visible:
		_furrow_mmi.visible = true
	return true

func _sample_ground_y(from_pos: Vector3, fallback_y: float) -> float:
	var space := get_world_3d().direct_space_state
	if space == null:
		return fallback_y
	var excl: Array[RID] = []
	if game and game.player:
		excl.append(game.player.get_rid())
	if _body_col:
		excl.append(_body_col.get_rid())
	_ray.exclude = excl
	_ray.collision_mask = 1
	_ray.from = from_pos
	_ray.to = from_pos + Vector3.DOWN * 3.5
	var hit := space.intersect_ray(_ray)
	return float(hit["position"].y) if hit else fallback_y

func _cut_vegetation_under_blades(blade_world: Vector3) -> Array:
	if game == null:
		return [0, 0]
	var cut_crops := 0
	var cut_grass := 0

	# Precompute blade bar inverse XZ frame (rotavator local X = width, local Z = length)
	var bx := blade_world.x
	var bz := blade_world.z
	var rx := global_transform.basis.x
	var rx_len := Vector2(rx.x, rx.z).length()
	var ux := Vector2(rx.x, rx.z) / maxf(rx_len, 1e-4)
	var uz := Vector2(-ux.y, ux.x) # perpendicular forward/back axis in XZ

	# Collect village flora layers + any streamed 10 km farmland crop batches
	var candidate_mmis: Array = []
	for spec in [
		["FarmlandLayer", true],
		["NaturalGrassLayer", false],
		["GrassLayer", false],
	]:
		var layer := game.get_node_or_null(String(spec[0])) as Node3D
		if layer == null or not layer.visible:
			continue
		for ch in layer.get_children():
			if ch is MultiMeshInstance3D and ch.visible:
				candidate_mmis.append([ch, bool(spec[1])])
	for smmi in get_tree().get_nodes_in_group("streamed_farmland_crops"):
		if smmi is MultiMeshInstance3D and is_instance_valid(smmi) and smmi.visible:
			candidate_mmis.append([smmi, true])

	# Prune evicted tile entries from cache occasionally
	if _mm_cache.size() > 64:
		for cid in _mm_cache.keys():
			if not is_instance_valid(_mm_cache[cid]["mmi"]):
				_mm_cache.erase(cid)

	for pair in candidate_mmis:
		var mmi: MultiMeshInstance3D = pair[0]
		var is_crop: bool = bool(pair[1])
		var mm := mmi.multimesh
		if mm == null or mm.instance_count <= 0:
			continue

		# Quick world-AABB reject (skips 98%+ of chunks in O(1)!)
		var id := mmi.get_instance_id()
		var entry: Dictionary
		if _mm_cache.has(id):
			entry = _mm_cache[id]
			var wa: AABB = entry["aabb"]
			if bx + 1.2 < wa.position.x or bx - 1.2 > wa.end.x or bz + 1.2 < wa.position.z or bz - 1.2 > wa.end.z:
				continue
		else:
			var aabb: AABB = mm.custom_aabb
			if aabb.size.length_squared() < 1e-4:
				aabb = mmi.get_aabb()
			var wa := mmi.global_transform * aabb
			if bx + 1.2 < wa.position.x or bx - 1.2 > wa.end.x or bz + 1.2 < wa.position.z or bz - 1.2 > wa.end.z:
				continue
			# Lazily cache XZ positions once for this MultiMesh chunk!
			var cache_cnt := mm.instance_count
			var cache_xzs := PackedVector2Array()
			cache_xzs.resize(cache_cnt)
			var cache_cuts := PackedByteArray()
			cache_cuts.resize(cache_cnt)
			var gxf := mmi.global_transform
			for i in range(cache_cnt):
				var wp: Vector3 = gxf * mm.get_instance_transform(i).origin
				cache_xzs[i] = Vector2(wp.x, wp.z)
				cache_cuts[i] = 0
			entry = {"mmi": mmi, "is_crop": is_crop, "xz": cache_xzs, "cut": cache_cuts, "aabb": wa}
			_mm_cache[id] = entry

		var xzs: PackedVector2Array = entry["xz"]
		var cuts: PackedByteArray = entry["cut"]
		var cnt := xzs.size()
		for i in range(cnt):
			if cuts[i] != 0:
				continue
			var dx := xzs[i].x - bx
			var dz := xzs[i].y - bz
			if absf(dx) > 1.15 or absf(dz) > 1.15:
				continue
			var lx := absf(dx * ux.x + dz * ux.y)
			var lz := absf(dx * uz.x + dz * uz.y)
			if lx <= BLADE_HALF_WIDTH and lz <= BLADE_HALF_DEPTH:
				cuts[i] = 1
				# Flatten / remove cut stalk cleanly so dark ploughed furrow shows!
				var cur_t := mm.get_instance_transform(i)
				mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ZERO), cur_t.origin + Vector3(0.0, -2.5, 0.0)))
				if is_crop:
					cut_crops += 1
				else:
					cut_grass += 1

	return [cut_crops, cut_grass]

# --- World-Space Pooled Furrow & Particle MultiMeshes (2 Draw Calls Total!) ---

func _ensure_world_pools() -> void:
	if game == null or _furrow_mmi != null:
		return

	# 1. Furrowed Dark Tilled-Soil MultiMesh (1 draw call for up to 1,400 strips!)
	_furrow_mm = MultiMesh.new()
	_furrow_mm.transform_format = MultiMesh.TRANSFORM_3D
	_furrow_mm.mesh = _build_furrow_mesh()
	_furrow_mm.instance_count = MAX_FURROW_STRIPS
	_furrow_mm.visible_instance_count = 0

	_furrow_mmi = MultiMeshInstance3D.new()
	_furrow_mmi.name = "RotavatorTilledSoil"
	_furrow_mmi.multimesh = _furrow_mm
	_furrow_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_furrow_mmi.extra_cull_margin = 500.0
	_furrow_mmi.visible = false # Zero draw calls until player actually tills soil!
	game.add_child(_furrow_mmi)

	# 2. Pooled 3D Soil Clod + Cut Crop Chaff Particles (1 draw call for 96 particles!)
	_part_mm = MultiMesh.new()
	_part_mm.transform_format = MultiMesh.TRANSFORM_3D
	_part_mm.use_colors = true
	var pm := BoxMesh.new()
	pm.size = Vector3(0.085, 0.055, 0.085)
	var pmat := StandardMaterial3D.new()
	pmat.vertex_color_use_as_albedo = true
	pmat.roughness = 0.92
	pm.material = pmat
	_part_mm.mesh = pm
	_part_mm.instance_count = PARTICLE_COUNT

	_part_pos.resize(PARTICLE_COUNT)
	_part_vel.resize(PARTICLE_COUNT)
	_part_rot.resize(PARTICLE_COUNT)
	_part_life.resize(PARTICLE_COUNT)
	_part_max_life.resize(PARTICLE_COUNT)
	_part_scale.resize(PARTICLE_COUNT)
	var hide_xf := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0.0, -50.0, 0.0))
	for i in range(PARTICLE_COUNT):
		_part_life[i] = 0.0
		_part_max_life[i] = 0.5
		_part_scale[i] = 1.0
		_part_mm.set_instance_transform(i, hide_xf)
		_part_mm.set_instance_color(i, Color(0.26, 0.17, 0.10))

	_part_mmi = MultiMeshInstance3D.new()
	_part_mmi.name = "RotavatorParticles"
	_part_mmi.multimesh = _part_mm
	_part_mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_part_mmi.extra_cull_margin = 500.0
	_part_mmi.visible = false # Zero draw calls & zero tris when idle!
	game.add_child(_part_mmi)

func _build_furrow_mesh() -> ArrayMesh:
	# 5 sculpted parallel plough ridges across 1.46 m width x 0.64 m length (zero textures, rich moist earth look!)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)

	var cols := 11 # 5 raised ridges + 6 dark troughs/edges across X
	var half_w := 0.73
	var half_l := 0.32
	var xs: PackedFloat32Array = PackedFloat32Array()
	var ys: PackedFloat32Array = PackedFloat32Array()
	var cols_c: Array[Color] = []

	for c in range(cols):
		var u := float(c) / float(cols - 1)
		var x := lerpf(-half_w, half_w, u)
		xs.append(x)
		if c == 0 or c == cols - 1:
			ys.append(-0.015) # Feather outer edges smoothly into surrounding terrain
			cols_c.append(Color(0.32, 0.22, 0.13))
		elif c % 2 == 1:
			# Raised freshly turned soil ridge crest
			ys.append(0.042)
			cols_c.append(Color(0.34, 0.22, 0.12))
		else:
			# Deep moist shadow furrow trough
			ys.append(0.006)
			cols_c.append(Color(0.17, 0.10, 0.055))

	for c in range(cols - 1):
		var v00 := Vector3(xs[c], ys[c], -half_l)
		var v10 := Vector3(xs[c + 1], ys[c + 1], -half_l)
		var v11 := Vector3(xs[c + 1], ys[c + 1], half_l)
		var v01 := Vector3(xs[c], ys[c], half_l)
		var c0 := cols_c[c]
		var c1 := cols_c[c + 1]

		st.set_color(c0); st.add_vertex(v00)
		st.set_color(c1); st.add_vertex(v10)
		st.set_color(c1); st.add_vertex(v11)

		st.set_color(c0); st.add_vertex(v00)
		st.set_color(c1); st.add_vertex(v11)
		st.set_color(c0); st.add_vertex(v01)

	st.generate_normals()
	var mesh := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.roughness = 0.96
	mat.metallic = 0.0
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mesh.surface_set_material(0, mat)
	return mesh

func _spawn_till_particle(is_crop_chaff: bool, intensity: float) -> void:
	if _part_mm == null:
		return
	var i := _part_cursor
	_part_cursor = (_part_cursor + 1) % PARTICLE_COUNT

	# Spawn across the 1.42 m spinning rotor width behind the blades
	var rx := _rng.randf_range(-0.68, 0.68)
	var rz := _rng.randf_range(0.05, 0.36)
	var spawn_pos := global_transform * Vector3(rx, _rng.randf_range(0.06, 0.22), rz)

	# Kick particles backward (+Z in rotavator local) and upward!
	var back_dir := global_transform.basis.z.normalized()
	var right_dir := global_transform.basis.x.normalized()
	var vel := (
		back_dir * _rng.randf_range(1.6, 3.6) * intensity
		+ Vector3.UP * _rng.randf_range(1.4, 3.4) * intensity
		+ right_dir * _rng.randf_range(-0.85, 0.85)
	)
	_part_pos[i] = spawn_pos
	_part_vel[i] = vel
	_part_rot[i] = Vector3(_rng.randf_range(0.0, TAU), _rng.randf_range(0.0, TAU), _rng.randf_range(0.0, TAU))
	var life := _rng.randf_range(0.45, 0.85) if is_crop_chaff else _rng.randf_range(0.35, 0.68)
	if _part_life[i] <= 0.0:
		_active_particles += 1
	_part_life[i] = life
	_part_max_life[i] = life
	_part_scale[i] = _rng.randf_range(0.75, 1.45)
	if _part_mmi and not _part_mmi.visible:
		_part_mmi.visible = true

	var col: Color
	if is_crop_chaff:
		# Bright golden wheat/mustard & fresh green paddy stalk bits!
		col = Color(0.84, 0.72, 0.22) if _rng.randf() < 0.6 else Color(0.34, 0.62, 0.20)
	else:
		# Rich dark moist soil clods & warm earthy dust specks
		var r := _rng.randf()
		if r < 0.65:
			col = Color(0.25, 0.16, 0.09)
		elif r < 0.88:
			col = Color(0.42, 0.30, 0.18)
		else:
			col = Color(0.58, 0.48, 0.34)
	_part_mm.set_instance_color(i, col)

func _update_particles(delta: float) -> void:
	var hide_xf := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0.0, -50.0, 0.0))
	for i in range(PARTICLE_COUNT):
		var life := _part_life[i]
		if life <= 0.0:
			continue
		life -= delta
		_part_life[i] = life
		if life <= 0.0:
			_part_mm.set_instance_transform(i, hide_xf)
			_active_particles = maxi(0, _active_particles - 1)
			continue
		var v := _part_vel[i]
		v.y -= 10.5 * delta
		v *= (1.0 - minf(1.8 * delta, 0.25))
		_part_vel[i] = v
		var p := _part_pos[i] + v * delta
		_part_pos[i] = p
		var r := _part_rot[i] + Vector3(5.0, 7.0, 4.0) * delta
		_part_rot[i] = r
		var frac := clampf(life / maxf(_part_max_life[i], 0.01), 0.0, 1.0)
		var sc := _part_scale[i] * (0.35 + 0.65 * frac)
		var b := Basis.from_euler(r) * Basis.from_scale(Vector3(sc, sc * 0.75, sc))
		_part_mm.set_instance_transform(i, Transform3D(b, p))
	if _active_particles <= 0 and _part_mmi and _part_mmi.visible:
		_part_mmi.visible = false
