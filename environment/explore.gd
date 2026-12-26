extends Node3D

const Motorcycle = preload("res://player/motorcycle.gd")
const OrbitCamera = preload("res://player/orbit_camera.gd")
const Controls = preload("res://controls/explore_controls.gd")
const BikeHUD = preload("res://ui/bike_hud.gd")
const VillageMapView = preload("res://ui/village_map_view.gd")
const IndiaMapAtlasUI = preload("res://ui/india_map_atlas_ui.gd")
const NavCompassHUD = preload("res://ui/nav_compass_hud.gd")
const MiniMapHUD = preload("res://ui/mini_map_hud.gd")
const BoatFleet = preload("res://added/boat_fleet.gd")
const KestrelPlacements = preload("res://world/india/placements/kestrel.gd")
const KestrelFactory = preload("res://features/vehicles/kestrel/kestrel_factory.gd")
const WorldSectorStreamer = preload("res://environment/world_sector_streamer.gd")
const Sagar = preload("res://environment/ocean/sagar.gd")
var ocean := Sagar.new()
const SPAWN := Vector3(1.0, .15, 16.0)
const WALK_SPEED := 2.45
const RUN_SPEED := 6.2
const GRAVITY := 20.0
const JUMP_SPEED := 5.8
const WORLD_MIN_X := World10KmConfig.PLAYABLE_MIN_X
const WORLD_MAX_X := World10KmConfig.PLAYABLE_MAX_X
const WORLD_MIN_Z := World10KmConfig.PLAYABLE_MIN_Z
const WORLD_MAX_Z := World10KmConfig.PLAYABLE_MAX_Z

signal menu_requested
signal nav_layout_saved(norm_pos: Vector2)

@onready var player: CharacterBody3D = $Player
@onready var camera: Camera3D = $Player/Eyes
@onready var overview: Camera3D = $Overview
@onready var model := get_node_or_null("Player/Model")
@onready var orbit := OrbitCamera.new(player)
var controls := Controls.new()
var bike_hud: Control
var bike_control_cfg := {
	"hud_scale": 1.20,
	"hud_opacity": 0.92,
	"steer_mode": "buttons",
	"show_switchgear": true,
}
var show_fps_overlay := false
var fps_label: Label
var _fps_accum := 0.0
var _fps_frames := 0
var start_in_menu := false
var menu_open := false
var overview_mode := false
var camera_sensitivity := 1.0
var jump_buffer := 0.0
var grace := 0.0
var boundary_notice := 0.0
var sector_streamer: Node = null
var control_session: ControlSession = null
var _menu_settled := false
var _shader_warmup_holder: Node3D = null
var _shader_warmup_frames := 0
var _india_map_overlay: Control = null
var _india_map_view: Control = null
var _india_map_atlas: Control = null
var _india_map_info: Label = null
var _india_map_mode_btn: Button = null
var _india_map_tp_btn: Button = null
var _india_map_wp_btn: Button = null
var _india_map_target_pos := Vector3(1.0, 0.15, 16.0)
var _india_map_target_label := ""
var _india_map_has_target := false
var nav_compass: Control = null
var mini_map: Control = null
var nav_hud_cfg: Dictionary = {
	"show_compass": true,
	"show_minimap": true,
	"shape": "circle",
	"rotation_mode": "heading",
	"auto_zoom": true,
	"map_size": 144.0,
	"opacity": 0.92,
	"show_roads": true,
	"show_waypoint": true,
	"show_landmarks": true,
	"norm_x": 0.015,
	"norm_y": 0.020,
}
var nav_waypoint_active := false
var nav_waypoint_pos := Vector3.ZERO
var nav_waypoint_label := ""
var _nav_hud_edit_mode := false
var _last_nav_layout_sig := ""

func _ready() -> void:
	setup_bike()
	enable_world_shadows()
	$HUD/Layout.hide()
	controls.menu_open = start_in_menu
	controls.has_menu = start_in_menu
	menu_open = start_in_menu
	bike_hud = BikeHUD.new()
	bike_hud.visible = false
	bike_hud.apply_settings(bike_control_cfg)
	bike_hud.action_pressed.connect(on_bike_hud_action)
	$HUD.add_child(controls)
	$HUD.add_child(bike_hud)
	_setup_nav_hud()
	_setup_india_map_overlay()
	_setup_fps_overlay()
	$HUD.add_child(preload("res://ui/india_regions.gd").new())
	controls.bike_hud_active = true
	controls.command.connect(on_command)
	controls.look.connect(rotate_view)
	controls.zoom.connect(orbit.change_zoom)
	if menu_open:
		activate_menu_camera()
	else:
		camera.current = true
	camera.fov = 64
	camera.near = 0.2
	camera.position = Vector3(0,1.26,0) + Vector3.BACK.rotated(Vector3.RIGHT,orbit.pitch)*orbit.zoom
	camera.rotation.x = orbit.pitch
	if not start_in_menu and (OS.has_feature("web") or OS.has_feature("mobile")):
		apply_graphics(false, 70.0, 0.72, 0, 1024, 0, 0, show_fps_overlay)
		camera.far = 1150.0
	else:
		camera.far = 1150.0 if (OS.has_feature("web") or OS.has_feature("mobile")) else 1600.0
	control_session = ControlSession.new()
	control_session.name = "ControlSession"
	add_child(control_session)
	control_session.control_changed.connect(_on_control_changed)
	sector_streamer = WorldSectorStreamer.new()
	sector_streamer.name = "WorldSectorStreamer"
	add_child(sector_streamer)
	sector_streamer.setup(self)
	ocean.name = "Sagar"
	add_child(ocean)
	ocean.setup(player, sector_streamer.world_10km.get_generator().ocean_materials())
	orbit.ocean = ocean
	_setup_boats()
	_setup_kestrel()
	if OS.has_feature("web") or OS.has_feature("mobile"):
		sector_streamer.set_low_mobile_mode(true)
	if DisplayServer.get_name() != "headless":
		_warmup_10km_shaders()

func _setup_boats() -> void:
	if get_node_or_null("BoatFleet") != null:
		return
	var fleet := BoatFleet.new()
	fleet.name = "BoatFleet"
	add_child(fleet)
	fleet.spawn_fleet()

func _on_control_changed(_prev_id: StringName, current_id: StringName) -> void:
	var bgm := get_node_or_null("/root/GameBGM")
	if bgm != null and bgm.has_method("set_vehicle_active"):
		bgm.set_vehicle_active(current_id != ControlSession.PLAYER_ID)

