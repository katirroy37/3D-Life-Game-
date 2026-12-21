extends SceneTree
## Generates lightweight low-poly crops, natural grass clumps, riverbank plants, bushes, details & optimized groundcover.
## Run: Godot --headless --path "c:\3d game\tg-plan" --script res://environment/vegetation/build_flora_meshes.gd

const OUT_MESH := "res://environment/vegetation/meshes/"
const OUT_MAT := "res://environment/vegetation/materials/"
const SHD_GRASS := "res://environment/vegetation/shaders/grass_wind.gdshader"
const SHD_SOIL := "res://environment/vegetation/shaders/farmland_soil.gdshader"

var rng := RandomNumberGenerator.new()
var mobile_blades := false

func _initialize() -> void:
	# Append -- --mobile-blades to regenerate only the Android low preset variants.
	mobile_blades = "--mobile-blades" in OS.get_cmdline_user_args()
	if mobile_blades:
		build_crops(null, null, null)
		build_natural_grass(null, null, null, null, null, null)
		quit()
		return
	build_all.call_deferred()

func make_grass_mat(use_vcol: bool, root_col: Color, top_col: Color, len_scale: float, wind_amp: float, wind_speed: float, anchor_min: float, anchor_max: float, dry_mix: float = 0.22, gust_str: float = 0.75) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHD_GRASS)
	m.set_shader_parameter("use_vertex_color", use_vcol)
	m.set_shader_parameter("root_color", Vector3(root_col.r, root_col.g, root_col.b))
	m.set_shader_parameter("top_color", Vector3(top_col.r, top_col.g, top_col.b))
	m.set_shader_parameter("length_scale", len_scale)
	m.set_shader_parameter("wind_amp", wind_amp)
	m.set_shader_parameter("wind_speed", wind_speed)
	m.set_shader_parameter("anchor_min", anchor_min)
	m.set_shader_parameter("anchor_max", anchor_max)
	m.set_shader_parameter("dry_mix", dry_mix)
	m.set_shader_parameter("gust_strength", gust_str)
	return m

func make_soil_mat(base_col: Color, accent_col: Color, rough: float = 0.94, spec: float = 0.08, water: bool = false) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(SHD_SOIL)
	m.set_shader_parameter("base_color", Vector3(base_col.r, base_col.g, base_col.b))
	m.set_shader_parameter("accent_color", Vector3(accent_col.r, accent_col.g, accent_col.b))
	m.set_shader_parameter("roughness_val", rough)
	m.set_shader_parameter("specular_val", spec)
	m.set_shader_parameter("is_water_channel", water)
	return m

func save_mat(mat: Material, file_name: String) -> Material:
	var path := OUT_MAT + file_name
	var err := ResourceSaver.save(mat, path)
	assert(err == OK, "Failed to save " + path)
	return load(path)

func save_mesh(st: SurfaceTool, mat: Material, file_name: String) -> void:
	if mobile_blades:
		if file_name == "nat_clover.res":
			return # Leaf cards only, no blades.
		var original := load(OUT_MESH + file_name) as ArrayMesh
		mat = original.surface_get_material(0)
		file_name = "mobile_" + file_name
		st.index()
	var mesh := st.commit()
	mesh.surface_set_material(0, mat)
	var path := OUT_MESH + file_name
	var err := ResourceSaver.save(mesh, path, ResourceSaver.FLAG_COMPRESS)
	assert(err == OK, "Failed to save " + path)
	var arr := mesh.surface_get_arrays(0)
	var idx = arr[Mesh.ARRAY_INDEX]
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var tris: int = int(idx.size() if idx != null else verts.size()) / 3
	print("Saved %-24s tris=%3d aabb=%s" % [file_name, tris, str(mesh.get_aabb())])

func emit_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color) -> void:
	st.set_color(ca); st.set_normal(na); st.add_vertex(a)
	st.set_color(cb); st.set_normal(nb); st.add_vertex(b)
	st.set_color(cc); st.set_normal(nc); st.add_vertex(c)

