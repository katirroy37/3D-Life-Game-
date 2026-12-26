extends RefCounted
const BoatLogic = preload("res://added/boat_logic.gd")
const BoatSpec = preload("res://features/vehicles/boats/boat_spec.gd")


static func create(definition: BoatSpec, display_name: String) -> Node3D:
	var pivot := definition.create_pivot()
	if pivot == null:
		return null
	var holder := BoatLogic.new()
	holder.boat_display_name = display_name
	holder.add_child(pivot)

	var anchors := Node3D.new()
	anchors.name = "Anchors"
	for row in [
		["DriverSeat", definition.driver_seat],
		["ExitLeft", definition.exit_left],
		["ExitRight", definition.exit_right],
		["CameraTarget", definition.camera_target],
	]:
		var m := Marker3D.new()
		m.name = String(row[0])
		m.position = row[1] as Vector3
		anchors.add_child(m)
	holder.add_child(anchors)

	var body := StaticBody3D.new()
	body.name = "BoatCollision"
	var cs := CollisionShape3D.new()
	cs.name = "CollisionShape3D"
	var box := BoxShape3D.new()
	box.size = definition.hull_size
	cs.shape = box
	cs.position = definition.hull_center
	body.add_child(cs)
	holder.add_child(body)
	return holder
