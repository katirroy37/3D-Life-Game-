class_name World10KmGenerator
extends RefCounted
## Deterministic 50 km x 50 km (2500 km^2) India open-world terrain, road, river, bridge,
## island, landmark & regional Indian vegetation generator.
## Design principles:
## - Single shared terrain height query `sample_height(x, z)` used by visuals, collision, roads,
##   bridges, vegetation, props, teleports and respawns.
## - Exact Bihar Village perimeter match (0.000 m seam error against GradedLandscapeHeightMap.res).
## - Pure math + immutable PackedFloat32Array sampling -> 100% thread-safe for worker threads.
## - Tile vertices strictly relative to tile origin (0..250 m) -> sub-millimetre local precision at +-10 km.
## - ZERO Oak Trees anywhere; authentic regional Indian species only.

const Cfg := preload("res://environment/world_10km_config.gd")
const SurfMesh := preload("res://environment/ocean/surf_mesh.gd")

# STRICT PROHIBITION: Oak trees are permanently forbidden in this project.
const ALLOWED_TREE_SPECIES: Array[String] = [
	"mango_a", "neem_a", "palm_a", "bamboo_a", "banyan",
	"pine_a", "deodar_a", "acacia_a", "date_palm_a",
	"banana_a", "teak_a", "peepal_a", "casuarina_a",
]

# Shared village heightmap cache (loaded once on main thread, read-only across threads).
var _vhm_ready := false
var _vhm_data := PackedFloat32Array()
var _vhm_w := 641
var _vhm_d := 561

# Lightweight 40000-cell world index (built once at startup, zero nodes created).
var world_index: Array[Dictionary] = []

# Shared main-thread materials & asset meshes (reused across all tiles, zero duplicate VRAM).
var _assets_loaded := false
var _mat_soil_near: Material = null
var _mat_soil_far: Material = null
var _mat_water: Material = null
var _mat_ocean: Material = null
var highways := preload("res://environment/highways/highway.gd").new()
var _mat_shoulder: StandardMaterial3D = null
var _mat_concrete: StandardMaterial3D = null
var _mat_rail: StandardMaterial3D = null
var _mat_wood: StandardMaterial3D = null
var _mat_stone: StandardMaterial3D = null
var _mat_sandstone: StandardMaterial3D = null
var _mat_plaster: StandardMaterial3D = null
var _mat_roof_red: StandardMaterial3D = null
var _mat_roof_tin: StandardMaterial3D = null
var _mat_awning_a: StandardMaterial3D = null
var _mat_awning_b: StandardMaterial3D = null
var _mat_boulder: StandardMaterial3D = null
var _boulder_mesh: ArrayMesh = null

var _tree_lod0: Dictionary = {} # species -> Mesh
var _tree_lod1: Dictionary = {} # species -> Mesh
var _grass_meshes: Dictionary = {} # kind -> Mesh
var _crop_meshes: Dictionary = {} # kind -> Mesh
var _house_mesh: Mesh = null
var _missing_resources: Array[String] = []


func ocean_materials() -> Array[ShaderMaterial]:
	return [_mat_ocean as ShaderMaterial, _mat_soil_near as ShaderMaterial]


func init_shared_data() -> void:
	Cfg.ensure_roads_built()
	_load_village_heightmap()
	if world_index.is_empty():
		highways.setup(load("res://environment/assets/p1/terrain_detail_tex.res"))
		_build_world_index()


func ensure_main_thread_assets() -> void:
	init_shared_data()
	if _assets_loaded:
		return
	_assets_loaded = true
	_missing_resources.clear()

	# Terrain shaders reusing the existing village detail texture (zero extra VRAM)
	var detail_tex := _safe_load("res://environment/assets/p1/terrain_detail_tex.res") as Texture2D
	var sh_near := _safe_load("res://environment/terrain/soil_10km.gdshader") as Shader
	var sh_far := _safe_load("res://environment/terrain/soil_10km_far.gdshader") as Shader
	if sh_near != null and detail_tex != null:
		var sm := ShaderMaterial.new()
		sm.shader = sh_near
		sm.set_shader_parameter("detail", detail_tex)
		_mat_soil_near = sm
	else:
		_mat_soil_near = _make_std_mat(Color("5b6e3f"), 0.94)

	if sh_far != null and detail_tex != null:
		var smf := ShaderMaterial.new()
		smf.shader = sh_far
		smf.set_shader_parameter("detail", detail_tex)
		_mat_soil_far = smf
	else:
		_mat_soil_far = _mat_soil_near

	var sh_water := _safe_load("res://environment/river_water_10km.gdshader") as Shader
	if sh_water != null:
		var wm := ShaderMaterial.new()
		wm.shader = sh_water
		_mat_water = wm
	else:
		var fw := _make_std_mat(Color("206678"), 0.15)
		fw.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		fw.albedo_color.a = 0.85
		_mat_water = fw

	var sh_ocean := _safe_load("res://environment/ocean_sagar.gdshader") as Shader
	if sh_ocean != null:
		var om := ShaderMaterial.new()
		om.shader = sh_ocean
		_mat_ocean = om
	else:
		_mat_ocean = _mat_water

	_mat_shoulder = _make_std_mat(Color("9c9172"), 0.94)
	_mat_concrete = _make_std_mat(Color("8c897e"), 0.92)
	_mat_rail = _make_std_mat(Color("536461"), 0.52)
	_mat_wood = _make_std_mat(Color("6e4524"), 0.85)
	_mat_stone = _make_std_mat(Color("6f6a61"), 0.95)
	_mat_sandstone = _make_std_mat(Color("c99c5e"), 0.92)
	_mat_plaster = _make_std_mat(Color("dfd1b7"), 0.91)
	_mat_roof_red = _make_std_mat(Color("a8442c"), 0.86)
	_mat_roof_tin = _make_std_mat(Color("6d7f89"), 0.58)
	_mat_awning_a = _make_std_mat(Color("d97706"), 0.88)
	_mat_awning_b = _make_std_mat(Color("1d7a64"), 0.88)
	_mat_boulder = _make_std_mat(Color("756d63"), 0.95)
	_boulder_mesh = _build_boulder_mesh()

	# Load ONLY approved regional Indian tree species (ZERO Oak Trees!).
	for sp: String in ALLOWED_TREE_SPECIES:
		assert(not sp.to_lower().contains("oak"), "Oak trees are strictly prohibited!")
		var m0 := _safe_load("res://environment/assets/p1/trees/%s_lod0_p1.res" % sp) as Mesh
		var m1 := _safe_load("res://environment/assets/p1/trees/%s_lod1_p1.res" % sp) as Mesh
		if m0 != null:
			_tree_lod0[sp] = m0
		if m1 != null:
			_tree_lod1[sp] = m1
		elif m0 != null:
			_tree_lod1[sp] = m0

	# Existing mobile-optimized grass & crop meshes
	for gk: String in ["short", "medium", "tall", "dry", "wildflower"]:
		var g_path := "res://environment/vegetation/meshes/mobile_nat_wildflower.res" if gk == "wildflower" else ("res://environment/vegetation/meshes/mobile_nat_grass_%s.res" % gk)
		var gm := _safe_load(g_path) as Mesh
		if gm != null:
			_grass_meshes[gk] = gm

	for ck: String in ["paddy", "wheat", "mustard"]:
		var cm := _safe_load("res://environment/vegetation/meshes/mobile_crop_%s.res" % ck) as Mesh
		if cm != null:
			_crop_meshes[ck] = cm

	_house_mesh = _safe_load("res://environment/assets/p1/NeighbourHouse_p1.res") as Mesh


func _safe_load(path: String) -> Resource:
	if not ResourceLoader.exists(path):
		_missing_resources.append(path)
		return null
	var res := load(path)
	if res == null:
		_missing_resources.append(path)
	return res


func get_missing_resources() -> Array[String]:
	return _missing_resources.duplicate()


func get_loaded_tree_species() -> Array[String]:
	var out: Array[String] = []
	for k: String in _tree_lod0.keys():
		out.append(k)
	out.sort()
	return out


func get_warmup_materials() -> Array[Material]:
	ensure_main_thread_assets()
	var out: Array[Material] = []
	for m in [_mat_soil_near, _mat_soil_far, _mat_water, _mat_ocean, highways.material]:
		if m != null:
			out.append(m)
	return out


func _make_std_mat(col: Color, rough := 0.9) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m


func _load_village_heightmap() -> void:
	if _vhm_ready:
		return
	var hm := _safe_load("res://environment/highways/village_ground.res") as HeightMapShape3D
	if hm != null and hm.map_data.size() > 0:
		_vhm_w = hm.map_width
		_vhm_d = hm.map_depth
		_vhm_data = hm.map_data.duplicate()
		_vhm_ready = true


func _build_world_index() -> void:
	world_index.clear()
	world_index.resize(Cfg.TOTAL_CELLS)
	var bridges := Cfg.get_bridges()
	var cities := Cfg.get_future_cities()

	# Pre-map landmarks, island landmarks & reserved city pads into tiles in O(N) instead of O(40000 * N)
	var tile_landmarks: Dictionary = {}
	for lm: Dictionary in Cfg.LANDMARK_ZONES:
		var tid := Cfg.world_to_cell_id((lm["center"] as Vector2).x, (lm["center"] as Vector2).y)
		if tid >= 0:
			tile_landmarks[tid] = String(lm["id"])
	# Also register island beach shelters for Andaman (Port Blair) and Lakshadweep (Kavaratti)
	for isl_lm in [["andaman_islands", Vector2(18042.594, 19783.966)], ["lakshadweep", Vector2(-20404.620, 20921.535)]]:
		var itid := Cfg.world_to_cell_id((isl_lm[1] as Vector2).x, (isl_lm[1] as Vector2).y)
		if itid >= 0 and not tile_landmarks.has(itid):
			tile_landmarks[itid] = String(isl_lm[0])

	var tile_cities: Dictionary = {}
	for cid: String in cities:
		var cp: Vector2 = cities[cid]["pos"]
		var ctid := Cfg.world_to_cell_id(cp.x, cp.y)
		if ctid >= 0 and not tile_landmarks.has(ctid):
			tile_cities[ctid] = cid

	var tile_bridges: Dictionary = {}
	for bi in range(bridges.size()):
		var bc: Vector2 = bridges[bi]["center"]
		var btid := Cfg.world_to_cell_id(bc.x, bc.y)
		if btid >= 0:
			var barr: PackedInt32Array = tile_bridges.get(btid, PackedInt32Array())
			barr.append(bi)
			tile_bridges[btid] = barr

	for cz in range(Cfg.GRID_ROWS):
		for cx in range(Cfg.GRID_COLS):
			var cell := Vector2i(cx, cz)
			var tid := cz * Cfg.GRID_COLS + cx
			var origin := Cfg.cell_origin(cell)
			var center := Cfg.cell_center(cell)
			var rect := Cfg.cell_rect(cell)
			var vrel := Cfg.cell_village_relation(cell)
			var biome := Cfg.dominant_biome(center.x, center.z)
			var road_segs := Cfg.get_tile_road_segment_ids(tid)
			var has_road := not road_segs.is_empty()

			# Fast conservative water check across tile corners & center
			var has_water := false
			if vrel != Cfg.VILLAGE_FULL:
				for sx: float in [0.0, 0.5, 1.0]:
					for sz: float in [0.0, 0.5, 1.0]:
						var wx := rect.position.x + sx * Cfg.TILE_SIZE
						var wz := rect.position.y + sz * Cfg.TILE_SIZE
						if Cfg.water_signed_distance(wx, wz) < 60.0:
							has_water = true
							break
					if has_water:
						break

			var br_ids: PackedInt32Array = tile_bridges.get(tid, PackedInt32Array())
			var lm_id: String = String(tile_landmarks.get(tid, ""))
			var city_id: String = String(tile_cities.get(tid, ""))

			var nbs := PackedInt32Array()
			if cx > 0: nbs.append(tid - 1)
			if cx < Cfg.GRID_COLS - 1: nbs.append(tid + 1)
			if cz > 0: nbs.append(tid - Cfg.GRID_COLS)
			if cz < Cfg.GRID_ROWS - 1: nbs.append(tid + Cfg.GRID_COLS)

			world_index[tid] = {
				"id": tid,
				"cell": cell,
				"origin": origin,
				"bounds": rect,
				"village_rel": vrel,
				"biome": biome,
				"has_road": has_road,
				"has_water": has_water,
				"bridge_ids": br_ids,
				"landmark_id": lm_id,
				"city_id": city_id,
				"neighbors": nbs,
			}


