extends RefCounted
const KestrelLogic = preload("res://added/kestrel_logic.gd")
const KestrelSpec = preload("res://features/vehicles/kestrel/kestrel_spec.gd")


static func create(definition: KestrelSpec, display_name_override: String = "") -> Node3D:
	if definition == null or not definition.is_valid():
		return null
	var holder := KestrelLogic.new()
	holder.set_meta("content_id", definition.content_id)
	holder.set_meta("display_name", display_name_override if not display_name_override.is_empty() else definition.display_name)
	holder.model_scene_override = definition.scene
	holder.hull_size_override = definition.hull_size
	holder.hull_center_override = definition.hull_center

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
	return holder
