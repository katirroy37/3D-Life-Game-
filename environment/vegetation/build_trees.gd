extends SceneTree
## Generates procedural low-poly Indian tree meshes & shared ShaderMaterials under res://environment/vegetation/.
## Run: Godot --headless --path "c:\3d game\tg-plan" --script res://environment/vegetation/build_trees.gd

const OUT_MESH := "res://environment/vegetation/meshes/"
const OUT_MAT := "res://environment/vegetation/materials/"
const SHD_BARK := "res://environment/vegetation/shaders/bark.gdshader"
const SHD_FOLIAGE := "res://environment/vegetation/shaders/foliage_wind.gdshader"

var rng := RandomNumberGenerator.new()

func _initialize() -> void:
	build_all.call_deferred()

func make_bark_mat(tip_sway: float, sway_start: float, sway_top: float, grain_str: float, grain_scale: float, rough: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHD_BARK)
	m.set_shader_parameter("tip_sway", tip_sway)
	m.set_shader_parameter("sway_start_y", sway_start)
	m.set_shader_parameter("sway_top_y", sway_top)
	m.set_shader_parameter("grain_strength", grain_str)
	m.set_shader_parameter("grain_scale", grain_scale)
	m.set_shader_parameter("roughness_val", rough)
	return m

func make_foliage_mat(sway_amp: float, flutter_amp: float, sway_speed: float, warm: Color, cool: Color, hue_shift: float = 0.13) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHD_FOLIAGE)
	m.set_shader_parameter("sway_amp", sway_amp)
	m.set_shader_parameter("flutter_amp", flutter_amp)
	m.set_shader_parameter("sway_speed", sway_speed)
	m.set_shader_parameter("warm_tint", Vector3(warm.r, warm.g, warm.b))
	m.set_shader_parameter("cool_tint", Vector3(cool.r, cool.g, cool.b))
	m.set_shader_parameter("hue_shift_amt", hue_shift)
	return m

func save_mat(mat: Material, file_name: String) -> Material:
	var path := OUT_MAT + file_name
	var err := ResourceSaver.save(mat, path)
	assert(err == OK, "Failed to save " + path)
	return load(path)

func commit_tree(st_bark: SurfaceTool, st_leaf: SurfaceTool, bark_mat: Material, leaf_mat: Material, file_name: String) -> void:
	var bark_arr := st_bark.commit_to_arrays()
	var leaf_arr := st_leaf.commit_to_arrays()
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, bark_arr)
	mesh.surface_set_material(0, bark_mat)
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, leaf_arr)
	mesh.surface_set_material(1, leaf_mat)
	var path := OUT_MESH + file_name
	var err := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	assert(err == OK, "Failed to save " + path)
	var tris := 0
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var idx = arr[Mesh.ARRAY_INDEX]
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		tris += (idx.size() if idx != null else verts.size()) / 3
	print("Saved %-22s tris=%4d aabb=%s" % [file_name, tris, str(mesh.get_aabb())])

func emit_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	st.set_color(ca)
	st.set_normal(na)
	st.add_vertex(a)
	st.set_color(cb)
	st.set_normal(nb)
	st.add_vertex(b)
	st.set_color(cc)
	st.set_normal(nc)
	st.add_vertex(c)

func add_tube(st: SurfaceTool, pts: Array[Vector3], radii: Array[float], sides: int, col_base: Color, col_tip: Color, jitter: float = 0.08, wind_start: float = 0.0, wind_end: float = 0.0, cap_top: bool = true) -> void:
	if pts.size() < 2:
		return
	var rings: Array[PackedVector3Array] = []
	var norms: Array[PackedVector3Array] = []
	var cols: Array[Color] = []
	var prev_up := Vector3.UP
	for i in pts.size():
		var t := float(i) / float(pts.size() - 1)
		var tangent: Vector3
		if i == 0:
			tangent = (pts[1] - pts[0]).normalized()
		elif i == pts.size() - 1:
			tangent = (pts[i] - pts[i - 1]).normalized()
		else:
			tangent = (pts[i + 1] - pts[i - 1]).normalized()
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
			if i == 0 and s % 2 == 0:
				mod += jitter * 1.4
			ring.append(pts[i] + dir * (r * mod))
			nring.append(dir)
		rings.append(ring)
		norms.append(nring)
		var c := col_base.lerp(col_tip, t)
		c.a = lerpf(wind_start, wind_end, t * t)
		cols.append(c)

	for i in range(rings.size() - 1):
		var r0 := rings[i]
		var r1 := rings[i + 1]
		var n0 := norms[i]
		var n1 := norms[i + 1]
		var c0 := cols[i]
		var c1 := cols[i + 1]
		for s in sides:
			var s2 := (s + 1) % sides
			emit_tri(st, r0[s], r1[s], r1[s2], n0[s], n1[s], n1[s2], c0, c1, c1)
			emit_tri(st, r0[s], r1[s2], r0[s2], n0[s], n1[s2], n0[s2], c0, c1, c0)

	if cap_top:
		var top_c := pts[-1] + (pts[-1] - pts[-2]).normalized() * radii[-1] * 0.65
		var top_col := col_tip
		top_col.a = wind_end
		var rn := rings[-1]
		var nn := norms[-1]
		for s in sides:
			var s2 := (s + 1) % sides
			emit_tri(st, rn[s], top_c, rn[s2], nn[s], Vector3.UP, nn[s2], cols[-1], top_col, cols[-1])