func get_cell_meta(cell: Vector2i) -> Dictionary:
	var tid := Cfg.cell_to_id(cell)
	if tid < 0 or tid >= world_index.size():
		return {}
	return world_index[tid]


# --- Pure Deterministic Math Noise (Thread-Safe, Platform-Identical) ---

static func _hash2(ix: int, iz: int, seed_val: int) -> float:
	var n: int = (ix * 374761393 + iz * 668265263 + seed_val * 1442695041) & 0x7FFFFFFF
	n = (n ^ (n >> 13)) * 1274126177
	n = n ^ (n >> 16)
	return float(n & 0xFFFF) / 65535.0


static func _value_noise(x: float, z: float, seed_val: int) -> float:
	var ix := int(floor(x))
	var iz := int(floor(z))
	var fx := x - float(ix)
	var fz := z - float(iz)
	var ux := fx * fx * (3.0 - 2.0 * fx)
	var uz := fz * fz * (3.0 - 2.0 * fz)
	var a := _hash2(ix, iz, seed_val)
	var b := _hash2(ix + 1, iz, seed_val)
	var c := _hash2(ix, iz + 1, seed_val)
	var d := _hash2(ix + 1, iz + 1, seed_val)
	return lerpf(lerpf(a, b, ux), lerpf(c, d, ux), uz)


static func _fbm(x: float, z: float, octaves: int, seed_val: int) -> float:
	var val := 0.0
	var amp := 0.5
	var freq := 1.0
	var norm := 0.0
	for _o in range(octaves):
		val += _value_noise(x * freq, z * freq, seed_val) * amp
		norm += amp
		amp *= 0.5
		freq *= 2.03
		seed_val += 97
	return val / maxf(norm, 1e-5)


static func _ridged(x: float, z: float, seed_val: int) -> float:
	var n := _value_noise(x, z, seed_val)
	var r := 1.0 - absf(n * 2.0 - 1.0)
	return r * r


# --- Single Common Terrain Height Query (Visuals, Collision, Roads, Vegetation, Spawns) ---

func sample_village_height(x: float, z: float) -> float:
	if not _vhm_ready:
		return 0.7
	var cx := clampf(x, Cfg.VILLAGE_MIN_X, Cfg.VILLAGE_MAX_X)
	var cz := clampf(z, Cfg.VILLAGE_MIN_Z, Cfg.VILLAGE_MAX_Z)
	var fx := (cx - Cfg.VILLAGE_MIN_X) / 2.5
	var fz := (cz - Cfg.VILLAGE_MIN_Z) / 2.5
	var ix := clampi(int(floor(fx)), 0, _vhm_w - 2)
	var iz := clampi(int(floor(fz)), 0, _vhm_d - 2)
	var tx := clampf(fx - float(ix), 0.0, 1.0)
	var tz := clampf(fz - float(iz), 0.0, 1.0)
	var h00 := _vhm_data[iz * _vhm_w + ix] * 2.5
	var h10 := _vhm_data[iz * _vhm_w + ix + 1] * 2.5
	var h01 := _vhm_data[(iz + 1) * _vhm_w + ix] * 2.5
	var h11 := _vhm_data[(iz + 1) * _vhm_w + ix + 1] * 2.5
	return lerpf(lerpf(h00, h10, tx), lerpf(h01, h11, tx), tz)


func _macro_land_height(x: float, z: float) -> float:
	# Multi-region realistic Indian topography using smooth geographical latitude/longitude masks.
	var isl := Cfg.island_info_at(x, z)
	if not isl.is_empty():
		var max_h: float = float(isl["max_h"])
		var oc := maxf(0.0, Cfg.ocean_signed_distance(x, z))
		var dome := smoothstep(0.0, 120.0, oc)
		var hill := _fbm(x * 0.0045, z * 0.0045, 2, Cfg.WORLD_SEED + 881)
		return 1.2 + dome * max_h * (0.45 + 0.55 * hill)

	var ll := Cfg.world_to_latlon(x, z) # Vector2(lat, lon)
	var lat := ll.x
	var lon := ll.y

	var macro := _fbm(x * 0.00038, z * 0.00038, 3, Cfg.WORLD_SEED)
	var mid := _fbm(x * 0.0017, z * 0.0017, 2, Cfg.WORLD_SEED + 311)
	var ridge := _ridged(x * 0.00062, z * 0.00062, Cfg.WORLD_SEED + 719)
	var ridge2 := _ridged(x * 0.00145, z * 0.00145, Cfg.WORLD_SEED + 1103)

	# Base fertile Gangetic / coastal lowland plain (~2..10 m)
	var y := 2.2 + macro * 6.5 + mid * 2.0

	# 1. NORTHERN HIMALAYAS & KARAKORAM (Kashmir, Ladakh, Himachal, Uttarakhand, Sikkim, Arunachal + northern frontier)
	# Arc follows the real Himalayan front from Jammu (32N, 74E) -> Dehradun (30N, 78E) -> Sikkim/Arunachal (27.5N, 90..97E)
	var him_front := 29.8 - 0.14 * clampf(lon - 77.0, 0.0, 20.0) + 0.45 * clampf(77.0 - lon, 0.0, 6.0)
	var him_t := smoothstep(him_front - 1.1, him_front + 2.4, lat)
	var high_him := smoothstep(him_front + 1.6, him_front + 5.8, lat)
	var far_north := smoothstep(-21500.0, -24850.0, z)
	if him_t > 0.001 or far_north > 0.001:
		var foothills := him_t * (28.0 + 36.0 * ridge + 18.0 * macro + 8.0 * mid)
		var peaks := high_him * (52.0 + 118.0 * ridge + 42.0 * ridge2 + 24.0 * macro)
		var frontier_wall := far_north * (45.0 + 95.0 * ridge + 30.0 * mid)
		y += foothills + peaks + frontier_wall
		# Carve broad scenic habitable mountain valleys for Srinagar (Kashmir), Leh (Ladakh) & Manali!
		var d_srinagar := Vector2(x + 14782.629, z + 20897.859).length()
		if d_srinagar < 520.0:
			y = lerpf(42.0 + mid * 4.0, y, smoothstep(160.0, 520.0, d_srinagar))
		var d_leh := Vector2(x + 9445.261, z + 20983.493).length()
		if d_leh < 480.0:
			y = lerpf(68.0 + mid * 5.0, y, smoothstep(140.0, 480.0, d_leh))
		var d_manali := Vector2(x + 10193.794, z + 18626.423).length()
		if d_manali < 420.0:
			y = lerpf(54.0 + mid * 4.5, y, smoothstep(120.0, 420.0, d_manali))

	# 2. WESTERN INDIA: Rajasthan Thar Desert Sand Dunes + Aravalli Hills + Rann of Kutch Salt Flats
	var thar_t := smoothstep(24.2, 25.5, lat) * (1.0 - smoothstep(28.5, 30.0, lat)) * (1.0 - smoothstep(73.2, 75.6, lon))
	if thar_t > 0.001:
		# Wind-sculpted longitudinal/barchan sand dunes (~5..20 m rolling dunes!)
		var warp := macro * 3.8
		var dune_a := 0.5 + 0.5 * sin(x * 0.014 + z * 0.008 + warp)
		var dune_b := 0.5 + 0.5 * cos(x * 0.023 - z * 0.017 + mid * 2.5)
		var dune_h := (dune_a * 11.5 + dune_b * 6.5) * thar_t
		y = lerpf(y, 5.5 + dune_h + macro * 6.0, thar_t * 0.85)
	# Aravalli Range (running SW->NE from Udaipur 24.5N,73.7E to Jaipur/Delhi 28N,76.8E)
	var arav_line := 73.7 + (lat - 24.5) * 0.85
	var arav_t := smoothstep(23.6, 24.8, lat) * (1.0 - smoothstep(27.8, 29.0, lat)) * (1.0 - smoothstep(0.0, 0.95, absf(lon - arav_line)))
	if arav_t > 0.001:
		y += arav_t * (18.0 + 32.0 * ridge + 10.0 * mid)
	# Rann of Kutch ultra-flat salt basin
	var kutch_t := smoothstep(23.1, 23.6, lat) * (1.0 - smoothstep(24.2, 24.8, lat)) * smoothstep(68.2, 69.0, lon) * (1.0 - smoothstep(70.8, 71.8, lon))
	if kutch_t > 0.001:
		y = lerpf(y, 1.85 + mid * 0.45, kutch_t * 0.92)

	# 3. CENTRAL INDIA HIGHLANDS (Vindhya / Satpura / Chota Nagpur plateau)
	var central_t := smoothstep(19.6, 21.4, lat) * (1.0 - smoothstep(23.8, 25.0, lat)) * smoothstep(74.8, 76.8, lon) * (1.0 - smoothstep(83.8, 85.8, lon))
	var dist_vil := Cfg.distance_outside_village(x, z)
	if central_t > 0.001 and dist_vil > 50.0:
		var c_fade := smoothstep(50.0, 650.0, dist_vil)
		y += central_t * c_fade * (12.0 + 22.0 * ridge + 10.0 * macro + 4.0 * mid)

	# 4. NORTHEAST INDIA (Meghalaya Plateau, Purvanchal & Arunachal Bamboo Hills, Brahmaputra Valley)
	var ne_t := smoothstep(89.0, 90.8, lon) * smoothstep(21.8, 24.0, lat)
	if ne_t > 0.001:
		# Keep Brahmaputra valley around Guwahati lower and drivable; raise Meghalaya/Arunachal/Nagaland hills!
		var b_valley := 1.0 - smoothstep(0.0, 0.95, absf(lat - (26.0 + (lon - 90.0) * 0.32)))
		var ne_hills := (1.0 - b_valley * 0.82) * ne_t
		y += ne_hills * (32.0 + 68.0 * ridge + 26.0 * ridge2 + 14.0 * macro) + b_valley * ne_t * 5.0

	# 5. WESTERN GHATS ESCARPMENT, NILGIRIS & DECCAN PLATEAU
	if lat < 20.5:
		var ghat_lon := lerpf(73.45, 77.15, clampf((20.3 - lat) / 11.8, 0.0, 1.0))
		var ghat_band := (1.0 - smoothstep(0.0, 0.92, absf(lon - ghat_lon))) * smoothstep(8.6, 10.2, lat) * (1.0 - smoothstep(19.4, 20.8, lat))
		if ghat_band > 0.001:
			# Nilgiri peak boost around 11.4N, 76.7E
			var nilgiri := 1.0 - smoothstep(0.0, 1.4, Vector2(lat - 11.4, lon - 76.7).length())
			y += ghat_band * (36.0 + 54.0 * ridge + 18.0 * mid + nilgiri * 36.0)
		# Deccan Plateau interior (elevated warm tableland between Western & Eastern Ghats)
		var deccan := smoothstep(ghat_lon + 0.35, ghat_lon + 1.5, lon) * (1.0 - smoothstep(79.0, 81.2, lon)) * smoothstep(10.5, 13.5, lat) * (1.0 - smoothstep(19.5, 21.5, lat))
		if deccan > 0.001:
			y += deccan * (16.0 + 14.0 * macro + 8.0 * ridge)
		# Eastern Ghats gentle hills along Andhra/Odisha inland ridge
		var eg_lon := lerpf(79.6, 85.0, clampf((lat - 13.5) / 7.0, 0.0, 1.0))
		var eg_band := (1.0 - smoothstep(0.0, 0.85, absf(lon - eg_lon))) * smoothstep(13.5, 15.0, lat) * (1.0 - smoothstep(19.8, 21.2, lat))
		if eg_band > 0.001:
			y += eg_band * (18.0 + 26.0 * ridge)

	# Broad valley depression cradling Neel Tal Lake
	var lnd := Cfg.lake_normalized_dist(x, z)
	if lnd < 2.35:
		y = lerpf(1.6, y, smoothstep(1.0, 2.35, lnd))

	# Gently lower valley floor around central river corridor so riverbanks & bridge approaches stay gentle
	if x > -21200.0 and x < 13000.0:
		var r_bank := absf(z - Cfg.river_center(x))
		if r_bank < 220.0:
			y = lerpf(1.4 + mid * 0.45, y, smoothstep(68.0, 220.0, r_bank))

	# Gently lower valley floor around major Indian rivers (Ganga, Brahmaputra, Godavari, Kaveri, Kerala Backwaters)
	var d_mr := Cfg.major_river_signed_distance(x, z)
	if d_mr < 140.0:
		y = lerpf(1.5 + mid * 0.4, y, smoothstep(26.0, 140.0, d_mr))

	# Gently level floodplain around eastern irrigation canals
	if x > 4300 and x < 9000 and z > 1750 and z < 3100:
		var cd := Cfg.canal_bank_distance(x, z)
		if cd < 55.0:
			y = lerpf(1.35, y, smoothstep(10.0, 55.0, cd))

	# Flatten active landmark plazas smoothly to clean elevations
	for lm: Dictionary in Cfg.LANDMARK_ZONES:
		var lc: Vector2 = lm["center"]
		var lr: float = float(lm["radius"])
		var d_lm := Vector2(x - lc.x, z - lc.y).length()
		if d_lm < lr + 60.0:
			var target_y := _landmark_base_elevation(String(lm["id"]))
			y = lerpf(target_y, y, smoothstep(lr, lr + 60.0, d_lm))

	# Gently flatten reserved future city pads (keeping their natural regional elevation!)
	var cities := Cfg.get_future_cities()
	for cid: String in cities:
		var ci: Dictionary = cities[cid]
		var cp: Vector2 = ci["pos"]
		var cr: float = float(ci["radius"])
		if absf(x - cp.x) < cr + 85.0 and absf(z - cp.y) < cr + 85.0:
			var dc := Vector2(x - cp.x, z - cp.y).length()
			if dc < cr + 80.0:
				var cy := _city_pad_elevation(cid)
				y = lerpf(cy, y, smoothstep(cr, cr + 80.0, dc))

	return y


