extends "res://life/home.gd"

# This scene stores the environment and avatar directly in the editor.
func _ready():
	player.free()
	camera.free()
	light.free()
	scene_body.free()
	player = $Player
	camera = $Player/Camera
	light = $House/Lamp
	scene_body = $Collisions
	for bird in $Birds.get_children():
		birds.append(bird)
	ui()
	reset()
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