func add_blade(st: SurfaceTool, base: Vector3, yaw: float, height: float, width: float, bend: float, segs: int, col_root: Color, col_tip: Color) -> void:
	if mobile_blades:
		# Preserve the tip, root and random placement. Compensate for the lost midsection.
		segs -= 1
		width *= 1.08
	var dir := Vector3(cos(yaw), 0.0, sin(yaw))
	var side := Vector3(-sin(yaw), 0.0, cos(yaw))
	var prev_l := base - side * (width * 0.5)
	var prev_r := base + side * (width * 0.5)
	var prev_c := col_root
	var norm := (Vector3.UP * 0.7 - dir * 0.3).normalized()

	for i in range(1, segs + 1):
		var t := float(i) / float(segs)
		var y := height * t - bend * t * t * 0.25
		var fwd := bend * t * t
		var w := width * (1.0 - 0.85 * t)
		var p := base + dir * fwd + Vector3(0.0, y, 0.0)
		var col := col_root.lerp(col_tip, t)
		if i == segs:
			emit_tri(st, prev_l, p, prev_r, norm, Vector3.UP, norm, prev_c, col, prev_c)
		else:
			var l := p - side * (w * 0.5)
			var r := p + side * (w * 0.5)
			emit_tri(st, prev_l, l, r, norm, norm, norm, prev_c, col, col)
			emit_tri(st, prev_l, r, prev_r, norm, norm, norm, prev_c, col, prev_c)
			prev_l = l
			prev_r = r
			prev_c = col

func add_head_diamond(st: SurfaceTool, pos: Vector3, dir: Vector3, len_h: float, rad: float, col_base: Color, col_tip: Color) -> void:
	var fwd := dir.normalized()
	var ref := Vector3.RIGHT if absf(fwd.y) > 0.9 else Vector3.UP
	var s1 := fwd.cross(ref).normalized() * rad
	var s2 := fwd.cross(s1).normalized() * rad
	var mid := pos + fwd * (len_h * 0.45)
	var tip := pos + fwd * len_h
	var cm := col_base.lerp(col_tip, 0.6)
	var ring: Array[Vector3] = [mid + s1, mid + s2, mid - s1, mid - s2]
	for k in 4:
		var k2 := (k + 1) % 4
		var n: Vector3 = ((ring[k] - mid) + (ring[k2] - mid)).normalized()
		emit_tri(st, pos, ring[k2], ring[k], -fwd, n, n, col_base, cm, cm)
		emit_tri(st, ring[k], ring[k2], tip, n, n, fwd, cm, cm, col_tip)

func add_leaf_card(st: SurfaceTool, base: Vector3, yaw: float, pitch: float, length: float, width: float, col_a: Color, col_b: Color) -> void:
	var fwd := Vector3(cos(yaw) * cos(pitch), sin(pitch), sin(yaw) * cos(pitch)).normalized()
	var ref := Vector3.UP if absf(fwd.y) < 0.9 else Vector3.RIGHT
	var side := fwd.cross(ref).normalized()
	var up := side.cross(fwd).normalized()
	var mid := base + fwd * (length * 0.5) + up * (length * 0.06)
	var tip := base + fwd * length - up * (length * 0.05)
	var l := mid - side * (width * 0.5)
	var r := mid + side * (width * 0.5)
	var cm := col_a.lerp(col_b, 0.55)
	emit_tri(st, base, l, tip, up, up, up, col_a, cm, col_b)
	emit_tri(st, base, tip, r, up, up, up, col_a, col_b, cm)

# ==============================================================================
# CROPS (Paddy, Wheat, Mustard)
# ==============================================================================