func _landmark_base_elevation(lm_id: String) -> float:
	match lm_id:
		"north_pass": return 38.0
		"east_mandi": return 2.8
		"patna_ganga": return 2.0
		"south_bazaar": return 22.0
		"west_lake": return 1.8
		"kashmir_valley": return 42.0
		"thar_desert": return 10.5
		"goa_coast": return 3.2
		"kanyakumari": return 4.0
		"assam_hills": return 12.0
		"ne_outpost": return 24.0
		"se_farmstead": return 6.0
		"sw_timber_camp": return 28.0
		"nw_overlook": return 68.0
		_: return 4.0


func _city_pad_elevation(cid: String) -> float:
	match cid:
		"leh": return 68.0
		"manali": return 54.0
		"srinagar": return 42.0
		"bengaluru": return 26.0
		"mysuru": return 24.0
		"pune": return 22.0
		"hyderabad": return 22.0
		"ranchi": return 18.0
		"bhopal", "indore": return 16.0
		"nagpur", "jaipur": return 14.0
		"chandigarh": return 15.0
		"guwahati", "raipur": return 11.0
		"delhi", "agra", "lucknow", "amritsar": return 8.0
		"varanasi", "patna", "ahmedabad": return 5.5
		_: return 3.2


func _coastal_profile(y: float, metres: float) -> float:
	if metres >= Cfg.BEACH_SLOPE_WIDTH:
		return y
	return lerpf(metres * 0.043, maxf(y, 1.15), smoothstep(22.0, Cfg.BEACH_SLOPE_WIDTH, metres))


func sample_road_surface_height(x: float, z: float) -> float:
	var hit := Cfg.nearest_road(x,z)
	if hit.y >= 0:
		return highways.level(hit)
	return sample_height(x,z)


func sample_height(x: float, z: float, coast_m := INF, hit := Vector3(-1,-1,0)) -> float:
	if Cfg.is_inside_village(x, z):
		return sample_village_height(x, z)

	var d_out := Cfg.distance_outside_village(x, z)
	var ocean_d := Cfg.ocean_signed_distance(x, z) if coast_m == INF else coast_m
	if ocean_d < 0.0:
		# Smooth golden shallow beach shelf transitioning cleanly into deep ocean seabed
		return maxf(-7.5, ocean_d * (0.043 + 0.016 * smoothstep(0.0, 120.0, -ocean_d)))

	var land_y := _macro_land_height(x, z)
	var detail := (_value_noise(x * 0.015, z * 0.015, Cfg.WORLD_SEED + 1511) - 0.5) * 0.65
	land_y += detail * smoothstep(0.0, 120.0, d_out)

	# Smooth perimeter stitch onto exact Bihar Village border height (0.000 m seam error!)
	var y := land_y
	if d_out < Cfg.VILLAGE_BLEND_WIDTH:
		y = lerpf(sample_village_height(x, z), land_y, smoothstep(0.0, Cfg.VILLAGE_BLEND_WIDTH, d_out))

	# Coastal beach slope
	y = _coastal_profile(y, ocean_d)

	# Carve central river channel (exact village cross-section profile)
	if x > -21200.0 and x < 13000.0:
		var r_bank := absf(z - Cfg.river_center(x))
		if r_bank < 29.0:
			var bed_y: float
			if r_bank < 21.0:
				var t := r_bank / 21.0
				bed_y = -3.6 + 1.0 * t * t * t
			else:
				bed_y = lerpf(-2.6, maxf(y, 0.72), smoothstep(21.0, 29.0, r_bank))
			y = minf(y, bed_y)

	# Carve major Indian polyline rivers & Kerala Backwaters
	var d_mr := Cfg.major_river_signed_distance(x, z)
	if d_mr < 8.0:
		var mr_bed: float
		if d_mr < -6.0:
			mr_bed = -3.4
		else:
			mr_bed = lerpf(-2.6, maxf(y, 0.78), smoothstep(-6.0, 8.0, d_mr))
		y = minf(y, mr_bed)

	# Carve Neel Tal Lake basin
	if absf(x-Cfg.LAKE_CENTER.x)<1700 and absf(z-Cfg.LAKE_CENTER.y)<1050:
		var lnd := Cfg.lake_normalized_dist(x, z)
		if lnd < 1.12:
			var lake_y: float
			if lnd < 0.82:
				lake_y = -2.8 + 0.6 * (lnd / 0.82)
			else:
				lake_y = lerpf(-2.2, maxf(y, 0.85), smoothstep(0.82, 1.12, lnd))
			y = minf(y, lake_y)

	# Carve Eastern Irrigation Canals
	if x > 4300 and x < 9000 and z > 1750 and z < 3100:
		var cd := Cfg.canal_bank_distance(x, z)
		if cd < 5.0:
			var wd := Cfg.water_signed_distance(x, z, ocean_d)
			var canal_y := lerpf(-1.75, maxf(y, 0.9), smoothstep(-3.0, 4.0, wd))
			y = minf(y, canal_y)

	# Reserve space under the solid deck and soften earthworks towards natural slopes.
	# Leave river channels open underneath the existing concrete spans.
	if hit.x < 0.0:
		hit = Cfg.nearest_road(x,z)
	if hit.x < 58.0 and Cfg.water_signed_distance(x,z,ocean_d) > 1.5:
		var bed := highways.level(hit) - 0.13
		var extent := clampf(22.0+absf(y-bed)*1.6,22.0,58.0)
		var weight := 1.0-smoothstep(10.0,extent,hit.x)
		var seam := smoothstep(0.0,8.0,d_out)
		y = lerpf(y,bed,weight*seam)
	return y


func sample_normal(x: float, z: float, eps := 2.0) -> Vector3:
	var hx0 := sample_height(x - eps, z)
	var hx1 := sample_height(x + eps, z)
	var hz0 := sample_height(x, z - eps)
	var hz1 := sample_height(x, z + eps)
	return Vector3(hx0 - hx1, 2.0 * eps, hz0 - hz1).normalized()


func get_destination_spawn(dest_id: String) -> Vector3:
	if not Cfg.DESTINATIONS.has(dest_id):
		return Vector3(1.0, 0.15, 16.0)
	var info: Dictionary = Cfg.DESTINATIONS[dest_id]
	var base: Vector3 = info["pos"]
	if bool(info.get("is_village", false)):
		return base
	var gy := sample_height(base.x, base.z)
	return Vector3(base.x, gy + 0.35, base.z)


# --- Thread-Safe Tile Data Computation (Worker-Ready!) ---

func compute_tile_data(cell: Vector2i, lod: int, include_content: bool) -> Dictionary:
	var tid := Cfg.cell_to_id(cell)
	var origin := Cfg.cell_origin(cell)
	var vrel := Cfg.cell_village_relation(cell)
	if tid < 0 or vrel == Cfg.VILLAGE_FULL:
		return {"cell": cell, "id": tid, "lod": lod, "empty": true}

	var grid_n := 65 if lod == 0 else (33 if lod == 1 else 17)
	var terrain := _build_terrain_arrays(cell, origin, grid_n, vrel, lod)

	var roads := {}
	var water := {}
	var veg := {}
	var bridges_in_tile: Array = []
	var landmark_id := ""
	var city_id := ""

	if include_content and lod <= 1:
		roads = highways.tile(tid, origin)
		if tid < world_index.size():
			var meta: Dictionary = world_index[tid]
			if bool(meta["has_water"]):
				water = _build_water_arrays(origin, vrel, 33, lod == 0)
			if lod == 0:
				for bi: int in meta["bridge_ids"]:
					bridges_in_tile.append(Cfg.get_bridges()[bi])
				landmark_id = String(meta["landmark_id"])
				city_id = String(meta["city_id"])
		if Cfg.ocean_signed_distance(origin.x + 125.0, origin.z + 125.0) > -180.0:
			veg = _build_vegetation_arrays(cell, tid, origin, vrel, lod)
	elif include_content and lod == 2:
		# Visual-only horizon highway ribbons (no collision) so highways stretch smoothly into the distance!
		roads = highways.tile(tid, origin)
		if tid < world_index.size() and bool(world_index[tid]["has_water"]):
			water = _build_water_arrays(origin, vrel, 17)

	return {
		"cell": cell,
		"id": tid,
		"lod": lod,
		"origin": origin,
		"village_rel": vrel,
		"empty": false,
		"terrain": terrain,
		"roads": roads,
		"water": water,
		"veg": veg,
		"bridges": bridges_in_tile,
		"landmark_id": landmark_id,
		"city_id": city_id,
	}


func _build_axis_coords(start_v: float, grid_n: int, snap_edges: Array[float]) -> PackedFloat32Array:
	var arr := PackedFloat32Array()
	arr.resize(grid_n)
	var step := Cfg.TILE_SIZE / float(grid_n - 1)
	for i in range(grid_n):
		arr[i] = start_v + float(i) * step
	for edge_v: float in snap_edges:
		if edge_v > start_v + 0.01 and edge_v < start_v + Cfg.TILE_SIZE - 0.01:
			var best_i := 1
			var best_d := 1e9
			for i in range(1, grid_n - 1):
				var d := absf(arr[i] - edge_v)
				if d < best_d:
					best_d = d
					best_i = i
			arr[best_i] = edge_v
	return arr


