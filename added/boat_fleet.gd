extends Node3D
## Existing scene entry point. Placements own instance IDs, definitions own visuals.
const Placements = preload("res://world/india/placements/boats.gd")
const Factory = preload("res://features/vehicles/boats/boat_factory.gd")

func spawn_fleet() -> void:
	for spec: Dictionary in Placements.entries():
		var holder := Factory.create(spec["definition"], spec["name"])
		if holder == null:
			push_error("Invalid boat definition for %s" % spec["id"])
			continue
		holder.name = spec["id"]
		holder.position = spec["pos"]
		holder.rotation.y = spec["yaw"]
		add_child(holder)
