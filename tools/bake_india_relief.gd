extends SceneTree
## Reproducible generator for the 1024x1024 realistic satellite-physical relief India map.
## Outputs: res://environment/india_relief_map.png (FORMAT_RGB8)
## Baked in exact UN-EXPANDED (_original) geographic coordinates matching VillageMapView:
##   ATLAS_MIN = (-9200, -9300) .. ATLAS_MAX = (9600, 9900)
## Restores true Survey of India proportions (tall J&K/Ladakh crown, accurate Gujarat & peninsular shape).

const Cfg := preload("res://environment/world_10km_config.gd")
const Gen := preload("res://environment/world_10km_generator.gd")

const OUT_PATH := "res://environment/india_relief_map.png"
const OUT_SIZE := 1024
const GRID_SIZE := 512
const ATLAS_MIN := Vector2(-9200.0, -9300.0)
const ATLAS_MAX := Vector2(9600.0, 9900.0)
const ATLAS_SPAN := Vector2(18800.0, 19200.0)

const SRI_LANKA_LATLON := [
	[9.82, 80.02], [9.55, 80.42], [8.85, 81.12], [8.02, 81.55],
	[7.20, 81.88], [6.22, 81.25], [5.92, 80.52], [6.20, 79.98],
	[7.25, 79.82], [8.25, 79.74], [9.05, 79.92],
]


func _initialize() -> void:
	call_deferred("_run")


static func _unexpand(wxz: Vector2) -> Vector2:
	return Vector2(Cfg._axis(wxz.x, Cfg.X_OUT, Cfg.X_IN), Cfg._axis(wxz.y, Cfg.Z_OUT, Cfg.Z_IN))


static func _orig_to_px_f(ox: float, oz: float, sz: int) -> Vector2:
	return Vector2(
		((ox - ATLAS_MIN.x) / ATLAS_SPAN.x) * float(sz),
		((oz - ATLAS_MIN.y) / ATLAS_SPAN.y) * float(sz)
	)


static func _orig_to_latlon(ox: float, oz: float) -> Vector2:
	return Vector2(
		Cfg.GEO_LAT_ORIGIN - oz / Cfg.M_PER_DEG_LAT,
		Cfg.GEO_LON_ORIGIN + ox / Cfg.M_PER_DEG_LON
	)


static func _latlon_to_orig(lat: float, lon: float) -> Vector2:
	return Vector2(
		(lon - Cfg.GEO_LON_ORIGIN) * Cfg.M_PER_DEG_LON,
		-(lat - Cfg.GEO_LAT_ORIGIN) * Cfg.M_PER_DEG_LAT
	)


func _fill_polygon_mask_orig(mask: PackedByteArray, sz: int, poly_orig: PackedVector2Array, val: int) -> void:
	var n := poly_orig.size()
	if n < 3:
		return
	var pts := PackedVector2Array()
	pts.resize(n)
	var min_y := float(sz)
	var max_y := 0.0
	for i in range(n):
		var p := _orig_to_px_f(poly_orig[i].x, poly_orig[i].y, sz)
		pts[i] = p
		if p.y < min_y:
			min_y = p.y
		if p.y > max_y:
			max_y = p.y

	var y0 := clampi(int(floor(min_y)), 0, sz - 1)
	var y1 := clampi(int(ceil(max_y)), 0, sz - 1)
	var xs: Array[float] = []
	for py in range(y0, y1 + 1):
		var sy := float(py) + 0.5
		xs.clear()
		var j := n - 1
		for i in range(n):
			var yi := pts[i].y
			var yj := pts[j].y
			if (yi > sy) != (yj > sy):
				var t := (sy - yi) / (yj - yi)
				xs.append(pts[i].x + t * (pts[j].x - pts[i].x))
			j = i
		if xs.size() < 2:
			continue
		xs.sort()
		var row_off := py * sz
		var k := 0
		while k + 1 < xs.size():
			var x_start := clampi(int(ceil(xs[k] - 0.5)), 0, sz - 1)
			var x_end := clampi(int(floor(xs[k + 1] - 0.5)), 0, sz - 1)
			if xs[k + 1] - xs[k] > 0.001 and x_end >= x_start:
				for px in range(x_start, x_end + 1):
					mask[row_off + px] = val
			k += 2


