extends RefCounted
## One shared strip per tile. Compute each station from the whole route, not a
## tile-local tangent, so the last and first cross-sections match at tile seams.
const C = preload("res://environment/world_10km_config.gd")
var routes: Dictionary
var edits: Dictionary
var material := ShaderMaterial.new()
var _vhm_ready := false
var _vhm_w := 0
var _vhm_d := 0
var _vhm_data: PackedFloat32Array = PackedFloat32Array()

func setup(detail: Texture2D) -> void:
	var network := load("res://environment/highways/network.res")
	routes = network.get_meta("routes")
	edits = network.get_meta("clearance")
	material.shader = preload("res://environment/highways/asphalt.gdshader")
	material.set_shader_parameter("detail",detail)
	_load_village_heightmap()

func _load_village_heightmap() -> void:
	if _vhm_ready:
		return
	var hm := load("res://environment/highways/village_ground.res") as HeightMapShape3D
	if hm != null and hm.map_data.size() > 0:
		_vhm_w = hm.map_width
		_vhm_d = hm.map_depth
		_vhm_data = hm.map_data.duplicate()
		_vhm_ready = true

func _village_ground_y(x: float, z: float) -> float:
	if not _vhm_ready:
		return 0.0
	var cx := clampf(x, C.VILLAGE_MIN_X, C.VILLAGE_MAX_X)
	var cz := clampf(z, C.VILLAGE_MIN_Z, C.VILLAGE_MAX_Z)
	var fx := (cx - C.VILLAGE_MIN_X) / 2.5
	var fz := (cz - C.VILLAGE_MIN_Z) / 2.5
	var ix := clampi(floori(fx), 0, _vhm_w - 2)
	var iz := clampi(floori(fz), 0, _vhm_d - 2)
	var tx := clampf(fx - float(ix), 0.0, 1.0)
	var tz := clampf(fz - float(iz), 0.0, 1.0)
	var h00 := _vhm_data[iz * _vhm_w + ix] * 2.5
	var h10 := _vhm_data[iz * _vhm_w + ix + 1] * 2.5
	var h01 := _vhm_data[(iz + 1) * _vhm_w + ix] * 2.5
	var h11 := _vhm_data[(iz + 1) * _vhm_w + ix + 1] * 2.5
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)

func level(hit: Vector3) -> float:
	var seg := C.get_road_segment(int(hit.y))
	var stations: PackedVector4Array = routes[seg[2]]
	var i: int = seg[4]
	return lerpf(stations[i].x,stations[i+1].x,hit.z)

func new_strip() -> Dictionary:
	return {"v":PackedVector3Array(),"uv":PackedVector2Array(),"info":PackedVector2Array(),
		"n":PackedVector3Array(),"i":PackedInt32Array()}

func _station(strip: Dictionary, origin: Vector3, pts: PackedVector2Array, data: PackedVector4Array, i: int, width: float) -> void:
	var t := (pts[mini(pts.size()-1,i+1)] - pts[maxi(i-1,0)]).normalized()
	var perp := Vector2(-t.y,t.x)*data[i].w
	var normal := Vector3.UP
	if i > 0 and i < data.size()-1:
		var ds := data[i+1].y-data[i-1].y
		if absf(ds) > 0.001:
			var slope := (data[i+1].x-data[i-1].x)/ds
			normal = Vector3(-t.x*slope,1.0,-t.y*slope).normalized()
	for side: float in [-width-1.35,-width-0.32,width+0.32,width+1.35]:
		var p := pts[i] + perp * side
		var drop := 0.20 if absf(side)>width+1.0 else 0.0
		strip.v.append(Vector3(p.x-origin.x,data[i].x-drop,p.y-origin.z))
		strip.n.append(normal)
		strip.uv.append(Vector2(side,data[i].y))
		strip.info.append(Vector2(width,data[i].z))

