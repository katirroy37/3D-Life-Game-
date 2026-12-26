extends Resource
## Shared read-only model metadata. Instance transforms belong to the pivot.
@export var content_id: StringName
@export var scene: PackedScene
@export var yaw_degrees := 0.0
@export var offset := Vector3.ZERO
@export_range(0.001, 100.0) var uniform_scale := 1.0
@export var mobile_shadows := false

func is_valid() -> bool:
	return not content_id.is_empty() and scene != null and scene.can_instantiate() and uniform_scale > 0.0

func create_pivot() -> Node3D:
	if not is_valid():
		return null
	var model := scene.instantiate()
	if not model is Node3D:
		model.free()
		return null
	var pivot := Node3D.new()
	pivot.name = "ModelPivot"
	pivot.rotation_degrees.y = yaw_degrees
	pivot.position = offset
	pivot.scale = Vector3.ONE * uniform_scale
	if not mobile_shadows and (OS.has_feature("mobile") or OS.has_feature("web")):
		_disable_shadows(model)
	pivot.add_child(model)
	return pivot

static func _disable_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows(child)
