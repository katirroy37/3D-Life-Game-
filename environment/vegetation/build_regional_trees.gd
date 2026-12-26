extends SceneTree
## Generates 8 mobile-optimized single-surface Indian regional tree species (LOD0 & LOD1)
## using the project's unified tree shader (`tree_unified.gdshader`, UV.x=0 bark, UV.x=1 foliage).
## ZERO Oak Trees. Reuses existing shared shader -> zero extra textures, ~15 KB per mesh.
## Run: Godot --headless --path "c:\3d game\tg-plan" --script res://environment/vegetation/build_regional_trees.gd

const OUT_DIR := "res://environment/assets/p1/trees/"
const UNIFIED_SHADER := "res://environment/assets/p1/tree_unified.gdshader"

var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	call_deferred("_build_all")

func _make_mat(tip_sway: float, sway_amp: float, flutter: float, warm: Color, cool: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(UNIFIED_SHADER)
	m.set_shader_parameter("tip_sway", tip_sway)
	m.set_shader_parameter("sway_start_y", 2.0)
	m.set_shader_parameter("sway_top_y", 11.0)
	m.set_shader_parameter("sway_amp", sway_amp)
	m.set_shader_parameter("flutter_amp", flutter)
	m.set_shader_parameter("sway_speed", 1.32)
	m.set_shader_parameter("hue_shift_amt", 0.14)
	m.set_shader_parameter("warm_tint", warm)
	m.set_shader_parameter("cool_tint", cool)
	return m

func _save_mat(mat: Material, fname: String) -> Material:
	var path := OUT_DIR + fname
	var err := ResourceSaver.save(mat, path)
	assert(err == OK, "Failed to save " + path)
	return load(path)

func _emit_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color, uv_x: float) -> void:
	var uv := Vector2(uv_x, 0.5)
	st.set_uv(uv); st.set_color(ca); st.set_normal(na); st.add_vertex(a)
	st.set_uv(uv); st.set_color(cb); st.set_normal(nb); st.add_vertex(b)
	st.set_uv(uv); st.set_color(cc); st.set_normal(nc); st.add_vertex(c)

func _add_tube(st: SurfaceTool, pts: Array[Vector3], radii: Array[float], sides: int, col_base: Color, col_tip: Color, jitter := 0.06, uv_x := 0.0) -> void:
	if pts.size() < 2:
		return
	var rings: Array[PackedVector3Array] = []
	var norms: Array[PackedVector3Array] = []
	var cols: Array[Color] = []
	var prev_up := Vector3.UP
	for i in pts.size():
		var t := float(i) / float(pts.size() - 1)
		var tangent := (pts[1] - pts[0]).normalized() if i == 0 else ((pts[i] - pts[i - 1]).normalized() if i == pts.size() - 1 else (pts[i + 1] - pts[i - 1]).normalized())
		if tangent.length_squared() < 1e-6:
			tangent = Vector3.UP
		if absf(tangent.dot(prev_up)) > 0.96:
			prev_up = Vector3.RIGHT
		var side := tangent.cross(prev_up).normalized()
		var up := side.cross(tangent).normalized()
		prev_up = up
		var ring := PackedVector3Array()
		var nring := PackedVector3Array()
		var r: float = radii[i]
		for s in sides:
			var ang := TAU * float(s) / float(sides)
			var dir := side * cos(ang) + up * sin(ang)
			var mod := 1.0 + rng.randf_range(-jitter, jitter)
			ring.append(pts[i] + dir * (r * mod))
			nring.append(dir)
		rings.append(ring)
		norms.append(nring)
		var c := col_base.lerp(col_tip, t)
		c.a = 0.0
		cols.append(c)
	for i in range(rings.size() - 1):
		for s in sides:
			var s2 := (s + 1) % sides
			_emit_tri(st, rings[i][s], rings[i + 1][s], rings[i + 1][s2], norms[i][s], norms[i + 1][s], norms[i + 1][s2], cols[i], cols[i + 1], cols[i + 1], uv_x)
			_emit_tri(st, rings[i][s], rings[i + 1][s2], rings[i][s2], norms[i][s], norms[i + 1][s2], norms[i][s2], cols[i], cols[i + 1], cols[i], uv_x)