func add_root_flares(st: SurfaceTool, origin: Vector3, trunk_r: float, count: int, col_root: Color, col_trunk: Color) -> void:
	for i in count:
		var ang := TAU * float(i) / float(count) + rng.randf_range(-0.28, 0.28)
		var dir := Vector3(cos(ang), 0.0, sin(ang))
		var pts: Array[Vector3] = [
			origin + dir * (trunk_r * 1.85) + Vector3(0.0, -0.40, 0.0),
			origin + dir * (trunk_r * 1.15) + Vector3(0.0, 0.02, 0.0),
			origin + dir * (trunk_r * 0.42) + Vector3(0.0, 0.52, 0.0),
		]
		var rads: Array[float] = [trunk_r * 0.26, trunk_r * 0.36, trunk_r * 0.28]
		add_tube(st, pts, rads, 4, col_root, col_trunk, 0.12, 0.0, 0.0, false)

func add_leaf_spray(st: SurfaceTool, hub: Vector3, dir: Vector3, length: float, width: float, col_base: Color, col_tip: Color, wind_base: float, wind_tip: float) -> void:
	var fwd := dir.normalized()
	if fwd.length_squared() < 1e-5:
		fwd = Vector3.FORWARD
	var ref_up := Vector3.UP if absf(fwd.y) < 0.9 else Vector3.RIGHT
	var right := fwd.cross(ref_up).normalized()
	var up := right.cross(fwd).normalized()

	var mid := hub + fwd * (length * 0.52) + up * (length * 0.09)
	var tip := hub + fwd * length - up * (length * 0.12)
	var l := mid - right * (width * 0.5) + up * (width * 0.12)
	var r := mid + right * (width * 0.5) + up * (width * 0.12)

	var n := (up * 0.8 + fwd * 0.2).normalized()
	var cb := col_base; cb.a = wind_base
	var cm := col_base.lerp(col_tip, 0.55); cm.a = lerpf(wind_base, wind_tip, 0.55)
	var ct := col_tip; ct.a = wind_tip

	emit_tri(st, hub, l, mid, n, n, n, cb, cm, cm)
	emit_tri(st, hub, mid, r, n, n, n, cb, cm, cm)
	emit_tri(st, mid, l, tip, n, n, n, cm, cm, ct)
	emit_tri(st, mid, tip, r, n, n, n, cm, ct, cm)