# Emergency 8x8 contact patch on exact LOD0 lattice (preserves car stuttering & anti-fall fix!).
func build_contact_patch(cell: Vector2i, block: Vector2i, show_ground: bool) -> Node3D:
	var origin := Cfg.cell_origin(cell)
	var xs := _build_axis_coords(origin.x, 65, [Cfg.VILLAGE_MIN_X, Cfg.VILLAGE_MAX_X])
	var zs := _build_axis_coords(origin.z, 65, [Cfg.VILLAGE_MIN_Z, Cfg.VILLAGE_MAX_Z])
	var vertices := PackedVector3Array()
	var indices := PackedInt32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var normals := PackedVector3Array()
	for j in range(9):
		var z := zs[block.y * 8 + j]
		for i in range(9):
			var x := xs[block.x * 8 + i]
			var oc := Cfg.ocean_signed_distance(x, z)
			var hit := Cfg.nearest_road(x,z)
			var rd := hit.x
			var wy := sample_height(x, z, oc, hit)
			vertices.append(Vector3(x - origin.x, wy, z - origin.z))
			if show_ground:
				uv.append(Vector2(rd, Cfg.water_signed_distance(x, z, oc)))
				uv2.append(Vector2(oc, Cfg.desert_and_snow_factor(x, z, wy)))
				normals.append(Vector3.UP)
			if i > 0 and j > 0:
				var mid_x := (x + xs[block.x * 8 + i - 1]) * 0.5
				var mid_z := (z + zs[block.y * 8 + j - 1]) * 0.5
				if not Cfg.is_inside_village(mid_x, mid_z):
					var a := j * 9 + i - 10
					indices.append_array(PackedInt32Array([a, a + 1, a + 9, a + 1, a + 10, a + 9]))
	var body := StaticBody3D.new()
	if indices.is_empty():
		return body
	var faces := PackedVector3Array()
	for id in indices:
		faces.append(vertices[id])
	var collider := CollisionShape3D.new()
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	collider.shape = shape
	body.add_child(collider)
	if show_ground:
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_TEX_UV2] = uv2
		arrays[Mesh.ARRAY_INDEX] = indices
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var mi := MeshInstance3D.new()
		mi.mesh = mesh
		mi.material_override = _mat_soil_far
		body.add_child(mi)
	return body


func _build_terrain_arrays(cell: Vector2i, origin: Vector3, grid_n: int, vrel: int, lod: int) -> Dictionary:
	var snap_x: Array[float] = []
	var snap_z: Array[float] = []
	if vrel == Cfg.VILLAGE_PARTIAL:
		snap_x = [Cfg.VILLAGE_MIN_X, Cfg.VILLAGE_MAX_X]
		snap_z = [Cfg.VILLAGE_MIN_Z, Cfg.VILLAGE_MAX_Z]

	var xs := _build_axis_coords(origin.x, grid_n, snap_x)
	var zs := _build_axis_coords(origin.z, grid_n, snap_z)

	var vert_count := grid_n * grid_n
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var coastal := PackedVector2Array()
	var cols := PackedColorArray()
	verts.resize(vert_count)
	norms.resize(vert_count)
	uvs.resize(vert_count)
	coastal.resize(vert_count)
	cols.resize(vert_count)

	var need_hm := (lod == 0 and vrel == Cfg.VILLAGE_NONE)
	var hm_data := PackedFloat32Array()
	var hm_step := Cfg.TILE_SIZE / float(grid_n - 1)
	if need_hm:
		hm_data.resize(vert_count)

	for j in range(grid_n):
		var wz := zs[j]
		var lz := wz - origin.z
		for i in range(grid_n):
			var wx := xs[i]
			var lx := wx - origin.x
			var idx := j * grid_n + i
			var oc := Cfg.ocean_signed_distance(wx, wz)
			var hit := Cfg.nearest_road(wx,wz)
			var rd := hit.x
			var wy := sample_height(wx, wz, oc, hit)
			verts[idx] = Vector3(lx, wy, lz)
			var wd := maxf(-4.0, Cfg.water_signed_distance(wx, wz, oc))
			uvs[idx] = Vector2(rd, wd)
			var d_out := Cfg.distance_outside_village(wx, wz)
			var fade := smoothstep(0.0, 220.0, d_out)
			var extra := Cfg.desert_and_snow_factor(wx, wz, wy) * fade
			coastal[idx] = Vector2(oc, extra)
			var bw := Cfg.biome_weights(wx, wz) * fade
			cols[idx] = Color(bw.x, bw.y, bw.z, bw.w)
			if need_hm:
				hm_data[idx] = wy / hm_step

	for j in range(grid_n):
		for i in range(grid_n):
			var idx := j * grid_n + i
			if i == 0 or j == 0 or i == grid_n - 1 or j == grid_n - 1:
				norms[idx] = sample_normal(xs[i], zs[j], 2.0)
			else:
				var dx := (verts[idx - 1].y - verts[idx + 1].y) / (xs[i + 1] - xs[i - 1])
				var dz := (verts[idx - grid_n].y - verts[idx + grid_n].y) / (zs[j + 1] - zs[j - 1])
				norms[idx] = Vector3(dx, 1.0, dz).normalized()

	var indices := PackedInt32Array()
	var trimesh_faces := PackedVector3Array()
	var need_trimesh := (lod == 0 and vrel == Cfg.VILLAGE_PARTIAL)

	for j in range(grid_n - 1):
		var cz_mid := (zs[j] + zs[j + 1]) * 0.5
		for i in range(grid_n - 1):
			var cx_mid := (xs[i] + xs[i + 1]) * 0.5
			if vrel == Cfg.VILLAGE_PARTIAL and Cfg.is_inside_village(cx_mid, cz_mid):
				continue
			var a := j * grid_n + i
			var b := a + 1
			var c := a + grid_n
			var d := c + 1
			indices.append(a); indices.append(b); indices.append(c)
			indices.append(b); indices.append(d); indices.append(c)
			if need_trimesh:
				trimesh_faces.append(verts[a]); trimesh_faces.append(verts[b]); trimesh_faces.append(verts[c])
				trimesh_faces.append(verts[b]); trimesh_faces.append(verts[d]); trimesh_faces.append(verts[c])

	if lod >= 1:
		var skirt_depth := 2.8 if lod == 1 else 4.5
		_append_skirt_edges(verts, norms, uvs, cols, indices, grid_n, xs, zs, vrel, skirt_depth, coastal)

	return {
		"verts": verts,
		"norms": norms,
		"uvs": uvs,
		"coastal": coastal,
		"cols": cols,
		"indices": indices,
		"grid_n": grid_n,
		"hm_data": hm_data,
		"trimesh_faces": trimesh_faces,
		"cell": cell,
	}


func _append_skirt_edges(verts: PackedVector3Array, norms: PackedVector3Array, uvs: PackedVector2Array, cols: PackedColorArray, indices: PackedInt32Array, grid_n: int, xs: PackedFloat32Array, zs: PackedFloat32Array, vrel: int, depth: float, coastal: PackedVector2Array) -> void:
	var edge_defs := [
		[0, 1, 0, 0, false],
		[(grid_n - 1) * grid_n, 1, 0, grid_n - 1, true],
		[0, grid_n, 0, 0, true],
		[grid_n - 1, grid_n, grid_n - 1, 0, false],
	]
	for ed in edge_defs:
		var start_idx: int = ed[0]
		var stride: int = ed[1]
		var flip: bool = ed[4]
		var base_v := verts.size()
		for k in range(grid_n):
			var src := start_idx + k * stride
			var v := verts[src]
			verts.append(Vector3(v.x, v.y - depth, v.z))
			norms.append(norms[src])
			uvs.append(uvs[src])
			coastal.append(coastal[src])
			cols.append(cols[src])
		for k in range(grid_n - 1):
			var i0 := start_idx + k * stride
			var i1 := start_idx + (k + 1) * stride
			if vrel == Cfg.VILLAGE_PARTIAL:
				var r0 := floori(float(i0) / float(grid_n)); var c0 := i0 % grid_n
				var r1 := floori(float(i1) / float(grid_n)); var c1 := i1 % grid_n
				if Cfg.is_inside_village((xs[c0] + xs[c1]) * 0.5, (zs[r0] + zs[r1]) * 0.5):
					continue
			var s0 := base_v + k
			var s1 := base_v + k + 1
			if flip:
				indices.append(i0); indices.append(i1); indices.append(s0)
				indices.append(i1); indices.append(s1); indices.append(s0)
			else:
				indices.append(i0); indices.append(s0); indices.append(i1)
				indices.append(i1); indices.append(s0); indices.append(s1)


func _build_water_arrays(origin: Vector3, vrel: int, n := 33, close := false) -> Dictionary:
	var step := Cfg.TILE_SIZE / float(n - 1)
	var in_verts := PackedVector3Array()
	var in_norms := PackedVector3Array()
	var in_uvs := PackedVector2Array()
	var in_indices := PackedInt32Array()
	var oc_verts := PackedVector3Array()
	var oc_norms := PackedVector3Array()
	var oc_uvs := PackedVector2Array()
	var oc_indices := PackedInt32Array()
	# Max 6.61 m run-up on the 4.3% beach, plus the half-diagonal to the quad centre.
	var limit := maxf(step * 1.1, 7.0 + step * 0.71)
	var has_surf := false

	var in_map := PackedInt32Array(); in_map.resize(n * n); in_map.fill(-1)
	var oc_map := PackedInt32Array(); oc_map.resize(n * n); oc_map.fill(-1)

	for j in range(n - 1):
		var z0 := origin.z + float(j) * step
		var z1 := z0 + step
		var zm := (z0 + z1) * 0.5
		for i in range(n - 1):
			var x0 := origin.x + float(i) * step
			var x1 := x0 + step
			var xm := (x0 + x1) * 0.5
			if vrel == Cfg.VILLAGE_PARTIAL and Cfg.is_inside_village(xm, zm):
				continue
			var oc_d := Cfg.ocean_signed_distance(xm, zm)
			var wd := Cfg.water_signed_distance(xm, zm, oc_d)
			if wd > step * 1.1 and oc_d > limit:
				continue
			var is_ocean_quad := oc_d <= 0.0 or (oc_d <= limit and Cfg.major_river_signed_distance(xm, zm) > 10.0 and (xm < -21200.0 or xm > 13000.0 or absf(zm - Cfg.river_center(xm)) > 30.0))
			if not is_ocean_quad and wd > step * 1.1:
				continue
			var c_ids := [j * n + i, j * n + i + 1, (j + 1) * n + i, (j + 1) * n + i + 1]
			var c_pos := [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1)]
			if is_ocean_quad:
				has_surf = has_surf or oc_d > -66.0
				for ci in range(4):
					var gi: int = c_ids[ci]
					if oc_map[gi] == -1:
						var wp: Vector2 = c_pos[ci]
						oc_map[gi] = oc_verts.size()
						oc_verts.append(Vector3(wp.x - origin.x, Cfg.WATER_LEVEL, wp.y - origin.z))
						oc_norms.append(Vector3.UP)
						oc_uvs.append(Vector2(-Cfg.ocean_signed_distance(wp.x, wp.y), 0.0))
				var a := oc_map[c_ids[0]]; var b := oc_map[c_ids[1]]; var c := oc_map[c_ids[2]]; var d := oc_map[c_ids[3]]
				oc_indices.append(a); oc_indices.append(b); oc_indices.append(c)
				oc_indices.append(b); oc_indices.append(d); oc_indices.append(c)
			else:
				for ci in range(4):
					var gi: int = c_ids[ci]
					if in_map[gi] == -1:
						var wp: Vector2 = c_pos[ci]
						var depth_in := maxf(-2.0, -Cfg.water_signed_distance(wp.x, wp.y))
						var flow := 0.12 if Cfg.is_in_lake(wp.x, wp.y) else (0.35 if Cfg.canal_bank_distance(wp.x, wp.y) < 15.0 else 0.85)
						in_map[gi] = in_verts.size()
						in_verts.append(Vector3(wp.x - origin.x, Cfg.WATER_LEVEL, wp.y - origin.z))
						in_norms.append(Vector3.UP)
						in_uvs.append(Vector2(depth_in, flow))
				var a := in_map[c_ids[0]]; var b := in_map[c_ids[1]]; var c := in_map[c_ids[2]]; var d := in_map[c_ids[3]]
				in_indices.append(a); in_indices.append(b); in_indices.append(c)
				in_indices.append(b); in_indices.append(d); in_indices.append(c)

	if in_verts.is_empty() and oc_verts.is_empty():
		return {}
	if close and has_surf:
		var mesh := SurfMesh.new(origin, oc_verts, oc_norms, oc_uvs)
		oc_indices = mesh.refine(oc_indices, 55.0)
		oc_indices = mesh.refine(oc_indices, 24.0)
	return {
		"in_verts": in_verts, "in_norms": in_norms, "in_uvs": in_uvs, "in_indices": in_indices,
		"oc_verts": oc_verts, "oc_norms": oc_norms, "oc_uvs": oc_uvs, "oc_indices": oc_indices,
	}


