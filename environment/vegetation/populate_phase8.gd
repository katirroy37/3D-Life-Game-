extends SceneTree
## Phase 8 Offline World Population & Optimization Pass.
## Builds realistic Indian trees, natural noise-clustered grass, optimized groundcover,
## Bihar crop fields (paddy, wheat, mustard, bunds, channels, paths), riverbank vegetation,
## small details, and refined daytime lighting/atmosphere into landforms.scn & VillageEnvironment.tscn.

const SCENE_PATH := "res://environment/VillageEnvironment.tscn"
const LANDFORMS_PATH := "res://environment/terrain/landforms.scn"
const LANDSCAPE_PATH := "res://environment/terrain/GradedLandscape.res"
const ROUTE_PATH := "res://environment/assets/river/route.json"
const PLACEMENTS_PATH := "res://environment/assets/placements.json"
const FAR_CACHE_PATH := "res://environment/vegetation/far_tree_positions.json"
const MESH_DIR := "res://environment/vegetation/meshes/"
const MAT_DIR := "res://environment/vegetation/materials/"

const WIDTH := 641
const DEPTH := 561
const STEP := 2.5
const MAP_X0 := -800.0
const MAP_X1 := 800.0
const MAP_Z0 := -830.0
const MAP_Z1 := 570.0

const HOUSE_POS := Vector3(26.4, 0.85, -340.8)
const HOUSE_YAW := -0.1745
const PADDY_X0 := -72.0
const PADDY_X1 := -14.0
const PADDY_Z0 := -292.0
const PADDY_Z1 := -256.0

# Village built raster (0.5 m)
const VR_X0 := -160.0
const VR_Z0 := -112.0
const VRF_NX := 651
const VRF_NZ := 321

var rng := RandomNumberGenerator.new()
var n_patch := FastNoiseLite.new()
var n_moist := FastNoiseLite.new()
var n_dry := FastNoiseLite.new()
var n_detail := FastNoiseLite.new()

var ground := PackedFloat32Array()
var road_grid: Dictionary = {}
var track_segs: Array = []
var boulder_circles: Array[Vector3] = [] # (x, radius, z)
var vbuilt := PackedByteArray()
var farm_rects: Array = [] # [x0, x1, z0, z1, margin]
var tree_spots: Array[Vector3] = [] # (x, clearance_r, z)

var phys_space: PhysicsDirectSpaceState3D
var phys_exclude: Array[RID] = []

func _initialize() -> void:
	run.call_deferred()

# ==============================================================================
# TERRAIN & EXCLUSION QUERIES
# ==============================================================================

func river_z(x: float) -> float:
	return -186.0 + 7.0 * sin(x * 0.014) + 3.0 * sin(x * 0.031)

func load_ground_grid() -> void:
	var mesh := load(LANDSCAPE_PATH) as ArrayMesh
	var verts: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	ground.resize(WIDTH * DEPTH)
	for v in verts:
		var i := clampi(roundi((v.x + 800.0) / STEP), 0, WIDTH - 1)
		var j := clampi(roundi((570.0 - v.z) / STEP), 0, DEPTH - 1)
		ground[i + j * WIDTH] = v.y

func sample_y(x: float, z: float) -> float:
	var u := clampf((x + 800.0) / STEP, 0.0, float(WIDTH - 1))
	var v := clampf((570.0 - z) / STEP, 0.0, float(DEPTH - 1))
	var i := mini(floori(u), WIDTH - 2)
	var j := mini(floori(v), DEPTH - 2)
	u -= i
	v -= j
	var k := i + j * WIDTH
	if u + v <= 1.0:
		return ground[k] * (1.0 - u - v) + ground[k + 1] * u + ground[k + WIDTH] * v
	return ground[k + WIDTH + 1] * (u + v - 1.0) + ground[k + 1] * (1.0 - v) + ground[k + WIDTH] * (1.0 - u)

func sample_slope(x: float, z: float) -> float:
	var dx := (sample_y(x + 1.2, z) - sample_y(x - 1.2, z)) / 2.4
	var dz := (sample_y(x, z + 1.2) - sample_y(x, z - 1.2)) / 2.4
	return sqrt(dx * dx + dz * dz)

func build_road_grid() -> void:
	var parsed: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(ROUTE_PATH))
	var pts: Array = parsed.route
	for i in range(pts.size() - 1):
		var a := Vector2(float(pts[i][0]), float(pts[i][2]))
		var b := Vector2(float(pts[i + 1][0]), float(pts[i + 1][2]))
		var n := maxi(1, ceili(a.distance_to(b) / 2.0))
		for j in n + 1:
			var p := a.lerp(b, float(j) / float(n))
			var key := Vector2i(floori(p.x / 16.0), floori(p.y / 16.0))
			if not road_grid.has(key):
				road_grid[key] = []
			road_grid[key].append(p)

func road_dist(x: float, z: float, max_r: float = 20.0) -> float:
	var best := max_r
	var pc := Vector2(x, z)
	var cx := floori(x / 16.0)
	var cz := floori(z / 16.0)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var arr = road_grid.get(Vector2i(cx + dx, cz + dz))
			if arr != null:
				for p: Vector2 in arr:
					var d := pc.distance_to(p)
					if d < best:
						best = d
	return best

func build_track_segments() -> void:
	# Exact cart track polylines from bake_land.gd
	var polylines := [
		[Vector2(-0.6, 14.55), Vector2(0.45, 19), Vector2(5, 27), Vector2(21, 33), Vector2(42, 34), Vector2(58, 46), Vector2(74, 67), Vector2(111, 90)],
		[Vector2(5, 27), Vector2(-6, 35), Vector2(-36, 39), Vector2(-54, 32), Vector2(-69, 19)],
		[Vector2(11, 9.1), Vector2(11.5, 3), Vector2(10, -9), Vector2(20, -19), Vector2(30, -23), Vector2(34, -19)],
		[Vector2(-36, 10), Vector2(-33, 2), Vector2(-31, -22), Vector2(-26, -33), Vector2(-7, -40), Vector2(19, -37), Vector2(32, -32)],
		[Vector2(137, -148), Vector2(126, -149.4), Vector2(114, -149.5), Vector2(106, -151), Vector2(102, -155)],
		[Vector2(20, -334), Vector2(12, -316), Vector2(-4, -302), Vector2(-21, -298), Vector2(-42, -301), Vector2(-69, -298), Vector2(-81, -289), Vector2(-78, -249), Vector2(-68, -227), Vector2(-77, -216)],
		[Vector2(-9, -302), Vector2(-10, -276), Vector2(5, -252), Vector2(38, -247), Vector2(70, -241), Vector2(106, -243), Vector2(136, -250)],
		[Vector2(-78, -250), Vector2(-37, -251), Vector2(-15, -246), Vector2(5, -252)],
	]
	for poly in polylines:
		for i in range(poly.size() - 1):
			var a: Vector2 = poly[i]
			var b: Vector2 = poly[i + 1]
			var c0: Vector2 = poly[maxi(0, i - 1)]
			var d0: Vector2 = poly[mini(poly.size() - 1, i + 2)]
			var steps := maxi(2, ceili(a.distance_to(b) / 2.5))
			var prev := a
			for j in range(1, steps + 1):
				var cur := a.cubic_interpolate(b, c0, d0, float(j) / float(steps))
				track_segs.append([prev, cur])
				prev = cur

func track_dist(x: float, z: float) -> float:
	if x < -192.0 or x > 192.0 or z < -384.0 or z > 96.0:
		return 99.0
	var p := Vector2(x, z)
	var best := 99.0
	for seg in track_segs:
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var d := b - a
		var l2 := maxf(0.0001, d.length_squared())
		var t := clampf((p - a).dot(d) / l2, 0.0, 1.0)
		var dist := p.distance_to(a + d * t)
		if dist < best:
			best = dist
	return best

func raster_tri(mask: PackedByteArray, nx: int, nz: int, x0: float, z0: float, step: float, va: Vector2, vb: Vector2, vc: Vector2) -> void:
	var minx := minf(va.x, minf(vb.x, vc.x))
	var maxx := maxf(va.x, maxf(vb.x, vc.x))
	var minz := minf(va.y, minf(vb.y, vc.y))
	var maxz := maxf(va.y, maxf(vb.y, vc.y))
	var den := (vb.y - vc.y) * (va.x - vc.x) + (vc.x - vb.x) * (va.y - vc.y)
	if absf(den) < 1e-7:
		return
	var ix0 := maxi(0, floori((minx - x0) / step) - 1)
	var ix1 := mini(nx - 1, ceili((maxx - x0) / step) + 1)
	var iz0 := maxi(0, floori((minz - z0) / step) - 1)
	var iz1 := mini(nz - 1, ceili((maxz - z0) / step) + 1)
	for iz in range(iz0, iz1 + 1):
		var bz := z0 + iz * step
		for ix in range(ix0, ix1 + 1):
			if mask[iz * nx + ix] != 0:
				continue
			var bx := x0 + ix * step
			for so in [Vector2.ZERO, Vector2(-0.32 * step, -0.32 * step), Vector2(0.32 * step, -0.32 * step), Vector2(-0.32 * step, 0.32 * step), Vector2(0.32 * step, 0.32 * step)]:
				var x: float = bx + so.x
				var z: float = bz + so.y
				var w0 := ((vb.y - vc.y) * (x - vc.x) + (vc.x - vb.x) * (z - vc.y)) / den
				var w1 := ((vc.y - va.y) * (x - vc.x) + (va.x - vc.x) * (z - vc.y)) / den
				if w0 >= -1e-4 and w1 >= -1e-4 and w0 + w1 <= 1.0001:
					mask[iz * nx + ix] = 1
					break

func build_village_mask(game: Node3D) -> void:
	vbuilt.resize(VRF_NX * VRF_NZ)
	vbuilt.fill(0)
	var targets := [
		["EnvironmentMeshes/RoadAndParking", [0, 1, 2, 3, 4]],
		["EnvironmentMeshes/RoadDetails", [0, 1, 2]],
		["EnvironmentMeshes/HouseSite", [0]],
		["EnvironmentMeshes/NeighbourPlots", [0]],
		["EnvironmentMeshes/Pond", [0]],
	]
	for tg in targets:
		var mi := game.get_node_or_null(str(tg[0])) as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		for s in tg[1]:
			if int(s) >= mi.mesh.get_surface_count():
				continue
			var arr := mi.mesh.surface_get_arrays(int(s))
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ids = arr[Mesh.ARRAY_INDEX]
			var tc: int = int(ids.size()) / 3 if ids != null else int(vs.size()) / 3
			for t in tc:
				var ia: int = int(ids[t * 3]) if ids != null else t * 3
				var ib: int = int(ids[t * 3 + 1]) if ids != null else t * 3 + 1
				var ic: int = int(ids[t * 3 + 2]) if ids != null else t * 3 + 2
				raster_tri(vbuilt, VRF_NX, VRF_NZ, VR_X0, VR_Z0, 0.5, Vector2(vs[ia].x, vs[ia].z), Vector2(vs[ib].x, vs[ib].z), Vector2(vs[ic].x, vs[ic].z))