func _setup_kestrel() -> void:
	if get_node_or_null("Kestrel04") != null:
		return
	for spec: Dictionary in KestrelPlacements.entries():
		var kestrel := KestrelFactory.create(spec["definition"], String(spec["name"]))
		if kestrel == null:
			push_error("Invalid Kestrel definition for %s" % String(spec["id"]))
			continue
		kestrel.name = String(spec["id"])
		var xz: Vector2 = spec["xz"]
		var ky: float = sector_streamer.sample_height(xz.x, xz.y) if sector_streamer else 0.15
		kestrel.position = Vector3(xz.x, ky + 0.04, xz.y)
		kestrel.rotation.y = float(spec["yaw"])
		add_child(kestrel)

func enable_world_shadows() -> void:
	for group_name: String in ["RiverAndBridge"]:
		var group := get_node_or_null(group_name)
		if group == null:
			continue
		for child in group.get_children():
			if child is MeshInstance3D and child.mesh:
				var rp: String = child.mesh.resource_path
				if rp.ends_with("GradedLandscape.res"):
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
	if sector_streamer != null:
		sector_streamer.sync_now()

func set_menu_mode(open: bool) -> void:
	menu_open = open
	_menu_settled = false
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
		if sector_streamer != null:
			sector_streamer.sync_now()

func apply_graphics(msaa: bool, max_shadow: float, render_scale: float = 1.0, shadow_splits: int = -1, shadow_atlas: int = 2048, soft_quality: int = 1, target_fps: int = 0, fps_on: bool = false) -> void:
	var vp := get_viewport()
	if vp:
		vp.msaa_3d = Viewport.MSAA_2X if msaa else Viewport.MSAA_DISABLED
		var sc := clampf(render_scale, 0.5, 1.0)
		# On 1080p+ mobile screens in Low-End Mobile mode, cap scale at 0.56 (~605p, BGMI Smooth spec)
		# to maximize Adreno 613/619 TBDR fill-rate while keeping crisp handheld visuals.
		if OS.has_feature("mobile") and soft_quality == 0 and mini(vp.size.x, vp.size.y) >= 1000:
			sc = minf(sc, 0.56)
		if sc < 0.99:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = sc
		else:
			vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			vp.scaling_3d_scale = 1.0
	if has_node("WarmMorningSun"):
		var sun := $WarmMorningSun as DirectionalLight3D
		var eff_shadow := clampf(max_shadow, 60.0, 100.0) if (soft_quality == 0 and OS.has_feature("mobile")) else max_shadow
		sun.directional_shadow_max_distance = eff_shadow
		if shadow_splits == 0:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		elif shadow_splits >= 1:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	var eff_atlas := 1024 if (soft_quality == 0 and OS.has_feature("mobile")) else shadow_atlas
	RenderingServer.directional_shadow_atlas_set_size(clampi(eff_atlas, 1024, 4096), false)
	var sq := RenderingServer.SHADOW_QUALITY_HARD
	if soft_quality == 1:
		sq = RenderingServer.SHADOW_QUALITY_SOFT_LOW
	elif soft_quality >= 2:
		sq = RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM
	RenderingServer.directional_soft_shadow_filter_set_quality(sq)
	var is_mobile_or_low := OS.has_feature("mobile") or OS.has_feature("web") or soft_quality == 0
	var env_node := get_node_or_null("MorningAtmosphere") as WorldEnvironment
	if env_node and env_node.environment:
		# Full-screen multi-pass glow & adjustment hurt Adreno 619 TBDR fill rate & VRAM.
		env_node.environment.glow_enabled = not is_mobile_or_low
		env_node.environment.adjustment_enabled = soft_quality >= 1 and not OS.has_feature("mobile")
		env_node.environment.fog_enabled = true
		env_node.environment.fog_density = 0.00105 if is_mobile_or_low else 0.00076
	_apply_mobile_scene_opts(is_mobile_or_low)
	_set_light_foliage(is_mobile_or_low)
	if sector_streamer != null and sector_streamer.has_method("set_low_mobile_mode"):
		sector_streamer.set_low_mobile_mode(is_mobile_or_low)
	if camera:
		camera.near = 0.2
		camera.far = 1150.0 if is_mobile_or_low else 1600.0
	Engine.max_fps = maxi(0, target_fps)
	show_fps_overlay = fps_on
	if fps_label:
		fps_label.visible = show_fps_overlay and not menu_open
	set_process(show_fps_overlay)

func _cache_vis_range(g: GeometryInstance3D) -> void:
	if not g.has_meta("_orig_vr_begin"):
		g.set_meta("_orig_vr_begin", g.visibility_range_begin)
		g.set_meta("_orig_vr_end", g.visibility_range_end)
		g.set_meta("_orig_vr_fade", g.visibility_range_fade_mode)

var _low_grass_cache: Dictionary = {}

func _get_low_grass_mesh(kind: String) -> Mesh:
	if _low_grass_cache.has(kind):
		return _low_grass_cache[kind]
	var path := "res://environment/assets/p1/grass_%s_low.res" % kind
	var m: Mesh = load(path) if ResourceLoader.exists(path) else null
	_low_grass_cache[kind] = m
	return m

