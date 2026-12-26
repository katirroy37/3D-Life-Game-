extends SceneTree
## Offline engineering pass. Always start with the original village resources.
const C = preload("res://environment/world_10km_config.gd")
const G = preload("res://environment/world_10km_generator.gd")
const OUT := "res://environment/highways/"
const GRADE := 0.070
var g := G.new()
var routes := {}
var junctions: Array[Vector2] = []
var original: PackedFloat32Array
var graded: PackedFloat32Array
var edits := {}

func _initialize() -> void:
	C.ensure_roads_built()
	var hm := load("res://environment/terrain/GradedLandscapeHeightMap.res") as HeightMapShape3D
	original = hm.map_data
	g._vhm_data = original
	g._vhm_ready = true
	_find_junctions()
	for rid: String in C.get_road_polylines():
		routes[rid] = _grade(rid,C.get_road_polylines()[rid])
	var network := Resource.new()
	network.set_meta("routes",routes)
	_bake_village(hm)
	_bake_clearance()
	network.set_meta("clearance",edits)
	var err := ResourceSaver.save(network,OUT+"network.res",ResourceSaver.FLAG_COMPRESS)
	print("Routes ",routes.size()," junctions ",junctions.size()," vegetation/rock batches changed ",edits.size()," save ",err)
	quit(err)

func _find_junctions() -> void:
	var polys := C.get_road_polylines()
	for rid: String in polys:
		var pts: PackedVector2Array = polys[rid]
		for i in pts.size()-1:
			var a := pts[i]
			var b := pts[i+1]
			for idx: int in C.get_tile_road_segment_ids(C.world_to_cell_id(a.x,a.y)):
				var other := C.get_road_segment(idx)
				if rid >= String(other[2]): continue
				var p = Geometry2D.segment_intersects_segment(a,b,other[0],other[1])
				if a == other[0] or a == other[1]: p = a
				if b == other[0] or b == other[1]: p = b
				if p != null and not junctions.has(p): junctions.append(p)

func _raw(p: Vector2) -> float:
	if C.is_inside_village(p.x,p.y):
		return g.sample_village_height(p.x,p.y) + 0.055
	var y := g._coastal_profile(g._macro_land_height(p.x,p.y),C.ocean_signed_distance(p.x,p.y))
	var t := smoothstep(0.0,C.VILLAGE_BLEND_WIDTH,C.distance_outside_village(p.x,p.y))
	return maxf(1.05,lerpf(g.sample_village_height(p.x,p.y),y,t))

# Constrain grades in both directions from bridge decks, junctions and village exits.
# Store elevation, cumulative metres, marking strength and signed lateral miter scale.
func _grade(rid: String, pts: PackedVector2Array) -> PackedVector4Array:
	var stations := PackedVector4Array()
	var pins := {}
	var metres := 0.0
	for i in pts.size():
		var p := pts[i]
		if i > 0: metres += p.distance_to(pts[i-1])
		var y := _raw(p)
		var paint := 1.0
		if C.is_inside_village(p.x,p.y) and i == 0:
			pins[i] = y
		for j in junctions:
			var dist := j.distance_to(p)
			paint = minf(paint,smoothstep(9.0,23.0,dist))
			if dist < 17.0:
				pins[i] = _raw(j)
				# Keep enough approach distance for every arm of a junction near a river.
				for bridge: Dictionary in C.get_bridges():
					var run := maxf(0.0,j.distance_to(bridge.center)-bridge.length*0.5-55.0)
					pins[i] = minf(pins[i],bridge.deck_y + 0.035 + GRADE*run)
		for lm: Dictionary in C.LANDMARK_ZONES:
			var center: Vector2 = lm.center
			if p.distance_to(center) < 23.0: pins[i] = _raw(center)
		for br: Dictionary in C.get_bridges():
			if br.road_id == rid and p.distance_to(br.center) < br.length * 0.5 + 18.0:
				pins[i] = br.deck_y + 0.035
		var prev := pts[maxi(0,i-1)]
		var next := pts[mini(pts.size()-1,i+1)]
		var tangent := (next-prev).normalized()
		var miter := 1.0/maxf(0.85,tangent.dot((next-p).normalized())) if next != p else 1.0
		stations.append(Vector4(y,metres,paint,miter))
	# Smooth short bumps before projecting onto the grade limit. Two envelopes avoid a
	# bias towards just cutting hills or just filling valleys.
	for pass_id in 5:
		_smooth(stations,pins)
	var upper := stations.duplicate()
	var lower := stations.duplicate()
	for i in pins:
		upper[i].x = pins[i]
		lower[i].x = pins[i]
	for step: int in [1,-1]:
		var start := 1 if step == 1 else pts.size()-2
		var end := pts.size() if step == 1 else -1
		for i in range(start,end,step):
			var delta := GRADE*absf(stations[i].y-stations[i-step].y)
			upper[i].x = minf(upper[i].x,upper[i-step].x+delta)
			lower[i].x = maxf(lower[i].x,lower[i-step].x-delta)
	for i in stations.size():
		var y := (upper[i].x + lower[i].x)*0.5
		for k in pins:
			var limit := GRADE*absf(stations[k].y-stations[i].y)
			y = clampf(y,pins[k]-limit,pins[k]+limit)
		stations[i].x = y
	for pass_id in 6:
		_smooth(stations,pins)
	return stations