func build_crops(mat_paddy: Material, mat_wheat: Material, mat_mustard: Material) -> void:
	# 1. Green Paddy Cluster (covering ~1.15m patch, 64 tris)
	rng.seed = 9101
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var p_root := Color("274917")
	var p_tip := Color("628c2c")
	var p_head := Color("8ca138")
	for h in 4:
		var hc := Vector3(rng.randf_range(-0.36, 0.36), 0.0, rng.randf_range(-0.36, 0.36))
		for b in 7:
			var a := TAU * float(b) / 7.0 + rng.randf_range(-0.3, 0.3)
			var bh := rng.randf_range(0.58, 0.84)
			var bend := rng.randf_range(0.14, 0.30)
			var tip_c := p_head if b % 3 == 0 else p_tip
			add_blade(st, hc + Vector3(cos(a) * 0.05, -0.02, sin(a) * 0.05), a, bh, 0.062, bend, 2, p_root, tip_c)
	save_mesh(st, mat_paddy, "crop_paddy.res")

	# 2. Golden Wheat Cluster (~1.15m patch, 68 tris: ultra-fast bearded wheat heads)
	rng.seed = 9102
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w_root := Color("665a24")
	var w_mid := Color("ad8b33")
	var w_ear := Color("d6b249")
	for h in 4:
		var hc := Vector3(rng.randf_range(-0.36, 0.36), 0.0, rng.randf_range(-0.36, 0.36))
		for b in 4:
			var a := TAU * float(b) / 4.0 + rng.randf_range(-0.35, 0.35)
			var bh := rng.randf_range(0.68, 0.96)
			var bend := rng.randf_range(0.10, 0.24)
			var stem_base := hc + Vector3(cos(a) * 0.06, -0.02, sin(a) * 0.06)
			add_blade(st, stem_base, a, bh, 0.045, bend, 2, w_root, w_mid)
			var ear_pos := stem_base + Vector3(cos(a) * bend * 0.70, bh * 0.72, sin(a) * bend * 0.70)
			add_leaf_card(st, ear_pos, a, rng.randf_range(0.85, 1.25), 0.26, 0.085, w_mid, w_ear)
	save_mesh(st, mat_wheat, "crop_wheat.res")

	# 3. Yellow Mustard (Sarson) Cluster (~1.15m patch, 68 tris)
	rng.seed = 9103
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var m_root := Color("274a1a")
	var m_leaf := Color("446c27")
	var m_flower := Color("dfb021")
	var m_flower_lit := Color("f0c93a")
	for h in 4:
		var hc := Vector3(rng.randf_range(-0.36, 0.36), 0.0, rng.randf_range(-0.36, 0.36))
		for b in 3:
			var a := TAU * float(b) / 3.0 + rng.randf_range(-0.4, 0.4)
			var bh := rng.randf_range(0.75, 1.05)
			var bend := rng.randf_range(0.08, 0.18)
			add_blade(st, hc + Vector3(cos(a) * 0.05, -0.02, sin(a) * 0.05), a, bh * 0.85, 0.065, bend, 2, m_root, m_leaf)
			# Mustard flower panicles at top
			var top_p := hc + Vector3(cos(a) * bend, bh * 0.82, sin(a) * bend)
			for f in 2:
				var fa := a + (0.8 if f == 0 else -0.8) + rng.randf_range(-0.3, 0.3)
				add_leaf_card(st, top_p + Vector3(0, rng.randf_range(-0.08, 0.08), 0), fa, rng.randf_range(0.15, 0.55), 0.22, 0.15, m_flower, m_flower_lit)
	save_mesh(st, mat_mustard, "crop_mustard.res")

# ==============================================================================
# NATURAL GRASS & WILDFLOWER CLUMPS
# ==============================================================================