func _build_vegetation_arrays(cell: Vector2i, tid: int, origin: Vector3, vrel: int, lod: int) -> Dictionary:
	# Deterministic per-cell PRNG so any load order generates bit-identical flora & trees!
	# ZERO Oak Trees — 100% regional Indian species!
	var rng := RandomNumberGenerator.new()
	rng.seed = (Cfg.WORLD_SEED ^ (tid * 2654435761)) & 0x7FFFFFFF

	var center := Cfg.cell_center(cell)
	var biome := Cfg.dominant_biome(center.x, center.z)
	var trees: Dictionary = {} # species -> Array[Transform3D]
	var tree_colliders: Array = [] # Array of [Vector3 local_pos, float radius]
	var grass: Dictionary = {} # kind -> Array[Transform3D]
	var crops: Dictionary = {} # kind -> Array[Transform3D]
	var boulders: Array[Transform3D] = []
	var rock_colliders: Array = []

	# Authentic Indian regional tree palettes & balanced mobile-friendly counts per 250 m tile!
	var tree_count := 24
	var species_pool: Array[String] = ["mango_a", "neem_a", "banyan", "peepal_a"]
	match biome:
		Cfg.BIOME_HIMALAYAS:
			tree_count = 32
			species_pool = ["pine_a", "pine_a", "deodar_a", "deodar_a"]
		Cfg.BIOME_NORTH_PLAINS:
			tree_count = 20
			species_pool = ["mango_a", "neem_a", "banyan", "peepal_a"]
		Cfg.BIOME_THAR_DESERT:
			tree_count = 9
			species_pool = ["acacia_a", "acacia_a", "date_palm_a"]
		Cfg.BIOME_GUJARAT_COAST:
			tree_count = 13
			species_pool = ["acacia_a", "date_palm_a", "neem_a", "palm_a"]
		Cfg.BIOME_CENTRAL_FOREST:
			tree_count = 30
			species_pool = ["teak_a", "teak_a", "neem_a", "banyan", "mango_a"]
		Cfg.BIOME_EAST_DELTA:
			tree_count = 18
			species_pool = ["palm_a", "mango_a", "banana_a", "bamboo_a", "peepal_a"]
		Cfg.BIOME_NORTHEAST_HILLS:
			tree_count = 34
			species_pool = ["bamboo_a", "bamboo_a", "banana_a", "teak_a", "banyan"]
		Cfg.BIOME_WESTERN_GHATS:
			tree_count = 30
			species_pool = ["palm_a", "banana_a", "teak_a", "bamboo_a", "mango_a"]
		Cfg.BIOME_DECCAN_SOUTH:
			tree_count = 20
			species_pool = ["neem_a", "mango_a", "banyan", "teak_a", "acacia_a"]
		Cfg.BIOME_ISLANDS:
			tree_count = 26
			species_pool = ["palm_a", "palm_a", "casuarina_a", "banana_a", "bamboo_a"]

	var placed_trees := 0
	var guard := 0
	while placed_trees < tree_count and guard < tree_count * 7:
		guard += 1
		var lx := rng.randf_range(6.0, Cfg.TILE_SIZE - 6.0)
		var lz := rng.randf_range(6.0, Cfg.TILE_SIZE - 6.0)
		var wx := origin.x + lx
		var wz := origin.z + lz
		if vrel == Cfg.VILLAGE_PARTIAL and Cfg.is_inside_village(wx, wz):
			continue
		if not _is_spot_clear_for_tree(wx, wz):
			continue
		var oc := Cfg.ocean_signed_distance(wx, wz)
		if oc < 10.0:
			continue
		var wy := sample_height(wx, wz, oc)
		if wy < 0.45:
			continue
		# No trees above Himalayan alpine snow line or on flat Rann of Kutch salt flats!
		var extra := Cfg.desert_and_snow_factor(wx, wz, wy)
		if extra < -0.35 or extra > 0.78:
			continue

		var sp: String = species_pool[rng.randi_range(0, species_pool.size() - 1)]
		# Coastal golden beach groves: Coconut palms & Casuarina (plus banana in Kerala/Goa/Islands!)
		if oc > 12.0 and oc < 125.0:
			var r_c := rng.randf()
			if r_c < 0.62:
				sp = "palm_a"
			elif r_c < 0.82:
				sp = "casuarina_a"
			elif (biome == Cfg.BIOME_WESTERN_GHATS or biome == Cfg.BIOME_ISLANDS) and r_c < 0.94:
				sp = "banana_a"

		var sc := rng.randf_range(0.84, 1.26)
		var yaw := rng.randf() * TAU
		var xf := Transform3D(Basis(Vector3.UP, yaw) * Basis.from_scale(Vector3(sc, sc * rng.randf_range(0.92, 1.12), sc)), Vector3(lx, wy - 0.22, lz))
		if not trees.has(sp):
			trees[sp] = []
		trees[sp].append(xf)
		if lod == 0:
			var tr_r := 0.55 if (sp == "banyan" or sp == "peepal_a") else (0.38 if sp in ["mango_a", "neem_a", "teak_a", "deodar_a"] else 0.28)
			tree_colliders.append([Vector3(lx, wy + 2.0, lz), tr_r * sc])
		placed_trees += 1

	# Only LOD0 tiles get close-range grass, crops and boulders!
	if lod == 0:
		# 1. Ground grass & wildflowers (skip desert sand dunes & snow peaks!)
		var grass_target := 65 if biome == Cfg.BIOME_THAR_DESERT else (175 if biome == Cfg.BIOME_EAST_DELTA else 220)
		var grass_pool: Array = ["dry", "short"] if (biome == Cfg.BIOME_THAR_DESERT or biome == Cfg.BIOME_GUJARAT_COAST) else (["short", "medium", "dry"] if biome == Cfg.BIOME_DECCAN_SOUTH else ["short", "medium", "tall", "wildflower"])
		var placed_g := 0
		var g_guard := 0
		while placed_g < grass_target and g_guard < grass_target * 4:
			g_guard += 1
			var lx := rng.randf_range(2.0, Cfg.TILE_SIZE - 2.0)
			var lz := rng.randf_range(2.0, Cfg.TILE_SIZE - 2.0)
			var wx := origin.x + lx
			var wz := origin.z + lz
			if vrel == Cfg.VILLAGE_PARTIAL and Cfg.is_inside_village(wx, wz):
				continue
			var oc := Cfg.ocean_signed_distance(wx, wz)
			if oc < 36.0 or Cfg.water_signed_distance(wx, wz, oc) < 2.5:
				continue
			if Cfg.distance_to_road(wx, wz) < 6.8:
				continue
			if _in_any_reserved_zone(wx, wz, 2.0):
				continue
			var wy := sample_height(wx, wz, oc)
			if wy < 0.25:
				continue
			var extra := Cfg.desert_and_snow_factor(wx, wz, wy)
			if extra < -0.20 or extra > 0.75:
				continue
			var gk: String = grass_pool[rng.randi_range(0, grass_pool.size() - 1)]
			var sc := rng.randf_range(0.85, 1.35)
			var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(sc, sc * rng.randf_range(0.85, 1.2), sc)), Vector3(lx, wy - 0.08, lz))
			if not grass.has(gk):
				grass[gk] = []
			grass[gk].append(xf)
			placed_g += 1

		# 2. Structured agricultural crop fields in Gangetic Plains, East Delta & South Farmland (cuttable by Tractor Rotavator!)
		if biome == Cfg.BIOME_EAST_DELTA or biome == Cfg.BIOME_NORTH_PLAINS or (biome == Cfg.BIOME_DECCAN_SOUTH and (tid % 3 == 0)):
			var crop_kinds: Array[String] = ["paddy", "wheat", "mustard"]
			var ck: String = crop_kinds[(cell.x * 3 + cell.y * 7) % 3]
			var crop_arr: Array = []
			var row_step := 4.6 if (biome == Cfg.BIOME_EAST_DELTA or biome == Cfg.BIOME_NORTH_PLAINS) else 6.0
			var cz_f := 26.0
			while cz_f <= 224.0 and crop_arr.size() < 400:
				var cx_f := 26.0
				while cx_f <= 224.0 and crop_arr.size() < 400:
					var wx := origin.x + cx_f + rng.randf_range(-0.5, 0.5)
					var wz := origin.z + cz_f + rng.randf_range(-0.5, 0.5)
					if fmod(absf(wx), 95.0) > 6.5 and fmod(absf(wz), 95.0) > 6.5:
						if not (vrel == Cfg.VILLAGE_PARTIAL and Cfg.is_inside_village(wx, wz)):
							var oc := Cfg.ocean_signed_distance(wx, wz)
							if oc > 125.0 and Cfg.water_signed_distance(wx, wz, oc) > 6.5 and Cfg.distance_to_road(wx, wz) > 10.5 and not _in_any_reserved_zone(wx, wz, 8.0):
								var wy := sample_height(wx, wz, oc)
								if wy >= 0.45 and wy <= 14.0:
									var sc := rng.randf_range(0.95, 1.25)
									crop_arr.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(sc, sc, sc)), Vector3(wx - origin.x, wy - 0.02, wz - origin.z)))
					cx_f += row_step
				cz_f += row_step
			if not crop_arr.is_empty():
				crops[ck] = crop_arr

		# 3. Natural boulders: Himalayan rocky slopes, Western Ghats, Central hills, desert rocky hills & coastal headland rocks!
		var center_oc := Cfg.ocean_signed_distance(center.x, center.z)
		var is_coastal_tile := center_oc > -130.0 and center_oc < 165.0
		if is_coastal_tile or biome in [Cfg.BIOME_HIMALAYAS, Cfg.BIOME_CENTRAL_FOREST, Cfg.BIOME_WESTERN_GHATS, Cfg.BIOME_THAR_DESERT, Cfg.BIOME_NORTHEAST_HILLS]:
			var rock_target := 16 if (biome == Cfg.BIOME_HIMALAYAS or biome == Cfg.BIOME_CENTRAL_FOREST) else 10
			var placed_r := 0
			var r_guard := 0
			while placed_r < rock_target and r_guard < rock_target * 6:
				r_guard += 1
				var lx := rng.randf_range(8.0, Cfg.TILE_SIZE - 8.0)
				var lz := rng.randf_range(8.0, Cfg.TILE_SIZE - 8.0)
				var wx := origin.x + lx
				var wz := origin.z + lz
				if vrel == Cfg.VILLAGE_PARTIAL and Cfg.is_inside_village(wx, wz):
					continue
				if Cfg.distance_to_road(wx, wz) < 10.0 or _in_any_reserved_zone(wx, wz, 6.0):
					continue
				var oc := Cfg.ocean_signed_distance(wx, wz)
				if oc < -3.0:
					continue
				# Allow natural shoreline rocks along coastal headlands (oc in -2..25 m), else stay clear of inland rivers
				if oc >= 25.0 and Cfg.water_signed_distance(wx, wz, oc) < 5.0:
					continue
				var wy := sample_height(wx, wz, oc)
				if wy < -0.15:
					continue
				var sx := rng.randf_range(1.1, 3.0)
				var sy := rng.randf_range(0.7, 1.9)
				var sz := rng.randf_range(1.1, 2.8)
				boulders.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(sx, sy, sz)), Vector3(lx, wy + sy * 0.22, lz)))
				rock_colliders.append([Vector3(lx, wy + sy * 0.32, lz), maxf(sx, sz) * 0.65])
				placed_r += 1

	var packed_trees: Dictionary = {}
	for sp: String in trees:
		packed_trees[sp] = _pack_buffer_arrays(trees[sp])
	var packed_grass: Dictionary = {}
	for gk: String in grass:
		packed_grass[gk] = _pack_buffer_arrays(grass[gk])
	var packed_crops: Dictionary = {}
	for ck: String in crops:
		packed_crops[ck] = _pack_buffer_arrays(crops[ck])
	var packed_boulders: Dictionary = _pack_buffer_arrays(boulders) if not boulders.is_empty() else {}

	return {
		"trees": trees,
		"packed_trees": packed_trees,
		"tree_colliders": tree_colliders,
		"packed_grass": packed_grass,
		"packed_crops": packed_crops,
		"packed_boulders": packed_boulders,
		"rock_colliders": rock_colliders,
	}