func _apply_mobile_scene_opts(low: bool) -> void:
	# Keep ALL flowers, bushes, grass, crops, and trees visible so the world stays lush.
	# On mobile/low-end presets swap legacy 305-1080 tri multi-surface GrassLayer meshes
	# for scale-matched 10-38 tri single-surface wind-animated meshes (restored on desktop/high).
	var legacy_grass := get_node_or_null("GrassLayer") as Node3D
	if legacy_grass:
		legacy_grass.visible = true
		for ch in legacy_grass.get_children():
			if ch is MultiMeshInstance3D and ch.multimesh != null:
				if not ch.has_meta("_orig_mm_mesh"):
					ch.set_meta("_orig_mm_mesh", ch.multimesh.mesh)
					ch.set_meta("_orig_mat_ovr", ch.material_override)
				if low:
					var kind := String(ch.name).get_slice("_", 1)
					var lm := _get_low_grass_mesh(kind)
					if lm != null:
						ch.multimesh.mesh = lm
						ch.material_override = null
				else:
					ch.multimesh.mesh = ch.get_meta("_orig_mm_mesh")
					ch.material_override = ch.get_meta("_orig_mat_ovr")

	# Free Fire / BGMI mobile foliage draw ranges: full lush vegetation around the player,
	# zero invisible 100m grass overdraw burning Adreno fill-rate & draw calls!
	for flora_spec in [
		["GrassLayer", 44.0],
		["NaturalGrassLayer", 48.0],
		["GroundcoverLayer", 36.0],
		["DetailLayer", 32.0],
		["RiverbankLayer", 68.0],
		["FarmlandLayer", 108.0],
	]:
		var fl := get_node_or_null(String(flora_spec[0]))
		if fl:
			var vr_lim: float = float(flora_spec[1])
			for ch in fl.get_children():
				if ch is GeometryInstance3D:
					var fg := ch as GeometryInstance3D
					_cache_vis_range(fg)
					fg.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED if low else int(fg.get_meta("_orig_vr_fade"))
					var orig_e: float = float(fg.get_meta("_orig_vr_end"))
					fg.visibility_range_end = minf(orig_e, vr_lim) if (low and orig_e > 0.0) else (vr_lim if low else orig_e)

	# Keep LOD0/LOD1 tree visibility seam tight on low/mobile (45m LOD switch, 270m far end).
	var trees := get_node_or_null("TreeLayer")
	if trees:
		for ch in trees.get_children():
			if ch is GeometryInstance3D:
				_cache_vis_range(ch)
				var orig_b: float = float(ch.get_meta("_orig_vr_begin"))
				var orig_e: float = float(ch.get_meta("_orig_vr_end"))
				if low:
					if orig_b > 0.0 and orig_b >= 105.0 and orig_b <= 125.0:
						ch.visibility_range_begin = 45.0
						ch.visibility_range_begin_margin = 0.0
					if orig_e > 0.0 and orig_e >= 105.0 and orig_e <= 125.0:
						ch.visibility_range_end = 45.0
						ch.visibility_range_end_margin = 0.0
					elif orig_e > 270.0 or orig_e == 0.0:
						ch.visibility_range_end = 270.0
						ch.visibility_range_end_margin = 0.0
				else:
					ch.visibility_range_begin = orig_b
					ch.visibility_range_end = orig_e
					ch.visibility_range_begin_margin = 0.0
					ch.visibility_range_end_margin = 0.0

	# Distance-cull outer hill groves & sandstone/shingle cells in TerrainDetails on mobile/low.
	var td_root := get_node_or_null("TerrainDetails")
	if td_root:
		for ch in td_root.get_children():
			var cname := String(ch.name)
			if ch is GeometryInstance3D and cname.begins_with("Grove_"):
				_cache_vis_range(ch)
				ch.visibility_range_end = 270.0 if low else float(ch.get_meta("_orig_vr_end"))
			elif cname == "ExposedSandstone":
				_set_subtree_vis_range(ch, 230.0 if low else -1.0)
			elif cname == "RiverShingle":
				_set_subtree_vis_range(ch, 185.0 if low else -1.0)

	# Trim shadow casting from high-poly structural & decorative meshes on mobile/low;
	# Aangan House gets a single 12-tri BoxMesh shadow proxy below (-85% shadow vertex load!).
	for np: String in [
		"EnvironmentMeshes/HouseWindows", "EnvironmentMeshes/HouseSite", "EnvironmentMeshes/HouseGate",
		"EnvironmentMeshes/HouseRoof", "EnvironmentMeshes/HouseWalls", "EnvironmentMeshes/HouseStairs",
		"EnvironmentMeshes/RoadDetails", "TerrainDetails/ExposedSandstone", "TerrainDetails/RiverShingle",
	]:
		var n := get_node_or_null(np)
		if n is GeometryInstance3D:
			var g := n as GeometryInstance3D
			if not g.has_meta("_orig_shadow"):
				g.set_meta("_orig_shadow", g.cast_shadow)
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low else int(g.get_meta("_orig_shadow"))
		elif n != null:
			for ch in n.get_children():
				if ch is GeometryInstance3D:
					var cg := ch as GeometryInstance3D
					if not cg.has_meta("_orig_shadow"):
						cg.set_meta("_orig_shadow", cg.cast_shadow)
					cg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low else int(cg.get_meta("_orig_shadow"))

	# Single 12-tri BoxMesh shadow proxy for Aangan House on mobile/low (preserves courtyard house shadow!).
	var em_root := get_node_or_null("EnvironmentMeshes") as Node3D
	if em_root:
		var hproxy := em_root.get_node_or_null("_AanganHouseShadowProxy") as MeshInstance3D
		if low:
			if hproxy == null:
				hproxy = MeshInstance3D.new()
				hproxy.name = "_AanganHouseShadowProxy"
				var hbm := BoxMesh.new()
				hbm.size = Vector3(13.5, 4.4, 10.2)
				hproxy.mesh = hbm
				hproxy.position = Vector3(0.0, 2.2, -3.6)
				hproxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				em_root.add_child(hproxy)
			hproxy.visible = true
		elif hproxy:
			hproxy.visible = false

	# Use lighter non-dependent mobile soil shader on Low-End Mobile (preserves desktop soil.gdshader).
	var soil_mat: ShaderMaterial = SOIL_NEAR_MAT
	if soil_mat != null:
		soil_mat.shader = SOIL_MOBILE_SHADER if low else SOIL_DESKTOP_SHADER

	# Tighten interior/furniture & heavy distant decorative draw ranges on mobile/low
	# (still 100% full detail whenever nearby; avoids burning draw calls across the map).
	for item in [
		["EnvironmentMeshes/HouseInterior", 24.0],
		["EnvironmentMeshes/HouseFurniture", 20.0],
		["EnvironmentMeshes/CourtyardPlants", 52.0],
		["EnvironmentMeshes/HouseWindows", 62.0],
		["EnvironmentMeshes/MeadowGrass", 72.0],
		["EnvironmentMeshes/RoadDetails", 115.0],
	]:
		var g := get_node_or_null(item[0]) as GeometryInstance3D
		if g:
			_cache_vis_range(g)
			g.visibility_range_end = float(item[1]) if low else float(g.get_meta("_orig_vr_end"))

	# Distance-cull NeighbourHomes & far AddedContent landmarks/eagles/parked vehicles on mobile/low.
	for sub_item in [
		["NeighbourHomes", 190.0],
		["AddedContent/LighthouseHolder", 250.0],
		["AddedContent/SkyEagles", 190.0],
		["AddedContent/SilverCarHolder", 140.0],
		["AddedContent/BlueCarHolder", 140.0],
		["AddedContent/TractorHolder", 150.0],
		["AddedContent/RotavatorHolder", 140.0],
	]:
		var root_n := get_node_or_null(String(sub_item[0]))
		if root_n:
			_set_subtree_vis_range(root_n, float(sub_item[1]) if low else -1.0)

	# Replace heavy 39k-tri NeighbourHouse shadows with exact 12-tri BoxMesh shadow proxies on mobile/low.
	var nh_root := get_node_or_null("NeighbourHomes")
	if nh_root:
		for home_node in nh_root.get_children():
			var nh_mesh := home_node.get_node_or_null("NeighbourHouse") as GeometryInstance3D
			if not nh_mesh:
				continue
			if not nh_mesh.has_meta("_orig_shadow"):
				nh_mesh.set_meta("_orig_shadow", nh_mesh.cast_shadow)
			nh_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low else int(nh_mesh.get_meta("_orig_shadow"))
			var proxy := nh_mesh.get_node_or_null("_ShadowProxy") as MeshInstance3D
			if low:
				if proxy == null:
					var col_node := nh_mesh.get_node_or_null("NeighbourHouseCollision")
					var cs := col_node.get_child(0) as CollisionShape3D if col_node and col_node.get_child_count() > 0 else null
					if cs and cs.shape is BoxShape3D:
						proxy = MeshInstance3D.new()
						proxy.name = "_ShadowProxy"
						var bm := BoxMesh.new()
						bm.size = (cs.shape as BoxShape3D).size
						proxy.mesh = bm
						proxy.transform = cs.transform
						proxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
						nh_mesh.add_child(proxy)
				if proxy:
					proxy.visible = true
			elif proxy:
				proxy.visible = false

	# Replace heavy 43k-tri / 32-draw ApacheBike shadow pass with a 12-tri shadow proxy on mobile/low.
	var bike_node := get_node_or_null("EnvironmentMeshes/ApacheBike") as Node3D
	if bike_node:
		_set_subtree_shadow(bike_node, not low)
		var bproxy := bike_node.get_node_or_null("_BikeShadowProxy") as MeshInstance3D
		if low:
			if bproxy == null:
				bproxy = MeshInstance3D.new()
				bproxy.name = "_BikeShadowProxy"
				var bm := BoxMesh.new()
				bm.size = Vector3(0.55, 1.05, 1.95)
				bproxy.mesh = bm
				bproxy.position = Vector3(0.0, 0.55, 0.0)
				bproxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				bike_node.add_child(bproxy)
			bproxy.visible = true
		elif bproxy:
			bproxy.visible = false

	# Replace heavy 33-draw Player shadow pass with a 1-draw CapsuleMesh shadow proxy on mobile/low.
	var boy_model := get_node_or_null("Player/Model") as Node3D
	if boy_model:
		_set_subtree_shadow(boy_model, not low)
		var pproxy := boy_model.get_node_or_null("_ShadowProxy") as MeshInstance3D
		if low:
			if pproxy == null:
				pproxy = MeshInstance3D.new()
				pproxy.name = "_ShadowProxy"
				var cm := CapsuleMesh.new()
				cm.radius = 0.24
				cm.height = 1.65
				cm.radial_segments = 8
				cm.rings = 2
				pproxy.mesh = cm
				pproxy.position = Vector3(0.0, 0.85, 0.0)
				pproxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				boy_model.add_child(pproxy)
			pproxy.visible = true
		elif pproxy:
			pproxy.visible = false

	# Replace multi-mesh Silver/Blue Car, Tractor & Rotavator shadow passes with 1-draw BoxMesh shadow proxies on mobile/low.
	for car_spec in [
		["AddedContent/SilverCarHolder", Vector3(1.95, 1.05, 4.45), Vector3(0.0, 0.62, 0.0)],
		["AddedContent/BlueCarHolder", Vector3(1.95, 1.05, 4.45), Vector3(0.0, 0.62, 0.0)],
		["AddedContent/TractorHolder", Vector3(1.70, 1.65, 3.30), Vector3(0.0, 0.95, 0.0)],
		["AddedContent/RotavatorHolder", Vector3(1.65, 0.90, 1.50), Vector3(0.0, 0.48, 0.0)],
	]:
		var car_node := get_node_or_null(String(car_spec[0])) as Node3D
		if car_node:
			_set_subtree_shadow(car_node, not low)
			var cproxy := car_node.get_node_or_null("_ShadowProxy") as MeshInstance3D
			if low:
				if cproxy == null:
					cproxy = MeshInstance3D.new()
					cproxy.name = "_ShadowProxy"
					var bm := BoxMesh.new()
					bm.size = car_spec[1]
					cproxy.mesh = bm
					cproxy.position = car_spec[2]
					cproxy.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
					car_node.add_child(cproxy)
				cproxy.visible = true
			elif cproxy:
				cproxy.visible = false

	# Skip redundant TerrainTile self-shadow casting & tighten Terrain LOD switch (215m -> 120m) on mobile/low.
	# Zero visual seams because both TerrainTile and TerrainFar share exact borders & heights; cuts terrain tris in half!
	var tc_root := get_node_or_null("RiverAndBridge/TerrainChunks")
	if tc_root:
		for ch in tc_root.get_children():
			if ch is GeometryInstance3D:
				var g := ch as GeometryInstance3D
				var cname := String(ch.name)
				if cname.begins_with("TerrainTile"):
					if not g.has_meta("_orig_shadow"):
						g.set_meta("_orig_shadow", g.cast_shadow)
					g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low else int(g.get_meta("_orig_shadow"))
					_cache_vis_range(g)
					g.visibility_range_end = 120.0 if low else float(g.get_meta("_orig_vr_end"))
					g.visibility_range_end_margin = 0.0
				elif cname.begins_with("TerrainFar"):
					_cache_vis_range(g)
					g.visibility_range_begin = 120.0 if low else float(g.get_meta("_orig_vr_begin"))
					g.visibility_range_begin_margin = 0.0

