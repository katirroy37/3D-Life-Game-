extends Node
## Global Background Music ("Aangan Sunrise — 3D Life City Theme")
## Plays seamlessly across Home Screen and the entire 20 km x 20 km India open world.
## Automatically ducks smoothly when driving a car, motorcycle, tractor, or Coral Boat
## so engine, water, and horn SFX remain crisp and clear.

const BGM_STREAM: AudioStreamWAV = preload("res://sound/life_city_theme.wav")

const VOL_EXPLORE_DB := -9.5   # Peaceful, clear presence while walking / on home screen
const VOL_VEHICLE_DB := -15.5  # Ducks gently when piloting boat/car/bike/tractor
const VOL_MUTED_DB := -80.0

var _player: AudioStreamPlayer = null
var _music_enabled := true
var _music_scale := 1.0
var _target_db := VOL_EXPLORE_DB
var _probe_accum := 0.0
var _in_vehicle := false
var _signal_driven := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_player = AudioStreamPlayer.new()
	_player.name = "LifeCityBGMPlayer"
	_player.bus = "Master"
	_player.stream = BGM_STREAM
	_player.volume_db = -34.0
	add_child(_player)

	_player.finished.connect(_on_finished)
	_player.play()


func _process(delta: float) -> void:
	if _player == null:
		return
	if _music_enabled and not _player.playing and BGM_STREAM != null:
		_player.play()

	# Signal-driven ducking when ControlSession is connected; polling fallback otherwise.
	if not _signal_driven:
		_probe_accum += delta
		if _probe_accum >= 0.25:
			_probe_accum = 0.0
			_in_vehicle = _detect_in_vehicle()

	if not _music_enabled or _music_scale <= 0.001:
		_target_db = VOL_MUTED_DB
	else:
		var base_db := VOL_VEHICLE_DB if _in_vehicle else VOL_EXPLORE_DB
		_target_db = base_db + linear_to_db(clampf(_music_scale, 0.01, 1.5))

	_player.volume_db = lerpf(_player.volume_db, _target_db, 1.0 - exp(-2.4 * delta))


func _on_finished() -> void:
	if _music_enabled and _player != null:
		_player.play()


func _detect_in_vehicle() -> bool:
	var root := get_tree().root
	if root == null:
		return false
	for n in root.get_children():
		if n.has_meta("active_car") and n.get_meta("active_car") != null:
			return true
		if "riding" in n and bool(n.get("riding")):
			return true
		# VillageEnvironment can also be hosted inside HomeScreen/WorldHost
		var world_host := n.get_node_or_null("WorldHost")
		if world_host != null:
			for ch in world_host.get_children():
				if ch.has_meta("active_car") and ch.get_meta("active_car") != null:
					return true
				if "riding" in ch and bool(ch.get("riding")):
					return true
	return false


func set_music_enabled(enabled: bool) -> void:
	_music_enabled = enabled
	if _player == null:
		return
	if enabled and not _player.playing:
		_player.play()


func set_music_volume(linear: float) -> void:
	_music_scale = clampf(linear, 0.0, 1.5)


func is_playing() -> bool:
	return _player != null and _player.playing


func set_vehicle_active(active: bool) -> void:
	_signal_driven = true
	_in_vehicle = active