func _add_cone_tier(st: SurfaceTool, center: Vector3, radius: float, height: float, droop: float, segs: int, col_dark: Color, col_mid: Color, col_lit: Color, wind_rim := 0.72) -> void:
	var apex := center + Vector3(0.0, height, 0.0)
	var bot_c := center + Vector3(0.0, -droop * 0.35, 0.0)
	var rim := PackedVector3Array()
	var nrim := PackedVector3Array()
	var ph := rng.randf() * TAU
	for i in segs:
		var a := TAU * float(i) / float(segs)
		var lobe := 0.84 + 0.22 * sin(a * 3.0 + ph) + 0.12 * cos(a * 5.0 - ph)
		var r := radius * lobe
		var p := center + Vector3(cos(a) * r, -droop * (0.7 + 0.3 * lobe), sin(a) * r)
		rim.append(p)
		nrim.append(Vector3(cos(a) * 0.72, 0.68, sin(a) * 0.72).normalized())
	var c_top := col_lit; c_top.a = wind_rim * 0.65
	var c_rim := col_mid; c_rim.a = wind_rim
	var c_bot := col_dark; c_bot.a = wind_rim * 0.25
	for i in segs:
		var j := (i + 1) % segs
		_emit_tri(st, apex, rim[i], rim[j], Vector3.UP, nrim[i], nrim[j], c_top, c_rim, c_rim, 1.0)
		_emit_tri(st, bot_c, rim[j], rim[i], Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, c_bot, c_bot, c_bot, 1.0)

func _add_blob(st: SurfaceTool, center: Vector3, rx: float, ry: float, rz: float, col_dark: Color, col_mid: Color, col_lit: Color, segs: int, wind := 0.78) -> void:
	var ph1 := rng.randf() * TAU
	var ph2 := rng.randf() * TAU
	var r_low := PackedVector3Array()
	var r_mid := PackedVector3Array()
	var r_hi := PackedVector3Array()
	for i in segs:
		var a := TAU * float(i) / float(segs)
		var lobe := 0.82 + 0.20 * sin(a * 3.0 + ph1) + 0.12 * cos(a * 5.0 + ph2)
		r_low.append(center + Vector3(cos(a) * rx * 0.84 * lobe, -ry * 0.42, sin(a) * rz * 0.84 * lobe))
		r_mid.append(center + Vector3(cos(a) * rx * 1.05 * lobe, ry * 0.08, sin(a) * rz * 1.05 * lobe))
		r_hi.append(center + Vector3(cos(a) * rx * 0.68 * lobe, ry * 0.58, sin(a) * rz * 0.68 * lobe))
	var bot := center + Vector3(0.0, -ry * 0.75, 0.0)
	var top := center + Vector3(0.0, ry * 0.96, 0.0)
	var c0 := col_dark; c0.a = wind * 0.25
	var c1 := col_dark.lerp(col_mid, 0.45); c1.a = wind * 0.55
	var c2 := col_mid; c2.a = wind * 0.85
	var c3 := col_mid.lerp(col_lit, 0.65); c3.a = wind
	var c4 := col_lit; c4.a = wind
	for i in segs:
		var j := (i + 1) % segs
		var n_l := (r_low[i] - center).normalized()
		var n_m := (r_mid[i] - center).normalized()
		var n_h := (r_hi[i] - center).normalized()
		_emit_tri(st, bot, r_low[j], r_low[i], Vector3.DOWN, n_l, n_l, c0, c1, c1, 1.0)
		_emit_tri(st, r_low[i], r_low[j], r_mid[j], n_l, n_l, n_m, c1, c1, c2, 1.0)
		_emit_tri(st, r_low[i], r_mid[j], r_mid[i], n_l, n_m, n_m, c1, c2, c2, 1.0)
		_emit_tri(st, r_mid[i], r_mid[j], r_hi[j], n_m, n_m, n_h, c2, c2, c3, 1.0)
		_emit_tri(st, r_mid[i], r_hi[j], r_hi[i], n_m, n_h, n_h, c2, c3, c3, 1.0)
		_emit_tri(st, r_hi[i], r_hi[j], top, n_h, n_h, Vector3.UP, c3, c3, c4, 1.0)

