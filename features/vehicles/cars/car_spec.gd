extends "res://core/content/model_spec.gd"
## Reusable car content contract. Visual upgrades replace `scene` without touching
## driving logic, physics, saves, or placement IDs.

@export var display_name := "Car"
@export var model_forward_z := 1.0
@export var accent_color := Color("38bdf8")
@export var max_speed := 28.0
@export var max_speed_sport := 38.0
@export var wheelbase := 2.85
@export var hull_size := Vector3(2.1, 1.1, 4.6)
@export var hull_center := Vector3(0.0, 0.55, 0.0)
@export var driver_seat := Vector3(-0.38, 0.52, 0.15)
@export var passenger_seat := Vector3(0.38, 0.52, 0.15)
@export var camera_target := Vector3(0.0, 1.25, 0.0)
@export var exit_left := Vector3(-1.85, 0.0, 0.0)
@export var exit_right := Vector3(1.85, 0.0, 0.0)
@export var wheel_fl := Vector3(-0.88, 0.34, 1.42)
@export var wheel_fr := Vector3(0.88, 0.34, 1.42)
@export var wheel_rl := Vector3(-0.88, 0.34, -1.42)
@export var wheel_rr := Vector3(0.88, 0.34, -1.42)


func is_valid() -> bool:
	return super.is_valid() and hull_size.x > 0.0 and hull_size.y > 0.0 and hull_size.z > 0.0 and wheelbase > 0.0