func add_foliage_cluster(st: SurfaceTool, center: Vector3, rx: float, ry: float, rz: float, col_dark: Color, col_mid: Color, col_lit: Color, lod0: bool, wind_hub: float = 0.25, wind_rim: float = 0.82, spray_count: int = 6) -> void:
	var segs := 9 if lod0 else 6
	var ph1 := rng.randf() * TAU
	var ph2 := rng.randf() * TAU
	var tilt := Basis(Vector3(rng.randf_range(-0.28, 0.28), 0.0, rng.randf_range(-0.28, 0.28)).normalized(), rng.randf_range(0.08, 0.30)) if lod0 else Basis.IDENTITY

	var make_ring := func(lat_y: float, rad_scale: float, droop: float) -> PackedVector3Array:
		var pts := PackedVector3Array()
		for i in segs:
			var a := TAU * float(i) / float(segs) + (0.22 if lat_y > 0.0 else 0.0)
			var lobe := 0.76 + 0.28 * sin(a * 3.0 + ph1) + 0.16 * cos(a * 5.0 + ph2)
			var jitter := rng.randf_range(0.88, 1.14)
			var p := Vector3(cos(a) * rx * rad_scale * lobe * jitter, lat_y * ry - droop * (lobe - 0.75), sin(a) * rz * rad_scale * lobe * jitter)
			pts.append(center + tilt * p)
		return pts

	var bot_center := center + tilt * Vector3(0.0, -ry * 0.78, 0.0)
	var top_center := center + tilt * Vector3(rng.randf_range(-0.18, 0.18) * rx, ry * 0.98, rng.randf_range(-0.18, 0.18) * rz)
	var r_low: PackedVector3Array = make_ring.call(-0.46, 0.88, ry * 0.24)
	var r_mid: PackedVector3Array = make_ring.call(0.06, 1.06, ry * 0.14)
	var r_high: PackedVector3Array = make_ring.call(0.56, 0.74, ry * 0.06)

	var c_bot := col_dark; c_bot.a = wind_hub
	var c_low := col_dark.lerp(col_mid, 0.42); c_low.a = lerpf(wind_hub, wind_rim, 0.45)
	var c_mid := col_mid.lerp(col_lit, 0.28); c_mid.a = lerpf(wind_hub, wind_rim, 0.78)
	var c_high := col_mid.lerp(col_lit, 0.72); c_high.a = wind_rim
	var c_top := col_lit; c_top.a = wind_rim

	var norm_for := func(p: Vector3, bias_y: float, face_n: Vector3) -> Vector3:
		var radial := ((p - center).normalized() + Vector3.UP * bias_y).normalized()
		return face_n.lerp(radial, 0.30).normalized()

	var darken := 1.0 if lod0 else 0.72
	var emit_cluster_tri := func(p0: Vector3, p1: Vector3, p2: Vector3, col0: Color, col1: Color, col2: Color, by0: float, by1: float, by2: float) -> void:
		var fn := (p1 - p0).cross(p2 - p0).normalized()
		if fn.dot((p0 + p1 + p2) / 3.0 - center) < 0.0:
			fn = -fn
		emit_tri(st, p0, p1, p2, norm_for.call(p0, by0, fn), norm_for.call(p1, by1, fn), norm_for.call(p2, by2, fn),
			Color(col0.r * darken, col0.g * darken, col0.b * darken, col0.a),
			Color(col1.r * darken, col1.g * darken, col1.b * darken, col1.a),
			Color(col2.r * darken, col2.g * darken, col2.b * darken, col2.a))

	for i in segs:
		var j := (i + 1) % segs
		emit_cluster_tri.call(bot_center, r_low[j], r_low[i], c_bot, c_low, c_low, -0.5, -0.2, -0.2)
		emit_cluster_tri.call(r_low[i], r_low[j], r_mid[j], c_low, c_low, c_mid, 0.1, 0.1, 0.3)
		emit_cluster_tri.call(r_low[i], r_mid[j], r_mid[i], c_low, c_mid, c_mid, 0.1, 0.3, 0.3)
		emit_cluster_tri.call(r_mid[i], r_mid[j], r_high[j], c_mid, c_mid, c_high, 0.3, 0.3, 0.55)
		emit_cluster_tri.call(r_mid[i], r_high[j], r_high[i], c_mid, c_high, c_high, 0.3, 0.55, 0.55)
		emit_cluster_tri.call(r_high[i], r_high[j], top_center, c_high, c_high, c_top, 0.55, 0.55, 0.8)

	if lod0 and spray_count > 0:
		for k in spray_count:
			var a := TAU * float(k) / float(spray_count) + rng.randf_range(-0.25, 0.25)
			var elev := rng.randf_range(-0.38, 0.52)
			var dir := Vector3(cos(a), elev, sin(a)).normalized()
			var anchor := center + Vector3(dir.x * rx * 0.58, dir.y * ry * 0.55, dir.z * rz * 0.58)
			var sp_len := maxf(rx, rz) * rng.randf_range(0.55, 0.88)
			var sp_w := sp_len * rng.randf_range(0.50, 0.74)
			var col_b := col_mid if elev >= 0.0 else col_dark
			add_leaf_spray(st, anchor, dir, sp_len, sp_w, col_b, col_lit, wind_hub + 0.25, minf(1.0, wind_rim + 0.15))

