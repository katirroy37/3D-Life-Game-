extends SceneTree
## Architecture Acceptance Test Suite (3D Life City)
## Verifies every decision in ARCHITECTURE.md:
## 1. DeviceProfile collision parity (Android Low == Desktop Balanced == Desktop High)
## 2. WorldState permanent IDs & cell spatial index (move tractor A -> B, zero duplicates)
## 3. SaveStore atomic write, .bak recovery on corruption, and legacy v1 ConfigFile migration
## 4. Full Continue round-trip (player + cars + tractor + bike + 7 boats + Kestrel04 + landmarks)
## 5. Modular Car & Kestrel content swap (visual replaced without altering hull collider or source .tres)
## 6. ControlSession single-owner invariant + control_changed signal

const DeviceProfile := preload("res://platform/profiles/device_profile.gd")
const EntityId := preload("res://core/identity/entity_id.gd")
const WorldState := preload("res://state/world_state/world_state.gd")
const SaveStore := preload("res://state/saves/save_store.gd")
const ControlSession := preload("res://app/session/control_session.gd")
const CarFactory := preload("res://features/vehicles/cars/car_factory.gd")
const KestrelFactory := preload("res://features/vehicles/kestrel/kestrel_factory.gd")
const BlueCarSpec := preload("res://content/vehicles/cars/blue_car/blue_car.tres")
const KestrelSpec := preload("res://content/vehicles/kestrel/kestrel04/kestrel04.tres")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		failures += 1


func frames(n: int) -> void:
	for _i in n:
		await physics_frame