func _span(strip: Dictionary, origin: Vector3, rid: String, i: int, width: float, reuse: bool) -> void:
	var pts: PackedVector2Array = C.get_road_polylines()[rid]
	var data: PackedVector4Array = routes[rid]
	if not reuse:
		_station(strip,origin,pts,data,i,width)
	var k: int = strip.v.size()-4
	_station(strip,origin,pts,data,i+1,width)
	for j in range(k,k+3):
		strip.i.append_array([j,j+4,j+1,j+1,j+4,j+5])

func tile(tid: int, origin: Vector3) -> Dictionary:
	var strip := new_strip()
	var rect := Rect2(origin.x,origin.z,C.TILE_SIZE,C.TILE_SIZE)
	var last := -2
	var previous := ""
	for idx: int in C.get_tile_road_segment_ids(tid):
		var seg := C.get_road_segment(idx)
		var mid: Vector2 = (seg[0]+seg[1])*0.5
		if not rect.has_point(mid) or C.is_inside_village(mid.x,mid.y):
			continue
		_span(strip,origin,seg[2],seg[4],seg[3],previous == seg[2] and last+1 == seg[4])
		previous = seg[2]
		last = seg[4]
	return {} if strip.v.is_empty() else strip

func mount(root: Node3D, strip: Dictionary, solid: bool, label := "RoadMesh") -> void:
	if strip.is_empty() or strip.v.is_empty(): return
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = strip.v
	a[Mesh.ARRAY_NORMAL] = strip.n
	a[Mesh.ARRAY_TEX_UV] = strip.uv
	a[Mesh.ARRAY_TEX_UV2] = strip.info
	a[Mesh.ARRAY_INDEX] = strip.i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,a)
	mesh.surface_set_material(0,material)
	var instance := MeshInstance3D.new()
	instance.name = label
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)
	if solid:
		var body := StaticBody3D.new()
		body.name = "RoadDeck"
		var collider := CollisionShape3D.new()
		collider.shape = mesh.create_trimesh_shape()
		body.add_child(collider)
		instance.add_child(body)

func connectors() -> Node3D:
	var root := Node3D.new()
	root.name = "VillageHighwayConnectors"
	for rid: String in ["north_highway","east_highway","west_highway","south_highway"]:
		var pts: PackedVector2Array = C.get_road_polylines()[rid]
		var strip := new_strip()
		for i in pts.size()-1:
			var mid := (pts[i]+pts[i+1])*0.5
			if not C.is_inside_village(mid.x,mid.y): break
			_span(strip,Vector3.ZERO,rid,i,3.8,i>0)
		mount(root,strip,true,"Connector_"+rid)
	return root

static func _near_exit(x: float, z: float) -> bool:
	return (z < -230.0 and absf(x - 145.0) < 60.0) or (z > -25.0 and absf(x - 60.0) < 85.0) or (absf(z + 228.0) < 55.0 and (x > 93.0 or x < -183.0))

static func _exit_rects() -> Array[Rect2]:
	return [
		Rect2(85.0, -830.0, 120.0, 600.0),   # North highway corridor
		Rect2(-25.0, -25.0, 170.0, 595.0),   # South highway corridor
		Rect2(93.0, -283.0, 707.0, 110.0),   # East highway corridor
		Rect2(-800.0, -283.0, 617.0, 110.0), # West highway corridor
	]

