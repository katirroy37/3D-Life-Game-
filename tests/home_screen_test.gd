extends SceneTree
## Automated verification of the horizontal Home Screen UI, drawers, spawns, settings & pause/resume flow.

var home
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
	home = load("res://ui/HomeScreen.tscn").instantiate()
	if home == null or home.get_script() == null:
		if home:
			home.free()
		print("FAIL Failed to instantiate HomeScreen with valid script")
		quit(1)
		return
	home.settings_path = "user://test_home_settings.cfg"
	if FileAccess.file_exists(home.settings_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(home.settings_path))
	root.add_child(home)
	var wait_i := 0
	while home.game == null and wait_i < 240:
		await process_frame
		wait_i += 1
	await frames(25)

	check(home.game != null, "HomeScreen loads VillageEnvironment")
	check(home.game.menu_open and home.ui_layer.visible, "Starts on Home Screen with 3D showcase active")
	check(not home.game.camera.current and home.showcase_cam.current, "Showcase camera active before Play")
	check(home.dock_buttons.size() == 4 and home.play_btn != null, "Horizontal icon dock has Play + 4 icon tabs")

	# Test Spawn & Map drawers
	home.open_drawer("spawn")
	check(home.drawer_panels["spawn"].visible, "Spawn drawer opens")
	home.select_spawn("east_bridge", false)
	check(home.selected_spawn_id == "east_bridge" and home.status_label.text == "East Bridge", "Spawn card updates status")

	home.open_drawer("map")
	check(home.drawer_panels["map"].visible, "Map drawer opens")
	home.toggle_aerial_preview()
	check(home.game.get_node("WholeMap").current, "Map 3D Aerial View switches camera")
	home.select_spawn("pond", false)
	check(home.map_view.selected_id == "pond", "Map selection syncs with spawn state")

	# Test Controls & Settings drawers + real engine effects
	home.open_drawer("controls")
	check(home.drawer_panels["controls"].visible, "Controls guide drawer opens")

	home.open_drawer("settings")
	check(home.drawer_panels["settings"].visible, "Settings drawer opens")
	home.set_quality_preset("High")
	check(root.msaa_3d == Viewport.MSAA_2X and absf(home.game.get_node("WarmMorningSun").directional_shadow_max_distance - 140.0) < 0.1, "High preset enables 2x MSAA and 140m shadow")
	home.set_quality_preset("Low-End Mobile")
	check(root.msaa_3d == Viewport.MSAA_DISABLED and absf(home.game.get_node("WarmMorningSun").directional_shadow_max_distance - 70.0) < 0.1, "Low-End Mobile preset disables MSAA and uses 70m shadow")

	home.toggle_theme()
	check(home.theme_id == "terracotta" and home.theme_btn.text == "Warm Terracotta", "Theme switches to Warm Terracotta")
	home.toggle_mute()
	var bus := AudioServer.get_bus_index("Master")
	check(bus >= 0 and AudioServer.is_bus_mute(bus), "Mute toggle mutes Master audio bus")
	home.toggle_mute()
	home.toggle_theme()

	# Test all 4 spawn points land safely on walkable floor
	for sid in ["east_bridge", "pond", "riverside", "aangan"]:
		home.open_menu()
		home.select_spawn(sid, true)
		await frames(18)
		check(not home.game.menu_open and not home.ui_layer.visible and home.game.camera.current, "Launch starts gameplay for " + sid)
		check(home.game.player.is_on_floor(), "Player grounded on spawn at " + sid)

	# Test walking + Pause (Escape) + Resume keeps exact position
	key(KEY_W, true)
	await frames(30)
	key(KEY_W, false)
	await frames(12)
	var before_pause: Vector3 = home.game.player.position
	check(before_pause.z < 15.3, "Player walks during gameplay")

	key(KEY_ESCAPE, true)
	key(KEY_ESCAPE, false)
	await frames(6)
	check(home.game.menu_open and home.ui_layer.visible, "Escape opens Pause / Home Screen")
	check(home.play_title_lbl.text == "Resume Game", "Play button switches to Resume Game while paused")

	home.start_or_resume_game()
	await frames(8)
	check(not home.game.menu_open and home.game.player.position.distance_to(before_pause) < 0.15, "Resume returns to exact world position")

	if FileAccess.file_exists(home.settings_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(home.settings_path))
	home.queue_free()
	await process_frame
	print("HOME_SCREEN_TEST failures=", failures)
	quit(failures)