func build_natural_grass(mat_short: Material, mat_med: Material, mat_tall: Material, mat_dry: Material, mat_wild: Material, mat_clover: Material) -> void:
	# Short grass tuft (wide low carpet cluster, 24 tris)
	rng.seed = 9201
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var a := TAU * float(i) / 12.0 + rng.randf_range(-0.25, 0.25)
		var r := rng.randf_range(0.04, 0.30)
		add_blade(st, Vector3(cos(a) * r, -0.02, sin(a) * r), a + rng.randf_range(-0.5, 0.5), rng.randf_range(0.22, 0.36), 0.075, rng.randf_range(0.07, 0.15), 2, Color("203616"), Color("4a6827"))
	save_mesh(st, mat_short, "nat_grass_short.res")

	# Medium grass clump (24 tris)
	rng.seed = 9202
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var a := TAU * float(i) / 12.0 + rng.randf_range(-0.25, 0.25)
		var r := rng.randf_range(0.04, 0.28)
		add_blade(st, Vector3(cos(a) * r, -0.02, sin(a) * r), a, rng.randf_range(0.40, 0.64), 0.068, rng.randf_range(0.11, 0.24), 2, Color("1f3515"), Color("516e28"))
	save_mesh(st, mat_med, "nat_grass_medium.res")

	# Tall wild kans grass (32 tris)
	rng.seed = 9203
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		var a := TAU * float(i) / 10.0 + rng.randf_range(-0.22, 0.22)
		var r := rng.randf_range(0.04, 0.28)
		var c_tip := Color("888f46") if i % 3 == 0 else Color("5f7430")
		add_blade(st, Vector3(cos(a) * r, -0.03, sin(a) * r), a, rng.randf_range(0.82, 1.24), 0.065, rng.randf_range(0.20, 0.42), 3, Color("253a17"), c_tip)
	save_mesh(st, mat_tall, "nat_grass_tall.res")

	# Dry golden grass (24 tris)
	rng.seed = 9204
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 12:
		var a := TAU * float(i) / 12.0 + rng.randf_range(-0.28, 0.28)
		var r := rng.randf_range(0.04, 0.28)
		add_blade(st, Vector3(cos(a) * r, -0.02, sin(a) * r), a, rng.randf_range(0.34, 0.62), 0.058, rng.randf_range(0.12, 0.26), 2, Color("564622"), Color("9d8645"))
	save_mesh(st, mat_dry, "nat_grass_dry.res")

	# Rural Bihar wildflower clump (36 tris, muted marigold/mustard/lilac/cream)
	rng.seed = 9205
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 9:
		var a := TAU * float(i) / 9.0 + rng.randf_range(-0.25, 0.25)
		var r := rng.randf_range(0.05, 0.24)
		add_blade(st, Vector3(cos(a) * r, -0.02, sin(a) * r), a, rng.randf_range(0.26, 0.44), 0.05, rng.randf_range(0.08, 0.16), 2, Color("25401a"), Color("4d702a"))
	var blooms := [Color("d99a28"), Color("d7b632"), Color("b58296"), Color("cfc5a8")]
	for f in 5:
		var a := TAU * float(f) / 5.0 + rng.randf_range(-0.3, 0.3)
		var r := rng.randf_range(0.08, 0.24)
		var p := Vector3(cos(a) * r, rng.randf_range(0.24, 0.40), sin(a) * r)
		var fc: Color = blooms[f % blooms.size()]
		add_leaf_card(st, p, a, 0.2, 0.14, 0.12, fc * 0.85, fc)
		add_leaf_card(st, p, a + 1.4, 0.25, 0.13, 0.11, fc * 0.85, fc)
	save_mesh(st, mat_wild, "nat_wildflower.res")

	# Low clover / groundcover mat (20 tris)
	rng.seed = 9206
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		var a := TAU * float(i) / 10.0 + rng.randf_range(-0.3, 0.3)
		var r := rng.randf_range(0.04, 0.26)
		var p := Vector3(cos(a) * r, 0.03 + rng.randf_range(0.0, 0.06), sin(a) * r)
		add_leaf_card(st, p, a, rng.randf_range(0.05, 0.28), 0.15, 0.13, Color("244a1c"), Color("45722b"))
	save_mesh(st, mat_clover, "nat_clover.res")

# ==============================================================================
# RIVERBANK PLANTS
# ==============================================================================

