extends SceneTree
# Headless verification of the 10-type grass layer in VillageEnvironment.tscn.
# Run: Godot --headless --path tg-plan --script res://environment/verify_grass_placement.gd
# Checks: every GrassLayer child is a MultiMeshInstance3D using its own GLB mesh, counts,
# instances sit on the ground (terrain raycast / yard top), and zone rules hold
# (reeds on river banks, paddy in the field, lawn/clover/wildflower in the yard, nothing in the house or on roads).

const HOUSE_POS := Vector3(26.4, 0.85, -340.8)
const HOUSE_YAW := -0.1745
const PADDY_X0 := -72.0
const PADDY_X1 := -14.0
const PADDY_Z0 := -292.0
const PADDY_Z1 := -256.0
const EXPECT_FILES := {
	"lawn": "lawn_grass", "meadow": "meadow_grass", "dry": "dry_golden_grass", "wildflower": "wildflower_grass",
	"clover": "clover_patch", "tall": "tall_wild_grass", "reeds": "river_reeds", "pampas": "pampas_grass",
	"paddy": "paddy_grass", "fern": "fern_grass",
}
var game: Node3D
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, label: String) -> void:
	print(("PASS " if ok else "FAIL ") + label)
	if not ok:
		failed += 1

func river_z(x: float) -> float:
	return -186.0 + 7.0 * sin(x * 0.014) + 3.0 * sin(x * 0.031)

func mesh_sig(mesh: Mesh) -> String:
	# Content signature used to prove each MultiMesh uses exactly its own GLB mesh
	# (resource identity differs after save/load, content must not).
	var tri := 0
	var verts := 0
	var cols: PackedStringArray = []
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		verts += v.size()
		var idx = arr[Mesh.ARRAY_INDEX]
		tri += int(idx.size() if idx != null else v.size()) / 3
		var m := mesh.surface_get_material(s) as BaseMaterial3D
		cols.append("#" + m.albedo_color.to_html(false) if m != null else "null")
	var b := mesh.get_aabb()
	return "surf=%d verts=%d tris=%d aabb=[%.2f,%.2f,%.2f|%.2f,%.2f,%.2f] cols=%s" % [
		mesh.get_surface_count(), verts, tri, b.position.x, b.position.y, b.position.z, b.size.x, b.size.y, b.size.z, ",".join(cols)]

# --- 0.5 m built-surface mask of the original village street / shoulders / stone plinths / fences ---
# (same rasterisation as extend_river.gd: grass must never sit on the old village road mesh, which is
#  coplanar with the generated terrain so physics raycasts cannot tell them apart)
const VR_X0 := -160.0
const VR_Z0 := -112.0
const VRF_NX := 651
const VRF_NZ := 321
func raster_tri(mask: PackedByteArray, nx: int, nz: int, x0: float, z0: float, step: float, va: Vector2, vb: Vector2, vc: Vector2) -> void:
	var minx := minf(va.x, minf(vb.x, vc.x))
	var maxx := maxf(va.x, maxf(vb.x, vc.x))
	var minz := minf(va.y, minf(vb.y, vc.y))
	var maxz := maxf(va.y, maxf(vb.y, vc.y))
	var den := (vb.y - vc.y) * (va.x - vc.x) + (vc.x - vb.x) * (va.y - vc.y)
	if absf(den) < 1e-7:
		return
	var ix0 := maxi(0, int(floor((minx - x0) / step)) - 1)
	var ix1 := mini(nx - 1, int(ceil((maxx - x0) / step)) + 1)
	var iz0 := maxi(0, int(floor((minz - z0) / step)) - 1)
	var iz1 := mini(nz - 1, int(ceil((maxz - z0) / step)) + 1)
	for iz in range(iz0, iz1 + 1):
		var bz := z0 + iz * step
		for ix in range(ix0, ix1 + 1):
			var bx := x0 + ix * step
			if mask[iz * nx + ix] != 0:
				continue
			for so in [Vector2.ZERO, Vector2(-0.32 * step, -0.32 * step), Vector2(0.32 * step, -0.32 * step), Vector2(-0.32 * step, 0.32 * step), Vector2(0.32 * step, 0.32 * step)]:
				var x: float = bx + so.x
				var z: float = bz + so.y
				var w0 := ((vb.y - vc.y) * (x - vc.x) + (vc.x - vb.x) * (z - vc.y)) / den
				var w1 := ((vc.y - va.y) * (x - vc.x) + (va.x - vc.x) * (z - vc.y)) / den
				if w0 >= -1e-4 and w1 >= -1e-4 and w0 + w1 <= 1.0001:
					mask[iz * nx + ix] = 1
					break