func _add_frond(st: SurfaceTool, hub: Vector3, yaw: float, pitch_up: float, length: float, width: float, droop: float, col_base: Color, col_tip: Color, segs: int, wind := 0.85) -> void:
	var dir_xz := Vector3(cos(yaw), 0.0, sin(yaw))
	var right := Vector3(-sin(yaw), 0.0, cos(yaw))
	var prev_l := hub
	var prev_c := hub
	var prev_r := hub
	var prev_col := col_base; prev_col.a = wind * 0.2
	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		var horiz := length * t
		var y_off := sin(t * PI * 0.62) * length * pitch_up - (t * t) * droop
		var w := width * sin(clampf(t * 0.85 + 0.14, 0.0, 1.0) * PI)
		var c_pos := hub + dir_xz * horiz + Vector3(0.0, y_off, 0.0)
		var l_pos := c_pos - right * (w * 0.5) - Vector3(0.0, w * 0.18, 0.0)
		var r_pos := c_pos + right * (w * 0.5) - Vector3(0.0, w * 0.18, 0.0)
		var col := col_base.lerp(col_tip, t); col.a = lerpf(wind * 0.2, wind, t * t)
		var nl := (Vector3.UP * 0.85 - right * 0.35).normalized()
		var nr := (Vector3.UP * 0.85 + right * 0.35).normalized()
		if i == 1:
			_emit_tri(st, hub, l_pos, c_pos, nl, nl, Vector3.UP, prev_col, col, col, 1.0)
			_emit_tri(st, hub, c_pos, r_pos, nr, Vector3.UP, nr, prev_col, col, col, 1.0)
		else:
			_emit_tri(st, prev_l, l_pos, c_pos, nl, nl, Vector3.UP, prev_col, col, col, 1.0)
			_emit_tri(st, prev_l, c_pos, prev_c, nl, Vector3.UP, Vector3.UP, prev_col, col, prev_col, 1.0)
			_emit_tri(st, prev_c, c_pos, r_pos, Vector3.UP, Vector3.UP, nr, prev_col, col, col, 1.0)
			_emit_tri(st, prev_c, r_pos, prev_r, Vector3.UP, nr, nr, prev_col, col, prev_col, 1.0)
		prev_l = l_pos; prev_c = c_pos; prev_r = r_pos; prev_col = col

func _save_tree(st: SurfaceTool, mat: Material, fname: String) -> void:
	var arr := st.commit_to_arrays()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	mesh.surface_set_material(0, mat)
	var path := OUT_DIR + fname
	var err := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	assert(err == OK, "Failed to save " + path)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	print("Saved %-24s tris=%4d" % [fname, verts.size() / 3])

func _build_pine(lod0: bool, mat: Material) -> void:
	rng.seed = 9101
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_tube(st, [Vector3(0, -0.35, 0), Vector3(0.04, 4.2, -0.02), Vector3(0, 9.8, 0)], [0.34, 0.22, 0.06], 6 if lod0 else 4, Color("4a2e1e"), Color("5c3a25"))
	var tiers := 6 if lod0 else 4
	var segs := 8 if lod0 else 5
	for i in tiers:
		var t := float(i) / float(tiers - 1)
		var y := lerpf(3.2, 9.5, t)
		var rad := lerpf(2.85, 0.65, t * 0.92)
		var h := lerpf(2.2, 1.65, t)
		_add_cone_tier(st, Vector3(0, y, 0), rad, h, 0.42, segs, Color("102617"), Color("1c3d22"), Color("2f5932"), 0.55)
	_save_tree(st, mat, "pine_a_%s_p1.res" % ("lod0" if lod0 else "lod1"))

