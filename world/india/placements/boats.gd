extends RefCounted
const Coral = preload("res://content/vehicles/boats/coral/coral.tres")

static func entries() -> Array:
	return [
		# 1 & 2: Two boats in the river right near Aangan Home (Bihar Village)!
		{
			"definition": Coral, "id": "CoralBoat_AanganEast",
			"name": "Coral Boat (River East)",
			"pos": Vector3(92.0, -0.16, World10KmConfig.river_center(92.0) + 9.0),
			"yaw": -PI * 0.5, # Facing West along the river
		},
		{
			"definition": Coral, "id": "CoralBoat_AanganWest",
			"name": "Coral Boat (River West)",
			"pos": Vector3(-95.0, -0.16, World10KmConfig.river_center(-95.0) + 9.0),
			"yaw": PI * 0.5,  # Facing East along the river
		},
		# 3: Indian Ocean — Kanyakumari Southern Cape
		{
			"definition": Coral, "id": "CoralBoat_IndianOcean",
			"name": "Coral Boat (Indian Ocean)",
			"pos": _find_offshore_spot(Vector2(-9492.270, 23028.145), Vector2(0.0, 1.0), 18.0),
			"yaw": 0.0, # Facing South into Indian Ocean
		},
		# 4: Arabian Sea — Goa Beach
		{
			"definition": Coral, "id": "CoralBoat_ArabianSea",
			"name": "Coral Boat (Goa Arabian Sea)",
			"pos": _find_offshore_spot(Vector2(-17275.961, 13973.485), Vector2(-1.0, 0.15), 18.0),
			"yaw": -PI * 0.5, # Facing West into Arabian Sea
		},
		# 5: Bay of Bengal — Andaman Islands (Port Blair)
		{
			"definition": Coral, "id": "CoralBoat_BayOfBengal",
			"name": "Coral Boat (Bay of Bengal)",
			"pos": _find_offshore_spot(Vector2(18042.594, 19783.966), Vector2(1.0, 0.0), 18.0),
			"yaw": PI * 0.5, # Facing East into Bay of Bengal
		},
		# 6: Arabian Sea Coral Lagoon — Lakshadweep (Kavaratti)
		{
			"definition": Coral, "id": "CoralBoat_Lakshadweep",
			"name": "Coral Boat (Lakshadweep)",
			"pos": _find_offshore_spot(Vector2(-20404.620, 20921.535), Vector2(-1.0, 0.0), 16.0),
			"yaw": -PI * 0.5,
		},
		# 7: Neel Tal Lake (right beside the wooden jetty!)
		{
			"definition": Coral, "id": "CoralBoat_NeelTal",
			"name": "Coral Boat (Neel Tal Lake)",
			"pos": Vector3(-10540.940, -0.16, 1068.158),
			"yaw": -PI * 0.5,
		},
	]

static func _find_offshore_spot(anchor_xz: Vector2, outward_dir: Vector2, target_offshore_m: float) -> Vector3:
	var d := outward_dir.normalized()
	for step in range(1, 500):
		var p := anchor_xz + d * (float(step) * 4.0)
		if World10KmConfig.ocean_signed_distance(p.x, p.y) <= -target_offshore_m:
			return Vector3(p.x, -0.16, p.y)
	var fallback := anchor_xz + d * 120.0
	return Vector3(fallback.x, -0.16, fallback.y)