func _set_subtree_shadow(node: Node, enabled: bool) -> void:
	for ch in node.get_children():
		if ch.name == "_BikeShadowProxy" or ch.name == "_ShadowProxy":
			continue
		if ch is GeometryInstance3D:
			if not ch.has_meta("_orig_shadow"):
				ch.set_meta("_orig_shadow", ch.cast_shadow)
			ch.cast_shadow = int(ch.get_meta("_orig_shadow")) if enabled else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_set_subtree_shadow(ch, enabled)

func _set_subtree_vis_range(node: Node, end_dist: float) -> void:
	for ch in node.get_children():
		if ch is GeometryInstance3D:
			var g := ch as GeometryInstance3D
			_cache_vis_range(g)
			g.visibility_range_end = end_dist if end_dist > 0.0 else float(g.get_meta("_orig_vr_end"))
		_set_subtree_vis_range(ch, end_dist)

const SOIL_NEAR_MAT: ShaderMaterial = preload("res://environment/assets/p1/mat_soil_near.tres")
const SOIL_DESKTOP_SHADER: Shader = preload("res://environment/terrain/soil.gdshader")
const SOIL_MOBILE_SHADER: Shader = preload("res://environment/terrain/soil_mobile.gdshader")

const LIGHT_FOLIAGE := {
	"crop_paddy": preload("res://environment/vegetation/meshes/mobile_crop_paddy.res"),
	"crop_wheat": preload("res://environment/vegetation/meshes/mobile_crop_wheat.res"),
	"crop_mustard": preload("res://environment/vegetation/meshes/mobile_crop_mustard.res"),
	"nat_grass_short": preload("res://environment/vegetation/meshes/mobile_nat_grass_short.res"),
	"nat_grass_medium": preload("res://environment/vegetation/meshes/mobile_nat_grass_medium.res"),
	"nat_grass_tall": preload("res://environment/vegetation/meshes/mobile_nat_grass_tall.res"),
	"nat_grass_dry": preload("res://environment/vegetation/meshes/mobile_nat_grass_dry.res"),
	"nat_wildflower": preload("res://environment/vegetation/meshes/mobile_nat_wildflower.res"),
}
var _original_foliage: Dictionary = {}

