extends SceneTree

var game: Node3D
var failures: Array[String] = []

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)
	print("PASS " if ok else "FAIL ", message)

func settle(position: Vector3, frames := 35) -> void:
	game.player.position = position
	game.player.velocity = Vector3.ZERO
	for i in frames: await physics_frame

func drive(direction: Vector3, frames: int) -> void:
	for i in frames:
		game.player.velocity = direction*3.6 + Vector3.DOWN*.6
		game.player.move_and_slide()
		await physics_frame

func snap(name: String) -> void:
	if DisplayServer.get_name() == "headless":return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("C:/3d game/3DLife Game/Environment/"+name+".png")

func run() -> void:
	game = load("res://environment/VillageEnvironment.tscn").instantiate()
	root.add_child(game)
	for i in 20:await physics_frame
	check(game.player.is_on_floor(),"Spawn stands on road")
	check(game.get_node("NeighbourHomes").get_child_count()==3,"Three imported neighbouring houses")
	check(game.get_node("OakGrove").get_child_count()>30,"Instanced oak grove and tree collisions")
	await snap("Godot - arriving home")
	game.toggle_overview()
	for i in 5:await process_frame
	await snap("Godot - environment")
	game.toggle_overview()
	game.set_physics_process(false)
	await settle(Vector3(0,1,11),1)
	await drive(Vector3.DOWN,35)
	check(game.player.position.y>-.2,"Road collision prevents falling")
	await settle(Vector3(2.8,.15,5),1)
	await drive(Vector3(0,0,1),100)
	check(game.player.position.z<7.9,"Courtyard boundary blocks walking through wall")
	await settle(Vector3(4.5,.12,2.5),1)
	await drive(Vector3(0,0,-1),180)
	print("STAIR_POSITION ",game.player.position)
	for i in game.player.get_slide_collision_count(): print("STAIR_HIT ",game.player.get_slide_collision(i).get_collider().name)
	check(game.player.position.y>3.5,"Terrace ramp can be climbed on foot")
	await drive(Vector3(-1,0,0),50)
	print("ROOF_POSITION ",game.player.position)
	check(game.player.position.y>3.5,"Terrace landing joins the roof")
	game.player.rotation.y=0
	game.camera.rotation.x=-.2
	await snap("Godot - terrace")
	await settle(Vector3(-.6,.43,1.5),1)
	await drive(Vector3(0,0,-1),70)
	check(game.player.position.z<-.6,"Open front door allows entry into the home")
	game.set_physics_process(true)
	game.reset_player()
	check(game.player.position.distance_to(Vector3(1,.15,16))<.01,"Return-home control resets player")
	print("ENVIRONMENT_VERIFICATION_COMPLETE failures=",failures)
	game.queue_free()
	await process_frame
	await process_frame
	quit(0 if failures.is_empty() else 1)
