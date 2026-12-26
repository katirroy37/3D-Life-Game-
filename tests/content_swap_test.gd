extends SceneTree
const Factory = preload("res://features/vehicles/boats/boat_factory.gd")
const Placements = preload("res://world/india/placements/boats.gd")

func _initialize() -> void:
	call_deferred("_run")

func _run() -> void:
	var ids := {}
	var definitions := {}
	for row: Dictionary in Placements.entries():
		assert(not ids.has(row.id))
		ids[row.id] = true
		var spec = row.definition
		assert(spec.is_valid())
		assert(definitions.get(spec.content_id, spec) == spec)
		definitions[spec.content_id] = spec
	var original = definitions[&"boat.coral"]
	var variant = original.duplicate()
	var replacement := Node3D.new()
	replacement.name = "Replacement"
	var packed := PackedScene.new()
	assert(packed.pack(replacement) == OK)
	replacement.free()
	variant.scene = packed
	variant.yaw_degrees = 45
	var a := Factory.create(original, "Original")
	var b := Factory.create(variant, "Variant")
	assert(b.has_node("ModelPivot/Replacement"))
	assert(not a.has_node("ModelPivot/Replacement"))
	assert(is_equal_approx(b.get_node("ModelPivot").rotation_degrees.y, 45.0))
	assert(a.get_node("BoatCollision/CollisionShape3D").shape.size == b.get_node("BoatCollision/CollisionShape3D").shape.size)
	a.free()
	b.free()
	variant.hull_size = Vector3.ZERO
	assert(not variant.is_valid())
	var bgm := root.get_node_or_null("GameBGM")
	if bgm != null:
		bgm.queue_free()
	await create_timer(0.4).timeout
	print("CONTENT_SWAP PASS")
	quit()