func add_palm_frond(st: SurfaceTool, hub: Vector3, yaw: float, pitch_start: float, length: float, width: float, droop: float, col_base: Color, col_tip: Color, lod0: bool, wind_w: float) -> void:
	var segs := 5 if lod0 else 3
	var dir_xz := Vector3(cos(yaw), 0.0, sin(yaw))
	var right := Vector3(-sin(yaw), 0.0, cos(yaw))
	var prev_l := hub
	var prev_c := hub
	var prev_r := hub
	var prev_col := col_base
	prev_col.a = wind_w * 0.25

	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		var horiz := length * t
		var y_off := sin(t * PI * 0.58) * length * pitch_start - (t * t) * droop
		var w := width * sin(clampf(t * 0.88 + 0.12, 0.0, 1.0) * PI) * (1.0 - 0.35 * t)
		var v_fold := w * 0.26
		var c_pos := hub + dir_xz * horiz + Vector3(0.0, y_off, 0.0)
		var l_pos := c_pos - right * (w * 0.5) - Vector3(0.0, v_fold, 0.0)
		var r_pos := c_pos + right * (w * 0.5) - Vector3(0.0, v_fold, 0.0)

		var col := col_base.lerp(col_tip, t)
		col.a = lerpf(wind_w * 0.25, wind_w, t * t)

		var n_l := (Vector3.UP * 0.85 - right * 0.35).normalized()
		var n_r := (Vector3.UP * 0.85 + right * 0.35).normalized()
		if i == 1:
			emit_tri(st, hub, l_pos, c_pos, n_l, n_l, Vector3.UP, prev_col, col, col)
			emit_tri(st, hub, c_pos, r_pos, n_r, Vector3.UP, n_r, prev_col, col, col)
		elif i == segs:
			var tip_pos := c_pos + dir_xz * (length * 0.12) - Vector3(0.0, droop * 0.16, 0.0)
			emit_tri(st, prev_l, tip_pos, prev_c, n_l, Vector3.UP, Vector3.UP, prev_col, col, prev_col)
			emit_tri(st, prev_c, tip_pos, prev_r, Vector3.UP, Vector3.UP, n_r, prev_col, col, prev_col)
		else:
			emit_tri(st, prev_l, l_pos, c_pos, n_l, n_l, Vector3.UP, prev_col, col, col)
			emit_tri(st, prev_l, c_pos, prev_c, n_l, Vector3.UP, Vector3.UP, prev_col, col, prev_col)
			emit_tri(st, prev_c, c_pos, r_pos, Vector3.UP, Vector3.UP, n_r, prev_col, col, col)
			emit_tri(st, prev_c, r_pos, prev_r, Vector3.UP, n_r, n_r, prev_col, col, prev_col)
		prev_l = l_pos
		prev_c = c_pos
		prev_r = r_pos
		prev_col = col