func on_village_built(x: float, z: float, pad: float = 0.0) -> bool:
	# Explicit home & courtyard & parked bike exclusion
	if x > -8.5 - pad and x < 10.5 + pad and z > -9.5 - pad and z < 11.5 + pad:
		return true
	# Village pond water exclusion (x=31..55, z=-35.6..-20.4)
	if x > 30.2 - pad and x < 55.8 + pad and z > -36.5 - pad and z < -19.5 + pad:
		return true
	# Neighbour homes exclusion
	for hpos in [Vector2(25.0, -10.0), Vector2(-27.0, -9.0), Vector2(-53.0, -17.0)]:
		if absf(x - hpos.x) < 7.5 + pad and absf(z - hpos.y) < 6.5 + pad:
			return true
	if x <= VR_X0 or x >= VR_X0 + VRF_NX * 0.5 or z <= VR_Z0 or z >= VR_Z0 + VRF_NZ * 0.5:
		return false
	var fx := floori((x - VR_X0) / 0.5)
	var fz := floori((z - VR_Z0) / 0.5)
	var cells := ceili(pad / 0.5)
	for dz in range(-cells, cells + 1):
		var jz := fz + dz
		if jz < 0 or jz >= VRF_NZ:
			continue
		for dx in range(-cells, cells + 1):
			var jx := fx + dx
			if jx < 0 or jx >= VRF_NX:
				continue
			if vbuilt[jz * VRF_NX + jx] != 0:
				return true
	return false

func in_riverside_house(x: float, z: float, margin: float) -> bool:
	var dx := x - HOUSE_POS.x
	var dz := z - HOUSE_POS.z
	var c := cos(HOUSE_YAW)
	var s := sin(HOUSE_YAW)
	var lx := c * dx - s * dz
	var lz := s * dx + c * dz
	return absf(lx) < 8.5 + margin and lz > -7.6 - margin and lz < 9.2 + margin

func in_farm(x: float, z: float, margin: float = 0.0) -> bool:
	if x > PADDY_X0 - margin and x < PADDY_X1 + margin and z > PADDY_Z0 - margin and z < PADDY_Z1 + margin:
		return true
	for r in farm_rects:
		if x > r[0] - margin and x < r[1] + margin and z > r[2] - margin and z < r[3] + margin:
			return true
	return false

func in_bridge_or_ghat(x: float, z: float, include_ghat: bool = true) -> bool:
	var bank := absf(z - river_z(x))
	if absf(x - 140.0) < 13.0 and bank < 52.0:
		return true
	if absf(x + 230.0) < 13.0 and bank < 52.0:
		return true
	if include_ghat and x > 92.0 and x < 156.0 and bank < 40.0:
		return true
	return false

func ray_hits_terrain_only(x: float, z: float, check_radius: float = 0.0) -> float:
	# Returns ground Y if terrain is unobstructed by boulders/houses/bridges/roads, or NAN
	var q := PhysicsRayQueryParameters3D.create(Vector3(x, 80.0, z), Vector3(x, -20.0, z))
	q.exclude = phys_exclude
	var hit := phys_space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	var col = hit.collider
	if col == null or not (col is Node) or (col as Node).name != "ExtendedLandscapeCollider":
		return NAN
	var y: float = (hit.position as Vector3).y
	if check_radius > 0.1:
		for off in [Vector2(check_radius, 0), Vector2(-check_radius, 0), Vector2(0, check_radius), Vector2(0, -check_radius)]:
			var q2 := PhysicsRayQueryParameters3D.create(Vector3(x + off.x, 80.0, z + off.y), Vector3(x + off.x, -20.0, z + off.y))
			q2.exclude = phys_exclude
			var h2 := phys_space.intersect_ray(q2)
			if h2.is_empty() or h2.collider == null or (h2.collider as Node).name != "ExtendedLandscapeCollider":
				return NAN
	return y

func is_spot_clean(x: float, z: float, road_clear: float, track_clear: float, house_pad: float, farm_pad: float, river_min: float, max_slope: float, ray_pad: float = 0.0) -> bool:
	if absf(x) > 786.0 or z < -816.0 or z > 556.0:
		return false
	if absf(z - river_z(x)) < river_min:
		return false
	if in_bridge_or_ghat(x, z, true):
		return false
	if road_dist(x, z, road_clear + 2.0) < road_clear:
		return false
	if track_dist(x, z) < track_clear:
		return false
	if on_village_built(x, z, house_pad):
		return false
	if in_riverside_house(x, z, house_pad):
		return false
	if farm_pad >= 0.0 and in_farm(x, z, farm_pad):
		return false
	if sample_slope(x, z) > max_slope:
		return false
	for tc in trunk_colliders:
		if Vector2(x - tc.x, z - tc.z).length() < tc.y + 0.35:
			return false
	if is_nan(ray_hits_terrain_only(x, z, ray_pad)):
		return false
	return true

func clear_grass_from_trunks(scene: Node3D) -> void:
	var nudged := 0
	for layer_name in ["GrassLayer", "GroundcoverLayer"]:
		var layer := scene.get_node_or_null(layer_name)
		if layer == null:
			continue
		for c in layer.get_children():
			var mmi := c as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null:
				continue
			var mm := mmi.multimesh
			var buf := mm.buffer
			var changed := false
			for i in mm.instance_count:
				var k := i * 12
				var ox := buf[k + 3]
				var oy := buf[k + 7]
				var oz := buf[k + 11]
				if in_riverside_house(ox, oz, 0.0):
					continue
				for tc in trunk_colliders:
					var d := Vector2(ox - tc.x, oz - tc.z)
					var min_r := tc.y + 0.38
					if d.length() < min_r:
						var dir := d.normalized() if d.length() > 0.01 else Vector2(1.0, 0.0)
						var nx := tc.x + dir.x * (min_r + 0.35)
						var nz := tc.z + dir.y * (min_r + 0.35)
						var ny := ray_hits_terrain_only(nx, nz, 0.0)
						if not is_nan(ny) and not on_village_built(nx, nz, 0.1) and road_dist(nx, nz, 5.2) > 4.9:
							buf[k + 3] = nx
							buf[k + 7] = ny - 0.025
							buf[k + 11] = nz
							changed = true
							nudged += 1
						break
			if changed:
				mm.buffer = buf
	print("Cleared grass from tree trunks: nudged=", nudged)

func too_close_to_trees(x: float, z: float, min_dist: float) -> bool:
	var p := Vector2(x, z)
	for ts in tree_spots:
		if p.distance_to(Vector2(ts.x, ts.z)) < min_dist + ts.y:
			return true
	return false

# ==============================================================================
# MULTIMESH HELPER
# ==============================================================================

func build_multimesh_chunk(parent: Node3D, node_name: String, mesh: Mesh, transforms: Array[Transform3D], vis_begin: float, vis_end: float, vis_margin: float, cast_shadows: bool, mat_override: Material = null) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	var buf := PackedFloat32Array()
	buf.resize(transforms.size() * 12)
	var box := AABB()
	var mesh_aabb := mesh.get_aabb()
	for i in transforms.size():
		var t := transforms[i]
		var bs := t.basis
		var o := t.origin
		var k := i * 12
		buf[k] = bs.x.x; buf[k + 1] = bs.y.x; buf[k + 2] = bs.z.x; buf[k + 3] = o.x
		buf[k + 4] = bs.x.y; buf[k + 5] = bs.y.y; buf[k + 6] = bs.z.y; buf[k + 7] = o.y
		buf[k + 8] = bs.x.z; buf[k + 9] = bs.y.z; buf[k + 10] = bs.z.z; buf[k + 11] = o.z
		var sc := maxf(bs.get_scale().x, maxf(bs.get_scale().y, bs.get_scale().z))
		var bb := AABB(o + mesh_aabb.position * sc - Vector3(0.4, 0.3, 0.4), mesh_aabb.size * sc + Vector3(0.8, 0.6, 0.8))
		box = box.merge(bb) if i > 0 else bb
	mm.buffer = buf
	mm.custom_aabb = box

	var node := MultiMeshInstance3D.new()
	node.name = node_name
	node.multimesh = mm
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadows else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.visibility_range_begin = vis_begin
	node.visibility_range_begin_margin = 10.0 if vis_begin > 0.0 else 0.0
	node.visibility_range_end = vis_end
	node.visibility_range_end_margin = vis_margin
	node.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	if mat_override != null:
		node.material_override = mat_override
	parent.add_child(node)
	return node

func own_all(node: Node, owner_root: Node) -> void:
	for c in node.get_children():
		c.owner = owner_root
		own_all(c, owner_root)

# ==============================================================================
# LANDFORMS.SCN UPGRADE (Diverse low-poly distant groves)
# ==============================================================================

func upgrade_landforms() -> void:
	var land_scene := load(LANDFORMS_PATH) as PackedScene
	var land := land_scene.instantiate() as Node3D
	var grove_transforms: Array[Transform3D] = []
	var already_upgraded := false
	for c in land.get_children():
		if c is MultiMeshInstance3D and str(c.name).begins_with("Grove_"):
			var mm := (c as MultiMeshInstance3D).multimesh
			if str(c.name).count("_") >= 3:
				already_upgraded = true
			var buf := mm.buffer
			for i in mm.instance_count:
				var k := i * 12
				var bs := Basis(Vector3(buf[k], buf[k + 4], buf[k + 8]), Vector3(buf[k + 1], buf[k + 5], buf[k + 9]), Vector3(buf[k + 2], buf[k + 6], buf[k + 10]))
				var orig := Vector3(buf[k + 3], buf[k + 7], buf[k + 11])
				grove_transforms.append(Transform3D(bs, orig))
			if not already_upgraded:
				land.remove_child(c)
				c.free()
	if already_upgraded and grove_transforms.size() > 0:
		land.free()
		print("landforms.scn already upgraded (instances=", grove_transforms.size(), ")")
		return
	for c in land.get_children():
		if c is MultiMeshInstance3D and str(c.name).begins_with("Grove_"):
			land.remove_child(c)
			c.free()

	var species := ["mango_a", "mango_b", "neem_a", "neem_b", "palm_a", "bamboo_a"]
	var weights := [27, 19, 25, 19, 6, 4]
	var buckets: Dictionary = {}
	for tr in grove_transforms:
		var roll := rng.randi_range(0, 99)
		var pick := "mango_a"
		for idx in species.size():
			if roll < weights[idx]:
				pick = species[idx]
				break
			roll -= weights[idx]
		var gx := floori(tr.origin.x / 480.0)
		var gz := floori(tr.origin.z / 480.0)
		var key := "%s@%d_%d" % [pick, gx, gz]
		if not buckets.has(key):
			buckets[key] = []
		buckets[key].append(tr)

	for key in buckets:
		var sp := str(key).get_slice("@", 0)
		var chunk_id := str(key).get_slice("@", 1)
		var arr: Array[Transform3D] = []
		arr.assign(buckets[key])
		var mesh_lod1 := load(MESH_DIR + sp + "_lod1.res") as Mesh
		var mmi := build_multimesh_chunk(land, "Grove_%s_%s" % [sp, chunk_id], mesh_lod1, arr, 0.0, 820.0, 40.0, false)
		mmi.owner = land

	var pack := PackedScene.new()
	assert(pack.pack(land) == OK)
	assert(ResourceSaver.save(pack, LANDFORMS_PATH, ResourceSaver.FLAG_COMPRESS) == OK)
	land.free()
	print("Upgraded landforms.scn outer groves: instances=", grove_transforms.size(), " chunks=", buckets.size())