func _set_light_foliage(enabled: bool) -> void:
	if not enabled:
		for batch in _original_foliage:
			batch.multimesh = _original_foliage[batch]
		_original_foliage.clear()
		return
	if not _original_foliage.is_empty():
		return
	for layer in [$FarmlandLayer, $NaturalGrassLayer]:
		for batch in layer.get_children():
			if not batch is MultiMeshInstance3D or not batch.multimesh:
				continue
			var source: MultiMesh = batch.multimesh
			var key := source.mesh.resource_path.get_file().get_basename()
			if LIGHT_FOLIAGE.has(key):
				# Keep the PackedScene resources untouched when switching presets.
				_original_foliage[batch] = source
				var local := source.duplicate() as MultiMesh
				local.mesh = LIGHT_FOLIAGE[key]
				var sb := source.buffer
				if sb.size() > 0:
					local.buffer = sb.duplicate()
				batch.multimesh = local

func apply_bike_controls(cfg: Dictionary) -> void:
	for k in cfg:
		bike_control_cfg[k] = cfg[k]
	if bike_hud and bike_hud.has_method("apply_settings"):
		bike_hud.apply_settings(bike_control_cfg)

func _setup_fps_overlay() -> void:
	fps_label = Label.new()
	fps_label.name = "FpsOverlay"
	fps_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_label.position = Vector2(20, 96)
	fps_label.add_theme_font_size_override("font_size", 14)
	fps_label.add_theme_color_override("font_color", Color("82f3ce"))
	fps_label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.75))
	fps_label.add_theme_constant_override("shadow_offset_y", 1)
	fps_label.text = "60 FPS"
	fps_label.visible = show_fps_overlay and not menu_open
	$HUD.add_child(fps_label)
	set_process(show_fps_overlay)

func _warmup_10km_shaders() -> void:
	if camera == null or sector_streamer == null or sector_streamer.world_10km == null:
		return
	var gen = sector_streamer.world_10km.get_generator()
	if gen == null or not gen.has_method("get_warmup_materials"):
		return
	var mats: Array[Material] = gen.get_warmup_materials()
	if mats.is_empty():
		return
	_shader_warmup_holder = Node3D.new()
	_shader_warmup_holder.name = "Warmup10KmShaders"
	camera.add_child(_shader_warmup_holder)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.0005, 0.0005)
	for i in range(mats.size()):
		var mi := MeshInstance3D.new()
		mi.mesh = quad
		mi.material_override = mats[i]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = Vector3((float(i) - 1.5) * 0.0006, 0.0, -0.35)
		_shader_warmup_holder.add_child(mi)
	_shader_warmup_frames = 3
	set_process(true)

func _setup_nav_hud() -> void:
	nav_compass = NavCompassHUD.new()
	nav_compass.name = "NavCompassHUD"
	$HUD.add_child(nav_compass)
	nav_compass.apply_config(nav_hud_cfg)

	mini_map = MiniMapHUD.new()
	mini_map.name = "MiniMapHUD"
	$HUD.add_child(mini_map)
	mini_map.apply_config(nav_hud_cfg)
	mini_map.map_tapped.connect(func():
		if not overview_mode and not menu_open:
			show_view("WholeMap"))
	mini_map.layout_changed.connect(func(np: Vector2):
		nav_hud_cfg["norm_x"] = np.x
		nav_hud_cfg["norm_y"] = np.y
		_sync_vehicle_nav_layout(true)
		nav_layout_saved.emit(np))
	mini_map.edit_finished.connect(func():
		_nav_hud_edit_mode = false
		if not menu_open and not controls.touch_mode and DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED)
	controls.show_legacy_compass = not bool(nav_hud_cfg.get("show_minimap", true))
	_sync_vehicle_nav_layout(true)
	set_process(true)

func _sync_vehicle_nav_layout(force := false) -> void:
	var compass_on := bool(nav_hud_cfg.get("show_compass", true))
	var mm_on := bool(nav_hud_cfg.get("show_minimap", true))
	var nx := float(nav_hud_cfg.get("norm_x", 0.015))
	var ny := float(nav_hud_cfg.get("norm_y", 0.020))
	var mm_sz := float(nav_hud_cfg.get("map_size", 144.0))
	var mm_top_left := mm_on and nx < 0.22 and ny < 0.25
	var mm_bottom := (ny * maxf(get_viewport().get_visible_rect().size.y, 720.0) + mm_sz + 26.0) if is_inside_tree() else (14.0 + mm_sz + 26.0)
	if mini_map and is_inside_tree():
		mm_bottom = mini_map.position.y + mini_map.size.y
	var sig := "%s|%s|%d|%d" % [str(compass_on), str(mm_top_left), roundi(mm_bottom), $HUD.get_child_count()]
	if not force and sig == _last_nav_layout_sig:
		return
	_last_nav_layout_sig = sig
	if controls != null:
		controls.show_legacy_compass = not mm_on
		controls.queue_redraw()
	if bike_hud != null and bike_hud.has_method("set_nav_hud_layout"):
		bike_hud.set_nav_hud_layout(compass_on, mm_top_left, mm_bottom)
	for ch in $HUD.get_children():
		if ch != bike_hud and ch.has_method("set_nav_hud_layout"):
			ch.set_nav_hud_layout(compass_on, mm_top_left, mm_bottom)

