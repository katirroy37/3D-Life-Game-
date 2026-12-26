extends Label
## Derived from https://github.com/india-in-data/india-states-2019
## © 2020 Shriphani Palakodety. Simplified to the game's outline, merged DN/DD.
## Each row holds name, anchor and parts [bounds, detailed rings, overview rings].
const DATA := preload("res://environment/india_states.res")
static var regions: Array = DATA.get_meta("regions")

static func at(point: Vector2) -> String:
	for row in regions:
		for part in row[2]:
			if not part[0].has_point(point):
				continue
			var inside := false
			for ring in part[1]:
				if Geometry2D.is_point_in_polygon(point, ring):
					inside = not inside
			if inside:
				return row[0]
	return ""

var last_point := Vector2.INF
var current := ""
var remaining := 0.0
var elapsed := 0.0

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	offset_top = 62
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_theme_font_size_override("font_size", 19)
	add_theme_constant_override("outline_size", 6)
	hide()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed < 0.2:
		return
	var game := get_parent().get_parent()
	remaining -= elapsed
	elapsed = 0
	if game.get("menu_open") or game.get("overview_mode") or (game.has_meta("active_car") and game.get_meta("active_car") != null):
		hide()
		remaining = 0
		return
	if remaining <= 0:
		hide()
	var actor := game.get_meta("active_car", game.get("player")) as Node3D
	if not is_instance_valid(actor):
		actor = game.get("player")
	var pos := actor.global_position
	var point := Vector2(pos.x, pos.z)
	if point.distance_squared_to(last_point) < 0.25:
		return
	last_point = point
	var region := at(point)
	if region == current:
		return
	current = region
	text = region
	remaining = 3.0
	visible = not region.is_empty()