func build_riverbank(mat_reeds: Material, mat_wetland: Material, mat_bush: Material) -> void:
	# 1. River reed + cattail clump (44 tris)
	rng.seed = 9301
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 11:
		var a := TAU * float(i) / 11.0 + rng.randf_range(-0.25, 0.25)
		var r := rng.randf_range(0.04, 0.26)
		var bp := Vector3(cos(a) * r, -0.04, sin(a) * r)
		var bh := rng.randf_range(1.05, 1.68)
		add_blade(st, bp, a, bh, 0.06, rng.randf_range(0.14, 0.32), 3, Color("25451a"), Color("607f33"))
		if i % 4 == 0:
			var cat_p := bp + Vector3(cos(a) * 0.12, bh * 0.78, sin(a) * 0.12)
			add_head_diamond(st, cat_p, Vector3(cos(a) * 0.12, 1.0, sin(a) * 0.12), 0.24, 0.038, Color("462d18"), Color("5c3d22"))
	save_mesh(st, mat_reeds, "river_reed_clump.res")

	# 2. Moist wetland sedge / fern fan (28 tris)
	rng.seed = 9302
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 10:
		var a := TAU * float(i) / 10.0 + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(0.03, 0.22)
		add_blade(st, Vector3(cos(a) * r, -0.03, sin(a) * r), a, rng.randf_range(0.45, 0.78), 0.085, rng.randf_range(0.18, 0.34), 2, Color("1d4219"), Color("48782e"))
	save_mesh(st, mat_wetland, "wetland_sedge.res")

	# 3. Irregular moist riverbank bush (68 tris, rooted woody twigs + low foliage)
	rng.seed = 9303
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tw in 4:
		var ta := TAU * float(tw) / 4.0 + 0.3
		add_head_diamond(st, Vector3(0.0, -0.06, 0.0), Vector3(cos(ta) * 0.45, 0.85, sin(ta) * 0.45), 0.55, 0.045, Color("3c2d1e"), Color("55422d"))
	for k in 14:
		var a := TAU * float(k) / 14.0 + rng.randf_range(-0.3, 0.3)
		var rad := rng.randf_range(0.06, 0.42)
		var h := rng.randf_range(0.08, 0.62)
		var pitch := rng.randf_range(-0.02, 0.48)
		var col_a := Color("21421a")
		var col_b := Color("4c782d") if k % 5 != 0 else Color("8aa142")
		add_leaf_card(st, Vector3(cos(a) * rad, h, sin(a) * rad), a, pitch, rng.randf_range(0.42, 0.72), rng.randf_range(0.28, 0.46), col_a, col_b)
		add_leaf_card(st, Vector3(cos(a) * rad * 0.7, h + 0.10, sin(a) * rad * 0.7), a + 0.8, pitch + 0.2, rng.randf_range(0.35, 0.55), rng.randf_range(0.24, 0.38), col_a, col_b)
	save_mesh(st, mat_bush, "riverbank_bush.res")

	# 4. Sparse riverbank flower clump (32 tris)
	rng.seed = 9304
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 8:
		var a := TAU * float(i) / 8.0
		add_blade(st, Vector3(cos(a) * 0.1, -0.02, sin(a) * 0.1), a, rng.randf_range(0.34, 0.55), 0.06, 0.14, 2, Color("20441a"), Color("4a742b"))
	for f in 5:
		var a := TAU * float(f) / 5.0
		var fc := Color("d695a8") if f % 2 == 0 else Color("e0bc42")
		add_leaf_card(st, Vector3(cos(a) * 0.16, rng.randf_range(0.28, 0.45), sin(a) * 0.16), a, 0.25, 0.16, 0.13, fc * 0.85, fc)
	save_mesh(st, mat_wetland, "riverbank_flower.res")

# ==============================================================================
# SMALL ENVIRONMENT DETAILS (Bushes, Fallen Leaves, Branches, Stones, Roots)
# ==============================================================================