func apply_clearance(game: Node3D) -> Dictionary:
	if game == null:
		return {}
	C.ensure_roads_built()
	_load_village_heightmap()
	var rects := _exit_rects()
	var hidden_trees := 0
	var hidden_veg := 0
	var reseated_veg := 0
	var disabled_trunks := 0
	var hidden_tree_pts: Array[Vector2] = []

	# 1. Clear village vegetation & tree MultiMesh instances encroaching on highway connectors,
	#    and re-seat/remove instances left floating on carved highway cut embankments (<= 62 m).
	var tree_r := float(edits.get("tree_clear_radius_m", 7.6))
	var veg_r := float(edits.get("veg_clear_radius_m", 5.8))
	var det_r := float(edits.get("detail_clear_radius_m", 6.2))
	var layers := [
		["TreeLayer", tree_r, true, ""],
		["TerrainDetails", tree_r, true, "Grove_"],
		["GrassLayer", veg_r, false, ""],
		["GroundcoverLayer", veg_r, false, ""],
		["DetailLayer", det_r, false, ""],
		["NaturalGrassLayer", veg_r, false, ""],
		["RiverbankLayer", veg_r, false, ""],
		["FarmlandLayer", veg_r, false, ""],
	]
	for spec in layers:
		var layer := game.get_node_or_null(String(spec[0]))
		if layer == null:
			continue
		var clear_r: float = float(spec[1])
		var is_tree: bool = bool(spec[2])
		var prefix: String = String(spec[3])
		for ch in layer.get_children():
			if not (ch is MultiMeshInstance3D):
				continue
			if not prefix.is_empty() and not String(ch.name).begins_with(prefix):
				continue
			var mmi := ch as MultiMeshInstance3D
			var mm := mmi.multimesh
			if mm == null or mm.instance_count <= 0:
				continue
			var gt := mmi.global_transform
			var local_aabb := mm.custom_aabb if mm.custom_aabb.size != Vector3.ZERO else mmi.get_aabb()
			var has_aabb := local_aabb.size != Vector3.ZERO
			var wa := gt * local_aabb
			var box2 := Rect2(wa.position.x - 2.0, wa.position.z - 2.0, wa.size.x + 4.0, wa.size.z + 4.0)
			var touches := not has_aabb
			if has_aabb:
				for r in rects:
					if box2.intersects(r):
						touches = true
						break
			var scan_hill := _vhm_ready and ((not has_aabb) or wa.end.y > 2.0)
			if not touches and not scan_hill:
				continue
			var inv_gt := gt.affine_inverse()
			var stride := 12 + (4 if mm.use_colors else 0) + (4 if mm.use_custom_data else 0)
			var raw_buf := mm.buffer
			var use_buf := raw_buf.size() >= mm.instance_count * stride
			var buf := raw_buf.duplicate() if use_buf else PackedFloat32Array()
			var dirty_idx: Array[int] = []
			var dirty_xf: Array[Transform3D] = []
			var new_aabb := local_aabb
			var expand_aabb := has_aabb
			for j in mm.instance_count:
				var xf := Transform3D.IDENTITY
				if use_buf:
					var off := j * stride
					var bx := Vector3(buf[off], buf[off + 4], buf[off + 8])
					if bx.length_squared() < 0.0001:
						continue
					xf = Transform3D(
						Basis(bx, Vector3(buf[off + 1], buf[off + 5], buf[off + 9]), Vector3(buf[off + 2], buf[off + 6], buf[off + 10])),
						Vector3(buf[off + 3], buf[off + 7], buf[off + 11])
					)
				else:
					xf = mm.get_instance_transform(j)
					if xf.basis.x.length_squared() < 0.0001:
						continue
				var wp := gt * xf.origin
				var in_exit := touches and _near_exit(wp.x, wp.z)
				var rd := C.nearest_road(wp.x, wp.z).x if in_exit else 999.0
				if in_exit and rd < clear_r:
					var zero_xf := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(xf.origin.x, -50.0, xf.origin.z))
					if use_buf:
						var zoff := j * stride
						buf[zoff] = 0.0; buf[zoff + 1] = 0.0; buf[zoff + 2] = 0.0; buf[zoff + 3] = zero_xf.origin.x
						buf[zoff + 4] = 0.0; buf[zoff + 5] = 0.0; buf[zoff + 6] = 0.0; buf[zoff + 7] = zero_xf.origin.y
						buf[zoff + 8] = 0.0; buf[zoff + 9] = 0.0; buf[zoff + 10] = 0.0; buf[zoff + 11] = zero_xf.origin.z
					dirty_idx.append(j)
					dirty_xf.append(zero_xf)
					if is_tree:
						hidden_trees += 1
						hidden_tree_pts.append(Vector2(wp.x, wp.z))
					else:
						hidden_veg += 1
				elif _vhm_ready and ((in_exit and rd < 62.0) or wp.y > 2.2):
					var gnd_y := _village_ground_y(wp.x, wp.z)
					if not in_exit and gnd_y <= 2.0:
						continue
					var gap := wp.y - gnd_y
					if gap > 0.12:
						if is_tree and in_exit and gap > 2.0:
							# Hide trees stranded high on steep road cut walls so they don't float or clip cliff edges.
							var hide_xf := Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(xf.origin.x, -50.0, xf.origin.z))
							if use_buf:
								var hoff := j * stride
								buf[hoff] = 0.0; buf[hoff + 1] = 0.0; buf[hoff + 2] = 0.0
								buf[hoff + 4] = 0.0; buf[hoff + 5] = 0.0; buf[hoff + 6] = 0.0; buf[hoff + 7] = -50.0
								buf[hoff + 8] = 0.0; buf[hoff + 9] = 0.0; buf[hoff + 10] = 0.0
							dirty_idx.append(j)
							dirty_xf.append(hide_xf)
							hidden_trees += 1
							hidden_tree_pts.append(Vector2(wp.x, wp.z))
						else:
							# Snap floating grass, groundcover, stones & hillside trees firmly onto ground.
							var sink := 0.22 if is_tree else 0.08
							var target_wp := Vector3(wp.x, gnd_y - sink, wp.z)
							var new_origin := inv_gt * target_wp
							var snap_xf := Transform3D(xf.basis, new_origin)
							if use_buf:
								var soff := j * stride
								buf[soff + 3] = new_origin.x
								buf[soff + 7] = new_origin.y
								buf[soff + 11] = new_origin.z
							dirty_idx.append(j)
							dirty_xf.append(snap_xf)
							if expand_aabb:
								new_aabb = new_aabb.expand(new_origin)
							reseated_veg += 1
			if not dirty_idx.is_empty():
				var local_mm := mm.duplicate() as MultiMesh
				if use_buf:
					local_mm.buffer = buf
				for k in dirty_idx.size():
					local_mm.set_instance_transform(dirty_idx[k], dirty_xf[k])
				if expand_aabb and new_aabb != local_aabb:
					local_mm.custom_aabb = new_aabb.grow(0.5)
				mmi.multimesh = local_mm

	# 2. Disable matching TrunkSector_* StaticBody3D colliders so vehicles never hit invisible tree trunks!
	var stack: Array[Node] = [game]
	while not stack.is_empty():
		var cur: Node = stack.pop_back()
		if cur is StaticBody3D and String(cur.name).begins_with("TrunkSector"):
			var body := cur as StaticBody3D
			var bgt := body.global_transform
			for col in body.get_children():
				if col is CollisionShape3D:
					var cs := col as CollisionShape3D
					if cs.disabled:
						continue
					var wp := bgt * cs.position
					var hit_hidden := false
					if _near_exit(wp.x, wp.z):
						if C.nearest_road(wp.x, wp.z).x < tree_r:
							hit_hidden = true
						else:
							var wp2 := Vector2(wp.x, wp.z)
							for hp: Vector2 in hidden_tree_pts:
								if hp.distance_squared_to(wp2) < 4.0:
									hit_hidden = true
									break
					if hit_hidden:
						cs.disabled = true
						disabled_trunks += 1
		elif cur.name != "World10KmRoot" and cur.name != "VillageHighwayConnectors" and cur.name != "BoatFleet":
			for c in cur.get_children():
				stack.append(c)

	return {"hidden_trees": hidden_trees, "hidden_veg": hidden_veg, "reseated_veg": reseated_veg, "disabled_trunks": disabled_trunks}
