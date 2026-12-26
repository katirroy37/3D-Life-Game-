extends "res://core/content/model_spec.gd"
## Reusable boat content contract extending ModelSpec with hull collider & anchor offsets.

@export var hull_size := Vector3(2.4, 1.5, 8.6)
@export var hull_center := Vector3(0.0, 0.45, 0.0)
@export var driver_seat := Vector3(0.46, 0.36, -0.66)
@export var exit_left := Vector3(-2.4, 0.0, 0.0)
@export var exit_right := Vector3(2.4, 0.0, 0.0)
@export var camera_target := Vector3(0.0, 1.65, 0.0)


func is_valid() -> bool:
	return super.is_valid() and hull_size.x > 0.0 and hull_size.y > 0.0 and hull_size.z > 0.0
