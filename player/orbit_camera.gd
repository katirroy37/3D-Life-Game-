extends RefCounted
## Camera orbit is independent of the body and of the direction the model faces.
const DEFAULT_DISTANCE := 4.2
const PITCH := -0.21
var yaw := 0.0
var pitch := PITCH
var zoom := DEFAULT_DISTANCE
var distance := DEFAULT_DISTANCE
var query := PhysicsShapeQueryParameters3D.new()
var pivot_height := 1.26

func _init(body: CharacterBody3D) -> void:
	var sphere := SphereShape3D.new()
	sphere.radius = 0.19
	query.shape = sphere
	query.exclude = [body.get_rid()]
	query.collision_mask = body.collision_mask
	query.margin = .025

func reset() -> void:
	yaw = 0.0
	pitch = PITCH
	zoom = DEFAULT_DISTANCE
	distance = DEFAULT_DISTANCE

func orbit(offset: Vector2) -> void:
	yaw = wrapf(yaw - offset.x, -PI, PI)
	pitch = clampf(pitch - offset.y, -1.17, .72)

func change_zoom(amount: float) -> void:
	zoom = clampf(zoom + amount, 1.65, 8.0)

func update(body: CharacterBody3D, camera: Camera3D, delta: float) -> void:
	var orientation := Basis.from_euler(Vector3(pitch, yaw, 0))
	var pivot := body.global_position + Vector3.UP * pivot_height
	query.transform = Transform3D(Basis.IDENTITY, pivot)
	query.motion = orientation.z * zoom
	var fraction := body.get_world_3d().direct_space_state.cast_motion(query)[0]
	var limit := zoom * fraction
	# Pull in immediately at a wall, ease back out after clearing it.
	distance = minf(limit, lerpf(distance, limit, 1.0 - exp(-10.0 * delta)))
	var cam_pos := pivot + orientation.z * distance
	# Never dip below the river water surface (y = 0.0) inside the river corridor.
	var river_z := -186.0 + 7.0 * sin(cam_pos.x * 0.014) + 3.0 * sin(cam_pos.x * 0.031)
	if absf(cam_pos.z - river_z) < 31.0 and cam_pos.y < 0.35:
		cam_pos.y = 0.35
	camera.global_transform = Transform3D(orientation, cam_pos)