func build_mango(variant: int, lod0: bool, bark_mat: Material, leaf_mat: Material) -> void:
	rng.seed = 8101 + variant * 73
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l := SurfaceTool.new(); st_l.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_root := Color("3b2c1d")
	var col_bark := Color("523d29")
	var col_twig := Color("5e4a34")
	var col_dark := Color("1a3512")
	var col_mid := Color("2e521b")
	var col_lit := Color("496c25") if variant == 0 else Color("416322")

	var sides_t := 7 if lod0 else 5
	var sides_b := 5 if lod0 else 4
	var trunk_r := 0.42 if variant == 0 else 0.38
	var fork := Vector3(rng.randf_range(-0.18, 0.18), 2.35 if variant == 0 else 2.65, rng.randf_range(-0.18, 0.18))
	add_root_flares(st_b, Vector3.ZERO, trunk_r, 5 if lod0 else 3, col_root, col_bark)
	add_tube(st_b, [Vector3(0, -0.38, 0), Vector3(0.05, 0.85, -0.04), fork], [trunk_r * 1.15, trunk_r * 0.86, trunk_r * 0.68], sides_t, col_root, col_bark, 0.09)

	var branch_count := 5 if variant == 0 else 4
	for b in branch_count:
		var ang := TAU * float(b) / float(branch_count) + rng.randf_range(-0.32, 0.32)
		var reach := rng.randf_range(2.2, 3.3)
		var h_gain := rng.randf_range(2.2, 3.4)
		var mid := fork + Vector3(cos(ang) * reach * 0.55, h_gain * 0.58, sin(ang) * reach * 0.55)
		var tip := fork + Vector3(cos(ang) * reach, h_gain, sin(ang) * reach)
		add_tube(st_b, [fork, mid, tip], [trunk_r * 0.44, trunk_r * 0.25, trunk_r * 0.10], sides_b, col_bark, col_twig, 0.07)

		var sub_clusters := 2 if lod0 else 1
		for sc in sub_clusters:
			var offset := Vector3(rng.randf_range(-0.95, 0.95), rng.randf_range(-0.2, 0.85), rng.randf_range(-0.95, 0.95)) if sc > 0 else Vector3.ZERO
			var cpos := tip + offset
			var rx := rng.randf_range(1.85, 2.55)
			var ry := rng.randf_range(1.45, 2.05)
			var rz := rng.randf_range(1.80, 2.50)
			add_foliage_cluster(st_l, cpos, rx, ry, rz, col_dark, col_mid, col_lit, lod0, 0.20, 0.78, 5 if lod0 else 0)

	var crown_tops := 4 if lod0 else 2
	for ct in crown_tops:
		var a := TAU * float(ct) / float(crown_tops) + rng.randf()
		var rad := 1.35 if ct < 3 else 0.35
		var y_off := rng.randf_range(3.6, 4.9) if ct < 3 else 5.2
		var cpos := fork + Vector3(cos(a) * rad, y_off, sin(a) * rad)
		add_foliage_cluster(st_l, cpos, rng.randf_range(2.05, 2.7), rng.randf_range(1.75, 2.25), rng.randf_range(1.95, 2.55), col_dark, col_mid, col_lit, lod0, 0.28, 0.88, 6 if lod0 else 0)

	var suffix := "lod0" if lod0 else "lod1"
	var vname := "a" if variant == 0 else "b"
	commit_tree(st_b, st_l, bark_mat, leaf_mat, "mango_%s_%s.res" % [vname, suffix])

func build_neem(variant: int, lod0: bool, bark_mat: Material, leaf_mat: Material) -> void:
	rng.seed = 8201 + variant * 89
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l := SurfaceTool.new(); st_l.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_root := Color("42362a")
	var col_bark := Color("5b4d3e")
	var col_twig := Color("655848")
	var col_dark := Color("223b18")
	var col_mid := Color("385625")
	var col_lit := Color("526d30") if variant == 0 else Color("4b662d")

	var trunk_r := 0.36
	var lean_x := rng.randf_range(-0.35, 0.35)
	var lean_z := rng.randf_range(-0.35, 0.35)
	var fork := Vector3(lean_x, 3.2 if variant == 0 else 3.6, lean_z)
	add_root_flares(st_b, Vector3.ZERO, trunk_r, 4 if lod0 else 3, col_root, col_bark)
	add_tube(st_b, [Vector3(0, -0.35, 0), Vector3(lean_x * 0.4, 1.5, lean_z * 0.4), fork], [trunk_r * 1.12, trunk_r * 0.78, trunk_r * 0.56], 6 if lod0 else 4, col_root, col_bark, 0.08)

	var tiers := [
		[0.0, 2.3, 2.5, 1.5],
		[0.8, 2.8, 4.1, 1.4],
		[1.5, 1.7, 5.4, 1.25],
	]
	for t_idx in tiers.size():
		var br_n := 3 if (t_idx < 2 or not lod0) else 2
		for b in br_n:
			var ang := TAU * float(b) / float(br_n) + float(t_idx) * 0.95 + rng.randf_range(-0.25, 0.25)
			var reach: float = tiers[t_idx][1] * rng.randf_range(0.85, 1.18)
			var h_up: float = tiers[t_idx][2] + rng.randf_range(-0.3, 0.4)
			var base := fork + Vector3(0.0, float(t_idx) * 0.95, 0.0)
			if t_idx > 0:
				add_tube(st_b, [fork, base], [trunk_r * 0.42, trunk_r * 0.30], 4, col_bark, col_bark, 0.05)
			var tip := base + Vector3(cos(ang) * reach, h_up - float(t_idx) * 0.75, sin(ang) * reach)
			add_tube(st_b, [base, base.lerp(tip, 0.55) + Vector3(0, 0.2, 0), tip], [trunk_r * 0.34, trunk_r * 0.18, trunk_r * 0.08], 4, col_bark, col_twig, 0.06)
			var sz: float = tiers[t_idx][3]
			add_foliage_cluster(st_l, tip, sz * rng.randf_range(1.1, 1.48), sz * rng.randf_range(0.88, 1.22), sz * rng.randf_range(1.1, 1.42), col_dark, col_mid, col_lit, lod0, 0.25, 0.92, 6 if lod0 else 0)
			if lod0 and t_idx < 2:
				var sub_p := tip + Vector3(cos(ang + 0.55) * 1.1, rng.randf_range(0.35, 0.85), sin(ang + 0.55) * 1.1)
				add_foliage_cluster(st_l, sub_p, sz * 0.95, sz * 0.85, sz * 0.95, col_dark, col_mid, col_lit, lod0, 0.28, 0.95, 4)

	var suffix := "lod0" if lod0 else "lod1"
	var vname := "a" if variant == 0 else "b"
	commit_tree(st_b, st_l, bark_mat, leaf_mat, "neem_%s_%s.res" % [vname, suffix])