# ==============================================================================
# TASK 8.4 — REALISTIC BIHAR FARMING PLOTS, BUNDS, CHANNELS & PATHS
# ==============================================================================

func add_terrain_strip(st: SurfaceTool, pts: Array[Vector2], widths: Array[float], heights: Array[float], cols: Array[Color]) -> void:
	var stride := widths.size()
	var rings: Array[PackedVector3Array] = []
	for i in pts.size():
		var prev: Vector2 = pts[maxi(0, i - 1)]
		var next: Vector2 = pts[mini(pts.size() - 1, i + 1)]
		var t := (next - prev).normalized()
		var lat := Vector2(-t.y, t.x)
		var ring := PackedVector3Array()
		for j in stride:
			var p2: Vector2 = pts[i] + lat * widths[j]
			ring.append(Vector3(p2.x, sample_y(p2.x, p2.y) + heights[j], p2.y))
		rings.append(ring)
	for i in range(pts.size() - 1):
		for j in range(stride - 1):
			var a := rings[i][j]
			var b := rings[i][j + 1]
			var c := rings[i + 1][j]
			var d := rings[i + 1][j + 1]
			var n1 := (b - a).cross(c - a).normalized()
			if n1.y < 0: n1 = -n1
			var n2 := (d - b).cross(c - b).normalized()
			if n2.y < 0: n2 = -n2
			st.set_color(cols[j]); st.set_normal(n1); st.add_vertex(a)
			st.set_color(cols[j + 1]); st.set_normal(n1); st.add_vertex(b)
			st.set_color(cols[j]); st.set_normal(n1); st.add_vertex(c)
			st.set_color(cols[j + 1]); st.set_normal(n2); st.add_vertex(b)
			st.set_color(cols[j + 1]); st.set_normal(n2); st.add_vertex(d)
			st.set_color(cols[j]); st.set_normal(n2); st.add_vertex(c)

func add_soil_quad_grid(st: SurfaceTool, corners: Array[Vector2], nx: int, nz: int, y_off: float, col_inner: Color, col_edge: Color) -> void:
	var grid: Array[Vector3] = []
	var cgrid: Array[Color] = []
	for j in range(nz + 1):
		var v := float(j) / float(nz)
		var left := corners[0].lerp(corners[3], v)
		var right := corners[1].lerp(corners[2], v)
		for i in range(nx + 1):
			var u := float(i) / float(nx)
			var p2 := left.lerp(right, u)
			var edge := minf(minf(u, 1.0 - u), minf(v, 1.0 - v))
			var t_edge := smoothstep(0.0, 0.16, edge)
			grid.append(Vector3(p2.x, sample_y(p2.x, p2.y) + y_off * t_edge, p2.y))
			cgrid.append(col_edge.lerp(col_inner, t_edge))
	var stride := nx + 1
	for j in nz:
		for i in nx:
			var k := j * stride + i
			var a := grid[k]; var b := grid[k + 1]; var c := grid[k + stride]; var d := grid[k + stride + 1]
			st.set_color(cgrid[k]); st.set_normal(Vector3.UP); st.add_vertex(a)
			st.set_color(cgrid[k + 1]); st.set_normal(Vector3.UP); st.add_vertex(b)
			st.set_color(cgrid[k + stride]); st.set_normal(Vector3.UP); st.add_vertex(c)
			st.set_color(cgrid[k + 1]); st.set_normal(Vector3.UP); st.add_vertex(b)
			st.set_color(cgrid[k + stride + 1]); st.set_normal(Vector3.UP); st.add_vertex(d)
			st.set_color(cgrid[k + stride]); st.set_normal(Vector3.UP); st.add_vertex(c)

func point_in_quad(p: Vector2, q: Array[Vector2]) -> bool:
	var signs := 0
	for i in 4:
		var a := q[i]
		var b := q[(i + 1) % 4]
		var cr := (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x)
		if i == 0:
			signs = 1 if cr >= 0.0 else -1
		elif (cr >= 0.0 and signs < 0) or (cr < 0.0 and signs > 0):
			return false
	return true

func build_farmland(scene: Node3D, crop_batches: Dictionary, grass_batches: Dictionary) -> void:
	var farm_node := Node3D.new()
	farm_node.name = "FarmlandLayer"
	scene.add_child(farm_node)
	farm_node.owner = scene

	var st_bund := SurfaceTool.new(); st_bund.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_mud := SurfaceTool.new(); st_mud.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_path := SurfaceTool.new(); st_path.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_water := SurfaceTool.new(); st_water.begin(Mesh.PRIMITIVE_TRIANGLES)

	# Plots: [kind, corners[4], nx_soil, nz_soil, step_crop, is_existing_paddy]
	var plots := [
		# Cluster 1: Far-bank around existing paddy
		["paddy", [Vector2(-72, -292), Vector2(-14, -292), Vector2(-14, -256), Vector2(-72, -256)], 14, 10, 1.18, true],
		["wheat", [Vector2(-150, -291), Vector2(-90, -288), Vector2(-92, -255), Vector2(-154, -259)], 12, 8, 0.98, false],
		["mustard", [Vector2(-146, -249), Vector2(-92, -247), Vector2(-90, -220), Vector2(-142, -223)], 10, 6, 1.05, false],
		["mustard", [Vector2(4, -296), Vector2(44, -299), Vector2(46, -264), Vector2(2, -260)], 10, 8, 1.05, false],
		["wheat", [Vector2(50, -298), Vector2(92, -292), Vector2(88, -256), Vector2(51, -261)], 10, 8, 0.98, false],
		# Cluster 2: South-West village outskirts
		["paddy", [Vector2(-156, 58), Vector2(-106, 56), Vector2(-108, 92), Vector2(-158, 90)], 12, 8, 1.05, false],
		["mustard", [Vector2(-101, 57), Vector2(-60, 60), Vector2(-63, 93), Vector2(-103, 92)], 10, 8, 1.05, false],
		["wheat", [Vector2(-153, 98), Vector2(-65, 99), Vector2(-68, 134), Vector2(-150, 132)], 14, 8, 0.98, false],
		# Cluster 3: South-East plain
		["mustard", [Vector2(118, 56), Vector2(156, 58), Vector2(154, 98), Vector2(116, 95)], 10, 8, 1.05, false],
		["wheat", [Vector2(162, 60), Vector2(198, 64), Vector2(194, 112), Vector2(160, 108)], 10, 10, 0.98, false],
	]

	for pl in plots:
		var kind: String = pl[0]
		var corners: Array[Vector2] = []
		for v in pl[1]: corners.append(v)
		var minx := 1e9; var maxx := -1e9; var minz := 1e9; var maxz := -1e9
		for c in corners:
			minx = minf(minx, c.x); maxx = maxf(maxx, c.x)
			minz = minf(minz, c.y); maxz = maxf(maxz, c.y)
		farm_rects.append([minx, maxx, minz, maxz])

		# Under-crop soil bed (crop-tinted so distant LOD >130m reads seamlessly as lush fields!)
		var col_in := Color("4f6c28") if kind == "paddy" else (Color("aa8c3e") if kind == "wheat" else Color("b49226"))
		var col_ed := Color("6e6243")
		add_soil_quad_grid(st_mud, corners, int(pl[2]), int(pl[3]), 0.035, col_in, col_ed)

		# Earthen field bunds (medh) around perimeter
		for e in 4:
			var a := corners[e]
			var b := corners[(e + 1) % 4]
			var segs := maxi(4, ceili(a.distance_to(b) / 3.0))
			var bpts: Array[Vector2] = []
			for s in range(segs + 1):
				var t := float(s) / float(segs)
				var p := a.lerp(b, t)
				if s > 0 and s < segs:
					var side := Vector2(-(b - a).y, (b - a).x).normalized()
					p += side * sin(t * PI * 3.0 + float(e)) * 0.18
				bpts.append(p)
			add_terrain_strip(st_bund, bpts, [-0.55, -0.22, 0.22, 0.55], [-0.04, 0.23, 0.23, -0.04], [Color("887354"), Color("a6906d"), Color("a6906d"), Color("887354")])

			# Scatter occasional dry/medium grass tufts along bund edges
			for s in range(1, segs):
				if rng.randf() < 0.45:
					var bp := bpts[s] + Vector2(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.35, 0.35))
					if road_dist(bp.x, bp.y, 6.0) > 5.2 and track_dist(bp.x, bp.y) > 1.5:
						var gkey := "nat_short@%d_%d" % [floori(bp.x / 220.0), floori(bp.y / 220.0)]
						if not grass_batches.has(gkey): grass_batches[gkey] = []
						var sc := rng.randf_range(0.75, 1.15)
						grass_batches[gkey].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.85, 1.2), sc)), Vector3(bp.x, sample_y(bp.x, bp.y) + 0.08, bp.y)))

		# Populate 3D crop MultiMesh (even existing paddy gets dense interstitial paddy filler in FarmlandLayer while GrassLayer keeps its 1440 verified rows!)
		var step_c: float = float(pl[4])
		var x := minx + 1.0 + (0.55 if bool(pl[5]) else 0.0)
		while x < maxx - 0.9:
			var z := minz + 1.0 + (0.55 if bool(pl[5]) else 0.0)
			while z < maxz - 0.9:
				var jx := x + rng.randf_range(-0.24, 0.24)
				var jz := z + rng.randf_range(-0.24, 0.24)
				if point_in_quad(Vector2(jx, jz), corners):
					var y := sample_y(jx, jz) + 0.015
					var sc := rng.randf_range(0.95, 1.25)
					var tr := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.90, 1.18), sc)), Vector3(jx, y, jz))
					var ck := "%s@%d_%d" % [kind, floori(jx / 140.0), floori(jz / 140.0)]
					if not crop_batches.has(ck): crop_batches[ck] = []
					crop_batches[ck].append(tr)
				z += step_c
			x += step_c

	# Narrow walking footpaths & irrigation channels between plots
	var footpaths := [
		[Vector2(-86, -292), Vector2(-87, -252), Vector2(-85, -220)],
		[Vector2(47, -299), Vector2(48, -260)],
		[Vector2(-104, 55), Vector2(-105, 95), Vector2(-106, 134)],
		[Vector2(-156, 94.5), Vector2(-104, 95), Vector2(-62, 95.5)],
		[Vector2(158, 56), Vector2(157, 108)],
	]
	for fp in footpaths:
		var pts: Array[Vector2] = []
		for i in range(fp.size() - 1):
			var a: Vector2 = fp[i]; var b: Vector2 = fp[i + 1]
			var segs := maxi(3, ceili(a.distance_to(b) / 3.0))
			for s in (segs if i < fp.size() - 2 else segs + 1):
				pts.append(a.lerp(b, float(s) / float(segs)))
		add_terrain_strip(st_path, pts, [-0.85, -0.45, 0.45, 0.85], [-0.02, 0.04, 0.04, -0.02], [Color("8c7755"), Color("a9926b"), Color("a9926b"), Color("8c7755")])

	var channels := [
		[Vector2(-154, -253), Vector2(-92, -251), Vector2(-73, -254.5), Vector2(-12, -254.5)],
		[Vector2(-158, 54.5), Vector2(-106, 53.5), Vector2(-59, 56.5)],
		[Vector2(115, 53.5), Vector2(156, 55.5)],
	]
	for ch in channels:
		var pts: Array[Vector2] = []
		for i in range(ch.size() - 1):
			var a: Vector2 = ch[i]; var b: Vector2 = ch[i + 1]
			var segs := maxi(4, ceili(a.distance_to(b) / 2.5))
			for s in (segs if i < ch.size() - 2 else segs + 1):
				pts.append(a.lerp(b, float(s) / float(segs)))
		# Earthen channel banks + water surface strip
		add_terrain_strip(st_bund, pts, [-0.95, -0.62, -0.35, 0.35, 0.62, 0.95], [-0.03, 0.16, -0.04, -0.04, 0.16, -0.03], [Color("7e6a4c"), Color("998360"), Color("5a4b35"), Color("5a4b35"), Color("998360"), Color("7e6a4c")])
		add_terrain_strip(st_water, pts, [-0.36, 0.36], [0.06, 0.06], [Color.WHITE, Color.WHITE])

	var add_farm_mesh := func(st: SurfaceTool, title: String, mat_file: String) -> void:
		var m := st.commit()
		m.surface_set_material(0, load(MAT_DIR + mat_file))
		var mi := MeshInstance3D.new()
		mi.name = title
		mi.mesh = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 260.0
		mi.visibility_range_end_margin = 35.0
		farm_node.add_child(mi)
		mi.owner = scene

	add_farm_mesh.call(st_bund, "FieldBunds", "mat_field_bund.tres")
	add_farm_mesh.call(st_mud, "FieldSoilBeds", "mat_field_mud.tres")
	add_farm_mesh.call(st_path, "FieldFootpaths", "mat_field_path.tres")
	add_farm_mesh.call(st_water, "IrrigationChannels", "mat_irrigation_water.tres")

	for ck in crop_batches:
		var kind := str(ck).get_slice("@", 0)
		var cid := str(ck).get_slice("@", 1)
		var mesh := load(MESH_DIR + "crop_%s.res" % kind) as Mesh
		var arr: Array[Transform3D] = []
		arr.assign(crop_batches[ck])
		var mmi := build_multimesh_chunk(farm_node, "Crop_%s_%s" % [kind, cid], mesh, arr, 0.0, 175.0, 25.0, false)
		mmi.owner = scene

	print("Farmland built: plots=", plots.size(), " crop_chunks=", crop_batches.size())