func build_details(mat_bush: Material, mat_static: Material) -> void:
	# 1. Scrub bush A (rooted twigs + foliage, 72 tris)
	rng.seed = 9401
	var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tw in 4:
		var ta := TAU * float(tw) / 4.0 + 0.2
		add_head_diamond(st, Vector3(0.0, -0.06, 0.0), Vector3(cos(ta) * 0.42, 0.88, sin(ta) * 0.42), 0.52, 0.045, Color("3e2f20"), Color("5a4631"))
	for k in 15:
		var a := TAU * float(k) / 15.0 + rng.randf_range(-0.3, 0.3)
		var rad := rng.randf_range(0.06, 0.45)
		var h := rng.randf_range(0.08, 0.58)
		add_leaf_card(st, Vector3(cos(a) * rad, h, sin(a) * rad), a, rng.randf_range(0.0, 0.48), rng.randf_range(0.38, 0.68), rng.randf_range(0.26, 0.42), Color("283e1b"), Color("53692d"))
		add_leaf_card(st, Vector3(cos(a) * rad * 0.6, h + 0.12, sin(a) * rad * 0.6), a + 1.1, rng.randf_range(0.05, 0.55), rng.randf_range(0.32, 0.54), rng.randf_range(0.22, 0.35), Color("2c421c"), Color("607433"))
	save_mesh(st, mat_bush, "bush_a.res")

	# 2. Flowering scrub bush B (rooted twigs + muted lantana/ber accent, 64 tris)
	rng.seed = 9402
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for tw in 3:
		var ta := TAU * float(tw) / 3.0 + 0.5
		add_head_diamond(st, Vector3(0.0, -0.06, 0.0), Vector3(cos(ta) * 0.4, 0.85, sin(ta) * 0.4), 0.44, 0.038, Color("3e2f20"), Color("5a4631"))
	for k in 12:
		var a := TAU * float(k) / 12.0 + rng.randf_range(-0.3, 0.3)
		var rad := rng.randf_range(0.06, 0.38)
		var h := rng.randf_range(0.07, 0.46)
		add_leaf_card(st, Vector3(cos(a) * rad, h, sin(a) * rad), a, rng.randf_range(0.0, 0.42), rng.randf_range(0.35, 0.58), rng.randf_range(0.24, 0.38), Color("2b401b"), Color("556b2c"))
		if k % 3 == 0:
			add_leaf_card(st, Vector3(cos(a) * (rad + 0.08), h + 0.12, sin(a) * (rad + 0.08)), a + 0.4, 0.28, 0.16, 0.14, Color("c47d24"), Color("de9d34"))
	save_mesh(st, mat_bush, "bush_b.res")

	# 3. Fallen dry leaves patch (16 tris, static grounded)
	rng.seed = 9403
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf_cols := [Color("7a572d"), Color("8d6b38"), Color("644925"), Color("997d42")]
	for i in 8:
		var a := TAU * float(i) / 8.0 + rng.randf_range(-0.35, 0.35)
		var r := rng.randf_range(0.08, 0.55)
		var c: Color = leaf_cols[i % leaf_cols.size()]
		add_leaf_card(st, Vector3(cos(a) * r, 0.025, sin(a) * r), rng.randf() * TAU, rng.randf_range(-0.08, 0.12), rng.randf_range(0.13, 0.22), rng.randf_range(0.08, 0.13), c * 0.85, c)
	save_mesh(st, mat_static, "fallen_leaves.res")

	# 4. Small broken branch (24 tris)
	rng.seed = 9404
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	add_head_diamond(st, Vector3(-0.42, 0.04, -0.05), Vector3(0.95, 0.05, 0.12), 0.85, 0.042, Color("4b3826"), Color("614a34"))
	add_head_diamond(st, Vector3(0.02, 0.06, 0.02), Vector3(0.45, 0.18, 0.55), 0.42, 0.026, Color("523d2a"), Color("6b543c"))
	add_head_diamond(st, Vector3(-0.14, 0.05, -0.02), Vector3(0.38, 0.14, -0.48), 0.34, 0.022, Color("4b3826"), Color("624d36"))
	save_mesh(st, mat_static, "broken_branch.res")

	# 5. Small field / path stone (24 tris)
	rng.seed = 9405
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var col_s0 := Color("595248")
	var col_s1 := Color("82796c")
	var ring := PackedVector3Array()
	for i in 6:
		var a := TAU * float(i) / 6.0 + rng.randf_range(-0.2, 0.2)
		var r := rng.randf_range(0.16, 0.26)
		ring.append(Vector3(cos(a) * r, -0.03, sin(a) * r * 0.78))
	var top := Vector3(0.03, 0.14, -0.02)
	var bot := Vector3(0.0, -0.05, 0.0)
	for i in 6:
		var j := (i + 1) % 6
		var n := ((ring[i] + ring[j]) * 0.5 + Vector3.UP * 0.15).normalized()
		emit_tri(st, ring[i], ring[j], top, n, n, Vector3.UP, col_s0, col_s0, col_s1)
		emit_tri(st, bot, ring[j], ring[i], Vector3.DOWN, Vector3.DOWN, Vector3.DOWN, col_s0, col_s0, col_s0)
	save_mesh(st, mat_static, "small_stone.res")

	# 6. Exposed tree surface roots (36 tris)
	rng.seed = 9406
	st = SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 5:
		var a := TAU * float(i) / 5.0 + rng.randf_range(-0.28, 0.28)
		var dir := Vector3(cos(a), 0.0, sin(a))
		var p0 := dir * 0.26 + Vector3(0.0, 0.11, 0.0)
		var l_len := rng.randf_range(0.95, 1.55)
		add_head_diamond(st, p0, Vector3(dir.x, -0.14, dir.z), l_len, 0.085, Color("443323"), Color("5c4732"))
	save_mesh(st, mat_static, "exposed_roots.res")