static func _pack_buffer_arrays(transforms: Array) -> Dictionary:
	var cnt := transforms.size()
	var buf := PackedFloat32Array()
	buf.resize(cnt * 12)
	var box := AABB()
	for i in range(cnt):
		var xf: Transform3D = transforms[i]
		var bs := xf.basis
		var o := xf.origin
		var k := i * 12
		buf[k] = bs.x.x; buf[k + 1] = bs.y.x; buf[k + 2] = bs.z.x; buf[k + 3] = o.x
		buf[k + 4] = bs.x.y; buf[k + 5] = bs.y.y; buf[k + 6] = bs.z.y; buf[k + 7] = o.y
		buf[k + 8] = bs.x.z; buf[k + 9] = bs.y.z; buf[k + 10] = bs.z.z; buf[k + 11] = o.z
		var ib := AABB(o - Vector3(6.0, 2.0, 6.0), Vector3(12.0, 16.0, 12.0))
		box = box.merge(ib) if i > 0 else ib
	return {"buf": buf, "aabb": box, "count": cnt}


func _in_any_reserved_zone(wx: float, wz: float, extra_pad := 0.0) -> bool:
	for lm: Dictionary in Cfg.LANDMARK_ZONES:
		var lc: Vector2 = lm["center"]
		var lr: float = float(lm["radius"]) + extra_pad
		if Vector2(wx - lc.x, wz - lc.y).length_squared() <= lr * lr:
			return true
	var cities := Cfg.get_future_cities()
	for cid: String in cities:
		var ci: Dictionary = cities[cid]
		var cp: Vector2 = ci["pos"]
		var cr: float = float(ci["radius"]) + extra_pad
		if absf(wx - cp.x) <= cr and absf(wz - cp.y) <= cr:
			if Vector2(wx - cp.x, wz - cp.y).length_squared() <= cr * cr:
				return true
	return false


func _is_spot_clear_for_tree(wx: float, wz: float) -> bool:
	if Cfg.water_signed_distance(wx, wz) < 5.0:
		return false
	if Cfg.distance_to_road(wx, wz) < 9.5:
		return false
	if _in_any_reserved_zone(wx, wz, 5.0):
		return false
	return true


# --- Main-Thread Staged Materialization (Zero-Jhatka 4-Stage Mount!) ---

func materialize_tile(tile_data: Dictionary, low_mobile: bool) -> Node3D:
	var root := create_tile_shell(tile_data)
	if bool(tile_data.get("empty", true)):
		return root
	for stage in range(1 if int(tile_data["lod"]) == 2 else 4):
		materialize_tile_stage(root, tile_data, stage, low_mobile)
	return root


func create_tile_shell(tile_data: Dictionary) -> Node3D:
	ensure_main_thread_assets()
	var cell: Vector2i = tile_data["cell"]
	var lod: int = int(tile_data["lod"])
	var root := Node3D.new()
	root.name = "Tile_%d_%d_L%d" % [cell.x, cell.y, lod]
	if not bool(tile_data.get("empty", true)):
		root.position = tile_data["origin"]
	return root


func materialize_tile_stage(root: Node3D, tile_data: Dictionary, stage: int, low_mobile: bool) -> void:
	if root == null or not is_instance_valid(root) or bool(tile_data.get("empty", true)):
		return
	ensure_main_thread_assets()
	var lod: int = int(tile_data["lod"])
	var origin: Vector3 = tile_data["origin"]

	match stage:
		0:
			var td: Dictionary = tile_data["terrain"]
			var t_verts: PackedVector3Array = td["verts"]
			var t_indices: PackedInt32Array = td["indices"]
			if not t_verts.is_empty() and not t_indices.is_empty():
				var arrays := []
				arrays.resize(Mesh.ARRAY_MAX)
				arrays[Mesh.ARRAY_VERTEX] = t_verts
				arrays[Mesh.ARRAY_NORMAL] = td["norms"]
				arrays[Mesh.ARRAY_TEX_UV] = td["uvs"]
				arrays[Mesh.ARRAY_TEX_UV2] = td["coastal"]
				arrays[Mesh.ARRAY_COLOR] = td["cols"]
				arrays[Mesh.ARRAY_INDEX] = t_indices

				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
				mesh.surface_set_material(0, _mat_soil_near if lod == 0 else _mat_soil_far)

				var mi := MeshInstance3D.new()
				mi.name = "TerrainMesh"
				mi.mesh = mesh
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				root.add_child(mi)

				if lod == 0:
					var body := StaticBody3D.new()
					body.name = "TerrainCollider"
					var cs := CollisionShape3D.new()
					var hm_data: PackedFloat32Array = td["hm_data"]
					if not hm_data.is_empty():
						var gn: int = int(td["grid_n"])
						var step := Cfg.TILE_SIZE / float(gn - 1)
						var hms := HeightMapShape3D.new()
						hms.map_width = gn
						hms.map_depth = gn
						hms.map_data = hm_data
						cs.shape = hms
						cs.position = Vector3(Cfg.TILE_SIZE * 0.5, 0.0, Cfg.TILE_SIZE * 0.5)
						cs.scale = Vector3(step, step, step)
					else:
						var faces: PackedVector3Array = td["trimesh_faces"]
						if not faces.is_empty():
							var poly := ConcavePolygonShape3D.new()
							poly.set_faces(faces)
							cs.shape = poly
					if cs.shape != null:
						body.add_child(cs)
						root.add_child(body)

			highways.mount(root,tile_data.get("roads",{}),lod == 0)

			var br_list: Array = tile_data.get("bridges", [])
			for br: Dictionary in br_list:
				root.add_child(_build_bridge_node(br, origin))

			if lod == 2 and not (tile_data["water"] as Dictionary).is_empty():
				materialize_tile_stage(root, tile_data, 1, low_mobile)
		1:
			var wd: Dictionary = tile_data.get("water", {})
			if not wd.is_empty():
				var in_v: PackedVector3Array = wd.get("in_verts", PackedVector3Array())
				if not in_v.is_empty():
					var warr := []
					warr.resize(Mesh.ARRAY_MAX)
					warr[Mesh.ARRAY_VERTEX] = in_v
					warr[Mesh.ARRAY_NORMAL] = wd["in_norms"]
					warr[Mesh.ARRAY_TEX_UV] = wd["in_uvs"]
					warr[Mesh.ARRAY_INDEX] = wd["in_indices"]
					var wmesh := ArrayMesh.new()
					wmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, warr)
					wmesh.surface_set_material(0, _mat_water)
					var wmi := MeshInstance3D.new()
					wmi.name = "WaterMesh"
					wmi.mesh = wmesh
					wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					root.add_child(wmi)
				var oc_v: PackedVector3Array = wd.get("oc_verts", PackedVector3Array())
				if not oc_v.is_empty():
					var oarr := []
					oarr.resize(Mesh.ARRAY_MAX)
					oarr[Mesh.ARRAY_VERTEX] = oc_v
					oarr[Mesh.ARRAY_NORMAL] = wd["oc_norms"]
					oarr[Mesh.ARRAY_TEX_UV] = wd["oc_uvs"]
					oarr[Mesh.ARRAY_INDEX] = wd["oc_indices"]
					var omesh := ArrayMesh.new()
					omesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, oarr)
					omesh.surface_set_material(0, _mat_ocean)
					var omi := MeshInstance3D.new()
					omi.name = "OceanCoastMesh"
					omi.extra_cull_margin = 0.85
					omi.mesh = omesh
					omi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
					root.add_child(omi)

			var lm_id: String = String(tile_data.get("landmark_id", ""))
			if not lm_id.is_empty():
				root.add_child(_build_landmark_node(lm_id, origin))

			var city_id: String = String(tile_data.get("city_id", ""))
			if not city_id.is_empty():
				root.add_child(_build_reserved_city_marker(city_id, origin))

			var veg: Dictionary = tile_data.get("veg", {})
			if not veg.is_empty():
				_attach_veg_stage(root, veg, lod, low_mobile, 1)

		2:
			var veg: Dictionary = tile_data.get("veg", {})
			if not veg.is_empty() and lod == 0:
				_attach_veg_stage(root, veg, lod, low_mobile, 2)

		3:
			var veg: Dictionary = tile_data.get("veg", {})
			if not veg.is_empty() and lod == 0:
				_attach_veg_stage(root, veg, lod, low_mobile, 3)


func _make_multimesh_from_packed(mesh: Mesh, packed: Dictionary) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = int(packed["count"])
	mm.buffer = packed["buf"]
	mm.custom_aabb = packed["aabb"]
	return mm


func _attach_veg_stage(root: Node3D, veg: Dictionary, lod: int, low_mobile: bool, stage: int) -> void:
	var tree_lod0_end := 110.0 if low_mobile else 155.0
	var tree_lod1_end := 430.0 if low_mobile else 560.0
	var packed_trees: Dictionary = veg.get("packed_trees", {})

	if stage == 1:
		for sp: String in packed_trees:
			var pt: Dictionary = packed_trees[sp]
			if int(pt["count"]) <= 0 or not _tree_lod1.has(sp):
				continue
			var mmi1 := MultiMeshInstance3D.new()
			mmi1.name = "TreeL1_" + sp
			mmi1.multimesh = _make_multimesh_from_packed(_tree_lod1[sp], pt)
			mmi1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			if lod == 0:
				mmi1.visibility_range_begin = tree_lod0_end
			mmi1.visibility_range_end = tree_lod1_end
			root.add_child(mmi1)
		return

	if stage == 2:
		for sp: String in packed_trees:
			var pt: Dictionary = packed_trees[sp]
			if int(pt["count"]) <= 0 or not _tree_lod0.has(sp):
				continue
			var mmi0 := MultiMeshInstance3D.new()
			mmi0.name = "TreeL0_" + sp
			mmi0.multimesh = _make_multimesh_from_packed(_tree_lod0[sp], pt)
			mmi0.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if low_mobile else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
			mmi0.visibility_range_end = tree_lod0_end
			root.add_child(mmi0)

		var packed_crops: Dictionary = veg.get("packed_crops", {})
		var crop_end := 115.0 if low_mobile else 165.0
		for ck: String in packed_crops:
			var pc: Dictionary = packed_crops[ck]
			if int(pc["count"]) <= 0 or not _crop_meshes.has(ck):
				continue
			var cmmi := MultiMeshInstance3D.new()
			cmmi.name = "Crop_" + ck
			cmmi.multimesh = _make_multimesh_from_packed(_crop_meshes[ck], pc)
			cmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			cmmi.visibility_range_end = crop_end
			cmmi.add_to_group("streamed_farmland_crops")
			root.add_child(cmmi)

		var pb: Dictionary = veg.get("packed_boulders", {})
		if not pb.is_empty() and int(pb.get("count", 0)) > 0 and _boulder_mesh != null:
			var bmmi := MultiMeshInstance3D.new()
			bmmi.name = "Boulders"
			bmmi.multimesh = _make_multimesh_from_packed(_boulder_mesh, pb)
			bmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bmmi.visibility_range_end = 260.0 if low_mobile else 420.0
			root.add_child(bmmi)
		return

	if stage == 3:
		var packed_grass: Dictionary = veg.get("packed_grass", {})
		var grass_end := 46.0 if low_mobile else 78.0
		for gk: String in packed_grass:
			var pg: Dictionary = packed_grass[gk]
			if int(pg["count"]) <= 0 or not _grass_meshes.has(gk):
				continue
			var gmmi := MultiMeshInstance3D.new()
			gmmi.name = "Grass_" + gk
			gmmi.multimesh = _make_multimesh_from_packed(_grass_meshes[gk], pg)
			gmmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			gmmi.visibility_range_end = grass_end
			root.add_child(gmmi)

		var tcols: Array = veg.get("tree_colliders", [])
		var rcols: Array = veg.get("rock_colliders", [])
		if not tcols.is_empty() or not rcols.is_empty():
			# Shared gameplay invariant: Android Low and Desktop mount the EXACT same obstacle colliders!
			var limits := DeviceProfile.shared_obstacle_limits()
			var col_body := StaticBody3D.new()
			col_body.name = "ObstacleColliders"
			var max_tc := mini(tcols.size(), int(limits["max_tree_colliders"]))
			for ti in range(max_tc):
				var tc: Array = tcols[ti]
				var cs := CollisionShape3D.new()
				var cyl := CylinderShape3D.new()
				cyl.radius = float(tc[1])
				cyl.height = 4.2
				cs.shape = cyl
				cs.position = tc[0]
				col_body.add_child(cs)
			var max_rc := mini(rcols.size(), int(limits["max_rock_colliders"]))
			for ri in range(max_rc):
				var rc: Array = rcols[ri]
				var cs := CollisionShape3D.new()
				var sph := SphereShape3D.new()
				sph.radius = float(rc[1])
				cs.shape = sph
				cs.position = rc[0]
				col_body.add_child(cs)
			root.add_child(col_body)


