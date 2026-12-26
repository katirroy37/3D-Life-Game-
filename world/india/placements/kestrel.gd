extends RefCounted
## Authored permanent placements for Kestrel transforming vehicles.

const Kestrel04 = preload("res://content/vehicles/kestrel/kestrel04/kestrel04.tres")


static func entries() -> Array[Dictionary]:
	return [
		{
			"id": "Kestrel04",
			"content_id": &"vehicle.kestrel04",
			"definition": Kestrel04,
			"name": "Kestrel 04",
			"xz": Vector2(10.5, 22.5),
			"yaw": -PI * 0.72,
		},
	]