func _unexpand_poly(poly_world: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(poly_world.size())
	for i in range(poly_world.size()):
		out[i] = _unexpand(poly_world[i])
	return out


func _chamfer_distance(dist: PackedFloat32Array, sz: int) -> void:
	const ORTH := 1.0
	const DIAG := 1.41421356
	for y in range(sz):
		var row := y * sz
		var has_up := y > 0
		var up_row := (y - 1) * sz
		for x in range(sz):
			var d := dist[row + x]
			if d <= 0.0:
				continue
			if x > 0:
				var c := dist[row + x - 1] + ORTH
				if c < d: d = c
			if has_up:
				var c2 := dist[up_row + x] + ORTH
				if c2 < d: d = c2
				if x > 0:
					var c3 := dist[up_row + x - 1] + DIAG
					if c3 < d: d = c3
				if x + 1 < sz:
					var c4 := dist[up_row + x + 1] + DIAG
					if c4 < d: d = c4
			dist[row + x] = d
	for y in range(sz - 1, -1, -1):
		var row := y * sz
		var has_dn := y + 1 < sz
		var dn_row := (y + 1) * sz
		for x in range(sz - 1, -1, -1):
			var d := dist[row + x]
			if d <= 0.0:
				continue
			if x + 1 < sz:
				var c := dist[row + x + 1] + ORTH
				if c < d: d = c
			if has_dn:
				var c2 := dist[dn_row + x] + ORTH
				if c2 < d: d = c2
				if x + 1 < sz:
					var c3 := dist[dn_row + x + 1] + DIAG
					if c3 < d: d = c3
				if x > 0:
					var c4 := dist[dn_row + x - 1] + DIAG
					if c4 < d: d = c4
			dist[row + x] = d


func _ridged_fbm(x: float, z: float, octaves: int, seed_val: int) -> float:
	var val := 0.0
	var amp := 0.55
	var freq := 1.0
	var weight := 1.0
	var norm := 0.0
	for _o in range(octaves):
		var n := Gen._value_noise(x * freq, z * freq, seed_val)
		var r := 1.0 - absf(n * 2.0 - 1.0)
		r = r * r * weight
		weight = clampf(r * 1.85, 0.25, 1.0)
		val += r * amp
		norm += amp
		amp *= 0.5
		freq *= 2.08
		seed_val += 131
	return val / maxf(norm, 1e-5)


func _natural_height(ox: float, oz: float, lat: float, lon: float) -> float:
	var wx_w := ox + (Gen._fbm(ox * 0.00048, oz * 0.00048, 2, 101) - 0.5) * 700.0
	var wz_w := oz + (Gen._fbm(ox * 0.00048, oz * 0.00048, 2, 202) - 0.5) * 700.0

	var macro := Gen._fbm(ox * 0.00072, oz * 0.00072, 3, Cfg.WORLD_SEED)
	var mid := Gen._fbm(ox * 0.0028, oz * 0.0028, 3, Cfg.WORLD_SEED + 311)
	var fine := Gen._fbm(ox * 0.0082, oz * 0.0082, 2, Cfg.WORLD_SEED + 521)
	var ridge_main := _ridged_fbm(wx_w * 0.00135, wz_w * 0.00135, 4, Cfg.WORLD_SEED + 719)
	var ridge_sharp := _ridged_fbm(wx_w * 0.0034, wz_w * 0.0034, 3, Cfg.WORLD_SEED + 1103)

	var y := 3.0 + macro * 6.5 + mid * 2.5 + fine * 1.2

	# Himalayas, Karakoram & Tibetan Plateau
	var him_front := 29.6 - 0.14 * clampf(lon - 77.0, 0.0, 20.0) + 0.55 * clampf(77.0 - lon, 0.0, 8.0)
	var him_warp := (Gen._fbm(ox * 0.00058, oz * 0.00058, 2, 913) - 0.5) * 1.2
	var him_t := smoothstep(him_front - 1.3 + him_warp, him_front + 2.0 + him_warp, lat)
	var high_him := smoothstep(him_front + 1.2 + him_warp, him_front + 5.2 + him_warp, lat)
	var far_north := smoothstep(32.5, 36.8, lat)
	if him_t > 0.001 or far_north > 0.001:
		y += him_t * (28.0 + 58.0 * ridge_main + 24.0 * ridge_sharp + 16.0 * macro)
		y += high_him * (56.0 + 135.0 * ridge_main + 68.0 * ridge_sharp + 24.0 * mid)
		y += far_north * (38.0 + 82.0 * ridge_main + 36.0 * ridge_sharp)

	# Aravalli Range
	var arav_warp := (mid - 0.5) * 0.7
	var arav_line := 73.7 + (lat - 24.3) * 0.84 + arav_warp
	var arav_t := smoothstep(23.5, 24.8, lat) * (1.0 - smoothstep(27.8, 29.2, lat)) * (1.0 - smoothstep(0.0, 1.15, absf(lon - arav_line)))
	if arav_t > 0.001:
		y += arav_t * (14.0 + 44.0 * ridge_main + 20.0 * ridge_sharp)

	# Central Highlands (Vindhya / Satpura / Chota Nagpur)
	var c_warp := (macro - 0.5) * 1.8
	var central_t := smoothstep(19.4, 21.4, lat + c_warp) * (1.0 - smoothstep(23.8, 25.4, lat + c_warp)) \
		* smoothstep(74.4, 76.8, lon + c_warp * 0.6) * (1.0 - smoothstep(83.6, 86.2, lon + c_warp * 0.6))
	if central_t > 0.001:
		y += central_t * (10.0 + 34.0 * ridge_main + 16.0 * ridge_sharp + 8.0 * mid)

	# Northeast Hills + Brahmaputra Valley
	var ne_t := smoothstep(89.0, 91.2, lon) * smoothstep(21.4, 23.6, lat)
	if ne_t > 0.001:
		var b_valley := 1.0 - smoothstep(0.0, 0.82, absf(lat - (26.15 + (lon - 90.0) * 0.30 + (macro - 0.5) * 0.45)))
		y += (1.0 - b_valley * 0.86) * ne_t * (26.0 + 82.0 * ridge_main + 42.0 * ridge_sharp + 14.0 * mid)

	# Western Ghats, Nilgiris, Deccan, Eastern Ghats
	if lat < 20.8:
		var g_warp := (macro - 0.5) * 0.55
		var ghat_lon := lerpf(73.42, 77.15, clampf((20.3 - lat) / 11.8, 0.0, 1.0)) + g_warp
		var ghat_band := (1.0 - smoothstep(0.0, 1.05, absf(lon - ghat_lon))) * smoothstep(8.5, 10.2, lat) * (1.0 - smoothstep(19.6, 21.0, lat))
		if ghat_band > 0.001:
			var nilgiri := 1.0 - smoothstep(0.0, 1.6, Vector2(lat - 11.4, lon - 76.7).length())
			y += ghat_band * (30.0 + 68.0 * ridge_main + 30.0 * ridge_sharp + nilgiri * 42.0)

		var dec_warp := (macro - 0.5) * 1.4
		var deccan := smoothstep(ghat_lon + 0.25, ghat_lon + 1.6, lon) * (1.0 - smoothstep(79.2, 82.0, lon + dec_warp)) \
			* smoothstep(10.0, 13.5, lat + dec_warp) * (1.0 - smoothstep(19.5, 22.0, lat + dec_warp))
		if deccan > 0.001:
			y += deccan * (16.0 + 18.0 * macro + 14.0 * ridge_main)

		var eg_lon := lerpf(79.5, 85.2, clampf((lat - 13.5) / 7.2, 0.0, 1.0)) + (mid - 0.5) * 0.65
		var eg_band := (1.0 - smoothstep(0.0, 0.95, absf(lon - eg_lon))) * smoothstep(13.2, 15.0, lat) * (1.0 - smoothstep(19.8, 21.6, lat))
		if eg_band > 0.001:
			y += eg_band * (18.0 + 36.0 * ridge_main + 16.0 * ridge_sharp)

	# Balochistan / Suleiman ranges
	var baloch := (1.0 - smoothstep(66.5, 69.8, lon)) * smoothstep(25.0, 27.5, lat)
	if baloch > 0.001:
		y += baloch * (24.0 + 54.0 * ridge_main + 24.0 * ridge_sharp)

	# Thar rolling dunes
	var thar_d := smoothstep(24.0, 25.8, lat) * (1.0 - smoothstep(28.5, 30.2, lat)) * (1.0 - smoothstep(72.8, 75.5, lon))
	if thar_d > 0.001:
		y += thar_d * (6.0 + 10.0 * mid + 6.0 * fine)

	return y


func _sample_f32_bilinear(arr: PackedFloat32Array, sz: int, u: float, v: float) -> float:
	var fx := clampf(u * float(sz) - 0.5, 0.0, float(sz - 1) - 1e-4)
	var fy := clampf(v * float(sz) - 0.5, 0.0, float(sz - 1) - 1e-4)
	var ix := int(floor(fx))
	var iy := int(floor(fy))
	var tx := fx - float(ix)
	var ty := fy - float(iy)
	var r0 := iy * sz
	var r1 := (iy + 1) * sz
	return lerpf(
		lerpf(arr[r0 + ix], arr[r0 + ix + 1], tx),
		lerpf(arr[r1 + ix], arr[r1 + ix + 1], tx),
		ty
	)


func _run() -> void:
	var t0 := Time.get_ticks_msec()
	Cfg._ensure_geo()

	var land_hi := PackedByteArray()
	land_hi.resize(OUT_SIZE * OUT_SIZE)
	land_hi.fill(0)
	var india_hi := PackedByteArray()
	india_hi.resize(OUT_SIZE * OUT_SIZE)
	india_hi.fill(0)

	var coast_orig := _unexpand_poly(Cfg.shoreline())
	var mainland := PackedVector2Array([Vector2(ATLAS_MIN.x - 500.0, coast_orig[0].y)])
	mainland.append_array(coast_orig)
	mainland.append(Vector2(ATLAS_MAX.x + 500.0, coast_orig[coast_orig.size() - 1].y))
	mainland.append(Vector2(ATLAS_MAX.x + 500.0, ATLAS_MIN.y - 500.0))
	mainland.append(Vector2(ATLAS_MIN.x - 500.0, ATLAS_MIN.y - 500.0))
	_fill_polygon_mask_orig(land_hi, OUT_SIZE, mainland, 1)

	var india_orig := _unexpand_poly(Cfg.india_polygon())
	_fill_polygon_mask_orig(india_hi, OUT_SIZE, india_orig, 1)

	var sl_poly := PackedVector2Array()
	for ll_pt in SRI_LANKA_LATLON:
		sl_poly.append(_latlon_to_orig(float(ll_pt[0]), float(ll_pt[1])))
	_fill_polygon_mask_orig(land_hi, OUT_SIZE, sl_poly, 1)

	var isl_polys := Cfg.island_polygons()
	for isl_id: String in isl_polys:
		var ip := _unexpand_poly(isl_polys[isl_id])
		_fill_polygon_mask_orig(land_hi, OUT_SIZE, ip, 1)
		_fill_polygon_mask_orig(india_hi, OUT_SIZE, ip, 1)

	var t1 := Time.get_ticks_msec()
	print("BAKE Masks built in %d ms" % (t1 - t0))

	var ocean_dist := PackedFloat32Array()
	ocean_dist.resize(GRID_SIZE * GRID_SIZE)
	var land_dist := PackedFloat32Array()
	land_dist.resize(GRID_SIZE * GRID_SIZE)
	var big := float(GRID_SIZE * 4)

	for gz in range(GRID_SIZE):
		var hz := gz * 2
		for gx in range(GRID_SIZE):
			var hx := gx * 2
			var land_sum := land_hi[hz * OUT_SIZE + hx] + land_hi[hz * OUT_SIZE + hx + 1] \
				+ land_hi[(hz + 1) * OUT_SIZE + hx] + land_hi[(hz + 1) * OUT_SIZE + hx + 1]
			var idx := gz * GRID_SIZE + gx
			if land_sum >= 2:
				ocean_dist[idx] = 0.0
				land_dist[idx] = big
			else:
				ocean_dist[idx] = big
				land_dist[idx] = 0.0

	_chamfer_distance(ocean_dist, GRID_SIZE)
	_chamfer_distance(land_dist, GRID_SIZE)

	var step_m := ATLAS_SPAN.x / float(GRID_SIZE)
	var step_z := ATLAS_SPAN.y / float(GRID_SIZE)
	var heights := PackedFloat32Array()
	heights.resize(GRID_SIZE * GRID_SIZE)

	for gz in range(GRID_SIZE):
		var oz := ATLAS_MIN.y + (float(gz) + 0.5) * step_z
		for gx in range(GRID_SIZE):
			var ox := ATLAS_MIN.x + (float(gx) + 0.5) * step_m
			var ll := _orig_to_latlon(ox, oz)
			heights[gz * GRID_SIZE + gx] = _natural_height(ox, oz, ll.x, ll.y)

	var t2 := Time.get_ticks_msec()
	print("BAKE Heightfield & Chamfer built in %d ms" % (t2 - t1))

	var out_step_x := ATLAS_SPAN.x / float(OUT_SIZE)
	var out_step_z := ATLAS_SPAN.y / float(OUT_SIZE)
	var sun_dir := Vector3(-0.62, 0.54, -0.57).normalized()

	var col_shoal := Color("34cdc4")
	var col_shelf := Color("197da0")
	var col_slope := Color("0d4c77")
	var col_abyss := Color("072643")
	var col_trench := Color("04182c")

	var col_plain_deep := Color("2e6432")
	var col_plain_mid := Color("4c7f3c")
	var col_plain_warm := Color("769648")
	var col_deccan := Color("7f8249")
	var col_deccan_ochre := Color("a48e58")
	var col_thar_gold := Color("d6b26d")
	var col_thar_light := Color("e6cb90")
	var col_thar_shade := Color("b88b50")
	var col_kutch := Color("ded8cb")
	var col_alpine := Color("2a5033")
	var col_rock_warm := Color("75685a")
	var col_rock_cool := Color("636a70")
	var col_snow := Color("f2f7fc")
	var col_snow_shd := Color("a4bcd4")
	var col_beach := Color("dcc48c")
	var col_neighbor_tint := Color("2d3b38")

	var buf := PackedByteArray()
	buf.resize(OUT_SIZE * OUT_SIZE * 3)

	for pz in range(OUT_SIZE):
		var oz := ATLAS_MIN.y + (float(pz) + 0.5) * out_step_z
		var v := (float(pz) + 0.5) / float(OUT_SIZE)
		var row_off := pz * OUT_SIZE
		for px in range(OUT_SIZE):
			var ox := ATLAS_MIN.x + (float(px) + 0.5) * out_step_x
			var u := (float(px) + 0.5) / float(OUT_SIZE)
			var p_idx := row_off + px
			var final_col: Color

			if land_hi[p_idx] == 0:
				var od_m := _sample_f32_bilinear(ocean_dist, GRID_SIZE, u, v) * step_m
				var seabed_a := Gen._fbm(ox * 0.00062, oz * 0.00062, 3, Cfg.WORLD_SEED + 409)
				var seabed_b := Gen._fbm(ox * 0.0022, oz * 0.0022, 2, Cfg.WORLD_SEED + 613)
				var od_eff := od_m * (0.82 + 0.30 * seabed_a + 0.12 * seabed_b)
				if od_eff < 180.0:
					final_col = col_shoal.lerp(col_shelf, smoothstep(0.0, 180.0, od_eff))
				elif od_eff < 1100.0:
					final_col = col_shelf.lerp(col_slope, smoothstep(180.0, 1100.0, od_eff))
				elif od_eff < 3600.0:
					final_col = col_slope.lerp(col_abyss, smoothstep(1100.0, 3600.0, od_eff))
				else:
					final_col = col_abyss.lerp(col_trench, smoothstep(3600.0, 8800.0, od_eff))
				if od_m < 140.0:
					final_col = final_col.lerp(Color("4de0d6"), (1.0 - smoothstep(0.0, 140.0, od_m)) * 0.45)
				var s_var := (seabed_a * 0.7 + seabed_b * 0.3 - 0.5) * 0.10
				final_col.r = clampf(final_col.r + s_var * 0.35, 0.0, 1.0)
				final_col.g = clampf(final_col.g + s_var * 0.65, 0.0, 1.0)
				final_col.b = clampf(final_col.b + s_var, 0.0, 1.0)
			else:
				var ll := _orig_to_latlon(ox, oz)
				var lat := ll.x
				var lon := ll.y
				var h := _sample_f32_bilinear(heights, GRID_SIZE, u, v)

				var warp_a := Gen._fbm(ox * 0.00058, oz * 0.00058, 3, 1777) - 0.5
				var warp_b := Gen._fbm(ox * 0.00058, oz * 0.00058, 3, 2887) - 0.5
				var lat_w := lat + warp_a * 2.2
				var lon_w := lon + warp_b * 2.2

				var micro := Gen._fbm(ox * 0.0046, oz * 0.0046, 3, Cfg.WORLD_SEED + 733)
				var patch := Gen._fbm(ox * 0.00125, oz * 0.00125, 2, Cfg.WORLD_SEED + 211)
				var detail_fine := Gen._fbm(ox * 0.013, oz * 0.013, 2, Cfg.WORLD_SEED + 997)

				var du := 1.0 / float(GRID_SIZE)
				var hx0 := _sample_f32_bilinear(heights, GRID_SIZE, u - du, v)
				var hx1 := _sample_f32_bilinear(heights, GRID_SIZE, u + du, v)
				var hz0 := _sample_f32_bilinear(heights, GRID_SIZE, u, v - du)
				var hz1 := _sample_f32_bilinear(heights, GRID_SIZE, u, v + du)
				var nrm := Vector3(hx0 - hx1, 2.0 * step_m * 0.62, hz0 - hz1).normalized()
				var steep := 1.0 - maxf(0.0, nrm.y)
				var ndotl := clampf(nrm.dot(sun_dir), 0.0, 1.0)
				var shade := 0.52 + 0.72 * ndotl
				var cool_ao := clampf(1.0 - ndotl, 0.0, 1.0) * 0.16

				var land_col := col_plain_deep.lerp(col_plain_mid, smoothstep(0.20, 0.78, patch * 0.65 + micro * 0.35))
				land_col = land_col.lerp(col_plain_warm, smoothstep(0.55, 0.92, micro * 0.7 + detail_fine * 0.3) * 0.42)

				var ghat_lon := lerpf(73.1, 77.0, clampf((20.3 - lat) / 12.0, 0.0, 1.0))
				var deccan_m := smoothstep(ghat_lon + 0.35, ghat_lon + 1.85, lon_w) \
					* (1.0 - smoothstep(79.6, 82.8, lon_w)) \
					* smoothstep(9.8, 13.5, lat_w) * (1.0 - smoothstep(20.5, 24.0, lat_w))
				land_col = land_col.lerp(col_deccan.lerp(col_deccan_ochre, smoothstep(0.25, 0.78, patch * 0.6 + micro * 0.4)), deccan_m * 0.85)

				var ghats_m := (1.0 - smoothstep(0.0, 1.4, absf(lon_w - (ghat_lon + 0.35)))) * (1.0 - smoothstep(18.5, 21.2, lat_w))
				var ne_m := smoothstep(88.2, 91.0, lon_w) * smoothstep(21.5, 24.0, lat_w)
				land_col = land_col.lerp(col_plain_deep.darkened(0.14), clampf(maxf(ghats_m, ne_m * 0.85), 0.0, 1.0) * 0.72)

				var thar_m := smoothstep(23.8, 25.8, lat_w) * (1.0 - smoothstep(28.5, 30.8, lat_w)) * (1.0 - smoothstep(72.6, 75.8, lon_w))
				if thar_m > 0.01:
					var dune_a := Gen._fbm(ox * 0.0036 + warp_b * 1.4, oz * 0.0023 + warp_a * 1.4, 3, 4441)
					var dune_b := Gen._fbm(ox * 0.0096 - dune_a * 1.2, oz * 0.0072 + dune_a * 1.2, 2, 5557)
					var dune_c := col_thar_shade.lerp(col_thar_gold, smoothstep(0.18, 0.65, dune_a))
					dune_c = dune_c.lerp(col_thar_light, smoothstep(0.55, 0.90, dune_b * 0.6 + dune_a * 0.4) * 0.72)
					land_col = land_col.lerp(dune_c, thar_m * 0.94)

				var guj_m := (1.0 - smoothstep(71.8, 75.0, lon_w)) * smoothstep(20.2, 22.0, lat_w) * (1.0 - smoothstep(23.8, 25.4, lat_w))
				if guj_m > 0.01:
					land_col = land_col.lerp(col_deccan_ochre.lerp(col_thar_gold, 0.40), guj_m * 0.65)

				var k_dx := (lon - 69.7 + warp_b * 0.7) / 1.45
				var k_dz := (lat - 23.85 + warp_a * 0.45) / 0.58
				var kutch_m := (1.0 - smoothstep(0.45, 1.05, sqrt(k_dx * k_dx + k_dz * k_dz))) * (1.0 - smoothstep(6.0, 16.0, h))
				if kutch_m > 0.01:
					land_col = land_col.lerp(col_kutch.lerp(Color("c9c0ae"), micro * 0.42), kutch_m * 0.88)

				var him_zone := smoothstep(27.0, 30.8, lat_w)
				land_col = land_col.lerp(col_alpine, clampf(smoothstep(18.0, 48.0, h) * him_zone, 0.0, 1.0) * 0.85)
				var rock_col := col_rock_warm.lerp(col_rock_cool, him_zone * 0.78)
				land_col = land_col.lerp(rock_col, clampf(smoothstep(0.16, 0.50, steep + smoothstep(32.0, 88.0, h) * 0.34), 0.0, 1.0) * 0.82)

				var snow_m := smoothstep(74.0, 128.0, h + (micro - 0.5) * 26.0) * smoothstep(26.8, 30.5, lat_w) * clampf(1.0 - steep * 0.42, 0.35, 1.0)
				var snow_lit := col_snow_shd.lerp(col_snow, clampf(0.18 + 0.92 * ndotl, 0.0, 1.0))

				land_col *= (0.86 + 0.28 * (micro * 0.65 + detail_fine * 0.35))

				var ld_m := _sample_f32_bilinear(land_dist, GRID_SIZE, u, v) * step_m
				if ld_m < 85.0 and snow_m < 0.05:
					land_col = land_col.lerp(col_beach, (1.0 - smoothstep(0.0, 85.0, ld_m)) * (1.0 - smoothstep(5.0, 18.0, h)) * 0.58)

				final_col = Color(
					clampf(land_col.r * shade - cool_ao * 0.05, 0.0, 1.0),
					clampf(land_col.g * shade - cool_ao * 0.01, 0.0, 1.0),
					clampf(land_col.b * shade + cool_ao * 0.11, 0.0, 1.0)
				)
				if snow_m > 0.01:
					final_col = final_col.lerp(snow_lit, clampf(snow_m, 0.0, 1.0))

				if india_hi[p_idx] == 0:
					var lum := final_col.r * 0.30 + final_col.g * 0.59 + final_col.b * 0.11
					var muted := Color(lum, lum, lum).lerp(col_neighbor_tint, 0.42)
					final_col = muted.lerp(final_col, 0.36) * 0.72

			var o3 := p_idx * 3
			buf[o3] = clampi(int(round(final_col.r * 255.0)), 0, 255)
			buf[o3 + 1] = clampi(int(round(final_col.g * 255.0)), 0, 255)
			buf[o3 + 2] = clampi(int(round(final_col.b * 255.0)), 0, 255)

	var img := Image.create_from_data(OUT_SIZE, OUT_SIZE, false, Image.FORMAT_RGB8, buf)
	var err := img.save_png(OUT_PATH)
	var t3 := Time.get_ticks_msec()
	if err != OK:
		print("FAIL save_png err=%d path=%s" % [err, OUT_PATH])
		quit(1)
		return
	print("PASS Baked undistorted India relief map to %s (%dx%d RGB8) in %d ms" % [OUT_PATH, OUT_SIZE, OUT_SIZE, t3 - t0])
	quit(0)
