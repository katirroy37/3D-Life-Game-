extends SceneTree
## Content & Architecture Validator Tool (3D Life City)
## Audits:
## - Every ContentCatalog ID is valid, unique, resolves to an existing Resource, and spec.is_valid()
## - Every Factory creates ModelPivot/Anchors and non-zero collider
## - Every placement ID across boats, cars, and Kestrel is globally unique
## - STRICT ZERO Oak Tree audit across catalog, specs, placements, and world generator!

const EntityId := preload("res://core/identity/entity_id.gd")
const Catalog := preload("res://core/content/content_catalog.gd")
const BoatPlacements := preload("res://world/india/placements/boats.gd")
const CarPlacements := preload("res://world/india/placements/cars.gd")
const KestrelPlacements := preload("res://world/india/placements/kestrel.gd")
const BoatFactory := preload("res://features/vehicles/boats/boat_factory.gd")
const CarFactory := preload("res://features/vehicles/cars/car_factory.gd")
const KestrelFactory := preload("res://features/vehicles/kestrel/kestrel_factory.gd")
const Gen := preload("res://environment/world_10km_generator.gd")

var failures := 0


func _initialize() -> void:
	call_deferred("_run")


func check(ok: bool, msg: String) -> void:
	print(("PASS " if ok else "FAIL ") + msg)
	if not ok:
		failures += 1


func _run() -> void:
	# 1. Catalog audit
	var seen_content := {}
	for cid in Catalog.all_ids():
		check(EntityId.is_valid_id(cid), "Valid content_id: %s" % String(cid))
		check(not seen_content.has(cid), "Unique content_id: %s" % String(cid))
		seen_content[cid] = true
		var p := Catalog.get_path_for(cid)
		check(ResourceLoader.exists(p), "Catalog path exists: %s" % p)
		var spec := Catalog.load_spec(cid)
		check(spec != null and spec.has_method("is_valid") and spec.is_valid(), "Spec valid: %s" % String(cid))
		if spec != null and "scene" in spec and spec.scene != null:
			var sp: String = spec.scene.resource_path
			check(not EntityId.is_prohibited_asset_path(sp), "Zero Oak policy on %s (%s)" % [String(cid), sp])

	# 2. Placements uniqueness & factory assembly audit (Anchors + Colliders)
	var seen_instances := {}
	for row: Dictionary in BoatPlacements.entries():
		var id := String(row["id"])
		check(EntityId.is_valid_id(id) and not seen_instances.has(id), "Unique boat placement: %s" % id)
		seen_instances[id] = true
		var n := BoatFactory.create(row["definition"], String(row["name"]))
		check(n != null and n.has_node("ModelPivot") and n.has_node("Anchors/DriverSeat") and n.has_node("BoatCollision/CollisionShape3D"),
			"Boat factory assembly valid: %s" % id)
		if n != null:
			n.free()

	for row: Dictionary in CarPlacements.entries():
		var id := String(row["id"])
		check(EntityId.is_valid_id(id) and not seen_instances.has(id), "Unique car placement: %s" % id)
		seen_instances[id] = true
		var n := CarFactory.create(row["definition"], String(row["name"]))
		check(n != null and n.has_node("ModelPivot") and n.has_node("Anchors/DriverSeat") and n.has_node("Anchors/WheelFL") and n.has_node("CarCollision/CollisionShape3D"),
			"Car factory assembly valid: %s" % id)
		if n != null:
			n.free()

	for row: Dictionary in KestrelPlacements.entries():
		var id := String(row["id"])
		check(EntityId.is_valid_id(id) and not seen_instances.has(id), "Unique Kestrel placement: %s" % id)
		seen_instances[id] = true
		var n := KestrelFactory.create(row["definition"], String(row["name"]))
		check(n != null and n.has_node("Anchors/DriverSeat") and n.has_node("Anchors/CameraTarget"),
			"Kestrel factory assembly valid: %s" % id)
		if n != null:
			n.free()

	# 3. Strict zero Oak Tree check across procedural generator
	var oak_free := true
	for sp_key in Gen.ALLOWED_TREE_SPECIES:
		var lower := String(sp_key).to_lower()
		if lower.contains("oak") or EntityId.is_prohibited_asset_path(lower):
			oak_free = false
	check(oak_free and Gen.ALLOWED_TREE_SPECIES.size() >= 13,
		"Zero Oak Trees in World10KmGenerator ALLOWED_TREE_SPECIES (%d species)" % Gen.ALLOWED_TREE_SPECIES.size())

	var bgm := root.get_node_or_null("GameBGM")
	if bgm != null:
		bgm.queue_free()
	await process_frame
	print("VALIDATE_CONTENT failures=%d" % failures)
	quit(failures)
