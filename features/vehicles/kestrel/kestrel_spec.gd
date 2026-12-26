extends "res://core/content/model_spec.gd"
## Reusable Kestrel 04 transforming vehicle definition (Car / Bike / Boat / Helicopter).

@export var display_name := "Kestrel 04"
@export var hull_size := Vector3(2.1, 1.35, 4.4)
@export var hull_center := Vector3(0.0, 0.72, 0.0)
@export var driver_seat := Vector3(0.0, 0.85, 0.0)
@export var exit_left := Vector3(-2.5, 0.0, 0.0)
@export var exit_right := Vector3(2.5, 0.0, 0.0)
@export var camera_target := Vector3(0.0, 1.45, 0.0)


func is_valid() -> bool:
	return super.is_valid() and hull_size.x > 0.0 and hull_size.y > 0.0 and hull_size.z > 0.0
