extends SceneTree
## Automated verification of Apache Bike Cockpit HUD, switchgear hardware, gears, and 120 km/h Sport mode.

var game
var failures := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	print("PASS " if ok else "FAIL ", message)
	if not ok:
		failures += 1

func frames(count: int) -> void:
	for i in count:
		await physics_frame

func key(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)
	Input.flush_buffered_events()

func run() -> void:
	game = load("res://environment/VillageEnvironment.tscn").instantiate()
	root.add_child(game)
	await frames(25)

	var hud = game.bike_hud
	var m = game.motor
	check(hud != null and not hud.visible, "Bike HUD exists and starts hidden while walking")

	# Mount the bike
	key(KEY_E, true)
	await frames(4)
	key(KEY_E, false)
	check(game.riding and hud.visible, "Bike HUD appears on mounting Apache bike")
	check(hud.gear_lbl.text == "N", "Digital cluster starts in Neutral (N)")

	# Side Stand lock check
	game.on_bike_hud_action("stand")
	await frames(2)
	check(m.stand_down and hud.stand_warn_box.visible, "Stand switch lowers side stand and shows warning pill")
	hud.gas_held = true
	await frames(20)
	check(absf(m.speed) < 0.05, "Side stand safety lock blocks acceleration while down")
	hud.gas_held = false
	game.on_bike_hud_action("stand")
	await frames(2)
	check(not m.stand_down and not hud.stand_warn_box.visible, "Stand switch lifts side stand cleanly")

	# Headlight, indicators, and horn hardware check
	game.on_bike_hud_action("beam")
	await frames(1)
	var b1: int = m.beam_level
	var lit1: bool = m.headlight.visible
	game.on_bike_hud_action("beam")
	await frames(1)
	var b2: int = m.beam_level
	game.on_bike_hud_action("beam")
	await frames(1)
	check(b1 == 1 and lit1 and b2 == 2 and m.beam_level == 0 and not m.headlight.visible, "Headlight cycles Low -> High -> Off")

	game.on_bike_hud_action("turn_l")
	await frames(2)
	var il: int = m.indicator
	game.on_bike_hud_action("turn_r")
	await frames(2)
	var ir: int = m.indicator
	game.on_bike_hud_action("turn_r")
	check(il == -1 and ir == 1 and m.indicator == 0, "Turn indicators toggle Left / Right / Off")

	hud.horn_held = true
	await frames(4)
	check(m.horn != null and m.horn.playing, "Holding Horn button activates dual-tone horn audio")
	hud.horn_held = false
	await frames(2)

	# Switch to clear runway road across East Bridge for Eco & 120 km/h Sport speed verification
	game.on_bike_hud_action("bike")
	await frames(2)
	game.teleport(Vector3(140.0, 3.8, -161.0))
	await frames(25)
	game.orbit.yaw = 0.0
	game.toggle_bike()
	await frames(4)
	check(game.riding and hud.visible, "Mounted cleanly for Eco & Sport top speed run")

	# Eco top speed (~49 km/h = 13.5 m/s)
	hud.gas_held = true
	await frames(220)
	var eco_kmh: int = hud.bike_speed_kmh
	check(eco_kmh >= 45 and eco_kmh <= 53, "Eco mode tops around 49 km/h (got %d km/h)" % eco_kmh)

	# Engage Sport mode -> accelerate to 120 km/h (~33.4 m/s)
	game.on_bike_hud_action("sport")
	await frames(320)
	var sport_kmh: int = hud.bike_speed_kmh
	check(sport_kmh >= 118 and sport_kmh <= 122, "Sport mode reaches 120 km/h (got %d km/h)" % sport_kmh)
	check(hud.gear_lbl.text == "5" and m.rpm > 6500.0, "5th gear and high RPM engaged at top speed")
	hud.gas_held = false

	# Map view hides Bike HUD, Back restores it
	game.on_command("map")
	await frames(2)
	check(not hud.visible, "Map view hides Bike HUD")
	game.on_command("back")
	await frames(2)
	check(hud.visible, "Returning from Map restores Bike HUD")

	# Brake to stop, then Reverse gear R
	hud.brake_held = true
	await frames(160)
	hud.brake_held = false
	check(absf(m.speed) < 0.6 and hud.gear_lbl.text == "N", "HUD Brake stops the bike cleanly")

	hud.rev_held = true
	await frames(35)
	check(m.speed < -0.5 and hud.gear_lbl.text == "R", "HUD Rev engages Reverse gear (R)")
	hud.rev_held = false

	# Brake and Dismount via Off button
	hud.brake_held = true
	await frames(40)
	hud.brake_held = false
	game.on_bike_hud_action("bike")
	await frames(3)
	check(not game.riding and not hud.visible, "Off/Park button dismounts and hides Bike HUD")

	print("BIKE_HUD failures=%d" % failures)
	game.queue_free()
	await process_frame
	await process_frame
	quit(1 if failures > 0 else 0)