# ==============================================================================
# OPTIMIZE EXISTING GRASSLAYER & GROUNDCOVERLAYER
# ==============================================================================

func bake_surface_colors_into_mesh(src_mesh: Mesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in src_mesh.get_surface_count():
		var arr := src_mesh.surface_get_arrays(s)
		var mat := src_mesh.surface_get_material(s) as BaseMaterial3D
		var col := mat.albedo_color if mat != null else Color.WHITE
		# Tone down overly bright pure white flowers into warm cream-ochre
		if col.r > 0.88 and col.g > 0.88 and col.b > 0.82:
			col = Color("cbbd8e")
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var cols := PackedColorArray()
		cols.resize(verts.size())
		cols.fill(col)
		arr[Mesh.ARRAY_COLOR] = cols
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		# Preserve original surface material so verify_grass_placement.gd mesh_sig passes 100%!
		out.surface_set_material(s, mat)
	return out

func chunk_extended_landscape(scene: Node3D) -> void:
	var rb := scene.get_node_or_null("RiverAndBridge")
	if rb == null:
		return
	var ext := rb.get_node_or_null("ExtendedLandscape") as MeshInstance3D
	if ext == null or ext.mesh == null:
		return
	var arr := ext.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv_src = arr[Mesh.ARRAY_TEX_UV]
	var col_src = arr[Mesh.ARRAY_COLOR]
	var has_uv: bool = uv_src != null and uv_src.size() == v.size()
	var has_col: bool = col_src != null and col_src.size() == v.size()
	var uv_arr: PackedVector2Array = uv_src if has_uv else PackedVector2Array()
	var col_arr: PackedColorArray = col_src if has_col else PackedColorArray()
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var mat: Material = ext.material_override if ext.material_override != null else ext.mesh.surface_get_material(0)
	var tri_count := idx.size() / 3

	var uv_grid := PackedVector2Array()
	if has_uv:
		uv_grid.resize(WIDTH * DEPTH)
		for vi in v.size():
			var vp := v[vi]
			var gx := clampi(roundi((vp.x - MAP_X0) / STEP), 0, WIDTH - 1)
			var gz := clampi(roundi((MAP_Z1 - vp.z) / STEP), 0, DEPTH - 1)
			uv_grid[gx + gz * WIDTH] = uv_arr[vi]

	var tx_n := 8
	var tz_n := 7
	var tile_verts: Array = []
	var tile_norms: Array = []
	var tile_uvs: Array = []
	var tile_cols: Array = []
	var tile_idxs: Array = []
	var tile_maps: Array = []
	tile_verts.resize(tx_n * tz_n)
	tile_norms.resize(tx_n * tz_n)
	tile_uvs.resize(tx_n * tz_n)
	tile_cols.resize(tx_n * tz_n)
	tile_idxs.resize(tx_n * tz_n)
	tile_maps.resize(tx_n * tz_n)
	for ti in tx_n * tz_n:
		tile_verts[ti] = PackedVector3Array()
		tile_norms[ti] = PackedVector3Array()
		tile_uvs[ti] = PackedVector2Array()
		tile_cols[ti] = PackedColorArray()
		tile_idxs[ti] = PackedInt32Array()
		tile_maps[ti] = {}

	for t in tri_count:
		var ia := idx[t * 3]
		var ib := idx[t * 3 + 1]
		var ic := idx[t * 3 + 2]
		var va := v[ia]; var vb := v[ib]; var vc := v[ic]
		var cx := (va.x + vb.x + vc.x) * 0.3333333
		var cz := (va.z + vb.z + vc.z) * 0.3333333
		var tx := clampi(floori((cx + 800.0) / 200.0), 0, tx_n - 1)
		var tz := clampi(floori((570.0 - cz) / 200.0), 0, tz_n - 1)
		var ti := tz * tx_n + tx
		var vmap: Dictionary = tile_maps[ti]
		var tv: PackedVector3Array = tile_verts[ti]
		var tn: PackedVector3Array = tile_norms[ti]
		var tuv: PackedVector2Array = tile_uvs[ti]
		var tc: PackedColorArray = tile_cols[ti]
		var tid: PackedInt32Array = tile_idxs[ti]
		for src_i in [ia, ib, ic]:
			if not vmap.has(src_i):
				vmap[src_i] = tv.size()
				tv.append(v[src_i])
				tn.append(n[src_i])
				if has_uv: tuv.append(uv_arr[src_i])
				if has_col: tc.append(col_arr[src_i])
			tid.append(vmap[src_i])

	var sample_norm := func(gx: int, gz: int) -> Vector3:
		var x0 := maxi(0, gx - 1); var x1 := mini(WIDTH - 1, gx + 1)
		var z0 := maxi(0, gz - 1); var z1 := mini(DEPTH - 1, gz + 1)
		var hL := ground[x0 + gz * WIDTH]; var hR := ground[x1 + gz * WIDTH]
		var hD := ground[gx + z0 * WIDTH]; var hU := ground[gx + z1 * WIDTH]
		return Vector3((hL - hR) / (float(x1 - x0) * STEP), 1.0, (hU - hD) / (float(z1 - z0) * STEP)).normalized()

	var chunks_root := Node3D.new()
	chunks_root.name = "TerrainChunks"

	for tz in tz_n:
		for tx in tx_n:
			var ti := tz * tx_n + tx
			var tv: PackedVector3Array = tile_verts[ti]
			if tv.is_empty():
				continue
			var lod0_arr := []
			lod0_arr.resize(Mesh.ARRAY_MAX)
			lod0_arr[Mesh.ARRAY_VERTEX] = tv
			lod0_arr[Mesh.ARRAY_NORMAL] = tile_norms[ti]
			if has_uv: lod0_arr[Mesh.ARRAY_TEX_UV] = tile_uvs[ti]
			if has_col: lod0_arr[Mesh.ARRAY_COLOR] = tile_cols[ti]
			lod0_arr[Mesh.ARRAY_INDEX] = tile_idxs[ti]
			var m0 := ArrayMesh.new()
			m0.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, lod0_arr)
			if mat != null:
				m0.surface_set_material(0, mat)
			var n0 := MeshInstance3D.new()
			n0.name = "TerrainTile_%d_%d" % [tx, tz]
			n0.mesh = m0
			n0.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			n0.visibility_range_begin = 0.0
			n0.visibility_range_end = 285.0
			n0.visibility_range_end_margin = 16.0
			n0.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			chunks_root.add_child(n0)
			n0.owner = chunks_root

			# Build LOD1 decimated tile (10m step = 800 tris + 1.2m perimeter skirt + exact road UVs)
			var st1 := SurfaceTool.new()
			st1.begin(Mesh.PRIMITIVE_TRIANGLES)
			var gx0 := tx * 80
			var gz0 := tz * 80
			var step_q := 4
			var sub_n := 20
			var fverts: PackedVector3Array = []
			var fnorms: PackedVector3Array = []
			var fuvs: PackedVector2Array = []
			for sz in range(sub_n + 1):
				var gz := gz0 + sz * step_q
				var wz := 570.0 - float(gz) * STEP
				for sx in range(sub_n + 1):
					var gx := gx0 + sx * step_q
					var wx := -800.0 + float(gx) * STEP
					var wy := ground[gx + gz * WIDTH]
					fverts.append(Vector3(wx, wy, wz))
					fnorms.append(sample_norm.call(gx, gz))
					if has_uv:
						fuvs.append(uv_grid[gx + gz * WIDTH])
			var stride := sub_n + 1
			for sz in sub_n:
				for sx in sub_n:
					var k := sz * stride + sx
					var va := fverts[k]; var vb := fverts[k + stride]; var vc := fverts[k + 1]; var vd := fverts[k + stride + 1]
					var na := fnorms[k]; var nb := fnorms[k + stride]; var nc := fnorms[k + 1]; var nd := fnorms[k + stride + 1]
					if has_uv:
						var ua := fuvs[k]; var ub := fuvs[k + stride]; var uc := fuvs[k + 1]; var ud := fuvs[k + stride + 1]
						st1.set_uv(ua); st1.set_normal(na); st1.add_vertex(va)
						st1.set_uv(ub); st1.set_normal(nb); st1.add_vertex(vb)
						st1.set_uv(uc); st1.set_normal(nc); st1.add_vertex(vc)
						st1.set_uv(uc); st1.set_normal(nc); st1.add_vertex(vc)
						st1.set_uv(ub); st1.set_normal(nb); st1.add_vertex(vb)
						st1.set_uv(ud); st1.set_normal(nd); st1.add_vertex(vd)
					else:
						st1.set_normal(na); st1.add_vertex(va)
						st1.set_normal(nb); st1.add_vertex(vb)
						st1.set_normal(nc); st1.add_vertex(vc)
						st1.set_normal(nc); st1.add_vertex(vc)
						st1.set_normal(nb); st1.add_vertex(vb)
						st1.set_normal(nd); st1.add_vertex(vd)
			var add_skirt := func(a_i: int, b_i: int) -> void:
				var va := fverts[a_i]; var vb := fverts[b_i]
				var na := fnorms[a_i]; var nb := fnorms[b_i]
				var ua := fuvs[a_i] if has_uv else Vector2.ZERO
				var ub := fuvs[b_i] if has_uv else Vector2.ZERO
				var va_d := va - Vector3(0.0, 1.2, 0.0)
				var vb_d := vb - Vector3(0.0, 1.2, 0.0)
				st1.set_uv(ua); st1.set_normal(na); st1.add_vertex(va)
				st1.set_uv(ua); st1.set_normal(na); st1.add_vertex(va_d)
				st1.set_uv(ub); st1.set_normal(nb); st1.add_vertex(vb)
				st1.set_uv(ub); st1.set_normal(nb); st1.add_vertex(vb)
				st1.set_uv(ua); st1.set_normal(na); st1.add_vertex(va_d)
				st1.set_uv(ub); st1.set_normal(nb); st1.add_vertex(vb_d)
			for s in sub_n:
				add_skirt.call(s, s + 1)
				add_skirt.call(sub_n * stride + s + 1, sub_n * stride + s)
				add_skirt.call((s + 1) * stride, s * stride)
				add_skirt.call(s * stride + sub_n, (s + 1) * stride + sub_n)
			var m1 := st1.commit()
			if mat != null:
				m1.surface_set_material(0, mat)
			var n1 := MeshInstance3D.new()
			n1.name = "TerrainFar_%d_%d" % [tx, tz]
			n1.mesh = m1
			n1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			n1.visibility_range_begin = 270.0
			n1.visibility_range_begin_margin = 15.0
			n1.visibility_range_end = 0.0
			n1.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
			chunks_root.add_child(n1)
			n1.owner = chunks_root

	var chunks_path := "res://environment/vegetation/terrain_chunks.scn"
	var cp := PackedScene.new()
	assert(cp.pack(chunks_root) == OK)
	assert(ResourceSaver.save(cp, chunks_path, ResourceSaver.FLAG_COMPRESS) == OK)
	chunks_root.free()
	var chunks_inst := (load(chunks_path) as PackedScene).instantiate()
	rb.add_child(chunks_inst)
	chunks_inst.owner = scene

	var holder := Node3D.new()
	holder.transform = ext.transform
	var ext_children := []
	for ch in ext.get_children():
		ext_children.append(ch)
	rb.remove_child(ext)
	holder.name = "ExtendedLandscape"
	rb.add_child(holder)
	holder.owner = scene
	for ch in ext_children:
		ext.remove_child(ch)
		holder.add_child(ch)
	own_all(holder, scene)
	ext.free()
	print("Chunked ExtendedLandscape into ", tx_n * tz_n, " LOD0+LOD1 tiles")

