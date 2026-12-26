extends Node
## One clock per world. Sample signed distance only at interaction points, never per tile per tick.
const Cfg = preload("res://environment/world_10km_config.gd")
const Breakers = preload("res://environment/ocean/breakers.res")
const Detail = preload("res://environment/ocean/surf_detail.res")
const PERIOD := TAU * 100.0

var phase := 0.0
var strength := 1.0
var cross_sea := 0.5
var daylight := 1.0
var wind := 1.0
var cloud := 0.0
var _elapsed := 0.0
var _audio_timer := 0.0
var _light_timer := 60.0
var _player: CharacterBody3D
var _surf: AudioStreamPlayer3D
var _materials: Array[ShaderMaterial] = []
var _spray: CPUParticles3D
var _step := 0.0
var _was_wet := false

func setup(body: CharacterBody3D, materials: Array[ShaderMaterial]) -> void:
	_player = body
	process_physics_priority = -10
	for mat in materials:
		if mat:
			mat.set_shader_parameter("surf_detail", Detail)
			_materials.append(mat)
	_surf = AudioStreamPlayer3D.new()
	_surf.name = "BreakingWaves"
	_surf.stream = Breakers
	_surf.unit_size = 12.0
	_surf.max_distance = 115.0
	_surf.max_db = -6.0
	add_child(_surf)
	_setup_spray()
	_update_light()
	_publish()

# Can be driven by a weather system. The default sea has slowly alternating wind and chop.
func set_weather(wind_scale: float, cloud_cover: float) -> void:
	wind = clampf(wind_scale, 0.45, 1.35)
	cloud = clampf(cloud_cover, 0.0, 1.0)

func _update_light() -> void:
	# Only tint the sea. Leave the village sky, lights and save clock alone.
	var local := Time.get_time_dict_from_system()
	var hour := float(local.hour) + float(local.minute) / 60.0
	daylight = smoothstep(5.0, 7.0, hour) * (1.0 - smoothstep(17.5, 19.5, hour))

func _physics_process(dt: float) -> void:
	_elapsed += dt
	var gust := 0.5 + 0.31 * sin(_elapsed * 0.084) + 0.19 * sin(_elapsed * 0.19)
	strength = clampf(wind * (0.72 + 0.47 * gust), 0.44, 1.24)
	cross_sea = 0.5 + 0.35 * sin(_elapsed * 0.048)
	phase = fmod(phase + dt * (0.78 + 0.22 * strength), PERIOD)
	_publish()
	_audio_timer -= dt
	if _audio_timer <= 0.0:
		_audio_timer = 0.16
		_update_audio()
	_light_timer -= dt
	if _light_timer <= 0.0:
		_light_timer = 60.0
		_update_light()

func _publish() -> void:
	var state := Vector4(phase, strength, cross_sea, daylight * (1.0 - 0.65 * cloud))
	for mat in _materials:
		mat.set_shader_parameter("sea", state)

# Keep the CPU profile in step with sagar_waves.gdshaderinc. Offshore is positive seaward.
func surf_phase(p: Vector2, offshore: float) -> float:
	return 1.14 * phase + 0.225 * maxf(0.0, offshore) + 0.62 * sin(p.dot(Vector2(0.081,0.058)) + 0.27 * phase) + 0.24 * sin(p.dot(Vector2(-0.21,0.16)) - 0.43 * phase)

func height_at(p: Vector2, offshore := INF) -> float:
	if offshore == INF:
		offshore = -Cfg.ocean_signed_distance(p.x,p.y)
	if offshore < -8.0:
		return 0.0
	var edge := 1.0 - smoothstep(24920.0, 25000.0, maxf(absf(p.x),absf(p.y)))
	var a := p.dot(Vector2(0.074,0.049)) + 0.93 * phase
	var b := p.dot(Vector2(-0.037,0.106)) + 1.06 * phase
	var deep := lerpf(0.39,0.18,cross_sea) * sin(a + 0.22*cos(a)) + lerpf(0.12,0.32,cross_sea) * sin(b + 0.16*cos(b))
	var blend := smoothstep(16.0, 60.0, offshore)
	if blend >= 1.0:
		return deep * strength * edge
	var angle := surf_phase(p,offshore)
	var crest := sin(angle + 0.32*cos(angle))
	var set_amp := 0.88 + 0.12*sin(0.32*phase + p.dot(Vector2(0.013,0.017)))
	var wash := 0.021 * sin(p.dot(Vector2(0.64,-0.76)) + 1.53*phase) * (1.0-smoothstep(0.0,7.0,offshore))
	var surf := 0.038 + wash + (0.17 + 0.26*smoothstep(2.0,13.0,offshore))*crest*set_amp
	return lerpf(surf,deep,blend) * strength * edge

func shore_direction(p: Vector2, offshore: float) -> Vector2:
	if offshore > 255.0:
		return -p.normalized()
	return Vector2(Cfg.ocean_signed_distance(p.x+1.0,p.y) - Cfg.ocean_signed_distance(p.x-1.0,p.y),
		Cfg.ocean_signed_distance(p.x,p.y+1.0) - Cfg.ocean_signed_distance(p.x,p.y-1.0)).normalized()

func current(p: Vector2, offshore: float) -> Vector3:
	var inland := shore_direction(p,offshore)
	var surge := 0.28 + strength * 0.68 * sin(surf_phase(p,offshore) + 0.66) * (1.0 - smoothstep(22.0,70.0,offshore))
	return Vector3(inland.x,0.0,inland.y) * surge

func _update_audio() -> void:
	var p := Vector2(_player.global_position.x,_player.global_position.z)
	var off := -Cfg.ocean_signed_distance(p.x,p.y)
	if absf(off-7.0) > _surf.max_distance or get_parent().menu_open:
		if _surf.playing:
			_surf.stop()
		return
	var source := p + shore_direction(p,off) * (off - 7.0)
	_surf.global_position = Vector3(source.x,0.4,source.y)
	_surf.volume_db = -16.0 + strength * 6.0 + 3.5 * sin(surf_phase(source,7.0) - 0.35)
	_surf.pitch_scale = 0.88 + strength * 0.11
	if not _surf.playing:
		_surf.play()

func _setup_spray() -> void:
	_spray = CPUParticles3D.new()
	_spray.name = "FootSpray"
	_spray.emitting = false
	_spray.one_shot = true
	_spray.amount = 14
	_spray.lifetime = 0.45
	_spray.explosiveness = 0.92
	_spray.direction = Vector3.UP
	_spray.spread = 62.0
	_spray.initial_velocity_min = 1.0
	_spray.initial_velocity_max = 2.65
	_spray.gravity = Vector3.DOWN * 10.0
	_spray.scale_amount_min = 0.4
	_spray.scale_amount_max = 1.25
	_spray.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var drop := SphereMesh.new()
	drop.radius = 0.022
	drop.height = 0.064
	drop.radial_segments = 4
	drop.rings = 1
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.78,0.94,0.98)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	drop.material = mat
	_spray.mesh = drop
	add_child(_spray)

func contact(dt: float, depth: float, surface: float, speed: float) -> bool:
	_step -= dt
	var wet := depth > 0.035
	var splash := wet and (not _was_wet or (speed > 0.45 and _step <= 0.0))
	_was_wet = wet
	if splash:
		_step = clampf(0.86 / maxf(speed,0.1),0.26,0.52)
		_spray.global_position = Vector3(_player.global_position.x,surface,_player.global_position.z)
		_spray.restart()
		_spray.emitting = true
	return splash