# Offshore horizon ocean panels + continuous distant Himalayan & overland border ranges (no world-edge holes!).
func build_surround_ocean() -> Node3D:
	ensure_main_thread_assets()
	var holder := Node3D.new()
	holder.name = "PeninsulaHorizon"
	var inn := Cfg.WORLD_MAX_X
	var out := Cfg.OCEAN_VISUAL_EXTENT
	var coast := Cfg.shoreline()
	var west_coast_z := coast[0].y
	var east_coast_z := coast[coast.size() - 1].y

	var panels := [
		["IndianOcean", -out, out, inn, out],
		["ArabianSea", -out, -inn, west_coast_z, inn],
		["BayOfBengal", inn, out, east_coast_z, inn],
	]
	for spec in panels:
		var pname: String = spec[0]
		var x0: float = float(spec[1]); var x1: float = float(spec[2])
		var z0: float = float(spec[3]); var z1: float = float(spec[4])
		var segs := 32
		var verts := PackedVector3Array()
		var norms := PackedVector3Array()
		var indices := PackedInt32Array()
		var n := segs + 1
		verts.resize(n * n)
		norms.resize(n * n)
		var ox := (x0 + x1) * 0.5
		var oz := (z0 + z1) * 0.5
		for j in range(n):
			var tz := float(j) / float(segs)
			var wz := lerpf(z0, z1, tz)
			for i in range(n):
				var tx := float(i) / float(segs)
				var wx := lerpf(x0, x1, tx)
				var idx := j * n + i
				verts[idx] = Vector3(wx - ox, Cfg.WATER_LEVEL, wz - oz)
				norms[idx] = Vector3.UP
		for j in range(segs):
			for i in range(segs):
				var a := j * n + i; var b := a + 1; var c := a + n; var d := c + 1
				indices.append(a); indices.append(b); indices.append(c)
				indices.append(b); indices.append(d); indices.append(c)
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		var sea_uv := PackedVector2Array()
		sea_uv.resize(verts.size())
		sea_uv.fill(Vector2(280.0, 1.0))
		arr[Mesh.ARRAY_TEX_UV] = sea_uv
		arr[Mesh.ARRAY_INDEX] = indices
		var m := ArrayMesh.new()
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(0, _mat_ocean)
		var mi := MeshInstance3D.new()
		mi.name = pname
		mi.mesh = m
		mi.position = Vector3(ox, 0.0, oz)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(mi)

	# Continue the three dry map borders into towering snow-capped Himalayas & distant highland ranges!
	_mount_range(holder, Vector2(-inn, -inn), Vector2(inn, -inn), Vector2.UP, 240, true)
	_mount_range(holder, Vector2(-inn, west_coast_z), Vector2(-inn, -inn), Vector2.LEFT, 120, false)
	_mount_range(holder, Vector2(inn, -inn), Vector2(inn, east_coast_z), Vector2.RIGHT, 140, false)
	return holder


func _mount_range(parent: Node3D, start: Vector2, end: Vector2, outward: Vector2, steps: int, snowy: bool) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var width := steps + 1
	for i in range(width):
		var p := start.lerp(end, float(i) / float(steps))
		var h := sample_height(p.x, p.y)
		for j in range(9):
			var dist := maxf(0.0, float(j - 1) * 380.0)
			var q := p + outward * dist
			var y := h - 24.0 if j == 0 else h
			if j > 1:
				var ridge := _ridged(q.x * 0.0014, q.y * 0.0014, Cfg.WORLD_SEED)
				y += (80.0 + 280.0 * ridge) * smoothstep(0.0, 1400.0, dist)
			var snow_val := -smoothstep(100.0, 210.0, y) if (snowy or q.y < -5200.0) else 0.0
			st.set_uv(Vector2(140.0, 140.0))
			st.set_uv2(Vector2(280.0, snow_val))
			st.set_color(Color(1.0, 0.0, 0.0, 0.0))
			st.add_vertex(Vector3(q.x, y, q.y))
			if i > 0 and j > 0:
				var k := i * 9 + j
				for id in [k - 10, k - 9, k - 1, k - 1, k - 9, k]:
					st.add_index(id)
	st.generate_normals()
	var range_mesh := MeshInstance3D.new()
	range_mesh.mesh = st.commit()
	range_mesh.material_override = _mat_soil_far
	range_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(range_mesh)


# --- Solid Concrete Bridge Builder ---

func _build_bridge_node(br: Dictionary, origin: Vector3) -> Node3D:
	var node := Node3D.new()
	node.name = "Bridge_" + String(br["id"])
	var c: Vector2 = br["center"]
	var d: Vector2 = br["dir"]
	var length: float = float(br["length"])
	var deck_y: float = float(br["deck_y"])
	node.position = Vector3(c.x - origin.x, 0.0, c.y - origin.z)
	node.rotation.y = atan2(d.x, d.y)

	var body := StaticBody3D.new()
	body.name = "BridgeCollider"
	node.add_child(body)

	_add_box(node, body, "Deck", Vector3(0.0, deck_y - 0.23, 0.0), Vector3(8.6, 0.46, length), _mat_concrete, true)
	for sx: float in [-3.85, 3.85]:
		_add_box(node, body, "Footway", Vector3(sx, deck_y + 0.09, 0.0), Vector3(0.85, 0.18, length), _mat_concrete, true)
		_add_box(node, body, "GuardRail", Vector3(sx + signf(sx) * 0.34, deck_y + 0.65, 0.0), Vector3(0.14, 1.05, length), _mat_rail, true)

	var half_l := length * 0.5
	var pier_count := maxi(2, mini(14, int(length / 18.0)))
	for pi in range(1, pier_count):
		var pz := lerpf(-half_l + 5.0, half_l - 5.0, float(pi) / float(pier_count))
		for px: float in [-2.4, 2.4]:
			_add_box(node, null, "Pier", Vector3(px, deck_y * 0.5 - 2.4, pz), Vector3(1.2, deck_y + 3.4, 1.6), _mat_concrete, false)
		_add_box(node, null, "PierCap", Vector3(0.0, deck_y - 0.65, pz), Vector3(8.4, 0.52, 1.9), _mat_concrete, false)

	# The continuous road strip supplies the pavement and its collision across both approaches.
	for end_s: float in [-1.0,1.0]:
		var ab_h := maxf(1.0, deck_y - 0.45 + 1.5)
		_add_box(node, null, "Abutment", Vector3(0.0, deck_y - 0.45 - ab_h * 0.5, end_s * half_l), Vector3(8.8, ab_h, 1.8), _mat_concrete, false)

	return node


# --- Regional Landmarks & Lightweight Reserved City Markers ---

func _build_reserved_city_marker(city_id: String, origin: Vector3) -> Node3D:
	# Keeps reserved future city terrain clean & ready for future construction (no heavy clutter!).
	var root := Node3D.new()
	root.name = "ReservedCity_" + city_id
	var cities := Cfg.get_future_cities()
	if not cities.has(city_id):
		return root
	var cp: Vector2 = cities[city_id]["pos"]
	var gy := sample_height(cp.x, cp.y)
	root.position = Vector3(cp.x - origin.x, gy, cp.y - origin.z)
	var body := StaticBody3D.new()
	body.name = "CityPadCollider"
	root.add_child(body)
	# Simple highway junction turnaround & milestone pylon at offset edge so vehicles never collide on spawn
	_add_box(root, body, "JunctionPad", Vector3(0.0, -0.14, 0.0), Vector3(24.0, 0.34, 24.0), _mat_concrete, true)
	_add_box(root, body, "MilestonePylon", Vector3(10.5, 1.25, -10.5), Vector3(1.4, 2.5, 0.6), _mat_plaster, true)
	_add_box(root, null, "MilestoneCap", Vector3(10.5, 2.6, -10.5), Vector3(1.6, 0.35, 0.8), _mat_awning_a, false)
	return root