# ==============================================================================
# OPTIMIZED LOW-POLY GROUNDCOVER (10 authentic Indian groundcover species)
# ==============================================================================

func build_groundcover(mat_gc: Material) -> void:
	var specs := [
		["gc_doob.res", 9501, 14, 0.26, 0.15, Color("294d1e"), Color("4f7b2e"), false, Color.WHITE],
		["gc_chhuimui.res", 9502, 12, 0.30, 0.16, Color("2d5424"), Color("567d34"), true, Color("c485a8")],
		["gc_gokhru.res", 9503, 12, 0.28, 0.07, Color("315622"), Color("5a7e33"), true, Color("d8b22e")],
		["gc_punarnava.res", 9504, 10, 0.26, 0.09, Color("2e5225"), Color("597c36"), true, Color("b86f8c")],
		["gc_dudhi.res", 9505, 12, 0.23, 0.04, Color("355427"), Color("647b3c"), false, Color.WHITE],
		["gc_oxalis.res", 9506, 12, 0.24, 0.13, Color("2b5825"), Color("588836"), true, Color("dab934")],
		["gc_mandukparni.res", 9507, 10, 0.26, 0.11, Color("275223"), Color("4f7e32"), false, Color.WHITE],
		["gc_bhringraj.res", 9508, 10, 0.26, 0.16, Color("284d1f"), Color("4f752e"), true, Color("cfc8b2")],
		["gc_wedelia.res", 9509, 12, 0.30, 0.15, Color("2a541f"), Color("517a2c"), true, Color("e0ac24")],
		["gc_portulaca.res", 9510, 12, 0.20, 0.13, Color("2e5926"), Color("558034"), true, Color("d46b88")],
	]
	for sp in specs:
		rng.seed = int(sp[1])
		var st := SurfaceTool.new(); st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var count: int = sp[2]
		var rad_max: float = sp[3]
		var h_max: float = sp[4]
		var c0: Color = sp[5]
		var c1: Color = sp[6]
		var has_fl: bool = sp[7]
		var fl_col: Color = sp[8]
		for i in count:
			var a := TAU * float(i) / float(count) + rng.randf_range(-0.3, 0.3)
			var r := rng.randf_range(0.03, rad_max * 0.72)
			var bp := Vector3(cos(a) * r, 0.015, sin(a) * r)
			add_leaf_card(st, bp, a, rng.randf_range(0.05, 0.48), rng.randf_range(0.11, 0.19), rng.randf_range(0.06, 0.11), c0, c1)
		if has_fl:
			for f in 3:
				var fa := TAU * float(f) / 3.0 + rng.randf_range(-0.4, 0.4)
				var fr := rng.randf_range(0.05, rad_max * 0.55)
				add_leaf_card(st, Vector3(cos(fa) * fr, h_max * 0.75, sin(fa) * fr), fa, 0.22, 0.09, 0.08, fl_col * 0.85, fl_col)
		save_mesh(st, mat_gc, str(sp[0]))