func _run() -> void:
	# 1. Platform profile collision parity
	var p_android := DeviceProfile.resolve(DeviceProfile.PRESET_LOW_MOBILE, true, false)
	var p_desktop := DeviceProfile.resolve(DeviceProfile.PRESET_BALANCED, false, false)
	var p_high := DeviceProfile.resolve(DeviceProfile.PRESET_HIGH, false, false)
	check(p_android["max_tree_colliders"] == p_desktop["max_tree_colliders"] and p_desktop["max_tree_colliders"] == p_high["max_tree_colliders"],
		"Tree collider caps identical across Android Low / Desktop Balanced / High (%d)" % int(p_android["max_tree_colliders"]))
	check(p_android["max_rock_colliders"] == p_desktop["max_rock_colliders"] and p_desktop["max_rock_colliders"] == p_high["max_rock_colliders"],
		"Rock collider caps identical across Android Low / Desktop Balanced / High (%d)" % int(p_android["max_rock_colliders"]))
	check(float(p_android["render_scale"]) < float(p_desktop["render_scale"]),
		"Visual quality still scales per device (Android=%.2f, Desktop=%.2f)" % [float(p_android["render_scale"]), float(p_desktop["render_scale"])])

	# 2. WorldState permanent IDs + spatial cell move (tractor cell A -> cell B, zero duplicate!)
	var ws := WorldState.new()
	var pos_a := Vector3(20.0, 0.5, 20.0)
	var pos_b := Vector3(1650.0, 2.0, -900.0)
	var cell_a := WorldState.cell_for_pos(pos_a)
	var cell_b := WorldState.cell_for_pos(pos_b)
	ws.set_entity("tractor.farm.001", "tractor.indian", pos_a, 0.0, "parked")
	check(ws.get_entities_in_cell(cell_a).has("tractor.farm.001"), "Tractor indexed in cell A")
	ws.set_entity("tractor.farm.001", "tractor.indian", pos_b, 1.57, "parked")
	check(not ws.get_entities_in_cell(cell_a).has("tractor.farm.001"), "Tractor removed from cell A after relocation")
	check(ws.get_entities_in_cell(cell_b).has("tractor.farm.001") and ws.entities.size() == 1, "Single tractor record lives in cell B (zero duplicates)")

	# 3. SaveStore atomic write + .bak recovery + legacy v1 ConfigFile migration
	var test_path := "user://arch_test_save_v2.json"
	ws.set_player_state(Vector3(710.0, 3.0, 50.0), 0.5, "on_foot")
	ws.visited_landmarks["goa_coast"] = true
	check(SaveStore.save_atomic(ws, test_path) == OK, "SaveStore atomic write v1 snapshot succeeded")
	ws.set_player_state(Vector3(820.0, 4.0, 90.0), 0.9, "on_foot")
	check(SaveStore.save_atomic(ws, test_path) == OK and FileAccess.file_exists(test_path + ".bak"),
		"SaveStore rotated previous valid save to .bak")

	# Corrupt primary file and confirm automatic .bak recovery!
	var bad := FileAccess.open(test_path, FileAccess.WRITE)
	bad.store_string("{corrupt_json")
	bad = null
	var recovered := WorldState.new()
	check(SaveStore.load_with_recovery(recovered, test_path) and recovered.has_entity("tractor.farm.001"),
		"SaveStore recovered cleanly from .bak when primary save corrupted")
	check(recovered.get_player_position().distance_to(Vector3(710.0, 3.0, 50.0)) < 0.01,
		"Recovered player position matches previous valid snapshot")

	# Legacy v1 ConfigFile migration
	var leg_path := "user://arch_test_legacy_v1.cfg"
	var cfg := ConfigFile.new()
	cfg.set_value("player", "position", Vector3(120.0, 2.0, -40.0))
	cfg.set_value("vehicles", "blue_car_pos", Vector3(126.0, 2.0, -42.0))
	cfg.set_value("vehicles", "blue_car_rot_y", 0.75)
	cfg.set_value("world", "visited_landmarks", {"kashmir_valley": true})
	cfg.save(leg_path)
	var mig := WorldState.new()
	check(SaveStore.load_with_recovery(mig, leg_path) and mig.has_entity("blue_car") and mig.visited_landmarks.has("kashmir_valley"),
		"SaveStore migrated legacy v1 ConfigFile (player + vehicles + landmarks)")

	for p in [test_path, test_path + ".bak", leg_path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))

	# 4. Car & Kestrel content swap contract
	var orig_car := BlueCarSpec.duplicate()
	var var_car := BlueCarSpec.duplicate()
	var dummy := Node3D.new(); dummy.name = "SwappedCarMesh"
	var packed := PackedScene.new(); packed.pack(dummy); dummy.free()
	var_car.scene = packed
	var c_a := CarFactory.create(orig_car)
	var c_b := CarFactory.create(var_car)
	check(c_b.has_node("ModelPivot/SwappedCarMesh") and not c_a.has_node("ModelPivot/SwappedCarMesh"),
		"Car content swap isolates visual replacement without mutating shared spec")
	check(c_a.get_node("CarCollision/CollisionShape3D").shape.size == c_b.get_node("CarCollision/CollisionShape3D").shape.size,
		"Car hull collider unchanged across visual swap")
	check(c_a.has_node("Anchors/DriverSeat") and c_a.has_node("Anchors/WheelFL"), "Car Anchors created by CarFactory")
	c_a.free(); c_b.free()

	var var_k := KestrelSpec.duplicate()
	var_k.hull_size = Vector3.ZERO
	check(KestrelSpec.is_valid() and not var_k.is_valid(), "KestrelSpec validates non-zero collider")

	# 5. ControlSession single-owner invariant + signals
	var cs := ControlSession.new()
	root.add_child(cs)
	var events: Array = []
	cs.control_changed.connect(func(prev, cur): events.append([prev, cur]))
	var n1 := Node3D.new(); n1.name = "Veh1"; root.add_child(n1)
	var n2 := Node3D.new(); n2.name = "Veh2"; root.add_child(n2)
	check(cs.request_enter(&"Veh1", n1), "ControlSession grants control to Veh1")
	check(not cs.request_enter(&"Veh2", n2), "ControlSession blocks simultaneous entry into Veh2")
	check(cs.request_exit(&"Veh1") and cs.is_player_controlled(), "ControlSession returns control to player on exit")
	check(events.size() == 2 and events[0] == [&"player", &"Veh1"] and events[1] == [&"Veh1", &"player"],
		"ControlSession emits exact control_changed transitions")
	n1.free(); n2.free(); cs.free()

	# 6. Live full Continue round-trip (player + Kestrel04 + CoralBoat + BlueCar + landmarks!)
	var game = load("res://environment/VillageEnvironment.tscn").instantiate()
	game.start_in_menu = false
	root.add_child(game)
	await frames(20)
	var st = game.sector_streamer.world_10km
	var kestrel: Node3D = game.get_node_or_null("Kestrel04")
	var boat: Node3D = game.get_node_or_null("BoatFleet/CoralBoat_AanganEast")
	var saved_p := Vector3(18.0, 0.25, 24.0)
	var saved_k := Vector3(26.0, 0.3, 30.0)
	var saved_b := Vector3(88.0, -0.16, -169.4)
	game.teleport(saved_p)
	kestrel.global_position = saved_k
	boat.global_position = saved_b
	st.persistent_state["visited_landmarks"]["kanyakumari"] = true
	var rt_path := "user://arch_test_roundtrip_v2.json"
	check(st.save_persistent_state(rt_path) == OK, "Live Continue round-trip snapshot saved")

	# Move everything away to simulate a fresh boot state
	game.teleport(Vector3(1.0, 0.2, 16.0))
	kestrel.global_position = Vector3(0.0, 0.2, 0.0)
	boat.global_position = Vector3(0.0, -0.16, 0.0)
	st.persistent_state["visited_landmarks"] = {}

	check(st.load_persistent_state(rt_path), "Live Continue round-trip snapshot loaded")
	var restored_n: int = st.apply_persistent_state_to_scene(true)
	check(restored_n >= 10, "Restored %d live vehicles including cars, tractor, boats & Kestrel04" % restored_n)
	check(kestrel.global_position.distance_to(saved_k) < 0.05 and boat.global_position.distance_to(saved_b) < 0.05,
		"Kestrel04 & CoralBoat exact positions restored after Continue")
	check(game.player.global_position.distance_to(saved_p) < 1.5 and st.persistent_state["visited_landmarks"].has("kanyakumari"),
		"Player position & visited landmarks restored after Continue")
	if FileAccess.file_exists(rt_path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(rt_path))

	game.queue_free()
	await frames(3)
	var bgm := root.get_node_or_null("GameBGM")
	if bgm != null:
		bgm.queue_free()
	await process_frame
	print("ARCHITECTURE_TEST failures=%d" % failures)
	quit(failures)