func build_banyan(lod0: bool, bark_mat: Material, leaf_mat: Material) -> void:
	rng.seed = 8301
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l := SurfaceTool.new(); st_l.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_root := Color("433324")
	var col_bark := Color("624e3a")
	var col_aerial := Color("6d5944")
	var col_dark := Color("173110")
	var col_mid := Color("284819")
	var col_lit := Color("3f6022")

	var trunk_r := 0.85
	add_root_flares(st_b, Vector3.ZERO, trunk_r * 1.15, 7 if lod0 else 4, col_root, col_bark)
	var hub := Vector3(0.0, 2.3, 0.0)
	add_tube(st_b, [Vector3(0, -0.4, 0), Vector3(0.1, 1.1, -0.08), hub], [trunk_r * 1.25, trunk_r * 0.92, trunk_r * 0.78], 8 if lod0 else 5, col_root, col_bark, 0.14)

	var bough_n := 5
	for i in bough_n:
		var ang := TAU * float(i) / float(bough_n) + rng.randf_range(-0.22, 0.22)
		var len_h := rng.randf_range(4.4, 5.8)
		var b_mid := hub + Vector3(cos(ang) * len_h * 0.48, rng.randf_range(1.1, 1.6), sin(ang) * len_h * 0.48)
		var b_end := hub + Vector3(cos(ang) * len_h, rng.randf_range(1.8, 2.6), sin(ang) * len_h)
		add_tube(st_b, [hub, b_mid, b_end], [0.46, 0.30, 0.14], 5 if lod0 else 4, col_bark, col_bark, 0.09)

		var drop_n := 2 if (lod0 and i % 2 == 0) else 1
		for d in drop_n:
			var t_drop := 0.34 + float(d) * 0.24
			var top_p := hub.lerp(b_end, t_drop)
			var bot_p := Vector3(top_p.x + rng.randf_range(-0.32, 0.32), -0.35, top_p.z + rng.randf_range(-0.32, 0.32))
			var mid_p := top_p.lerp(bot_p, 0.5) + Vector3(rng.randf_range(-0.18, 0.18), 0.0, rng.randf_range(-0.18, 0.18))
			var ar := rng.randf_range(0.09, 0.15)
			add_tube(st_b, [bot_p, mid_p, top_p], [ar * 1.45, ar, ar * 0.85], 4, col_root, col_aerial, 0.08)

		add_foliage_cluster(st_l, b_end + Vector3(0, 0.95, 0), rng.randf_range(2.6, 3.2), rng.randf_range(1.55, 2.05), rng.randf_range(2.5, 3.1), col_dark, col_mid, col_lit, lod0, 0.18, 0.72, 8 if lod0 else 0)
		if lod0:
			var side_c := b_mid + Vector3(-sin(ang) * 1.3, 1.65, cos(ang) * 1.3)
			add_foliage_cluster(st_l, side_c, 2.3, 1.55, 2.2, col_dark, col_mid, col_lit, lod0, 0.18, 0.70, 6)

	add_foliage_cluster(st_l, Vector3(0.0, 6.4, 0.0), 3.7, 2.25, 3.6, col_dark, col_mid, col_lit, lod0, 0.20, 0.78, 8 if lod0 else 0)
	add_foliage_cluster(st_l, Vector3(1.1, 5.9, -0.9), 2.8, 1.85, 2.7, col_dark, col_mid, col_lit, lod0, 0.20, 0.75, 5 if lod0 else 0)
	add_foliage_cluster(st_l, Vector3(-1.3, 5.8, 1.1), 2.6, 1.75, 2.5, col_dark, col_mid, col_lit, lod0, 0.20, 0.75, 5 if lod0 else 0)

	commit_tree(st_b, st_l, bark_mat, leaf_mat, "banyan_%s.res" % ("lod0" if lod0 else "lod1"))