func build_all() -> void:
	DirAccess.make_dir_recursive_absolute(OUT_MESH)
	DirAccess.make_dir_recursive_absolute(OUT_MAT)

	var mat_paddy := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 1.4, 0.095, 1.75, 0.02, 0.78, 0.08), "mat_crop_paddy.tres")
	var mat_wheat := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 1.2, 0.115, 1.60, 0.02, 0.85, 0.10), "mat_crop_wheat.tres")
	var mat_mustard := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 1.1, 0.105, 1.50, 0.02, 0.90, 0.05), "mat_crop_mustard.tres")

	var mat_short := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 3.2, 0.045, 1.9, 0.02, 0.28, 0.24), "mat_nat_short.tres")
	var mat_med := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 1.9, 0.075, 1.7, 0.02, 0.55, 0.26), "mat_nat_med.tres")
	var mat_tall := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 0.95, 0.140, 1.35, 0.02, 1.10, 0.28), "mat_nat_tall.tres")
	var mat_dry := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 1.8, 0.082, 1.65, 0.02, 0.55, 0.12), "mat_nat_dry.tres")
	var mat_wild := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 2.2, 0.068, 1.8, 0.02, 0.45, 0.18, 0.70), "mat_nat_wildflower.tres")
	var mat_clover := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 4.0, 0.025, 2.0, 0.01, 0.16, 0.15), "mat_nat_clover.tres")

	var mat_reeds := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 0.72, 0.165, 1.25, 0.02, 1.45, 0.10), "mat_river_reeds.tres")
	var mat_wetland := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 1.45, 0.080, 1.6, 0.02, 0.65, 0.06), "mat_wetland.tres")
	var mat_bush := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 1.4, 0.042, 1.45, 0.10, 0.70, 0.14), "mat_bush.tres")
	var mat_static := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 1.0, 0.0, 1.0, 10.0, 20.0, 0.05), "mat_detail_static.tres")
	var mat_gc := save_mat(make_grass_mat(true, Color.WHITE, Color.WHITE, 4.0, 0.022, 2.0, 0.01, 0.16, 0.16), "mat_groundcover.tres")

	save_mat(make_soil_mat(Color("3a2b1d"), Color("4a3d22"), 0.96, 0.05, false), "mat_field_bund.tres")
	save_mat(make_soil_mat(Color("2b2318"), Color("3a3021"), 0.88, 0.12, false), "mat_field_mud.tres")
	save_mat(make_soil_mat(Color("4c3c28"), Color("635036"), 0.95, 0.06, false), "mat_field_path.tres")
	save_mat(make_soil_mat(Color("1c3a32"), Color("2e5244"), 0.22, 0.35, true), "mat_irrigation_water.tres")

	build_crops(mat_paddy, mat_wheat, mat_mustard)
	build_natural_grass(mat_short, mat_med, mat_tall, mat_dry, mat_wild, mat_clover)
	build_riverbank(mat_reeds, mat_wetland, mat_bush)
	build_details(mat_bush, mat_static)
	build_groundcover(mat_gc)

	print("FLORA_MESHES_BUILT_OK")
	quit()
