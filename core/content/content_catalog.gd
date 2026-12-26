class_name ContentCatalog
extends RefCounted
## Lightweight content registry mapping permanent content_id -> .tres resource path.
## Does NOT hard-preload every GLB so memory remains bounded as the vehicle/asset library grows.

const ENTRIES := {
	&"boat.coral": "res://content/vehicles/boats/coral/coral.tres",
	&"car.silver_vanta": "res://content/vehicles/cars/silver_car/silver_car.tres",
	&"car.blue_ev": "res://content/vehicles/cars/blue_car/blue_car.tres",
	&"vehicle.kestrel04": "res://content/vehicles/kestrel/kestrel04/kestrel04.tres",
}

const _EntityId := preload("res://core/identity/entity_id.gd")


static func all_ids() -> Array:
	return ENTRIES.keys()


static func get_path_for(content_id: StringName) -> String:
	var resolved := _EntityId.resolve_content_id(content_id)
	return String(ENTRIES.get(resolved, ""))


static func has_content(content_id: StringName) -> bool:
	var p := get_path_for(content_id)
	return not p.is_empty() and ResourceLoader.exists(p)


static func load_spec(content_id: StringName) -> Resource:
	var p := get_path_for(content_id)
	if p.is_empty() or not ResourceLoader.exists(p):
		return null
	return ResourceLoader.load(p)