func _has_active_nav_hud() -> bool:
	return _nav_hud_edit_mode or bool(nav_hud_cfg.get("show_compass", true)) or bool(nav_hud_cfg.get("show_minimap", true))

func apply_nav_hud_settings(cfg: Dictionary) -> void:
	for k in cfg:
		nav_hud_cfg[k] = cfg[k]
	if nav_compass:
		nav_compass.apply_config(nav_hud_cfg)
	if mini_map:
		mini_map.apply_config(nav_hud_cfg)
	_sync_vehicle_nav_layout(true)
	if _has_active_nav_hud():
		set_process(true)

func set_nav_theme_colors(p_accent: Color, p_panel: Color) -> void:
	if nav_compass:
		nav_compass.set_theme_colors(p_accent, p_panel)
	if mini_map:
		mini_map.set_theme_colors(p_accent, p_panel)

func set_nav_waypoint(active: bool, pos: Vector3 = Vector3.ZERO, label: String = "") -> void:
	nav_waypoint_active = active
	nav_waypoint_pos = pos
	nav_waypoint_label = label
	if nav_compass:
		nav_compass.set_waypoint(active, pos, label)
	if mini_map:
		mini_map.set_waypoint(active, pos, label)

func set_hud_edit_mode(on: bool) -> void:
	_nav_hud_edit_mode = on
	if mini_map:
		mini_map.set_edit_mode(on)
	if on:
		set_process(true)
		if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func _active_nav_info() -> Dictionary:
	var actor: Node3D = player
	var vtag := "Walk"
	var vel := Vector3.ZERO
	if has_meta("active_car") and is_instance_valid(get_meta("active_car")):
		actor = get_meta("active_car") as Node3D
		var an := actor.name.to_lower()
		if an.contains("boat"):
			vtag = "Boat"
		elif an.contains("kestrel"):
			vtag = "Kestrel"
		else:
			vtag = "Car"
		if actor is CharacterBody3D:
			vel = (actor as CharacterBody3D).velocity
		elif actor is RigidBody3D:
			vel = (actor as RigidBody3D).linear_velocity
		elif "velocity" in actor and actor.velocity is Vector3:
			vel = actor.velocity
		elif "speed" in actor:
			var sp := float(actor.speed)
			vel = Vector3(0.0, 0.0, sp)
	elif riding:
		vtag = "Bike"
		vel = player.velocity
	else:
		vel = player.velocity
	return {"actor": actor, "pos": actor.global_position, "vel": vel, "tag": vtag}

func _process(delta: float) -> void:
	if _shader_warmup_holder != null:
		_shader_warmup_frames -= 1
		if _shader_warmup_frames <= 0:
			_shader_warmup_holder.queue_free()
			_shader_warmup_holder = null
			if not show_fps_overlay and not _has_active_nav_hud():
				set_process(false)
	var show_hud := (not menu_open and not overview_mode) or _nav_hud_edit_mode
	_sync_vehicle_nav_layout(false)
	if _has_active_nav_hud():
		var info := _active_nav_info()
		var apos: Vector3 = info["pos"]
		var place := World10KmConfig.area_name_at(apos, SPAWN)
		if nav_waypoint_active and Vector2(apos.x, apos.z).distance_to(Vector2(nav_waypoint_pos.x, nav_waypoint_pos.z)) < 25.0:
			set_nav_waypoint(false)
		if nav_compass:
			nav_compass.update_state(apos, orbit.yaw, not menu_open and not overview_mode)
		if mini_map:
			mini_map.update_state(apos, orbit.yaw, info["vel"], String(info["tag"]), place, show_hud)
	if not show_fps_overlay or fps_label == null:
		return
	var vis := not menu_open
	if fps_label.visible != vis:
		fps_label.visible = vis
	if not vis:
		return
	_fps_accum += delta
	_fps_frames += 1
	if _fps_accum >= 0.45:
		var val := roundi(float(_fps_frames) / maxf(_fps_accum, 0.001))
		var mini_on := mini_map != null and mini_map.visible and float(nav_hud_cfg.get("norm_x", 0.015)) < 0.18 and float(nav_hud_cfg.get("norm_y", 0.02)) < 0.25
		var fy := (float(nav_hud_cfg.get("map_size", 144.0)) + 48.0) if mini_on else (140.0 if (has_meta("active_car") and get_meta("active_car") != null) else 96.0)
		fps_label.position = Vector2(20, fy)
		fps_label.text = "%d FPS" % val
		fps_label.add_theme_color_override("font_color", Color("82f3ce") if val >= 45 else (Color("fbbf24") if val >= 28 else Color("fb7185")))
		_fps_accum = 0.0
		_fps_frames = 0

func set_camera_sensitivity(mult: float) -> void:
	camera_sensitivity = clampf(mult, 0.2, 2.5)

func rotate_view(offset: Vector2) -> void:
	if not overview_mode and not menu_open:
		orbit.orbit(offset * camera_sensitivity)
		if riding: motor.camera_delay = 1.25

func on_command(action: String) -> void:
	if has_meta("active_car") and get_meta("active_car") != null and action != "menu":
		return
	if action == "overview" and has_meta("nearby_car") and get_meta("nearby_car") != null and not riding and not swimming:
		return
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