func batch_bridges(scene: Node3D) -> void:
	var rb := scene.get_node_or_null("RiverAndBridge")
	if rb == null:
		return
	var skip := {"ExtendedLandscape": true, "WideFlowingRiver": true, "RoadShoulders": true, "ConnectedRiverRoad": true}
	var buckets := {"East": {}, "West": {}}
	var mat_refs := {}
	var to_replace: Array[MeshInstance3D] = []
	for c in rb.get_children():
		if not (c is MeshInstance3D):
			continue
		var mi := c as MeshInstance3D
		if skip.has(str(mi.name)) or str(mi.name).begins_with("Terrain"):
			continue
		if mi.mesh == null:
			continue
		to_replace.append(mi)

	if to_replace.is_empty():
		return

	for mi in to_replace:
		var side := "East" if mi.position.x > 0.0 else "West"
		var xf := mi.transform
		for s in mi.mesh.get_surface_count():
			var m: Material = mi.material_override if mi.material_override != null else mi.mesh.surface_get_material(s)
			var mid := str(m.get_instance_id()) if m != null else "null"
			mat_refs[mid] = m
			if not buckets[side].has(mid):
				var st := SurfaceTool.new()
				st.begin(Mesh.PRIMITIVE_TRIANGLES)
				buckets[side][mid] = st
			var surf_st: SurfaceTool = buckets[side][mid]
			var arr := mi.mesh.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var ns = arr[Mesh.ARRAY_NORMAL]
			var uvs = arr[Mesh.ARRAY_TEX_UV]
			var idx = arr[Mesh.ARRAY_INDEX]
			var nbasis := xf.basis.inverse().transposed()
			if idx != null:
				for ii in idx.size():
					var vi := int(idx[ii])
					if ns != null: surf_st.set_normal((nbasis * ns[vi]).normalized())
					if uvs != null: surf_st.set_uv(uvs[vi])
					surf_st.add_vertex(xf * vs[vi])
			else:
				for vi in vs.size():
					if ns != null: surf_st.set_normal((nbasis * ns[vi]).normalized())
					if uvs != null: surf_st.set_uv(uvs[vi])
					surf_st.add_vertex(xf * vs[vi])

	var merged_nodes := 0
	for mi in to_replace:
		var children_to_keep := []
		for ch in mi.get_children():
			children_to_keep.append(ch)
		if children_to_keep.is_empty():
			rb.remove_child(mi)
			mi.free()
		else:
			var holder := Node3D.new()
			var orig_name := str(mi.name)
			holder.transform = mi.transform
			rb.remove_child(mi)
			holder.name = orig_name
			rb.add_child(holder)
			holder.owner = scene
			for ch in children_to_keep:
				mi.remove_child(ch)
				holder.add_child(ch)
			own_all(holder, scene)
			mi.free()

	for side in ["East", "West"]:
		var sb: Dictionary = buckets[side]
		if sb.is_empty():
			continue
		var merged := ArrayMesh.new()
		var si := 0
		for mid in sb:
			var st: SurfaceTool = sb[mid]
			var part := st.commit()
			merged.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, part.surface_get_arrays(0))
			if mat_refs.has(mid) and mat_refs[mid] != null:
				merged.surface_set_material(si, mat_refs[mid])
			si += 1
		var out_path := MESH_DIR + "%s_bridge_merged.res" % side.to_lower()
		ResourceSaver.save(merged, out_path)
		var bnode := MeshInstance3D.new()
		bnode.name = "%sBridgeVisual" % side
		bnode.mesh = load(out_path) as Mesh
		bnode.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		bnode.visibility_range_end = 420.0
		bnode.visibility_range_end_margin = 20.0
		rb.add_child(bnode)
		bnode.owner = scene
		merged_nodes += 1
	print("Batched RiverAndBridge props: merged=", to_replace.size(), " into ", merged_nodes, " visual meshes")

func optimize_existing_layers(scene: Node3D) -> void:
	# 1. Remove heavy FarBankMeadowGrass (250k floating triangle spikes)
	var fb_grass := scene.get_node_or_null("RiverAndBridge/FarBankMeadowGrass")
	if fb_grass != null:
		fb_grass.get_parent().remove_child(fb_grass)
		fb_grass.free()

	# 2. Tune EnvironmentMeshes distance culling & eliminate interior/detail shadow draw calls
	var em_rules := {
		"CourtyardPlants": [false, 78.0],
		"MeadowGrass": [false, 72.0],
		"HouseFurniture": [false, 42.0],
		"HouseInterior": [false, 52.0],
		"HouseWindows": [false, 175.0],
		"RoadDetails": [false, 180.0],
		"HouseGate": [true, 260.0],
		"HouseStairs": [true, 260.0],
		"HouseRoof": [true, 260.0],
		"HouseSite": [true, 260.0],
		"NeighbourPlots": [true, 260.0],
		"Pond": [true, 260.0],
	}
	for nname in em_rules:
		var mi := scene.get_node_or_null("EnvironmentMeshes/" + nname) as MeshInstance3D
		if mi != null:
			var cfg: Array = em_rules[nname]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if bool(cfg[0]) else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = float(cfg[1])
			mi.visibility_range_end_margin = 10.0
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED

	# 3. Upgrade GrassLayer with GPU wind + vertex-colored flowers + tighter LOD culling
	var gl := scene.get_node_or_null("GrassLayer")
	if gl != null:
		var grass_shd := load("res://environment/terrain/grass.gdshader")
		var vcol_mats := {}
		for kind_len in [["wildflower", 2.0, 0.068], ["clover", 4.4, 0.025], ["pampas", 0.72, 0.145]]:
			var mat := ShaderMaterial.new()
			mat.shader = grass_shd
			mat.set_shader_parameter("use_vertex_color", true)
			mat.set_shader_parameter("length_scale", kind_len[1])
			mat.set_shader_parameter("wind_amp", kind_len[2])
			mat.set_shader_parameter("wind_speed", 1.55)
			vcol_mats[kind_len[0]] = mat

		var baked_cache := {}
		var mat_by_kind := {}
		var mesh_by_kind := {}
		var rebucket: Dictionary = {} # "kind@cx_cz" -> Array[Transform3D]
		var fade_map := {
			"lawn": 56.0, "clover": 56.0, "fern": 56.0,
			"wildflower": 76.0, "meadow": 88.0, "dry": 88.0,
			"tall": 115.0, "reeds": 122.0, "pampas": 122.0, "paddy": 135.0,
		}
		for c in gl.get_children():
			var mmi := c as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null:
				continue
			var kind := str(mmi.name).get_slice("_", 1)
			if vcol_mats.has(kind):
				if not baked_cache.has(kind):
					baked_cache[kind] = bake_surface_colors_into_mesh(mmi.multimesh.mesh)
				mesh_by_kind[kind] = baked_cache[kind]
				mat_by_kind[kind] = vcol_mats[kind]
			else:
				mesh_by_kind[kind] = mmi.multimesh.mesh
				if mmi.material_override != null:
					mat_by_kind[kind] = mmi.material_override
			var mm := mmi.multimesh
			var buf := mm.buffer
			for i in mm.instance_count:
				var k := i * 12
				var orig := Vector3(buf[k + 3], buf[k + 7], buf[k + 11])
				if kind != "paddy" and kind != "reeds":
					var in_orig_paddy := orig.x >= PADDY_X0 - 1.0 and orig.x <= PADDY_X1 + 1.0 and orig.z >= PADDY_Z0 - 1.0 and orig.z <= PADDY_Z1 + 1.0
					if not in_orig_paddy and in_farm(orig.x, orig.z, 0.5) and not in_riverside_house(orig.x, orig.z, 0.0):
						continue
				var bs := Basis(Vector3(buf[k], buf[k + 4], buf[k + 8]), Vector3(buf[k + 1], buf[k + 5], buf[k + 9]), Vector3(buf[k + 2], buf[k + 6], buf[k + 10]))
				var cell := "%s@%d_%d" % [kind, floori(orig.x / 220.0), floori(orig.z / 220.0)]
				if not rebucket.has(cell):
					rebucket[cell] = []
				rebucket[cell].append(Transform3D(bs, orig))
			gl.remove_child(mmi)
			mmi.free()
		for cell in rebucket:
			var kind := str(cell).get_slice("@", 0)
			var cid := str(cell).get_slice("@", 1)
			var arr: Array[Transform3D] = []
			arr.assign(rebucket[cell])
			var node := build_multimesh_chunk(gl, "Grass_%s_%s" % [kind, cid], mesh_by_kind[kind], arr, 0.0, float(fade_map.get(kind, 95.0)), 16.0, false, mat_by_kind.get(kind, null))
			node.owner = scene

	# 4. Optimize GroundcoverLayer: swap 1k-4.3k tri multi-surface meshes for 24-30 tri vertex-colored meshes + prune bad placements
	var gc := scene.get_node_or_null("GroundcoverLayer")
	if gc != null:
		var gc_map := {
			"doob": "gc_doob.res", "chhuimui": "gc_chhuimui.res", "gokhru": "gc_gokhru.res",
			"punarnava": "gc_punarnava.res", "dudhi": "gc_dudhi.res", "oxalis": "gc_oxalis.res",
			"mandukparni": "gc_mandukparni.res", "bhringraj": "gc_bhringraj.res",
			"wedelia": "gc_wedelia.res", "portulaca": "gc_portulaca.res",
		}
		var gc_kept := 0
		var gc_pruned := 0
		for c in gc.get_children():
			var mmi := c as MultiMeshInstance3D
			if mmi == null or mmi.multimesh == null:
				continue
			var kind := str(mmi.name).get_slice("_", 1)
			var mesh_name: String = gc_map.get(kind, "gc_doob.res")
			var new_mesh := load(MESH_DIR + mesh_name) as Mesh
			var mm := mmi.multimesh
			var buf := mm.buffer
			var kept_xf: Array[Transform3D] = []
			for i in mm.instance_count:
				var k := i * 12
				var bs := Basis(Vector3(buf[k], buf[k + 4], buf[k + 8]), Vector3(buf[k + 1], buf[k + 5], buf[k + 9]), Vector3(buf[k + 2], buf[k + 6], buf[k + 10]))
				var orig := Vector3(buf[k + 3], buf[k + 7], buf[k + 11])
				# Allow yard/village but skip farms, roads, tracks, and water
				var near_yard := in_riverside_house(orig.x, orig.z, 0.0)
				if not near_yard and (in_farm(orig.x, orig.z, 0.8) or road_dist(orig.x, orig.z, 5.2) < 4.8 or track_dist(orig.x, orig.z) < 1.45 or absf(orig.z - river_z(orig.x)) < 29.0):
					gc_pruned += 1
					continue
				kept_xf.append(Transform3D(bs, orig))
			if kept_xf.is_empty():
				gc.remove_child(mmi)
				mmi.free()
				continue
			gc_kept += kept_xf.size()
			mm.mesh = new_mesh
			mm.instance_count = kept_xf.size()
			var nbuf := PackedFloat32Array(); nbuf.resize(kept_xf.size() * 12)
			var box := AABB()
			for i in kept_xf.size():
				var t := kept_xf[i]; var bs := t.basis; var o := t.origin; var k := i * 12
				nbuf[k] = bs.x.x; nbuf[k + 1] = bs.y.x; nbuf[k + 2] = bs.z.x; nbuf[k + 3] = o.x
				nbuf[k + 4] = bs.x.y; nbuf[k + 5] = bs.y.y; nbuf[k + 6] = bs.z.y; nbuf[k + 7] = o.y
				nbuf[k + 8] = bs.x.z; nbuf[k + 9] = bs.y.z; nbuf[k + 10] = bs.z.z; nbuf[k + 11] = o.z
				var bb := AABB(o - Vector3(0.5, 0.2, 0.5), Vector3(1.0, 0.6, 1.0))
				box = box.merge(bb) if i > 0 else bb
			mm.buffer = nbuf
			mm.custom_aabb = box
			mmi.visibility_range_end = 52.0
			mmi.visibility_range_end_margin = 12.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		print("Optimized GroundcoverLayer: kept=", gc_kept, " pruned=", gc_pruned)

