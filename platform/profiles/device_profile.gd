class_name DeviceProfile
extends RefCounted
## Single effective device profile separating VISUAL quality from SHARED gameplay invariants.
## Rule: Graphics presets (Low-End Mobile / Balanced / High) may adjust render scale, shadows,
## grass distance, fog, glow, and distant LOD — NEVER road, bridge, tree or rock collision.

const PRESET_LOW_MOBILE := "Low-End Mobile"
const PRESET_BALANCED := "Balanced"
const PRESET_HIGH := "High"

# SHARED GAMEPLAY INVARIANTS (identical across Android, Windows, and Web!)
const MAX_TREE_COLLIDERS_PER_TILE := 40
const MAX_ROCK_COLLIDERS_PER_TILE := 20


static func resolve(preset_name: String, is_mobile: bool, is_web: bool) -> Dictionary:
	var low_visual := is_mobile or is_web or preset_name == PRESET_LOW_MOBILE
	match preset_name:
		PRESET_HIGH:
			return {
				"preset": PRESET_HIGH,
				"low_visual": false,
				"render_scale": 0.85 if is_mobile else 1.0,
				"shadow_distance": 140.0,
				"shadow_atlas": 1536 if is_mobile else 2048,
				"shadow_splits": 1,
				"soft_quality": 2,
				"msaa": not is_mobile,
				"glow_enabled": not is_mobile,
				"adjustment_enabled": not is_mobile,
				"fog_density": 0.00076,
				"camera_far": 1150.0 if is_mobile else 1600.0,
				"grass_end_m": 46.0 if is_mobile else 78.0,
				"tree_lod0_end_m": 110.0 if is_mobile else 155.0,
				"tree_lod1_end_m": 430.0 if is_mobile else 560.0,
				"lod2_radius_m": 1050.0 if is_mobile else 1420.0,
				"max_active_tiles": 96 if is_mobile else 148,
				"max_tree_colliders": MAX_TREE_COLLIDERS_PER_TILE,
				"max_rock_colliders": MAX_ROCK_COLLIDERS_PER_TILE,
			}
		PRESET_BALANCED:
			return {
				"preset": PRESET_BALANCED,
				"low_visual": is_mobile or is_web,
				"render_scale": 0.68 if is_mobile else 1.0,
				"shadow_distance": 95.0,
				"shadow_atlas": 1024 if is_mobile else 2048,
				"shadow_splits": 0 if is_mobile else 1,
				"soft_quality": 0 if is_mobile else 1,
				"msaa": false,
				"glow_enabled": not (is_mobile or is_web),
				"adjustment_enabled": not is_mobile,
				"fog_density": 0.00105 if is_mobile else 0.00076,
				"camera_far": 1150.0 if is_mobile else 1600.0,
				"grass_end_m": 46.0 if is_mobile else 78.0,
				"tree_lod0_end_m": 110.0 if is_mobile else 155.0,
				"tree_lod1_end_m": 430.0 if is_mobile else 560.0,
				"lod2_radius_m": 1050.0 if is_mobile else 1420.0,
				"max_active_tiles": 96 if is_mobile else 148,
				"max_tree_colliders": MAX_TREE_COLLIDERS_PER_TILE,
				"max_rock_colliders": MAX_ROCK_COLLIDERS_PER_TILE,
			}
		_:
			return {
				"preset": PRESET_LOW_MOBILE,
				"low_visual": low_visual,
				"render_scale": 0.56 if is_mobile else 0.85,
				"shadow_distance": 70.0,
				"shadow_atlas": 1024,
				"shadow_splits": 0,
				"soft_quality": 0,
				"msaa": false,
				"glow_enabled": false,
				"adjustment_enabled": false,
				"fog_density": 0.00105,
				"camera_far": 1150.0,
				"grass_end_m": 46.0,
				"tree_lod0_end_m": 110.0,
				"tree_lod1_end_m": 430.0,
				"lod2_radius_m": 1050.0,
				"max_active_tiles": 96,
				"max_tree_colliders": MAX_TREE_COLLIDERS_PER_TILE,
				"max_rock_colliders": MAX_ROCK_COLLIDERS_PER_TILE,
			}


static func shared_obstacle_limits() -> Dictionary:
	return {
		"max_tree_colliders": MAX_TREE_COLLIDERS_PER_TILE,
		"max_rock_colliders": MAX_ROCK_COLLIDERS_PER_TILE,
	}