func _setup_india_map_overlay() -> void:
	_india_map_overlay = Control.new()
	_india_map_overlay.name = "IndiaMapOverlay"
	_india_map_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_india_map_overlay.visible = false
	_india_map_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	$HUD.add_child(_india_map_overlay)

	var backdrop := ColorRect.new()
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	backdrop.color = Color(0.04, 0.09, 0.12, 0.90)
	backdrop.mouse_filter = Control.MOUSE_FILTER_STOP
	_india_map_overlay.add_child(backdrop)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 18)
	margin.add_theme_constant_override("margin_right", 18)
	margin.add_theme_constant_override("margin_top", 14)
	margin.add_theme_constant_override("margin_bottom", 14)
	_india_map_overlay.add_child(margin)

	var panel := PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color("11202bf0")
	psb.border_color = Color(0.51, 0.95, 0.81, 0.35)
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(14)
	psb.content_margin_left = 14
	psb.content_margin_right = 14
	psb.content_margin_top = 10
	psb.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", psb)
	margin.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	vbox.add_child(hdr)

	var tcol := VBoxContainer.new()
	tcol.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tcol.add_theme_constant_override("separation", 0)
	var title := Label.new()
	title.text = "Realistic India Open-World Map (50 km × 50 km • 2,500 km²)"
	title.add_theme_font_size_override("font_size", 16)
	title.add_theme_color_override("font_color", Color.WHITE)
	_india_map_info = Label.new()
	_india_map_info.text = "Tap any landmark or spot on India to teleport"
	_india_map_info.add_theme_font_size_override("font_size", 12)
	_india_map_info.add_theme_color_override("font_color", Color("82f3ce"))
	tcol.add_child(title)
	tcol.add_child(_india_map_info)
	hdr.add_child(tcol)

	var mk_btn := func(txt: String, accent_bg: bool = false) -> Button:
		var b := Button.new()
		b.text = txt
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(0, 36)
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color("82f3ce") if accent_bg else Color(1, 1, 1, 0.12)
		sb.border_color = Color("82f3ce") if accent_bg else Color(1, 1, 1, 0.24)
		sb.set_border_width_all(1)
		sb.set_corner_radius_all(9)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", sb)
		b.add_theme_stylebox_override("pressed", sb)
		b.add_theme_color_override("font_color", Color("0c1a22") if accent_bg else Color.WHITE)
		b.add_theme_font_size_override("font_size", 12)
		return b

	var z_out: Button = mk_btn.call("−")
	z_out.pressed.connect(func():
		if _india_map_view: _india_map_view.zoom_out())
	hdr.add_child(z_out)

	var z_in: Button = mk_btn.call("+")
	z_in.pressed.connect(func():
		if _india_map_view: _india_map_view.zoom_in())
	hdr.add_child(z_in)

	_india_map_mode_btn = mk_btn.call("Village Zoom")
	_india_map_mode_btn.pressed.connect(func():
		if _india_map_view:
			var m: String = _india_map_view.toggle_view_mode()
			_india_map_mode_btn.text = "50 km Map" if m == "village" else "Village Zoom")
	hdr.add_child(_india_map_mode_btn)

	var aerial_btn: Button = mk_btn.call("3D Aerial")
	aerial_btn.pressed.connect(func():
		if _india_map_overlay:
			_india_map_overlay.visible = false)
	hdr.add_child(aerial_btn)

	_india_map_wp_btn = mk_btn.call("Set Waypoint")
	_india_map_wp_btn.name = "MapSetWaypointBtn"
	_india_map_wp_btn.disabled = true
	_india_map_wp_btn.pressed.connect(func():
		if _india_map_has_target:
			set_nav_waypoint(true, _india_map_target_pos, _india_map_target_label)
			if _india_map_info:
				_india_map_info.text = "Waypoint set: %s — follow compass & Mini-Map beacon!" % _india_map_target_label
			return_to_player())
	hdr.add_child(_india_map_wp_btn)

	_india_map_tp_btn = mk_btn.call("Teleport Here ▶", true)
	_india_map_tp_btn.disabled = true
	_india_map_tp_btn.pressed.connect(func():
		if _india_map_has_target:
			teleport(_india_map_target_pos))
	hdr.add_child(_india_map_tp_btn)

	var close_btn: Button = mk_btn.call("✕ Back")
	close_btn.pressed.connect(return_to_player)
	hdr.add_child(close_btn)

	_india_map_view = VillageMapView.new()
	_india_map_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_india_map_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var on_dest := func(lid: String):
		if World10KmConfig.DESTINATIONS.has(lid):
			var info: Dictionary = World10KmConfig.DESTINATIONS[lid]
			_india_map_target_pos = info["pos"]
			_india_map_target_label = String(info["title"])
			_india_map_has_target = true
			if _india_map_tp_btn: _india_map_tp_btn.disabled = false
			if _india_map_wp_btn: _india_map_wp_btn.disabled = false
			if _india_map_info: _india_map_info.text = "%s — %s" % [String(info["title"]), String(info["desc"])]
	var on_wp := func(wxz: Vector2):
		_india_map_target_pos = Vector3(wxz.x, 0.0, wxz.y)
		_india_map_has_target = true
		if _india_map_tp_btn: _india_map_tp_btn.disabled = false
		if _india_map_wp_btn: _india_map_wp_btn.disabled = false
		var bname := preload("res://ui/india_regions.gd").at(wxz)
		if bname.is_empty(): bname = World10KmConfig.area_name_at(_india_map_target_pos)
		_india_map_target_label = bname
		if _india_map_info: _india_map_info.text = "Waypoint: %s (X: %d m, Z: %d m)" % [bname, roundi(wxz.x), roundi(wxz.y)]
	_india_map_view.landmark_selected.connect(on_dest)
	_india_map_view.waypoint_selected.connect(on_wp)

	_india_map_atlas = IndiaMapAtlasUI.new()
	_india_map_atlas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_india_map_atlas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_india_map_atlas.setup(
		_india_map_view,
		on_dest,
		on_wp,
		func(msg: String):
			if _india_map_info:
				_india_map_info.text = msg,
		false
	)
	vbox.add_child(_india_map_atlas)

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
	if path == "WholeMap" and _india_map_overlay != null:
		_india_map_has_target = false
		if _india_map_tp_btn: _india_map_tp_btn.disabled = true
		if _india_map_wp_btn: _india_map_wp_btn.disabled = true
		if _india_map_view:
			_india_map_view.set_view_mode("world")
			_india_map_view.set_player_position(player.position, orbit.yaw)
		if _india_map_mode_btn: _india_map_mode_btn.text = "Village Zoom"
		if _india_map_info: _india_map_info.text = "You are at: %s • Tap any spot on India to teleport" % area_name()
		_india_map_overlay.visible = true
		if DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
			Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif _india_map_overlay != null:
		_india_map_overlay.visible = false
	_sync_bike_hud()
	if sector_streamer != null:
		sector_streamer.sync_now()