func _build_deodar(lod0: bool, mat: Material) -> void:
	rng.seed = 9201
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_tube(st, [Vector3(0, -0.4, 0), Vector3(0.05, 5.2, 0.04), Vector3(0, 12.6, 0)], [0.46, 0.28, 0.07], 6 if lod0 else 4, Color("3c2f26"), Color("4d3f34"))
	var tiers := 7 if lod0 else 4
	var segs := 9 if lod0 else 5
	for i in tiers:
		var t := float(i) / float(tiers - 1)
		var y := lerpf(2.8, 11.8, t)
		var rad := lerpf(3.85, 0.72, pow(t, 0.85))
		var h := lerpf(2.3, 1.85, t)
		_add_cone_tier(st, Vector3(0, y, 0), rad, h, 0.75, segs, Color("132824"), Color("21443c"), Color("386459"), 0.58)
	_save_tree(st, mat, "deodar_a_%s_p1.res" % ("lod0" if lod0 else "lod1"))

func _build_acacia(lod0: bool, mat: Material) -> void:
	rng.seed = 9301
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fork := Vector3(0.18, 2.35, -0.10)
	_add_tube(st, [Vector3(0, -0.35, 0), Vector3(0.08, 1.1, -0.05), fork], [0.28, 0.21, 0.16], 6 if lod0 else 4, Color("3d3126"), Color("4e4033"))
	var br_n := 5 if lod0 else 3
	var segs := 7 if lod0 else 5
	for b in br_n:
		var ang := TAU * float(b) / float(br_n) + rng.randf_range(-0.25, 0.25)
		var reach := rng.randf_range(2.2, 3.2)
		var mid := fork + Vector3(cos(ang) * reach * 0.55, 1.15, sin(ang) * reach * 0.55)
		var tip := fork + Vector3(cos(ang) * reach, rng.randf_range(1.9, 2.5), sin(ang) * reach)
		_add_tube(st, [fork, mid, tip], [0.12, 0.08, 0.04], 4, Color("4e4033"), Color("5a4b3c"))
		# Iconic flat-topped umbrella desert acacia crown!
		_add_blob(st, tip + Vector3(0, 0.35, 0), rng.randf_range(1.6, 2.2), rng.randf_range(0.55, 0.78), rng.randf_range(1.5, 2.1), Color("2f3b1e"), Color("4a572c"), Color("67733a"), segs, 0.75)
	_add_blob(st, fork + Vector3(0, 2.65, 0), 2.3, 0.72, 2.2, Color("2f3b1e"), Color("4a572c"), Color("67733a"), segs, 0.80)
	_save_tree(st, mat, "acacia_a_%s_p1.res" % ("lod0" if lod0 else "lod1"))

func _build_date_palm(lod0: bool, mat: Material) -> void:
	rng.seed = 9401
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = [Vector3(0, -0.35, 0), Vector3(0.25, 2.2, 0.12), Vector3(0.55, 4.8, 0.22), Vector3(0.75, 7.2, 0.25)]
	var rads: Array[float] = [0.36, 0.30, 0.28, 0.26]
	_add_tube(st, pts, rads, 6 if lod0 else 4, Color("5a4430"), Color("6e553d"), 0.10)
	var hub := pts[-1]
	var fronds := 13 if lod0 else 7
	for i in fronds:
		var yaw := TAU * float(i) / float(fronds) + rng.randf_range(-0.15, 0.15)
		var upper := (i % 2 == 0)
		_add_frond(st, hub, yaw, 0.58 if upper else 0.32, rng.randf_range(2.4, 3.1), 0.72, 1.35 if upper else 1.85, Color("2e4727"), Color("556e3d"), 4 if lod0 else 2, 0.82)
	_save_tree(st, mat, "date_palm_a_%s_p1.res" % ("lod0" if lod0 else "lod1"))

