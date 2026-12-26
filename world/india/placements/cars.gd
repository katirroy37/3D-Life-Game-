extends RefCounted
## Authored permanent placements for parked cars in Bihar Village.
## Keeping these separate from content/*.tres lets models upgrade without losing IDs or transforms.

const SilverCar = preload("res://content/vehicles/cars/silver_car/silver_car.tres")
const BlueCar = preload("res://content/vehicles/cars/blue_car/blue_car.tres")


static func entries() -> Array[Dictionary]:
	return [
		{
			"id": "SilverCarHolder",
			"content_id": &"car.silver_vanta",
			"definition": SilverCar,
			"name": "Silver Car (VANTA E01)",
			"pos": Vector3(15.5, 0.04, 7.5),
			"yaw": 2.094395, # matches AddedContent.tscn Transform3D
		},
		{
			"id": "BlueCarHolder",
			"content_id": &"car.blue_ev",
			"definition": BlueCar,
			"name": "Blue Car (EV)",
			"pos": Vector3(15.5, 0.04, 13.5),
			"yaw": 2.094395,
		},
	]