func build_built_mask(game_node: Node3D) -> PackedByteArray:
	var mask := PackedByteArray()
	mask.resize(VRF_NX * VRF_NZ)
	mask.fill(0)
	var targets: Array = [["EnvironmentMeshes/RoadAndParking", [0, 1, 2, 3, 4]], ["EnvironmentMeshes/RoadDetails", [0, 1, 2]]]
	for tg in targets:
		var mi := game_node.get_node_or_null(str(tg[0])) as MeshInstance3D
		if mi == null:
			continue
		for s in tg[1]:
			var arr := mi.mesh.surface_get_arrays(int(s))
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ids = arr[Mesh.ARRAY_INDEX]
			var tc := int(ids.size()) / 3 if ids != null else int(vs.size()) / 3
			for t in tc:
				var ia := int(ids[t * 3]) if ids != null else t * 3
				var ib := int(ids[t * 3 + 1]) if ids != null else t * 3 + 1
				var ic := int(ids[t * 3 + 2]) if ids != null else t * 3 + 2
				raster_tri(mask, VRF_NX, VRF_NZ, VR_X0, VR_Z0, 0.5, Vector2(vs[ia].x, vs[ia].z), Vector2(vs[ib].x, vs[ib].z), Vector2(vs[ic].x, vs[ic].z))
	return mask

func house_local(x: float, z: float) -> Vector2:
	var dx := x - HOUSE_POS.x
	var dz := z - HOUSE_POS.z
	var c := cos(HOUSE_YAW)
	var s := sin(HOUSE_YAW)
	return Vector2(c * dx - s * dz, s * dx + c * dz)