func _build_banana(lod0: bool, mat: Material) -> void:
	rng.seed = 9501
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var stems := 3 if lod0 else 2
	for s in stems:
		var ang := TAU * float(s) / float(stems)
		var base := Vector3(cos(ang) * 0.42, -0.15, sin(ang) * 0.42)
		var h := rng.randf_range(2.3, 3.1)
		var top := base + Vector3(cos(ang) * 0.25, h, sin(ang) * 0.25)
		_add_tube(st, [base, base.lerp(top, 0.5), top], [0.16, 0.13, 0.09], 5 if lod0 else 4, Color("3c5922"), Color("587a2c"), 0.04)
		var leaves := 6 if lod0 else 4
		for l in leaves:
			var yaw := TAU * float(l) / float(leaves) + float(s) * 0.8
			_add_frond(st, top, yaw, 0.52, rng.randf_range(1.65, 2.25), 0.68, 1.05, Color("2e6619"), Color("68a328"), 4 if lod0 else 2, 0.90)
	_save_tree(st, mat, "banana_a_%s_p1.res" % ("lod0" if lod0 else "lod1"))

func _build_teak(lod0: bool, mat: Material) -> void:
	rng.seed = 9601
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fork := Vector3(0.06, 4.5, -0.04)
	_add_tube(st, [Vector3(0, -0.4, 0), Vector3(0.03, 2.2, -0.02), fork, Vector3(0.0, 7.6, 0.0)], [0.38, 0.30, 0.22, 0.11], 6 if lod0 else 4, Color("4c3f30"), Color("635442"))
	var segs := 8 if lod0 else 5
	for i in (5 if lod0 else 3):
		var ang := TAU * float(i) / float(5 if lod0 else 3) + rng.randf_range(-0.2, 0.2)
		var y := rng.randf_range(5.8, 8.2)
		var rad := rng.randf_range(1.5, 2.3)
		var p := Vector3(cos(ang) * rad, y, sin(ang) * rad)
		_add_tube(st, [fork, p], [0.14, 0.06], 4, Color("5a4b3a"), Color("665745"))
		_add_blob(st, p + Vector3(0, 0.7, 0), rng.randf_range(1.7, 2.3), rng.randf_range(1.5, 2.0), rng.randf_range(1.7, 2.2), Color("1b3b14"), Color("315c1e"), Color("4f7b29"), segs, 0.78)
	_add_blob(st, Vector3(0, 9.6, 0), 2.5, 2.1, 2.4, Color("1b3b14"), Color("315c1e"), Color("4f7b29"), segs, 0.85)
	_save_tree(st, mat, "teak_a_%s_p1.res" % ("lod0" if lod0 else "lod1"))

func _build_peepal(lod0: bool, mat: Material) -> void:
	rng.seed = 9701
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fork := Vector3(0.0, 2.8, 0.0)
	_add_tube(st, [Vector3(0, -0.4, 0), Vector3(0.08, 1.4, -0.06), fork], [0.56, 0.42, 0.34], 7 if lod0 else 4, Color("64594d"), Color("786d5f"), 0.12)
	var segs := 8 if lod0 else 5
	for i in (5 if lod0 else 3):
		var ang := TAU * float(i) / float(5 if lod0 else 3) + rng.randf_range(-0.25, 0.25)
		var reach := rng.randf_range(2.6, 3.6)
		var tip := fork + Vector3(cos(ang) * reach, rng.randf_range(2.4, 3.5), sin(ang) * reach)
		_add_tube(st, [fork, fork.lerp(tip, 0.5) + Vector3(0, 0.4, 0), tip], [0.22, 0.14, 0.07], 4, Color("706558"), Color("7e7366"))
		_add_blob(st, tip + Vector3(0, 0.8, 0), rng.randf_range(2.1, 2.7), rng.randf_range(1.6, 2.1), rng.randf_range(2.0, 2.6), Color("244a16"), Color("3d7320"), Color("63992e"), segs, 0.84)
	_add_blob(st, fork + Vector3(0, 4.4, 0), 3.0, 2.2, 2.9, Color("244a16"), Color("3d7320"), Color("63992e"), segs, 0.88)
	_save_tree(st, mat, "peepal_a_%s_p1.res" % ("lod0" if lod0 else "lod1"))

