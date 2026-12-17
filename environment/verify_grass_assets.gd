extends SceneTree
# Headless verification of the 10 grass GLB assets in res://environment/assets/grass/.
# Run: Godot --headless --path tg-plan --script res://environment/verify_grass_assets.gd
# Checks: loads, single MeshInstance3D, origin at ground (y=0), expected height/surface count,
# every material double-sided (blades visible from both sides).

const DIR := "res://environment/assets/grass/"
# file: [expected surface count, expected height (Y max), expected name]
const ASSETS := {
	"lawn_grass.glb": [3, 0.18, "LawnGrass"],
	"meadow_grass.glb": [4, 0.58, "MeadowGrass"],
	"dry_golden_grass.glb": [4, 0.59, "DryGoldenGrass"],
	"wildflower_grass.glb": [8, 0.50, "WildflowerGrass"],
	"clover_patch.glb": [6, 0.22, "CloverPatch"],
	"tall_wild_grass.glb": [5, 1.20, "TallWildGrass"],
	"river_reeds.glb": [5, 1.67, "RiverReeds"],
	"pampas_grass.glb": [7, 1.63, "PampasGrass"],
	"paddy_grass.glb": [4, 0.83, "PaddyGrass"],
	"fern_grass.glb": [4, 0.29, "FernGrass"],
}

func _find_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n
	for c in n.get_children():
		var r := _find_mesh(c)
		if r != null:
			return r
	return null

func _init() -> void:
	var failures := 0
	var total_tris := 0
	for fn in ASSETS:
		var exp: Array = ASSETS[fn]
		var path: String = DIR + fn
		if not ResourceLoader.exists(path):
			print("FAIL missing ", fn)
			failures += 1
			continue
		var ps := load(path) as PackedScene
		if ps == null:
			print("FAIL load ", fn)
			failures += 1
			continue
		var inst := ps.instantiate()
		var mi := _find_mesh(inst)
		if mi == null or mi.mesh == null:
			print("FAIL no mesh ", fn)
			failures += 1
			continue
		var mesh := mi.mesh
		var box := mesh.get_aabb()
		var surf := mesh.get_surface_count()
		var double_ok := true
		var cols: PackedStringArray = []
		var tris := 0
		for s in surf:
			var mat := mesh.surface_get_material(s) as BaseMaterial3D
			if mat == null or mat.cull_mode != BaseMaterial3D.CULL_DISABLED:
				double_ok = false
			else:
				cols.append("#" + mat.albedo_color.to_html(false))
			var arr := mesh.surface_get_arrays(s)
			var idx = arr[Mesh.ARRAY_INDEX]
			tris += (idx.size() if idx != null else arr[Mesh.ARRAY_VERTEX].size()) / 3
		total_tris += tris
		var node_ok: bool = str(mi.name).begins_with(exp[2])
		var origin_ok: bool = absf(box.position.y) < 0.03 and absf(mi.position.y) < 0.01
		var h_ok: bool = absf(box.end.y - float(exp[1])) < 0.06
		var s_ok: bool = surf == int(exp[0])
		var ok: bool = origin_ok and h_ok and s_ok and double_ok and node_ok
		if not ok:
			failures += 1
		print("%s %-22s node=%s %.2f m wide x %.2f m tall  y0=%+.3f  surfaces=%d tris=%d double_sided=%s  %s" % [
			"PASS" if ok else "FAIL", fn, mi.name, box.size.x, box.size.y, box.position.y, surf, tris, str(double_ok), " ".join(cols)])
		inst.free()
	print("GRASS_ASSETS_CHECK assets=%d total_tris=%d failures=%d" % [ASSETS.size(), total_tris, failures])
	quit(1 if failures > 0 else 0)