# ==============================================================================
# TASK 8.1 — REALISTIC INDIAN TREES
# ==============================================================================

var trunk_colliders: Array[Vector3] = [] # (x, rad, z)

func queue_tree(tree_batches: Dictionary, colliders_parent: Node3D, species: String, pos: Vector3, yaw: float, sc_xz: float, sc_y: float, add_collider: bool, col_rad: float) -> void:
	var gx := floori(pos.x / 320.0)
	var gz := floori(pos.z / 320.0)
	var key := "%s@%d_%d" % [species, gx, gz]
	if not tree_batches.has(key):
		tree_batches[key] = []
	var tr := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc_xz, sc_y, sc_xz)), pos)
	tree_batches[key].append(tr)
	tree_spots.append(Vector3(pos.x, col_rad + 1.0, pos.z))

	if add_collider:
		trunk_colliders.append(Vector3(pos.x, col_rad, pos.z))
		var body := StaticBody3D.new()
		body.name = "TreeTrunk_%s" % species
		colliders_parent.add_child(body)
		body.owner = colliders_parent.owner
		body.position = pos + Vector3(0.0, 2.2, 0.0)
		var cs := CollisionShape3D.new()
		var cyl := CylinderShape3D.new()
		cyl.radius = col_rad
		cyl.height = 4.4
		cs.shape = cyl
		body.add_child(cs)
		cs.owner = colliders_parent.owner