func build_bamboo(variant: int, lod0: bool, bark_mat: Material, leaf_mat: Material) -> void:
	rng.seed = 8401 + variant * 67
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l := SurfaceTool.new(); st_l.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_culm_base := Color("4f5822")
	var col_culm_top := Color("6d7732")
	var col_leaf_dark := Color("2e4b1a")
	var col_leaf_lit := Color("536f2c") if lod0 else Color("435b23")

	var culms := (11 if variant == 0 else 9) if lod0 else 6
	var sides := 5 if lod0 else 4
	for c in culms:
		var ang := TAU * float(c) / float(culms) + rng.randf_range(-0.25, 0.25)
		var ring_r := rng.randf_range(0.12, 0.65)
		var base := Vector3(cos(ang) * ring_r, -0.25, sin(ang) * ring_r)
		var h := rng.randf_range(7.2, 10.6) if variant == 0 else rng.randf_range(6.4, 9.5)
		var arch_out := rng.randf_range(0.95, 2.2)
		var dir := Vector3(cos(ang), 0.0, sin(ang))

		var segs := 6 if lod0 else 4
		var pts: Array[Vector3] = []
		var rads: Array[float] = []
		var r0 := rng.randf_range(0.055, 0.080)
		for s in range(segs + 1):
			var t := float(s) / float(segs)
			var bend := t * t * arch_out
			pts.append(base + dir * bend + Vector3(0.0, h * t, 0.0))
			rads.append(lerpf(r0, r0 * 0.32, t))
		add_tube(st_b, pts, rads, sides, col_culm_base, col_culm_top, 0.02, 0.0, 0.85, true)

		var spray_nodes := (4 if lod0 else 2)
		for sn in spray_nodes:
			var t_node := lerpf(0.45, 0.96, float(sn) / float(max(1, spray_nodes - 1)))
			var idx_f := t_node * float(segs)
			var i0 := mini(segs - 1, floori(idx_f))
			var anchor := pts[i0].lerp(pts[i0 + 1], idx_f - float(i0))
			var wind_w := clampf(t_node * 0.95, 0.25, 0.98)
			var fan_n := 3 if lod0 else 2
			for f in fan_n:
				var f_ang := ang + rng.randf_range(-1.3, 1.3)
				var f_dir := Vector3(cos(f_ang), rng.randf_range(-0.35, 0.28), sin(f_ang)).normalized()
				var sp_len := rng.randf_range(1.15, 1.85) * (1.1 - 0.35 * t_node)
				add_leaf_spray(st_l, anchor, f_dir, sp_len, sp_len * 0.44, col_leaf_dark, col_leaf_lit, wind_w * 0.65, wind_w)

	var suffix := "lod0" if lod0 else "lod1"
	var vname := "a" if variant == 0 else "b"
	commit_tree(st_b, st_l, bark_mat, leaf_mat, "bamboo_%s_%s.res" % [vname, suffix])

