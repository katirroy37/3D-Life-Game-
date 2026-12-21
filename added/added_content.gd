extends Node3D
## Added content only (nothing deleted/removed from the original game):
## LowPoly lighthouse island + Silver VANTA E01 car + Blue EV car.
## The GLB instances are baked into AddedContent.tscn so they are visible
## in the Godot editor as well as in-game. This script only adds walkable
## collision to the lighthouse island at runtime.
## Original .blend sources stay untouched outside the project:
##   C:\3d game\light house\LowPoly\Lighthouse_LowPoly.blend
##   C:\3d game\Car\DeepSeek - Silver Car.blend
##   C:\3d game\Car\Gemini Helium - Blue Car.blend
## Car driving logic will be added later; cars are parked static for now.

# Lighthouse meshes that need walkable/blocking collision (terrain, plaza,
# stairs, tower bands, keeper house shell). Decorative parts stay visual-only.
const COLLISION_PREFIXES := [
	"headland", "fractured", "concrete", "stair_yellow",
	"lh_band", "lh_foundation", "house_walls", "house_foundation", "house_roof",
]

func _ready() -> void:
	_optimize_car_shadows(get_node_or_null("SilverCarHolder"))
	_optimize_car_shadows(get_node_or_null("BlueCarHolder"))
	call_deferred("_init_distant_collisions")

func _init_distant_collisions() -> void:
	var lighthouse := get_node_or_null("LighthouseHolder/LighthouseIsland")
	if lighthouse and lighthouse.get_node_or_null("BakedCollision") == null:
		_add_lighthouse_collision(lighthouse)
		_optimize_lighthouse_shadows(lighthouse)
	var ramp_w := get_node_or_null("BikeStuntRampHolder/BikeStuntRamp")
	var ramp_e := get_node_or_null("BikeStuntRampEastHolder/BikeStuntRampEast")
	if ramp_w and ramp_w.get_node_or_null("BakedCollision") == null:
		_add_ramp_collision(ramp_w)
		_optimize_ramp_shadows(ramp_w)
	if ramp_e and ramp_e.get_node_or_null("BakedCollision") == null:
		_add_ramp_collision(ramp_e)
		_optimize_ramp_shadows(ramp_e)

const LIGHTHOUSE_SHADOW_PREFIXES := ["lh_band", "lh_foundation", "house_walls", "house_roof"]

func _optimize_lighthouse_shadows(root_node: Node) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root_node, meshes)
	for mi in meshes:
		var lower := mi.name.to_lower()
		var keep := false
		for prefix in LIGHTHOUSE_SHADOW_PREFIXES:
			if lower.begins_with(prefix):
				keep = true
				break
		if not keep:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _optimize_ramp_shadows(root_node: Node) -> void:
	# Only RampTopSurface needs to cast shadows; stripes/posts/chords are 77 tiny extra draw calls per ramp.
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root_node, meshes)
	for mi in meshes:
		if mi.name != "RampTopSurface":
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _optimize_car_shadows(car_holder: Node) -> void:
	if car_holder == null:
		return
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(car_holder, meshes)
	for mi in meshes:
		var nm := mi.name
		var keep := (
			nm == "LOD0_Body_Shell" or nm == "LOD0_RearWing" or nm.ends_with("_Tire")
			or nm == "EV_Body_Shell" or nm == "EV_Rear_Wing" or nm == "EV_Roof_Frame"
			or nm.begins_with("Wheel_")
		)
		if not keep:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func _add_lighthouse_collision(root_node: Node) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root_node, meshes)
	for mi in meshes:
		var lower := mi.name.to_lower()
		for prefix in COLLISION_PREFIXES:
			if lower.begins_with(prefix):
				mi.create_trimesh_collision()
				break

# Bike stunt ramp: collision sirf asli upar wali surface (RampTopSurface) par
# lagti hai. Stripes / chords / posts visual-only hain — unpar collision rakhne
# se unke chhote kinare bike ko ataka dete the aur speed kat jati thi.
func _add_ramp_collision(root_node: Node) -> void:
	var meshes: Array[MeshInstance3D] = []
	_collect_meshes(root_node, meshes)
	for mi in meshes:
		if mi.name == "RampTopSurface":
			mi.create_trimesh_collision()

func _collect_meshes(node: Node, out: Array[MeshInstance3D]) -> void:
	for child in node.get_children():
		if child is MeshInstance3D:
			out.append(child)
		_collect_meshes(child, out)
