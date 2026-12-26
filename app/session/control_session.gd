class_name ControlSession
extends Node
## Single owner for which entity currently holds player input, camera focus, and HUD control.
## Prevents two vehicles from ever claiming control simultaneously and guarantees clean
## handoff & audio ducking notifications via `control_changed`.

signal control_changed(previous_id: StringName, current_id: StringName)

const PLAYER_ID := &"player"

var active_id: StringName = PLAYER_ID
var active_node: Node = null


func is_player_controlled() -> bool:
	return active_id == PLAYER_ID


func is_controlling(instance_id: StringName) -> bool:
	return active_id == instance_id


func request_enter(instance_id: StringName, node: Node, owner_game: Node = null) -> bool:
	if instance_id.is_empty() or node == null or not is_instance_valid(node):
		return false
	# Reject double-entry while another vehicle already owns control!
	if active_id != PLAYER_ID and active_id != instance_id:
		return false
	if owner_game != null:
		if owner_game.has_meta("active_car"):
			var existing = owner_game.get_meta("active_car")
			if existing != null and is_instance_valid(existing) and existing != node:
				return false
		if "menu_open" in owner_game and bool(owner_game.get("menu_open")):
			return false
	var prev := active_id
	active_id = instance_id
	active_node = node
	if owner_game != null:
		owner_game.set_meta("active_car", node)
	if prev != active_id:
		control_changed.emit(prev, active_id)
	return true


func request_exit(instance_id: StringName, owner_game: Node = null) -> bool:
	if active_id != instance_id:
		return false
	var prev := active_id
	var old_node := active_node
	active_id = PLAYER_ID
	active_node = null
	if owner_game != null and owner_game.has_meta("active_car"):
		if owner_game.get_meta("active_car") == old_node or old_node == null:
			owner_game.remove_meta("active_car")
	control_changed.emit(prev, PLAYER_ID)
	return true


func force_clear_to_player(owner_game: Node = null) -> void:
	var prev := active_id
	active_id = PLAYER_ID
	active_node = null
	if owner_game != null and owner_game.has_meta("active_car"):
		owner_game.remove_meta("active_car")
	if prev != PLAYER_ID:
		control_changed.emit(prev, PLAYER_ID)