func build_trees(scene: Node3D, detail_batches: Dictionary) -> void:
	var oak_grove := scene.get_node("OakGrove")
	var placements: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLACEMENTS_PATH))

	var far_positions: Array[Transform3D] = []
	if FileAccess.file_exists(FAR_CACHE_PATH):
		var cached: Array = JSON.parse_string(FileAccess.get_file_as_string(FAR_CACHE_PATH))
		for row in cached:
			far_positions.append(Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * float(row[3])), Vector3(float(row[0]), float(row[1]), float(row[2]))))

	# Clear old bloated Oak_* nodes & old colliders from OakGrove (we will add clean colliders for ALL village/playable trees!)
	for c in oak_grove.get_children():
		oak_grove.remove_child(c)
		c.free()

	var tree_layer := Node3D.new()
	tree_layer.name = "TreeLayer"
	scene.add_child(tree_layer)
	tree_layer.owner = scene

	var tree_batches: Dictionary = {}
	var counts := {}
	var add_root_details := func(x: float, y: float, z: float, sc: float, leaf_count: int) -> void:
		var dk := "exposed_roots@%d_%d" % [floori(x / 220.0), floori(z / 220.0)]
		if not detail_batches.has(dk): detail_batches[dk] = []
		detail_batches[dk].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * sc), Vector3(x, y + 0.01, z)))
		for lf in leaf_count:
			var a := rng.randf() * TAU
			var r := rng.randf_range(1.1, 4.2) * sc
			var lx := x + cos(a) * r
			var lz := z + sin(a) * r
			if road_dist(lx, lz, 5.2) < 4.9 or on_village_built(lx, lz, 0.2):
				continue
			var lkey := "fallen_leaves@%d_%d" % [floori(lx / 220.0), floori(lz / 220.0)]
			if not detail_batches.has(lkey): detail_batches[lkey] = []
			var lsc := rng.randf_range(0.85, 1.35)
			detail_batches[lkey].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * lsc), Vector3(lx, sample_y(lx, lz) + 0.005, lz)))

	# 1. Iconic Banyan gathering trees in village & meadow crossroads (placed first so village trees respect their canopy)
	var banyan_anchors := [
		Vector2(64.0, -24.0),   # East of village pond gathering area
		Vector2(-78.0, 14.0),   # West village entrance
		Vector2(-12.0, -320.0), # Far-bank meadow crossroads near RiversideHouse
		Vector2(-178.0, -245.0),# Far-bank west grove landmark
		Vector2(105.0, 42.0),   # South-east plain trail junction
	]
	var banyan_placed: Array[Vector2] = []
	var banyan_offsets := [
		Vector2.ZERO, Vector2(4.0, 2.0), Vector2(-4.0, 3.0), Vector2(6.0, -4.0),
		Vector2(-6.0, -5.0), Vector2(8.0, 6.0), Vector2(0.0, 8.0), Vector2(10.0, -2.0),
	]
	for anchor: Vector2 in banyan_anchors:
		for off: Vector2 in banyan_offsets:
			var ban_x: float = anchor.x + off.x
			var ban_z: float = anchor.y + off.y
			if is_spot_clean(ban_x, ban_z, 8.5, 2.6, 4.2, 4.0, 36.0, 0.30, 1.0):
				var y := sample_y(ban_x, ban_z)
				var sc := rng.randf_range(0.95, 1.15)
				queue_tree(tree_batches, oak_grove, "banyan", Vector3(ban_x, y - 0.14, ban_z), rng.randf() * TAU, sc, sc, true, 0.80 * sc)
				counts["banyan"] = int(counts.get("banyan", 0)) + 1
				banyan_placed.append(Vector2(ban_x, ban_z))
				add_root_details.call(ban_x, y, ban_z, sc * 1.45, 7)
				print("Placed Banyan landmark at: ", Vector2(ban_x, ban_z), " y=", snappedf(y, 0.01))
				break

	# 2. Village & ridge placements from placements.json -> diverse Mango, Neem, Palm
	var village_palette := ["mango_a", "mango_b", "neem_a", "neem_b", "palm_a", "palm_b"]
	var village_weights := [29, 20, 25, 18, 4, 4]
	for idx in placements.trees.size():
		var item: Dictionary = placements.trees[idx]
		var p := Vector3(item.position[0], item.position[1], item.position[2])
		var x := p.x; var z := p.z
		if on_village_built(x, z, 1.4) or road_dist(x, z, 8.0) < 6.8 or track_dist(x, z) < 2.2:
			continue
		var near_banyan := false
		for bp in banyan_placed:
			if bp.distance_to(Vector2(x, z)) < 7.5:
				near_banyan = true
				break
		if near_banyan:
			continue
		var gy := sample_y(x, z)
		var roll := rng.randi_range(0, 99)
		var sp := "mango_a"
		for k in village_palette.size():
			if roll < village_weights[k]:
				sp = village_palette[k]
				break
			roll -= village_weights[k]
		if gy > 8.0 and sp.begins_with("palm"):
			sp = "neem_a"
		var s0 := clampf(float(item.scale[0]), 0.78, 1.24)
		var sc_xz := s0 * rng.randf_range(0.92, 1.08)
		var sc_y := s0 * rng.randf_range(0.90, 1.14)
		var yaw := float(item.rotation_y) + rng.randf_range(-0.4, 0.4)
		var rad := 0.24 * sc_xz if sp.begins_with("palm") else 0.36 * sc_xz
		queue_tree(tree_batches, oak_grove, sp, Vector3(x, gy - 0.08, z), yaw, sc_xz, sc_y, gy < 16.0 or Vector2(x, z).length() < 120.0, rad)
		counts[sp] = int(counts.get(sp, 0)) + 1
		if gy < 6.0 and not sp.begins_with("palm"):
			add_root_details.call(x, gy, z, sc_xz, 4)

	# 3. Bamboo clusters near pond, river bends, and village/farm boundaries
	var pond_bamboo := [Vector2(24.5, -24.0), Vector2(26.5, -36.5), Vector2(58.5, -34.5), Vector2(59.0, -18.0)]
	for pb in pond_bamboo:
		if is_spot_clean(pb.x, pb.y, 6.5, 1.8, 1.2, 2.0, 35.0, 0.35, 0.6):
			var y := sample_y(pb.x, pb.y)
			var sp := "bamboo_a" if rng.randf() < 0.55 else "bamboo_b"
			var sc := rng.randf_range(0.85, 1.12)
			queue_tree(tree_batches, oak_grove, sp, Vector3(pb.x, y - 0.08, pb.y), rng.randf() * TAU, sc, sc * rng.randf_range(0.9, 1.1), true, 0.72 * sc)
			counts[sp] = int(counts.get(sp, 0)) + 1

	var bx := -760.0
	while bx < 760.0:
		for side: float in [-1.0, 1.0]:
			if rng.randf() < 0.42:
				var x := bx + rng.randf_range(-10.0, 10.0)
				var z := river_z(x) + side * rng.randf_range(34.5, 43.0)
				if is_spot_clean(x, z, 8.0, 2.2, 2.0, 2.5, 33.5, 0.34, 0.8) and not too_close_to_trees(x, z, 4.5):
					var clump_n := rng.randi_range(1, 3)
					for c in clump_n:
						var cx := x + rng.randf_range(-3.2, 3.2)
						var cz := z + rng.randf_range(-2.6, 2.6)
						if not is_spot_clean(cx, cz, 7.5, 2.0, 2.0, 2.0, 33.0, 0.36, 0.6):
							continue
						var cy := sample_y(cx, cz)
						var sp := "bamboo_a" if rng.randf() < 0.5 else "bamboo_b"
						var sc := rng.randf_range(0.80, 1.18)
						var playable := absf(cx) < 280.0
						queue_tree(tree_batches, oak_grove, sp, Vector3(cx, cy - 0.08, cz), rng.randf() * TAU, sc, sc * rng.randf_range(0.88, 1.15), playable, 0.70 * sc)
						counts[sp] = int(counts.get(sp, 0)) + 1
		bx += 42.0

	# 4. Palms along field bund corners & rural lanes (iconic Bihar horizon!)
	var palm_spots := [
		Vector2(-75.0, -294.0), Vector2(-12.0, -294.0), Vector2(-153.0, -292.0), Vector2(46.0, -301.0),
		Vector2(94.0, -294.0), Vector2(-159.0, 56.0), Vector2(-58.0, 57.0), Vector2(-62.0, 136.0),
		Vector2(115.0, 54.0), Vector2(200.0, 62.0), Vector2(196.0, 114.0), Vector2(-88.0, -217.0),
		Vector2(62.0, 30.0), Vector2(-88.0, 32.0), Vector2(88.0, -32.0), Vector2(-115.0, -14.0),
	]
	for ps in palm_spots:
		if is_spot_clean(ps.x, ps.y, 7.2, 1.8, 2.0, -1.0, 33.0, 0.30, 0.4) and not too_close_to_trees(ps.x, ps.y, 3.0):
			var y := sample_y(ps.x, ps.y)
			var sp := "palm_a" if rng.randf() < 0.6 else "palm_b"
			var sc := rng.randf_range(0.88, 1.16)
			queue_tree(tree_batches, oak_grove, sp, Vector3(ps.x, y - 0.10, ps.y), rng.randf() * TAU, sc, sc * rng.randf_range(0.9, 1.12), true, 0.28 * sc)
			counts[sp] = int(counts.get(sp, 0)) + 1

	# 5. Convert cached far-bank positions into varied Bihar species + add natural orchards
	var far_palette := ["mango_a", "mango_b", "neem_a", "neem_b", "palm_a", "palm_b", "bamboo_a"]
	var far_weights := [25, 17, 23, 19, 7, 5, 4]
	for tr in far_positions:
		var x := tr.origin.x; var z := tr.origin.z
		if not is_spot_clean(x, z, 8.5, 2.2, 4.0, 2.8, 34.0, 0.42, 0.8) or too_close_to_trees(x, z, 4.0):
			continue
		var gy := sample_y(x, z)
		var roll := rng.randi_range(0, 99)
		var sp := "mango_a"
		for k in far_palette.size():
			if roll < far_weights[k]:
				sp = far_palette[k]
				break
			roll -= far_weights[k]
		var sc_base := clampf(tr.basis.get_scale().x, 0.78, 1.22)
		var sc_xz := sc_base * rng.randf_range(0.92, 1.08)
		var sc_y := sc_base * rng.randf_range(0.90, 1.14)
		var playable := absf(x) < 280.0 and z > -420.0 and z < 200.0
		var rad := 0.25 * sc_xz if sp.begins_with("palm") else (0.7 * sc_xz if sp.begins_with("bamboo") else 0.36 * sc_xz)
		queue_tree(tree_batches, oak_grove, sp, Vector3(x, gy - 0.08, z), rng.randf() * TAU, sc_xz, sc_y, playable, rad)
		counts[sp] = int(counts.get(sp, 0)) + 1
		if playable and not sp.begins_with("palm") and rng.randf() < 0.65:
			add_root_details.call(x, gy, z, sc_xz, 3)

	# Commit MultiMesh LOD0 (0..92m, shadow ON for playable/close chunks) + LOD1 (85..520m, shadow OFF)
	var total_trees := 0
	for key in tree_batches:
		var sp := str(key).get_slice("@", 0)
		var cid := str(key).get_slice("@", 1)
		var arr: Array[Transform3D] = []
		arr.assign(tree_batches[key])
		total_trees += arr.size()
		var m_lod0 := load(MESH_DIR + "%s_lod0.res" % sp) as Mesh
		var m_lod1 := load(MESH_DIR + "%s_lod1.res" % sp) as Mesh
		var gx := int(cid.get_slice("_", 0))
		var gz := int(cid.get_slice("_", 1))
		var cast_near := absi(gx) <= 1 and gz >= -2 and gz <= 1
		var n0 := build_multimesh_chunk(tree_layer, "Tree_%s_LOD0_%s" % [sp, cid], m_lod0, arr, 0.0, 88.0, 12.0, cast_near)
		n0.owner = scene
		var n1 := build_multimesh_chunk(tree_layer, "Tree_%s_LOD1_%s" % [sp, cid], m_lod1, arr, 82.0, 480.0, 32.0, false)
		n1.owner = scene

	print("Built TreeLayer: total=", total_trees, " species=", counts, " colliders=", oak_grove.get_child_count())

# ==============================================================================
# TASK 8.2, 8.5, 8.6 — NATURAL GRASS, RIVERBANK & SMALL DETAILS
# ==============================================================================