func return_to_player() -> void:
	if riding:
		motor.engine.stream_paused = false
		if motor.horn: motor.horn.stream_paused = false
	overview_mode = false
	if _india_map_overlay != null:
		_india_map_overlay.visible = false
	if not menu_open and not controls.touch_mode and DisplayServer.get_name() != "headless" and not OS.has_feature("web"):
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	camera.current = true
	controls.set_view("")
	_sync_bike_hud()
	if sector_streamer != null:
		sector_streamer.sync_now()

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
	_menu_settled = false
	var target := destination
	target.x = clampf(target.x, WORLD_MIN_X, WORLD_MAX_X)
	target.z = clampf(target.z, WORLD_MIN_Z, WORLD_MAX_Z)
	if sector_streamer != null:
		sector_streamer.prepare_location_sync(target)
		# Auto-resolve ground height for outer-world destinations when caller supplies y==0
		if not World10KmConfig.is_inside_village(target.x, target.z) and absf(target.y) < 0.05:
			target.y = sector_streamer.sample_height(target.x, target.z) + 0.35
			if target.y < -0.95 and World10KmConfig.is_in_ocean(target.x, target.z):
				target.y = -0.95
	player.position = target
	player.velocity = Vector3.ZERO
	player.rotation.y = 0
	orbit.reset()
	grace = 0.0
	jump_buffer = 0.0
	if model: model.rotation.y = PI
	player.reset_physics_interpolation()

func area_name() -> String:
	return World10KmConfig.area_name_at(player.position, SPAWN)

func river_center(x: float) -> float:
	return World10KmConfig.river_center(x)

func is_in_water(pos: Vector3, depth_thresh := -0.55) -> bool:
	if pos.y >= depth_thresh:
		return false
	if absf(pos.z - river_center(pos.x)) < 29.0:
		return true
	return World10KmConfig.is_in_water_body(pos.x, pos.z)

func _physics_process(delta: float) -> void:
	if menu_open and (riding or swimming): return
	if menu_open:
		if not _menu_settled:
			player.velocity.x = 0.0
			player.velocity.z = 0.0
			if not player.is_on_floor():
				player.velocity.y -= GRAVITY * delta
			player.move_and_slide()
			if player.is_on_floor():
				player.velocity = Vector3.ZERO
				_menu_settled = true
		if model:
			model.visible = true
			model.update_motion(player.velocity, player.is_on_floor(), delta, Vector2.ZERO, orbit.yaw)
		return
	if overview_mode: return
	if riding and bike_hud and bike_hud.visible:
		controls.bike_axis = bike_hud.get_axis_override()
		controls.bike_brake = bike_hud.brake_held
		if bike_hud.has_method("has_active_controls") and bike_hud.has_active_controls():
			controls.stick = Vector2.ZERO
			for fk in controls.fingers.keys():
				if str(controls.fingers[fk]) == "brake":
					controls.fingers.erase(fk)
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
	var xz := Vector2(player.position.x,player.position.z)
	var off := -World10KmConfig.ocean_signed_distance(xz.x,xz.y)
	if off >= -7.0:
		var surface := ocean.height_at(xz,off)
		var depth := surface - player.position.y
		var submerged := smoothstep(0.0,0.94,depth)
		if depth > 0.0:
			target *= 1.0 - 0.57 * submerged
			target += ocean.current(xz,off) * (0.18 + submerged)
		var splash := ocean.contact(delta,depth,surface,player.velocity.length())
		_update_foot_rings(delta,splash,surface)
	elif _rings_active:
		_update_foot_rings(delta,false,0.0)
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
	# Base the mode change on sustained depth. A passing crest must not toggle swimming.
	if has_node("RiverAndBridge") and is_in_water(p, -0.85):
		enter_water()
		return
	elif p.y < -15.0:
		reset_player()
	clamp_to_world_bounds(delta)
	orbit.update(player,camera,delta)
	if model:
		model.visible = orbit.distance > .68
		# A small wave can slide a stationary player without triggering a walk cycle.
		var motion := player.velocity
		if off >= -7.0 and axis.is_zero_approx():
			motion = Vector3.UP * motion.y
		model.update_motion(motion,player.is_on_floor(),delta,axis,orbit.yaw)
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
var _ring_cursor := 0
var _rings_active := false
var _ring_age := [1.0,1.0,1.0]

func _update_foot_rings(dt: float, splash: bool, surface: float) -> void:
	if ripples.is_empty():
		return
	_rings_active = false
	if splash:
		var ring := ripples[_ring_cursor]
		ring.position = Vector3(player.position.x,surface+0.024,player.position.z)
		ring.show()
		_ring_age[_ring_cursor] = 0.0
		_ring_cursor = (_ring_cursor + 1) % ripples.size()
	for i in ripples.size():
		var ring := ripples[i]
		if not ring.visible:
			continue
		_ring_age[i] += dt * 1.4
		var t: float = _ring_age[i]
		if t >= 1.0:
			ring.hide()
			continue
		_rings_active = true
		ring.position.y = ocean.height_at(Vector2(ring.position.x,ring.position.z)) + 0.024
		ring.scale = Vector3.ONE * (0.11 + 0.65*t)
		ring.material_override.albedo_color = Color(0.76,0.98,1.0,0.46*(1.0-t))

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
		mat.render_priority = 2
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
	controls.clear_input()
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
	if is_in_water(p, -0.35):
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
	var current: Vector3
	var xz := Vector2(p.x,p.z)
	var off := -World10KmConfig.ocean_signed_distance(p.x,p.z)
	var sea_y := 0.0
	if off > 0.0:
		sea_y = ocean.height_at(xz,off)
		current = ocean.current(xz,off)
		ocean.contact(dt,sea_y-p.y,sea_y,direction.length()*1.7)
	else:
		current = Vector3(.52,0,.52*(river_center(p.x+1)-river_center(p.x)))
	var wish := direction*(3.8 if controls.running() else 2.25) + current
	wish.y = clampf((sea_y-.98-p.y)*9,-2,4)
	player.velocity = player.velocity.move_toward(wish,dt*12)
	player.move_and_slide()
	clamp_to_world_bounds(dt)
	p = player.position
	var shallow := off < 15.5 if off > 0.0 else p.y > -0.7
	if shallow or not World10KmConfig.is_in_water_body(p.x, p.z):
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
		if off > 0.0:
			ring.position.y = ocean.height_at(Vector2(ring.position.x,ring.position.z)) + 0.035
		ring.scale = Vector3.ONE*(.28+t*1.35)
		ring.material_override.albedo_color = Color(.76,.98,1,.58*(1-t))
	orbit.pitch = minf(orbit.pitch,0)
	orbit.update(player,camera,dt)
	var b_label := "Deep Sea Boundary" if World10KmConfig.is_in_ocean(p.x, p.z) else "Map boundary"
	controls.update_status(b_label if boundary_notice > 0.0 else ("Swimming (Sagar)" if World10KmConfig.is_in_ocean(p.x, p.z) else "Swimming"),orbit.yaw)