func _smooth(points: PackedVector4Array, pins: Dictionary) -> void:
	var prev := points.duplicate()
	for i in points.size():
		if pins.has(i):
			points[i].x = pins[i]
		elif i > 0 and i < points.size()-1:
			var t := (prev[i].y-prev[i-1].y)/(prev[i+1].y-prev[i-1].y)
			points[i].x = lerpf(prev[i].x,lerpf(prev[i-1].x,prev[i+1].x,t),0.5)

func _bake_village(hm: HeightMapShape3D) -> void:
	graded = original.duplicate()
	var changes := 0
	for iz in hm.map_depth:
		var z := -830.0 + 2.5*iz
		for ix in hm.map_width:
			var x := -800.0 + 2.5*ix
			if not _near_exit(x,z): continue
			var hit := C.nearest_road(x,z)
			if hit.x >= 45.0: continue
			var seg := C.get_road_segment(int(hit.y))
			var profile: PackedVector4Array = routes[seg[2]]
			var i: int = seg[4]
			var station := profile[i].lerp(profile[i+1],hit.z)
			var f := 1.0 - smoothstep(9.5,45.0,hit.x)
			f *= smoothstep(25.0,32.0,absf(z-C.river_center(x)))
			# Keep authored lanes, houses and bridge abutments at the mouths intact.
			f *= smoothstep(0.0,16.0,station.y) if hit.x > 8.0 else 1.0
			var k := iz*hm.map_width+ix
			graded[k] = lerpf(original[k],(station.x-0.13)/2.5,f)
			changes += 1
	var new_hm := hm.duplicate() as HeightMapShape3D
	new_hm.map_data = graded
	assert(ResourceSaver.save(new_hm,OUT+"village_ground.res",ResourceSaver.FLAG_COMPRESS)==OK)
	var chunks := (load("res://environment/vegetation/terrain_chunks.scn") as PackedScene).instantiate()
	for tile: MeshInstance3D in chunks.get_children():
		var a := tile.mesh.surface_get_arrays(0)
		var verts: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var normals: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		for i in verts.size():
			var p := verts[i]
			var ix := clampi(roundi((p.x+800)/2.5),0,640)
			var iz := clampi(roundi((p.z+830)/2.5),0,560)
			var k := iz*641+ix
			verts[i].y += (graded[k]-original[k])*2.5
			if ix>0 and ix<640 and iz>0 and iz<560 and graded[k]!=original[k]:
				normals[i] = Vector3(graded[k-1]-graded[k+1],2.0,graded[k-641]-graded[k+641]).normalized()
		a[Mesh.ARRAY_VERTEX] = verts
		a[Mesh.ARRAY_NORMAL] = normals
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
		mesh.surface_set_material(0,tile.mesh.surface_get_material(0))
		tile.mesh = mesh
	var scene := PackedScene.new()
	assert(scene.pack(chunks)==OK)
	assert(ResourceSaver.save(scene,OUT+"village_ground.scn",ResourceSaver.FLAG_COMPRESS)==OK)
	chunks.free()
	print("Village ground samples ",changes)

func _near_exit(x: float,z: float) -> bool:
	return (z < -230 and absf(x-145)<60) or (z > -25 and absf(x-60)<85) or (absf(z+228)<55 and (x>93 or x< -183))

func _bake_clearance() -> void:
	# Runtime clearance is applied dynamically by highway.gd::apply_clearance()
	# across TreeLayer, TrunkSector_* colliders & flora layers so network.res stays tiny
	# and never loses MultiMesh buffers in headless bakes.
	edits = {
		"mode": "runtime_corridor_clearance",
		"tree_clear_radius_m": 7.6,
		"veg_clear_radius_m": 5.8,
		"detail_clear_radius_m": 6.2,
		"corridors": [
			Rect2(85.0, -830.0, 120.0, 600.0),
			Rect2(-25.0, -25.0, 170.0, 595.0),
			Rect2(93.0, -283.0, 707.0, 110.0),
			Rect2(-800.0, -283.0, 617.0, 110.0),
		],
	}