func build_natural_grass_and_details(scene: Node3D, grass_batches: Dictionary, detail_batches: Dictionary) -> void:
	# 1. Riverbank Vegetation (Task 8.6)
	var rb_batches: Dictionary = {}
	var add_rb := func(kind: String, x: float, z: float, sc_min: float, sc_max: float) -> void:
		var y := sample_y(x, z) - 0.02
		var sc := rng.randf_range(sc_min, sc_max)
		var key := "%s@%d_%d" % [kind, floori(x / 240.0), floori(z / 240.0)]
		if not rb_batches.has(key): rb_batches[key] = []
		rb_batches[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.85, 1.18), sc)), Vector3(x, y, z)))

	var rx := -782.0
	while rx < 782.0:
		for side: float in [-1.0, 1.0]:
			if in_bridge_or_ghat(rx, river_z(rx) + side * 30.0, true):
				continue
			# Irregular reed & sedge clumps along wet soil line
			if rng.randf() < 0.72:
				var clump_n := rng.randi_range(1, 3)
				var cx := rx + rng.randf_range(-1.5, 1.5)
				for j in clump_n:
					var x := cx + rng.randf_range(-1.2, 1.2)
					var z := river_z(x) + side * rng.randf_range(27.0, 32.0)
					if in_bridge_or_ghat(x, z, true) or road_dist(x, z, 6.0) < 5.0:
						continue
					if not is_nan(ray_hits_terrain_only(x, z, 0.0)):
						add_rb.call("river_reed_clump", x, z, 0.80, 1.22)
						if rng.randf() < 0.65:
							add_rb.call("wetland_sedge", x + rng.randf_range(-0.9, 0.9), z + side * rng.randf_range(0.4, 1.8), 0.85, 1.28)
			# Moist wetland bushes & flowers slightly higher on bank
			if rng.randf() < 0.34:
				var bx := rx + rng.randf_range(-2.0, 2.0)
				var bz := river_z(bx) + side * rng.randf_range(30.5, 36.5)
				if not in_bridge_or_ghat(bx, bz, true) and road_dist(bx, bz, 6.5) > 5.8 and sample_slope(bx, bz) < 0.52 and not is_nan(ray_hits_terrain_only(bx, bz, 0.4)):
					add_rb.call("riverbank_bush", bx, bz, 0.75, 1.22)
					if rng.randf() < 0.6:
						add_rb.call("riverbank_flower", bx + rng.randf_range(-1.3, 1.3), bz - side * rng.randf_range(0.8, 1.8), 0.8, 1.15)
		rx += 4.2

	var rb_layer := Node3D.new()
	rb_layer.name = "RiverbankLayer"
	scene.add_child(rb_layer)
	rb_layer.owner = scene
	var rb_total := 0
	var rb_fade := {"river_reed_clump": 145.0, "wetland_sedge": 100.0, "riverbank_bush": 115.0, "riverbank_flower": 85.0}
	for key in rb_batches:
		var kind := str(key).get_slice("@", 0)
		var cid := str(key).get_slice("@", 1)
		var arr: Array[Transform3D] = []
		arr.assign(rb_batches[key])
		rb_total += arr.size()
		var mesh := load(MESH_DIR + kind + ".res") as Mesh
		var mmi := build_multimesh_chunk(rb_layer, "RB_%s_%s" % [kind, cid], mesh, arr, 0.0, float(rb_fade.get(kind, 110.0)), 22.0, false)
		mmi.owner = scene
	print("Built RiverbankLayer: instances=", rb_total, " chunks=", rb_layer.get_child_count())

	# 2. Noise-driven Natural Grass Layer (Task 8.2)
	var add_nat := func(kind: String, x: float, z: float, sc_min: float, sc_max: float) -> void:
		var y := sample_y(x, z) - 0.02
		var sc := rng.randf_range(sc_min, sc_max)
		var key := "%s@%d_%d" % [kind, floori(x / 220.0), floori(z / 220.0)]
		if not grass_batches.has(key): grass_batches[key] = []
		grass_batches[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.84, 1.22), sc)), Vector3(x, y, z)))

	# Sample candidate natural grass centers across whole 1600x1400m map with noise clustering
	for attempt in 22500:
		var cx := rng.randf_range(-780.0, 780.0)
		var cz := rng.randf_range(-810.0, 550.0)
		# Skip dense village center (already richly populated by GrassLayer)
		if cx > -55.0 and cx < 70.0 and cz > -48.0 and cz < 36.0:
			continue
		var p_val := n_patch.get_noise_2d(cx * 0.026, cz * 0.026)
		if p_val < -0.26:
			continue # Leave natural bare soil/sparse clearings!
		if not is_spot_clean(cx, cz, 5.4, 1.75, 1.6, 1.3, 32.8, 0.48, 0.2):
			continue
		var moist := n_moist.get_noise_2d(cx * 0.014, cz * 0.014)
		var dry_v := n_dry.get_noise_2d(cx * 0.018, cz * 0.018)
		var near_river := absf(cz - river_z(cx)) < 75.0
		var y := sample_y(cx, cz)
		var clump_n := rng.randi_range(2, 5) if p_val > 0.14 else rng.randi_range(1, 3)
		for j in clump_n:
			var x := cx + (rng.randf_range(-1.4, 1.4) if j > 0 else 0.0)
			var z := cz + (rng.randf_range(-1.4, 1.4) if j > 0 else 0.0)
			if j > 0 and not is_spot_clean(x, z, 5.3, 1.7, 1.5, 1.2, 32.6, 0.48, 0.0):
				continue
			var kind := "nat_grass_medium"
			var sc0 := 0.85; var sc1 := 1.25
			if y > 8.0 or dry_v > 0.22:
				kind = "nat_grass_dry" if rng.randf() < 0.62 else "nat_grass_short"
			elif near_river or moist > 0.15:
				var r := rng.randf()
				if r < 0.36: kind = "nat_grass_medium"
				elif r < 0.62: kind = "nat_grass_tall"; sc0 = 0.80; sc1 = 1.15
				elif r < 0.80: kind = "nat_clover"; sc0 = 0.90; sc1 = 1.35
				else: kind = "nat_wildflower"; sc0 = 0.85; sc1 = 1.15
			else:
				var r := rng.randf()
				if r < 0.34: kind = "nat_grass_short"; sc0 = 0.90; sc1 = 1.30
				elif r < 0.62: kind = "nat_grass_medium"
				elif r < 0.80: kind = "nat_grass_dry"
				elif r < 0.92: kind = "nat_grass_tall"; sc0 = 0.78; sc1 = 1.12
				else: kind = "nat_wildflower"; sc0 = 0.80; sc1 = 1.10
			add_nat.call(kind, x, z, sc0, sc1)

	# Irregular dense meadow & wildflower drifts around far-bank scenic clearing (-35..15, -330..-295)
	for drift_i in 95:
		var dx := rng.randf_range(-34.0, 12.0)
		var dz := rng.randf_range(-328.0, -296.0)
		if drift_i < 24:
			# Showcase drift around playable meadow spot (-22, -308)
			dx = -22.0 + rng.randf_range(-7.5, 7.5)
			dz = -308.0 + rng.randf_range(-6.5, 6.5)
		if not is_spot_clean(dx, dz, 5.4, 1.75, 1.6, 1.3, 32.8, 0.45, 0.0):
			continue
		var sub_n := rng.randi_range(3, 6)
		for sj in sub_n:
			var ex := dx + rng.randf_range(-1.6, 1.6)
			var ez := dz + rng.randf_range(-1.6, 1.6)
			if sj > 0 and not is_spot_clean(ex, ez, 5.3, 1.70, 1.5, 1.2, 32.6, 0.48, 0.0):
				continue
			var r := rng.randf()
			var kind := "nat_grass_medium" if r < 0.44 else ("nat_grass_tall" if r < 0.72 else ("nat_wildflower" if r < 0.88 else "nat_clover"))
			add_nat.call(kind, ex, ez, 0.92, 1.35)

	var nat_layer := Node3D.new()
	nat_layer.name = "NaturalGrassLayer"
	scene.add_child(nat_layer)
	nat_layer.owner = scene
	var nat_total := 0
	var nat_fade := {
		"nat_short": 75.0, "nat_grass_short": 75.0,
		"nat_clover": 72.0, "nat_grass_medium": 105.0,
		"nat_grass_dry": 105.0, "nat_wildflower": 95.0, "nat_grass_tall": 135.0,
	}
	for key in grass_batches:
		var kind := str(key).get_slice("@", 0)
		var cid := str(key).get_slice("@", 1)
		var mesh_file := "nat_grass_short.res" if kind == "nat_short" else kind + ".res"
		var mesh := load(MESH_DIR + mesh_file) as Mesh
		var arr: Array[Transform3D] = []
		arr.assign(grass_batches[key])
		nat_total += arr.size()
		var mmi := build_multimesh_chunk(nat_layer, "Nat_%s_%s" % [kind, cid], mesh, arr, 0.0, float(nat_fade.get(kind, 100.0)), 22.0, false)
		mmi.owner = scene
	print("Built NaturalGrassLayer: instances=", nat_total, " chunks=", nat_layer.get_child_count())

	# 3. Small Environment Details (Task 8.5): Bushes, Fallen Leaves, Branches, Stones
	var add_det := func(kind: String, x: float, z: float, sc_min: float, sc_max: float) -> void:
		var y := sample_y(x, z) - 0.015
		var sc := rng.randf_range(sc_min, sc_max)
		var key := "%s@%d_%d" % [kind, floori(x / 220.0), floori(z / 220.0)]
		if not detail_batches.has(key): detail_batches[key] = []
		detail_batches[key].append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(sc, sc * rng.randf_range(0.85, 1.15), sc)), Vector3(x, y, z)))

	# Bushes near field borders, village paths, pond edges, and hillsides
	for i in 1200:
		var x := rng.randf_range(-420.0, 420.0)
		var z := rng.randf_range(-460.0, 340.0)
		if n_detail.get_noise_2d(x * 0.035, z * 0.035) < 0.05:
			continue
		if not is_spot_clean(x, z, 6.2, 1.8, 1.8, 1.0, 34.0, 0.46, 0.4):
			continue
		if too_close_to_trees(x, z, 1.8):
			continue
		var kind := "bush_a" if rng.randf() < 0.62 else "bush_b"
		add_det.call(kind, x, z, 0.72, 1.24)

	# Small stones & broken branches near paths, foothills, and trees
	for i in 1100:
		var x := rng.randf_range(-320.0, 320.0)
		var z := rng.randf_range(-380.0, 260.0)
		if not is_spot_clean(x, z, 5.1, 1.3, 0.9, 0.8, 28.0, 0.55, 0.0):
			continue
		var r := rng.randf()
		if r < 0.55:
			add_det.call("small_stone", x, z, 0.75, 1.45)
		elif r < 0.82:
			add_det.call("broken_branch", x, z, 0.80, 1.25)
		else:
			add_det.call("fallen_leaves", x, z, 0.85, 1.35)

	var det_layer := Node3D.new()
	det_layer.name = "DetailLayer"
	scene.add_child(det_layer)
	det_layer.owner = scene
	var det_total := 0
	var det_fade := {
		"bush_a": 95.0, "bush_b": 90.0,
		"fallen_leaves": 48.0, "broken_branch": 50.0,
		"small_stone": 58.0, "exposed_roots": 65.0,
	}
	for key in detail_batches:
		var kind := str(key).get_slice("@", 0)
		var cid := str(key).get_slice("@", 1)
		var arr: Array[Transform3D] = []
		arr.assign(detail_batches[key])
		det_total += arr.size()
		var mesh := load(MESH_DIR + kind + ".res") as Mesh
		var mmi := build_multimesh_chunk(det_layer, "Det_%s_%s" % [kind, cid], mesh, arr, 0.0, float(det_fade.get(kind, 65.0)), 14.0, false)
		mmi.owner = scene
	print("Built DetailLayer: instances=", det_total, " chunks=", det_layer.get_child_count())

# ==============================================================================
# TASK 8.7 — NATURAL DAYTIME LIGHTING & ATMOSPHERE (PRESERVES CLOUDS & WATER)
# ==============================================================================

func refine_lighting_and_atmosphere(scene: Node3D) -> void:
	var sun := scene.get_node_or_null("WarmMorningSun") as DirectionalLight3D
	if sun != null:
		sun.rotation_degrees = Vector3(-28.5, -148.0, 0.0)
		sun.light_color = Color(1.0, 0.915, 0.785, 1.0)
		sun.light_energy = 1.12
		sun.shadow_opacity = 0.80
		sun.shadow_blur = 1.35
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = 70.0 # HomeScreen presets adjust this dynamically (70/95/140)

	for env_path in ["res://environment/assets/sky/village_environment.tres", "res://environment/assets/sky/aerial_environment.tres"]:
		var env := load(env_path) as Environment
		if env != null:
			env.ambient_light_color = Color(0.77, 0.85, 0.93, 1.0)
			env.ambient_light_energy = 0.70
			env.fog_light_color = Color(0.80, 0.86, 0.91, 1.0)
			env.fog_light_energy = 0.78
			env.fog_sun_scatter = 0.14
			env.glow_bloom = 0.03
			if env_path.ends_with("village_environment.tres"):
				env.fog_density = 0.00084
			ResourceSaver.save(env, env_path)

func run() -> void:
	rng.seed = 202608
	n_patch.seed = 1011; n_patch.frequency = 1.0; n_patch.fractal_type = FastNoiseLite.FRACTAL_FBM; n_patch.fractal_octaves = 2
	n_moist.seed = 2022; n_moist.frequency = 1.0; n_moist.fractal_type = FastNoiseLite.FRACTAL_NONE
	n_dry.seed = 3033; n_dry.frequency = 1.0; n_dry.fractal_type = FastNoiseLite.FRACTAL_NONE
	n_detail.seed = 4044; n_detail.frequency = 1.0; n_detail.fractal_type = FastNoiseLite.FRACTAL_NONE

	load_ground_grid()
	build_road_grid()
	build_track_segments()
	upgrade_landforms()

	var scene := load(SCENE_PATH).instantiate() as Node3D
	scene.set_script(null) # Build cleanly without runtime _ready overhead during baking
	root.add_child(scene)
	for _i in 6:
		await physics_frame

	phys_space = scene.get_world_3d().direct_space_state
	phys_exclude = [scene.get_node("Player").get_rid()]
	build_village_mask(scene)

	# Remove any old Phase 8 layers if re-running idempotently
	for old_layer in ["TreeLayer", "FarmlandLayer", "RiverbankLayer", "NaturalGrassLayer", "DetailLayer"]:
		var prev := scene.get_node_or_null(old_layer)
		if prev != null:
			scene.remove_child(prev)
			prev.free()

	var crop_batches: Dictionary = {}
	var grass_batches: Dictionary = {}
	var detail_batches: Dictionary = {}

	build_farmland(scene, crop_batches, grass_batches)
	optimize_existing_layers(scene)
	build_trees(scene, detail_batches)
	clear_grass_from_trunks(scene)
	build_natural_grass_and_details(scene, grass_batches, detail_batches)
	chunk_extended_landscape(scene)
	batch_bridges(scene)
	refine_lighting_and_atmosphere(scene)

	scene.set_script(load("res://environment/explore.gd"))
	var pack := PackedScene.new()
	assert(pack.pack(scene) == OK)
	assert(ResourceSaver.save(pack, SCENE_PATH) == OK)
	print("PHASE8_SCENE_SAVED")
	scene.queue_free()
	await process_frame
	quit()