func _build_landmark_node(lm_id: String, origin: Vector3) -> Node3D:
	var root := Node3D.new()
	root.name = "Landmark_" + lm_id
	var center := Vector2.ZERO
	var found := false
	for lm: Dictionary in Cfg.LANDMARK_ZONES:
		if String(lm["id"]) == lm_id:
			center = lm["center"]
			found = true
			break
	if not found and Cfg.DESTINATIONS.has(lm_id):
		var dp: Vector3 = Cfg.DESTINATIONS[lm_id]["pos"]
		center = Vector2(dp.x, dp.z)
	var gy := sample_height(center.x, center.y)
	root.position = Vector3(center.x - origin.x, gy, center.y - origin.z)
	var body := StaticBody3D.new()
	body.name = "LandmarkCollider"
	root.add_child(body)

	match lm_id:
		"north_pass":
			_add_box(root, body, "LookoutPad", Vector3(0.0, -0.15, 0.0), Vector3(32.0, 0.4, 24.0), _mat_stone, true)
			_add_box(root, body, "ParapetN", Vector3(0.0, 0.55, -11.6), Vector3(32.0, 1.0, 0.7), _mat_stone, true)
			_add_box(root, body, "TowerBase", Vector3(-11.0, 1.5, -5.5), Vector3(4.6, 3.0, 4.6), _mat_stone, true)
			for px: float in [-1.8, 1.8]:
				for pz: float in [-1.8, 1.8]:
					_add_box(root, null, "TowerPost", Vector3(-11.0 + px, 6.2, -5.5 + pz), Vector3(0.32, 6.8, 0.32), _mat_wood, false)
			_add_box(root, null, "TowerDeck", Vector3(-11.0, 9.6, -5.5), Vector3(5.4, 0.35, 5.4), _mat_wood, false)
			_add_box(root, null, "TowerCabin", Vector3(-11.0, 10.9, -5.5), Vector3(4.2, 2.3, 4.2), _mat_plaster, false)
			_add_box(root, null, "TowerRoof", Vector3(-11.0, 12.4, -5.5), Vector3(5.6, 0.65, 5.6), _mat_roof_red, false)
			_place_house(root, body, Vector3(11.5, 0.0, -3.5), -0.35)

		"east_mandi":
			_add_box(root, body, "MandiYard", Vector3(0.0, -0.15, 0.0), Vector3(46.0, 0.4, 34.0), _mat_concrete, true)
			for i in range(3):
				var sx := -15.0 + float(i) * 15.0
				_build_open_shed(root, body, Vector3(sx, 0.0, -10.5), Vector3(11.0, 4.4, 7.2), _mat_roof_tin)
				_add_box(root, body, "GrainStack", Vector3(sx - 2.2, 0.65, -10.5), Vector3(2.8, 1.3, 2.2), _mat_shoulder, true)
			_place_house(root, body, Vector3(-20.0, 0.0, 11.5), 1.57)
			_place_house(root, body, Vector3(20.0, 0.0, 11.5), -1.57)
			_add_box(root, body, "ArchL", Vector3(-6.0, 2.5, 16.0), Vector3(0.6, 5.0, 0.6), _mat_plaster, true)
			_add_box(root, body, "ArchR", Vector3(6.0, 2.5, 16.0), Vector3(0.6, 5.0, 0.6), _mat_plaster, true)
			_add_box(root, null, "ArchBeam", Vector3(0.0, 5.1, 16.0), Vector3(13.2, 0.9, 0.8), _mat_awning_a, false)

		"south_bazaar":
			_add_box(root, body, "TownPlaza", Vector3(0.0, -0.15, 0.0), Vector3(52.0, 0.4, 48.0), _mat_concrete, true)
			for px: float in [-2.0, 2.0]:
				for pz: float in [-2.0, 2.0]:
					_add_box(root, body, "TankLeg", Vector3(-18.0 + px, 6.0, -16.0 + pz), Vector3(0.55, 12.0, 0.55), _mat_concrete, true)
			_add_box(root, null, "TankBody", Vector3(-18.0, 13.8, -16.0), Vector3(6.2, 4.2, 6.2), _mat_plaster, false)
			_add_box(root, null, "TankCap", Vector3(-18.0, 16.3, -16.0), Vector3(6.8, 0.7, 6.8), _mat_roof_tin, false)
			_add_box(root, body, "PanchayatHall", Vector3(0.0, 2.3, -17.5), Vector3(16.0, 4.6, 8.5), _mat_plaster, true)
			_add_box(root, null, "PanchayatRoof", Vector3(0.0, 4.85, -17.5), Vector3(17.2, 0.55, 10.6), _mat_roof_red, false)
			for si in range(3):
				var sz := -4.0 + float(si) * 8.5
				var mat_aw := _mat_awning_a if (si % 2 == 0) else _mat_awning_b
				_build_open_shed(root, body, Vector3(-19.5, 0.0, sz), Vector3(5.6, 3.2, 5.2), mat_aw)
				_build_open_shed(root, body, Vector3(19.5, 0.0, sz), Vector3(5.6, 3.2, 5.2), _mat_awning_b if (si % 2 == 0) else _mat_awning_a)
			_place_house(root, body, Vector3(-34.0, 0.0, 14.0), 0.7)
			_place_house(root, body, Vector3(34.0, 0.0, 14.0), -0.7)

		"west_lake":
			_add_box(root, body, "LakeTerrace", Vector3(2.0, -0.15, 0.0), Vector3(24.0, 0.4, 24.0), _mat_stone, true)
			_place_house(root, body, Vector3(9.5, 0.0, 6.0), -2.2)
			_build_open_shed(root, body, Vector3(-2.0, 0.0, 9.0), Vector3(8.5, 3.6, 6.0), _mat_roof_red)
			var jetty_y := maxf(0.95 - gy, 0.25)
			_add_box(root, body, "JettyDeck", Vector3(-27.0, jetty_y, -2.0), Vector3(38.0, 0.28, 4.2), _mat_wood, true)
			for jx: float in [-12.0, -19.0, -26.0, -33.0, -40.0]:
				for jz: float in [-3.8, -0.2]:
					_add_box(root, null, "JettyPile", Vector3(jx, jetty_y - 1.5, jz), Vector3(0.30, 3.6, 0.30), _mat_wood, false)
			_add_box(root, null, "BoatHull", Vector3(-36.0, -gy + 0.12, 2.5), Vector3(4.8, 0.55, 1.6), _mat_wood, false)

		"kashmir_valley":
			# Alpine timber pavilion & stone overlook offset neatly beside the highway
			_add_box(root, body, "ValleyDeck", Vector3(18.0, -0.08, -14.0), Vector3(26.0, 0.4, 20.0), _mat_stone, true)
			_build_open_shed(root, body, Vector3(11.0, 0.0, -18.5), Vector3(9.0, 3.8, 6.4), _mat_roof_tin)
			_place_house(root, body, Vector3(24.0, 0.0, -12.0), -0.4)

		"thar_desert":
			# Golden Jaisalmer sandstone desert pavilion & fort gateway offset neatly beside the desert highway
			_add_box(root, body, "DesertCourtyard", Vector3(20.0, -0.08, -14.0), Vector3(26.0, 0.4, 22.0), _mat_sandstone, true)
			_add_box(root, body, "FortWallL", Vector3(11.5, 2.6, -21.5), Vector3(4.8, 5.2, 2.2), _mat_sandstone, true)
			_add_box(root, body, "FortWallR", Vector3(28.5, 2.6, -21.5), Vector3(4.8, 5.2, 2.2), _mat_sandstone, true)
			_add_box(root, null, "FortArch", Vector3(20.0, 4.6, -21.5), Vector3(14.5, 1.4, 2.0), _mat_sandstone, false)
			_build_open_shed(root, body, Vector3(22.0, 0.0, -8.5), Vector3(7.5, 3.4, 5.2), _mat_awning_a)

		"goa_coast":
			# Coastal beach promenade, white lighthouse beacon & colorful beach shacks
			_add_box(root, body, "BeachPlaza", Vector3(0.0, -0.15, 0.0), Vector3(24.0, 0.4, 24.0), _mat_stone, true)
			_add_box(root, body, "LighthouseBase", Vector3(-9.0, 5.5, -7.5), Vector3(3.4, 11.0, 3.4), _mat_plaster, true)
			_add_box(root, null, "LighthouseBand", Vector3(-9.0, 8.2, -7.5), Vector3(3.6, 1.6, 3.6), _mat_roof_red, false)
			_add_box(root, null, "LighthouseCap", Vector3(-9.0, 11.8, -7.5), Vector3(3.8, 1.4, 3.8), _mat_roof_red, false)
			_build_open_shed(root, body, Vector3(8.0, 0.0, -6.0), Vector3(7.4, 3.2, 5.2), _mat_awning_b)
			_build_open_shed(root, body, Vector3(8.0, 0.0, 6.0), Vector3(7.4, 3.2, 5.2), _mat_awning_a)

		"kanyakumari":
			# Southern tip stone cape promenade & sunset pavilion overlooking three seas
			_add_box(root, body, "CapeTerrace", Vector3(0.0, -0.15, 0.0), Vector3(30.0, 0.5, 24.0), _mat_stone, true)
			_add_box(root, body, "CapeMemorial", Vector3(0.0, 3.6, -7.5), Vector3(9.5, 7.2, 9.5), _mat_sandstone, true)
			_add_box(root, null, "MemorialDome", Vector3(0.0, 8.2, -7.5), Vector3(6.8, 2.2, 6.8), _mat_roof_red, false)
			_add_box(root, body, "SeaWallS", Vector3(0.0, 0.65, 11.6), Vector3(30.0, 1.1, 0.7), _mat_stone, true)

		"assam_hills":
			# Bamboo stilt pavilion & Northeast valley overlook
			_add_box(root, body, "AssamDeck", Vector3(0.0, -0.15, 0.0), Vector3(26.0, 0.4, 22.0), _mat_wood, true)
			_build_open_shed(root, body, Vector3(-7.5, 0.0, -6.0), Vector3(9.5, 3.8, 6.2), _mat_awning_b)
			_place_house(root, body, Vector3(9.5, 0.0, -4.5), -0.6)

		"andaman_islands", "lakshadweep":
			# Tropical coral island timber pier & palm-shaded beach pavilion
			_add_box(root, body, "IslandDeck", Vector3(0.0, -0.05, 0.0), Vector3(20.0, 0.4, 18.0), _mat_wood, true)
			_build_open_shed(root, body, Vector3(5.5, 0.05, -4.5), Vector3(7.6, 3.4, 5.2), _mat_awning_b)
			_add_box(root, body, "IslandSign", Vector3(-7.0, 1.15, 5.5), Vector3(1.4, 2.2, 0.45), _mat_plaster, true)

		"patna_ganga":
			# Patna Ganga riverfront promenade, stepped sandstone ghat, mandap & ferry jetty
			_add_box(root, body, "GhatTerrace", Vector3(0.0, -0.25, 0.0), Vector3(34.0, 0.5, 18.0), _mat_sandstone, true)
			for si in range(6):
				var step_top := -0.38 * float(si)
				var step_h := step_top + 2.8
				var sz := -10.3 - float(si) * 2.5
				_add_box(root, body, "GhatStep_%d" % si, Vector3(0.0, step_top - step_h * 0.5, sz), Vector3(24.0, step_h, 2.6), _mat_sandstone, true)
			for px: float in [-12.5, 12.5]:
				_add_box(root, body, "GhatPillar", Vector3(px, 1.8, -8.5), Vector3(1.1, 3.6, 1.1), _mat_sandstone, true)
				_add_box(root, null, "GhatPillarCap", Vector3(px, 3.75, -8.5), Vector3(1.45, 0.35, 1.45), _mat_awning_a, false)
			_build_open_shed(root, body, Vector3(-10.0, 0.0, 3.0), Vector3(8.4, 3.8, 6.2), _mat_roof_red)
			_add_box(root, body, "FerryJetty", Vector3(10.5, -1.35, -24.0), Vector3(3.4, 0.28, 16.0), _mat_wood, true)
			for jz: float in [-17.5, -22.0, -26.5, -31.0]:
				for jx: float in [9.1, 11.9]:
					_add_box(root, null, "JettyPile", Vector3(jx, -2.75, jz), Vector3(0.28, 3.0, 0.28), _mat_wood, false)
			_add_box(root, null, "GangaBoatHull", Vector3(14.2, -1.85, -26.5), Vector3(1.6, 0.55, 5.2), _mat_wood, false)

		_:
			_add_box(root, body, "OutpostPad", Vector3(0.0, -0.15, 0.0), Vector3(22.0, 0.4, 18.0), _mat_stone, true)
			_build_open_shed(root, body, Vector3(0.0, 0.0, -5.5), Vector3(8.0, 3.6, 5.4), _mat_roof_red)
			_add_box(root, body, "MilestonePost", Vector3(8.5, 1.0, 5.5), Vector3(0.9, 2.0, 0.5), _mat_plaster, true)

	return root


func _build_open_shed(parent: Node3D, body: StaticBody3D, pos: Vector3, size: Vector3, roof_mat: Material) -> void:
	var hw := size.x * 0.5 - 0.35
	var hd := size.z * 0.5 - 0.35
	for px: float in [-hw, hw]:
		for pz: float in [-hd, hd]:
			_add_box(parent, body, "Post", pos + Vector3(px, size.y * 0.5, pz), Vector3(0.28, size.y, 0.28), _mat_wood, true)
	_add_box(parent, null, "Roof", pos + Vector3(0.0, size.y + 0.16, 0.0), Vector3(size.x + 0.6, 0.32, size.z + 0.6), roof_mat, false)


func _place_house(parent: Node3D, body: StaticBody3D, pos: Vector3, yaw: float) -> void:
	if _house_mesh != null:
		var mi := MeshInstance3D.new()
		mi.name = "RegionalHouse"
		mi.mesh = _house_mesh
		mi.position = pos
		mi.rotation.y = yaw
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = Vector3(8.2, 4.2, 7.0)
		cs.shape = bs
		cs.position = pos + Vector3(0.0, 2.1, 0.0)
		cs.rotation.y = yaw
		body.add_child(cs)
	else:
		_add_box(parent, body, "FallbackHouse", pos + Vector3(0.0, 2.0, 0.0), Vector3(7.6, 4.0, 6.2), _mat_plaster, true)
		_add_box(parent, null, "FallbackRoof", pos + Vector3(0.0, 4.35, 0.0), Vector3(8.4, 0.7, 7.0), _mat_roof_red, false)


func _add_box(parent: Node3D, body: StaticBody3D, node_name: String, pos: Vector3, size: Vector3, mat: Material, with_col: bool) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	var bm := BoxMesh.new()
	bm.size = size
	bm.material = mat
	mi.mesh = bm
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if with_col and body != null:
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		cs.position = pos
		body.add_child(cs)


func _build_boulder_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var t := (1.0 + sqrt(5.0)) * 0.5
	var raw := [
		Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
		Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
		Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1),
	]
	var pts: Array[Vector3] = []
	for i in range(raw.size()):
		var v: Vector3 = (raw[i] as Vector3).normalized()
		v.y *= 0.72
		pts.append(v * (0.86 + 0.14 * sin(float(i) * 2.3)))
	var faces := [
		[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11],
		[1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9],
		[4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1],
	]
	for f in faces:
		st.add_vertex(pts[f[0]])
		st.add_vertex(pts[f[1]])
		st.add_vertex(pts[f[2]])
	st.generate_normals()
	var m := st.commit()
	m.surface_set_material(0, _mat_boulder)
	return m


# --- Non-Destructive Village Exit Connector Roads (Links Existing Bihar Village Loop to National Highways) ---

func build_village_connectors() -> Node3D:
	ensure_main_thread_assets()
	return highways.connectors()
