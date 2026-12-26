class_name EntityId
extends RefCounted
## Pure stable identity helpers for content types (e.g. "boat.coral") and
## persistent world instances (e.g. "tractor.farm.001" or "CoralBoat_AanganEast").
## Zero dependency on scenes, UI, regions, or vehicles.

const LEGACY_RENAMES := {
	# Map retired content IDs here when upgrading definitions without breaking old saves.
}


static func is_valid_id(id_value: Variant) -> bool:
	var s := String(id_value).strip_edges()
	if s.is_empty() or s.length() > 96:
		return false
	for i in range(s.length()):
		var c := s.unicode_at(i)
		var ok := (
			(c >= 97 and c <= 122)   # a-z
			or (c >= 65 and c <= 90) # A-Z
			or (c >= 48 and c <= 57) # 0-9
			or c == 46               # .
			or c == 95               # _
			or c == 45               # -
		)
		if not ok:
			return false
	return true


static func resolve_content_id(raw_id: StringName) -> StringName:
	if LEGACY_RENAMES.has(raw_id):
		return StringName(LEGACY_RENAMES[raw_id])
	return raw_id


static func is_prohibited_asset_path(res_path: String) -> bool:
	var lower := res_path.to_lower()
	return lower.contains("oak tree") or lower.contains("village_oak") or lower.ends_with("/oak.glb") or lower.ends_with("/oak_distant.glb")