func run() -> void:
	game = load("res://environment/VillageEnvironment.tscn").instantiate() as Node3D
	root.add_child(game)
	for i in 15:
		await physics_frame
	game.set_physics_process(false)
	var layer := game.get_node_or_null("GrassLayer")
	check(layer != null, "GrassLayer node exists in VillageEnvironment.tscn")
	if layer == null:
		finish()
		return
	var space := game.get_world_3d().direct_space_state
	var player_rid = game.get_node("Player").get_rid()
	var route_data = JSON.parse_string(FileAccess.get_file_as_string("res://environment/assets/river/route.json"))
	var route: Array = route_data.route
	# coarse 8 m spatial hash of route samples for nearest-road queries
	var rgrid := {}
	for ri in route.size():
		var a: Array = route[ri]
		var key := Vector2i(int(floor(float(a[0]) / 8.0)), int(floor(float(a[2]) / 8.0)))
		if not rgrid.has(key):
			rgrid[key] = []
		rgrid[key].append([Vector2(float(a[0]), float(a[2])), ri])
	var total := 0
	var stats := {}
	var fails := {"ground": 0, "house_body": 0, "road": 0, "reeds_zone": 0, "paddy_zone": 0, "yard": 0, "village_built": 0}
	var built_mask := build_built_mask(game)
	var built_first := ""
	var ground_worst := 0.0
	var ground_worst_desc := ""
	var road_min := 1e9
	var road_min_desc := ""
	var yard_counts := {"lawn": 0, "clover": 0, "wildflower": 0}
	var village_counts := {}
	var verge := {"left": 0, "right": 0, "near": 0}
	for n in layer.get_children():
		var mmi := n as MultiMeshInstance3D
		if mmi == null or mmi.multimesh == null:
			check(false, "child %s is not a MultiMeshInstance3D" % [n.name])
			continue
		var nm := str(mmi.name)  # Grass_<kind>_<chunkx>_<chunkz>
		var kind := nm.get_slice("_", 1)
		var mm := mmi.multimesh
		if not stats.has(kind):
			stats[kind] = {"inst": 0, "chunks": 0, "tris": 0, "ymin": 1e9, "ymax": -1e9, "gmin": 1e9, "gmax": -1e9, "gsum": 0.0, "fade": 0}
		var st: Dictionary = stats[kind]
		st.chunks += 1
		st.inst += mm.instance_count
		total += mm.instance_count
		st.fade = int(mmi.visibility_range_end)
		if st.tris == 0:
			var tri := 0
			for si in mm.mesh.get_surface_count():
				var idx = mm.mesh.surface_get_arrays(si)[Mesh.ARRAY_INDEX]
				if idx != null:
					tri += int(idx.size()) / 3
			st.tris = tri
		var is_yard_kind: bool = kind in ["lawn", "clover", "wildflower"]
		# Decode transforms straight from the serialized buffer (headless dummy renderer returns
		# identity from get_instance_transform). Layout: [bx.x,by.x,bz.x,ox, bx.y,by.y,bz.y,oy, bx.z,by.z,bz.z,oz].
		var buf: PackedFloat32Array = mm.buffer
		if buf.size() != mm.instance_count * 12:
			check(false, "%s has bad buffer size %d (expected %d)" % [nm, buf.size(), mm.instance_count * 12])
			continue
		for i in mm.instance_count:
			var k := i * 12
			var bs := Basis(Vector3(buf[k], buf[k + 4], buf[k + 8]), Vector3(buf[k + 1], buf[k + 5], buf[k + 9]), Vector3(buf[k + 2], buf[k + 6], buf[k + 10]))
			var t := Transform3D(bs, Vector3(buf[k + 3], buf[k + 7], buf[k + 11]))
			var p := t.origin
			st.ymin = minf(st.ymin, p.y)
			st.ymax = maxf(st.ymax, p.y)
			# --- zone rules ---
			var l := house_local(p.x, p.z)
			var is_yard_inst: bool = is_yard_kind and p.y > HOUSE_POS.y - 0.3 and absf(l.x) < 6.6 and l.y > -5.6 and l.y < 6.6
			if is_yard_inst:
				yard_counts[kind] += 1
				if not (absf(l.x) <= 6.16 and l.y >= -5.16 and l.y <= 6.16):
					fails.yard += 1
			if absf(l.x) < 3.55 and absf(l.y) < 2.55 and p.y < HOUSE_POS.y + 3.0 and p.y > HOUSE_POS.y - 0.3:
				fails.house_body += 1
			if kind == "reeds":
				var dz := absf(p.z - river_z(p.x))
				if dz < 26.5 or dz > 33.0:
					fails.reeds_zone += 1
			if kind == "paddy":
				if not (p.x > PADDY_X0 and p.x < PADDY_X1 and p.z > PADDY_Z0 and p.z < PADDY_Z1):
					fails.paddy_zone += 1
			if p.x < -800.5 or p.x > 800.5 or p.z < -830.5 or p.z > 570.5:
				fails.road += 1  # out of map
			# --- original village home / street area (grass added by the village layer) ---
			if p.x > -80.0 and p.x < 150.0 and p.z > -112.0 and p.z < 42.0 and p.y < 25.0:
				village_counts[kind] = int(village_counts.get(kind, 0)) + 1
			# --- nothing on the village street / shoulders / plinths / fences ---
			if p.y < 25.0 and p.x > VR_X0 and p.x < VR_X0 + VRF_NX * 0.5 and p.z > VR_Z0 and p.z < VR_Z0 + VRF_NZ * 0.5:
				var fx := int(floor((p.x - VR_X0) / 0.5))
				var fz := int(floor((p.z - VR_Z0) / 0.5))
				if built_mask[fz * VRF_NX + fx] != 0:
					fails.village_built += 1
					if built_first == "":
						built_first = "%s @ %s" % [kind, str(p)]
			# --- nearest route sample (coarse) for non-yard instances ---
			if not is_yard_inst:
				var ck := Vector2i(int(floor(p.x / 8.0)), int(floor(p.z / 8.0)))
				var best := 1e9
				var best_i := -1
				for dx in range(-1, 2):
					for dzz in range(-1, 2):
						var arr = rgrid.get(Vector2i(ck.x + dx, ck.y + dzz))
						if arr != null:
							for q in arr:
								var qd: float = Vector2(p.x, p.z).distance_to(q[0])
								if qd < best:
									best = qd
									best_i = int(q[1])
				if best < road_min:
					road_min = best
					road_min_desc = "%s @ %s" % [kind, str(p)]
				if best < 3.2 and kind != "paddy":
					fails.road += 1
				# roadside verge coverage: instances sitting 5.0-6.2 m from the route centreline,
				# counted per side (cross product sign of position against local route tangent)
				if best >= 5.0 and best <= 6.2 and best_i >= 0:
					var a0: Array = route[maxi(0, best_i - 1)]
					var a1: Array = route[mini(route.size() - 1, best_i + 1)]
					var ab: Array = route[best_i]
					var tx := float(a1[0]) - float(a0[0])
					var tz := float(a1[2]) - float(a0[2])
					var cross := tx * (p.z - float(ab[2])) - tz * (p.x - float(ab[0]))
					if cross > 0.0:
						verge.left += 1
					else:
						verge.right += 1
					verge.near += 1
			# --- ground raycast ---
			var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, p.y + 25.0, p.z), Vector3(p.x, p.y - 15.0, p.z))
			q.exclude = [player_rid]
			var hit := space.intersect_ray(q)
			if hit.is_empty():
				# Jolt can miss a ray that runs almost exactly along a terrain triangle edge (z on a
				# 2.5 m grid line); retry a few cm around the sample before calling it a failure.
				for off in [Vector2(0.06, 0.03), Vector2(-0.06, -0.03), Vector2(0.03, -0.06), Vector2(-0.03, 0.06)]:
					var q2 := PhysicsRayQueryParameters3D.create(Vector3(p.x + off.x, p.y + 25.0, p.z + off.y), Vector3(p.x + off.x, p.y - 15.0, p.z + off.y))
					q2.exclude = [player_rid]
					hit = space.intersect_ray(q2)
					if not hit.is_empty():
						break
			var d := 999.0
			if not hit.is_empty():
				d = p.y - (hit.position as Vector3).y
			if is_yard_inst:
				d = p.y - (HOUSE_POS.y + 0.05)  # yard slab top (slab is visual only, no collider)
			if absf(d) > absf(ground_worst):
				ground_worst = d
				ground_worst_desc = "%s inst %d @ (%.1f, %.2f, %.1f) delta=%+.3f" % [kind, i, p.x, p.y, p.z, d]
			if d < -0.10 or d > 0.05:
				fails.ground += 1
			st.gmin = minf(st.gmin, d)
			st.gmax = maxf(st.gmax, d)
			st.gsum += d
	# --- per-kind report, plus verify mesh identity against its GLB ---
	for kind in EXPECT_FILES:
		if not stats.has(kind):
			check(false, "grass kind '%s' present" % kind)
			continue
		var st: Dictionary = stats[kind]
		var glb := load("res://environment/assets/grass/%s.glb" % EXPECT_FILES[kind]) as PackedScene
		var glb_inst := glb.instantiate()
		var ref_mesh: Mesh = (glb_inst.get_child(0) as MeshInstance3D).mesh
		var ref_sig := mesh_sig(ref_mesh)
		glb_inst.free()
		var mesh_ok := true
		for n in layer.get_children():
			if str(n.name).begins_with("Grass_%s_" % kind) and mesh_sig((n as MultiMeshInstance3D).multimesh.mesh) != ref_sig:
				mesh_ok = false
		var gavg: float = st.gsum / maxf(1.0, st.inst - (yard_counts.get(kind, 0) if kind in yard_counts else 0))
		print("KIND %-10s glb=%-17s inst=%4d chunks=%3d tris=%3d total_tris=%6d  y=[%.2f..%.2f]  ground_delta=[%+.3f..%+.3f]  fade=%dm  mesh_is_own_glb=%s" % [
			kind, EXPECT_FILES[kind], st.inst, st.chunks, st.tris, st.tris * st.inst, st.ymin, st.ymax, st.gmin, st.gmax, st.fade, str(mesh_ok)])
		check(st.inst > 0 and mesh_ok, "%s: instances>0 and MultiMesh uses %s.glb mesh" % [kind, EXPECT_FILES[kind]])
	print("YARD_COUNTS ", yard_counts)
	print("VILLAGE_COUNTS ", village_counts)
	print("VERGE_COUNTS ", verge)
	check(yard_counts.lawn == 250, "250 lawn tufts on the yard slab (got %d)" % yard_counts.lawn)
	check(yard_counts.clover == 66, "66 clover patches on the yard slab (got %d)" % yard_counts.clover)
	check(yard_counts.wildflower == 26, "26 wildflower tufts on the yard slab (got %d)" % yard_counts.wildflower)
	var village_total := 0
	for vk in village_counts:
		village_total += int(village_counts[vk])
	check(village_total > 500, "Original village home/street area has 3D grass and flowers (instances=%d)" % village_total)
	check(int(village_counts.get("wildflower", 0)) > 100 and int(village_counts.get("clover", 0)) > 80, "Village area has plenty of flowers and clover")
	check(verge.left > 150 and verge.right > 150, "Roadside grass/flowers exist on both sides of the loop road (left=%d, right=%d, within 5.0-6.2 m=%d)" % [verge.left, verge.right, verge.near])
	check(fails.yard == 0, "All yard grass inside yard slab bounds (bad=%d)" % fails.yard)
	check(fails.house_body == 0, "No grass inside the house body footprint (bad=%d)" % fails.house_body)
	check(fails.reeds_zone == 0, "All river reeds sit on the banks 26.5-33 m from the river centreline (bad=%d)" % fails.reeds_zone)
	check(fails.paddy_zone == 0, "All paddy tufts inside the field rectangle (bad=%d)" % fails.paddy_zone)
	check(fails.road == 0, "No grass on the road / out of bounds (bad=%d)" % fails.road)
	check(fails.village_built == 0, "No grass on the village street / shoulders / plinths / fences (bad=%d%s)" % [fails.village_built, (", first=" + built_first) if built_first != "" else ""])
	check(fails.ground == 0, "All %d instances sit on the ground within [-0.10, +0.05] m (bad=%d, worst=%s)" % [total, fails.ground, ground_worst_desc])
	check(road_min > 4.5, "Closest non-yard grass to road centreline: %.2f m (%s)" % [road_min, road_min_desc])
	print("GRASS_PLACEMENT_CHECK total_instances=%d chunks=%d failed_checks=%d" % [total, layer.get_child_count(), failed])
	finish()

func finish() -> void:
	if game != null:
		game.queue_free()
	await process_frame
	quit(1 if failed > 0 else 0)