func build_palm(variant: int, lod0: bool, bark_mat: Material, leaf_mat: Material) -> void:
	rng.seed = 8501 + variant * 59
	var st_b := SurfaceTool.new(); st_b.begin(Mesh.PRIMITIVE_TRIANGLES)
	var st_l := SurfaceTool.new(); st_l.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_root := Color("46372a")
	var col_trunk := Color("695745")
	var col_neck := Color("76674f")
	var col_frond_base := Color("2a4519")
	var col_frond_tip := Color("4c6827") if lod0 else Color("3c541f")
	var col_dry_frond := Color("705c34")

	var height := rng.randf_range(11.5, 13.5) if variant == 0 else rng.randf_range(8.5, 10.2)
	var curve_ang := rng.randf_range(0.0, TAU)
	var lean := (1.1 if variant == 0 else 1.4)
	var dir_l := Vector3(cos(curve_ang), 0.0, sin(curve_ang))
	var segs := 8 if lod0 else 5
	var pts: Array[Vector3] = []
	var rads: Array[float] = []
	for s in range(segs + 1):
		var t := float(s) / float(segs)
		var offset := dir_l * (sin(t * PI * 0.85) * lean)
		var r := lerpf(0.32, 0.16, t)
		if s == 0: r = 0.42
		pts.append(Vector3(offset.x, -0.35 + (height + 0.35) * t, offset.z))
		rads.append(r)
	add_tube(st_b, pts, rads, 6 if lod0 else 4, col_root, col_neck, 0.05, 0.0, 0.7, true)

	var crown := pts[-1]
	var dry_n := 4 if lod0 else 2
	for d in dry_n:
		var a := TAU * float(d) / float(dry_n) + rng.randf_range(-0.2, 0.2)
		add_palm_frond(st_l, crown - Vector3(0, 0.18, 0), a, 0.05, 1.85, 0.52, 1.45, col_dry_frond * 0.8, col_dry_frond, lod0, 0.65)

	var frond_n := (18 if lod0 else 9) if variant == 0 else (19 if lod0 else 10)
	for f in frond_n:
		var layer_top := f % 2 == 0
		var a := TAU * float(f) / float(frond_n) + rng.randf_range(-0.12, 0.12)
		var pitch := rng.randf_range(0.55, 0.82) if layer_top else rng.randf_range(0.28, 0.48)
		var flen := rng.randf_range(2.7, 3.5) if variant == 0 else rng.randf_range(2.9, 3.7)
		var droop := rng.randf_range(1.15, 1.65) if layer_top else rng.randf_range(1.45, 2.0)
		add_palm_frond(st_l, crown, a, pitch, flen, 0.84, droop, col_frond_base, col_frond_tip, lod0, 0.88)

	var suffix := "lod0" if lod0 else "lod1"
	var vname := "a" if variant == 0 else "b"
	commit_tree(st_b, st_l, bark_mat, leaf_mat, "palm_%s_%s.res" % [vname, suffix])

func build_all() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_MESH)
	DirAccess.make_dir_recursive_absolute(OUT_MAT)

	var mat_bark_std := save_mat(make_bark_mat(0.0, 2.0, 10.0, 0.16, 5.2, 0.93), "mat_bark_rough.tres")
	var mat_bark_bamboo := save_mat(make_bark_mat(0.24, 2.0, 10.5, 0.08, 2.8, 0.82), "mat_bark_bamboo.tres")
	var mat_bark_palm := save_mat(make_bark_mat(0.18, 3.0, 13.0, 0.20, 8.5, 0.94), "mat_bark_palm.tres")

	var mat_mango := save_mat(make_foliage_mat(0.085, 0.028, 1.35, Color(1.03, 1.00, 0.87), Color(0.84, 0.93, 0.86), 0.12), "mat_foliage_mango.tres")
	var mat_neem := save_mat(make_foliage_mat(0.105, 0.036, 1.55, Color(1.04, 1.00, 0.86), Color(0.85, 0.93, 0.88), 0.14), "mat_foliage_neem.tres")
	var mat_banyan := save_mat(make_foliage_mat(0.075, 0.024, 1.20, Color(1.02, 1.00, 0.89), Color(0.85, 0.93, 0.87), 0.10), "mat_foliage_banyan.tres")
	var mat_bamboo := save_mat(make_foliage_mat(0.24, 0.048, 1.65, Color(1.04, 1.01, 0.84), Color(0.85, 0.94, 0.85), 0.14), "mat_foliage_bamboo.tres")
	var mat_palm := save_mat(make_foliage_mat(0.18, 0.040, 1.45, Color(1.03, 0.99, 0.84), Color(0.85, 0.93, 0.85), 0.12), "mat_foliage_palm.tres")

	for lod0 in [true, false]:
		build_mango(0, lod0, mat_bark_std, mat_mango)
		build_mango(1, lod0, mat_bark_std, mat_mango)
		build_neem(0, lod0, mat_bark_std, mat_neem)
		build_neem(1, lod0, mat_bark_std, mat_neem)
		build_banyan(lod0, mat_bark_std, mat_banyan)
		build_bamboo(0, lod0, mat_bark_bamboo, mat_bamboo)
		build_bamboo(1, lod0, mat_bark_bamboo, mat_bamboo)
		build_palm(0, lod0, mat_bark_palm, mat_palm)
		build_palm(1, lod0, mat_bark_palm, mat_palm)

	print("TREES_BUILT_OK")
	quit()