func _build_casuarina(lod0: bool, mat: Material) -> void:
	rng.seed = 9801
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_tube(st, [Vector3(0, -0.35, 0), Vector3(0.18, 4.6, 0.10), Vector3(0.32, 10.4, 0.16)], [0.24, 0.16, 0.05], 5 if lod0 else 4, Color("51463a"), Color("615447"))
	var tiers := 6 if lod0 else 4
	var segs := 7 if lod0 else 5
	for i in tiers:
		var t := float(i) / float(tiers - 1)
		var y := lerpf(3.4, 10.0, t)
		var rad := lerpf(1.75, 0.58, t * 0.85)
		_add_cone_tier(st, Vector3(0.2 * t, y, 0.1 * t), rad, 1.95, 0.55, segs, Color("1c3824"), Color("2f5737"), Color("48734d"), 0.88)
	_save_tree(st, mat, "casuarina_a_%s_p1.res" % ("lod0" if lod0 else "lod1"))

func _build_all() -> void:
	var mat_pine := _save_mat(_make_mat(0.06, 0.07, 0.025, Color(0.96, 1.02, 0.90), Color(0.76, 0.90, 0.88)), "mat_tree_pine_a.tres")
	var mat_deodar := _save_mat(_make_mat(0.05, 0.065, 0.022, Color(0.92, 1.00, 0.95), Color(0.74, 0.88, 0.92)), "mat_tree_deodar_a.tres")
	var mat_acacia := _save_mat(_make_mat(0.02, 0.08, 0.032, Color(1.08, 1.02, 0.82), Color(0.88, 0.90, 0.78)), "mat_tree_acacia_a.tres")
	var mat_date := _save_mat(_make_mat(0.14, 0.11, 0.035, Color(1.04, 1.00, 0.84), Color(0.82, 0.92, 0.84)), "mat_tree_date_palm_a.tres")
	var mat_banana := _save_mat(_make_mat(0.08, 0.12, 0.040, Color(1.06, 1.04, 0.84), Color(0.84, 0.96, 0.82)), "mat_tree_banana_a.tres")
	var mat_teak := _save_mat(_make_mat(0.02, 0.085, 0.028, Color(1.04, 1.00, 0.86), Color(0.84, 0.93, 0.84)), "mat_tree_teak_a.tres")
	var mat_peepal := _save_mat(_make_mat(0.02, 0.095, 0.038, Color(1.06, 1.04, 0.86), Color(0.86, 0.95, 0.84)), "mat_tree_peepal_a.tres")
	var mat_casuarina := _save_mat(_make_mat(0.16, 0.12, 0.042, Color(1.00, 1.02, 0.88), Color(0.80, 0.92, 0.86)), "mat_tree_casuarina_a.tres")

	for lod0: bool in [true, false]:
		_build_pine(lod0, mat_pine)
		_build_deodar(lod0, mat_deodar)
		_build_acacia(lod0, mat_acacia)
		_build_date_palm(lod0, mat_date)
		_build_banana(lod0, mat_banana)
		_build_teak(lod0, mat_teak)
		_build_peepal(lod0, mat_peepal)
		_build_casuarina(lod0, mat_casuarina)
	print("ALL 8 REGIONAL INDIAN TREE SPECIES (16 LOD MESHES) GENERATED! ZERO OAK TREES.")
	quit(0)
