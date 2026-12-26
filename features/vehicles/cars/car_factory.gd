extends RefCounted
const CarLogic = preload("res://added/car_logic.gd")
const CarSpec = preload("res://features/vehicles/cars/car_spec.gd")


static func create(definition: CarSpec, display_name_override: String = "") -> Node3D:
	var pivot := definition.create_pivot()
	if pivot == null:
		return null
	var holder := CarLogic.new()
	holder.car_display_name = display_name_override if not display_name_override.is_empty() else definition.display_name
	holder.model_forward_z = definition.model_forward_z
	holder.accent_color = definition.accent_color
	holder.max_speed = definition.max_speed
	holder.max_speed_sport = definition.max_speed_sport
	holder.add_child(pivot)

	var anchors := Node3D.new()
	anchors.name = "Anchors"
	for row in [
		["DriverSeat", definition.driver_seat],
		["PassengerSeat", definition.passenger_seat],
		["CameraTarget", definition.camera_target],
		["ExitLeft", definition.exit_left],
		["ExitRight", definition.exit_right],
		["WheelFL", definition.wheel_fl],
		["WheelFR", definition.wheel_fr],
		["WheelRL", definition.wheel_rl],
		["WheelRR", definition.wheel_rr],
	]:
		var m := Marker3D.new()
		m.name = String(row[0])
		m.position = row[1] as Vector3
		anchors.add_child(m)
	holder.add_child(anchors)

	var body := StaticBody3D.new()
	body.name = "CarCollision"
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = definition.hull_size
	cs.shape = box
	cs.position = definition.hull_center
	body.add_child(cs)
	holder.add_child(body)
	return holder
