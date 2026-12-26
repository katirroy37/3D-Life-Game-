class_name World10KmConfig
extends RefCounted
## Single source of truth for the 50 km x 50 km (2500 km^2) India-shaped continuous open world.
## Coordinates: 1 Godot unit = 1 metre. X (+East) and Z (+South) are horizontal, Y is elevation.
## World extent: X in [-25000, +25000], Z in [-25000, +25000].
## Tile layout: 250 m square tiles -> 200 columns x 200 rows = 40000 logical cells (0..39999).
## Existing Bihar Village remains untouched at its original world coordinates inside
## X in [-800, +800], Z in [-830, +570].
## Note: Class name `World10KmConfig` is retained for backwards compatibility with existing scenes & saves.

const WORLD_MIN_X := -25000.0
const WORLD_MAX_X := 25000.0
const WORLD_MIN_Z := -25000.0
const WORLD_MAX_Z := 25000.0
const WORLD_SIZE_KM := 50.0
const WORLD_AREA_KM2 := 2500.0

# Playable barrier inset (4 m inside the +-25000 m terrain edge so vehicles & player never slip off).
const PLAYABLE_MIN_X := -24996.0
const PLAYABLE_MAX_X := 24996.0
const PLAYABLE_MIN_Z := -24996.0
const PLAYABLE_MAX_Z := 24996.0

const TILE_SIZE := 250.0
const GRID_COLS := 200
const GRID_ROWS := 200
const HALF_GRID_COLS := 100
const HALF_GRID_ROWS := 100
const TOTAL_CELLS := 40000
const WORLD_SEED := 20261001
const INVALID_CELL := Vector2i(-1, -1)

# Original village footprint (exact measured GradedLandscapeHeightMap & TerrainChunks AABB).
const VILLAGE_MIN_X := -800.0
const VILLAGE_MAX_X := 800.0
const VILLAGE_MIN_Z := -830.0
const VILLAGE_MAX_Z := 570.0
const VILLAGE_BLEND_WIDTH := 150.0

const VILLAGE_NONE := 0
const VILLAGE_PARTIAL := 1
const VILLAGE_FULL := 2

const WATER_LEVEL := 0.0
const RIVER_HALF_WIDTH := 28.0
const CANAL_HALF_WIDTH := 9.0

# Uniform geographical projection centered on the IST meridian (22.50N, 82.50E).
# Scale: 1 real km = 5.20 Godot metres (real India 3214 km N-S -> 16.71 km, 2933 km E-W -> 15.55 km).
const GEO_LAT_ORIGIN := 22.50
const GEO_LON_ORIGIN := 82.50
const GEO_SCALE_M_PER_KM := 5.20
const M_PER_DEG_LAT := 576.316 # 110.83 * 5.20
const M_PER_DEG_LON := 530.869 # 111.32 * cos(23.5 deg) * 5.20

# Surrounding oceans & coastline configuration.
# West = Arabian Sea, East = Bay of Bengal, South = Indian Ocean, North = Continuous Himalayan Mainland.
const OCEAN_VISUAL_EXTENT := 36000.0
const BEACH_SLOPE_WIDTH := 190.0
const COAST_INDEX_BAND := 280.0

# Authoritative WGS84 [lat, lon] continuous coastline from West edge (X=-25000) ->
# Kutch -> Saurashtra -> Khambhat -> Konkan -> Goa -> Kerala -> Kanyakumari ->
# Tamil Nadu -> Andhra -> Odisha -> West Bengal Sundarbans -> Bay of Bengal east edge (X=+25000).
const COAST_LATLON := [
	[25.25, 63.66], [25.18, 65.20], [25.10, 66.50], [24.80, 67.05], [24.05, 67.45],
	[23.72, 68.12], # idx 5: Sir Creek / Guhar Moti (Kutch west)
	[23.22, 68.62], [22.84, 69.35], [22.98, 70.12], [23.06, 70.52],
	[22.74, 70.30], [22.48, 69.85], [22.42, 69.08], [22.24, 68.96],
	[21.64, 69.60], [20.90, 70.36], [20.71, 70.98], [21.08, 71.82],
	[21.75, 72.18], [22.28, 72.58], [21.68, 72.58], [21.12, 72.68], [20.40, 72.82],
	[19.65, 72.72], [19.08, 72.80], [18.65, 72.88], [17.95, 73.02], [17.00, 73.28], [16.05, 73.46],
	[15.50, 73.76], [15.02, 74.02], [14.80, 74.12], [13.98, 74.54], [13.34, 74.70], [12.88, 74.83],
	[12.20, 75.12], [11.86, 75.36], [11.25, 75.77], [10.52, 76.02], [9.93, 76.22],
	[9.49, 76.33], [8.88, 76.58], [8.50, 76.92],
	[8.08, 77.55], # Kanyakumari Cape Comorin
	[8.38, 77.96], [8.80, 78.16], [9.28, 79.16], [9.28, 79.35], [9.46, 78.92],
	[10.29, 79.85], [10.77, 79.85], [11.45, 79.77], [11.94, 79.83], [12.62, 80.19],
	[13.08, 80.29], [13.68, 80.24], [14.45, 80.15], [15.48, 80.20], [15.86, 80.98],
	[16.20, 81.20], [16.65, 82.32], [17.02, 82.28], [17.69, 83.28], [18.30, 84.12],
	[19.26, 84.92], [19.79, 85.83], [20.26, 86.68], [20.78, 87.02], [21.48, 87.04],
	[21.62, 87.52], [21.65, 88.08], [21.62, 88.62],
	[21.74, 89.08], # idx 72: West Bengal Sundarbans border
	[21.92, 89.85], [22.42, 90.85], [22.34, 91.78], [21.42, 91.97], [20.75, 92.35],
	[20.14, 92.90], [19.05, 93.75], [18.10, 94.35], [16.05, 94.30], [16.45, 96.80],
	[15.70, 101.34],
]

# Updated modern India overland frontier [lat, lon]: Kutch -> Thar -> Punjab -> full J&K & Ladakh ->
# Himachal -> Uttarakhand -> Nepal border -> Sikkim -> Siliguri Corridor -> Bhutan border ->
# Arunachal Pradesh -> Nagaland -> Manipur -> Mizoram -> Tripura -> Meghalaya -> West Bengal -> Sundarbans.
const INDIA_FRONTIER_LATLON := [
	[23.72, 68.12], [24.08, 68.82], [24.48, 69.52], [24.65, 70.95], [25.75, 70.20],
	[26.78, 69.52], [27.42, 70.18], [28.05, 71.75], [29.18, 72.90], [30.15, 73.85],
	[31.05, 74.55], [31.65, 74.58], [32.35, 75.05], [32.78, 74.42], [33.42, 73.72],
	[34.28, 73.68], [34.92, 73.95], [35.85, 73.60], [36.72, 73.35], [37.06, 74.65],
	[36.75, 75.55], [35.95, 76.50], [35.58, 77.75], [35.88, 78.95], [35.10, 79.82],
	[34.35, 79.75], [33.42, 79.05], [32.55, 78.62], [31.78, 78.75], [31.18, 79.15],
	[30.32, 80.22], [29.02, 80.08], [28.62, 80.95], [27.78, 82.05], [27.45, 83.45],
	[27.32, 84.35], [26.62, 85.45], [26.48, 86.95], [26.38, 88.15],
	[27.12, 88.06], [27.88, 88.12], [28.10, 88.62], [27.35, 88.92], [26.85, 88.95],
	[26.82, 90.45], [26.92, 91.65], [27.78, 91.85], [28.22, 93.15], [29.25, 94.85],
	[29.38, 96.05], [28.25, 97.38], [27.28, 97.02], [26.65, 95.38], [25.55, 94.88],
	[24.62, 94.68], [23.85, 93.85], [23.22, 93.32], [22.02, 92.95], [22.65, 92.42],
	[23.82, 92.32], [23.02, 91.55], [23.85, 91.22], [24.42, 92.15], [25.18, 92.18],
	[25.25, 90.10], [26.02, 89.85], [26.32, 89.25], [26.55, 88.58], [26.18, 88.18],
	[25.25, 88.85], [24.55, 88.15], [23.92, 88.78], [22.92, 88.95], [21.74, 89.08],
]

# Offshore Indian Archipelagos (Andaman & Nicobar Islands in Bay of Bengal; Lakshadweep in Arabian Sea).
# Each island is a genuine playable 3D landmass driven by the exact same coastal SDF as mainland India!
const ISLAND_SPECS := {
	"north_andaman": {
		"name": "North Andaman", "group": "andaman", "max_h": 28.0,
		"pts": [[13.60, 92.95], [13.48, 93.08], [13.22, 93.10], [12.96, 93.00], [12.88, 92.84], [13.06, 92.76], [13.38, 92.80]],
	},
	"middle_andaman": {
		"name": "Middle Andaman", "group": "andaman", "max_h": 30.0,
		"pts": [[12.84, 92.86], [12.74, 93.04], [12.46, 93.02], [12.22, 92.92], [12.18, 92.74], [12.44, 92.70], [12.68, 92.74]],
	},
	"south_andaman": {
		"name": "South Andaman (Port Blair)", "group": "andaman", "max_h": 26.0,
		"pts": [[12.14, 92.74], [12.02, 92.94], [11.74, 92.90], [11.48, 92.80], [11.44, 92.60], [11.72, 92.58], [11.98, 92.62]],
	},
	"little_andaman": {
		"name": "Little Andaman", "group": "andaman", "max_h": 18.0,
		"pts": [[10.92, 92.52], [10.84, 92.68], [10.64, 92.70], [10.48, 92.58], [10.52, 92.42], [10.74, 92.40]],
	},
	"car_nicobar": {
		"name": "Car Nicobar", "group": "nicobar", "max_h": 12.0,
		"pts": [[9.34, 92.82], [9.26, 92.96], [9.12, 92.95], [9.04, 92.82], [9.10, 92.70], [9.25, 92.71]],
	},
	"great_nicobar": {
		"name": "Great Nicobar (Indira Point)", "group": "nicobar", "max_h": 26.0,
		"pts": [[7.30, 93.76], [7.20, 93.96], [6.96, 93.98], [6.76, 93.86], [6.78, 93.66], [7.04, 93.62]],
	},
	"agatti": {
		"name": "Agatti Island", "group": "lakshadweep", "max_h": 6.5,
		"pts": [[11.2967, 72.2588], [11.1871, 72.4780], [10.9679, 72.4506], [10.8857, 72.2314], [10.9953, 72.0670], [11.1871, 72.0944]],
	},
	"kavaratti": {
		"name": "Kavaratti (Lakshadweep)", "group": "lakshadweep", "max_h": 7.0,
		"pts": [[10.7817, 72.6412], [10.6721, 72.8878], [10.4255, 72.8604], [10.3159, 72.6138], [10.4529, 72.3946], [10.6721, 72.4220]],
	},
	"andrott": {
		"name": "Andrott Island", "group": "lakshadweep", "max_h": 6.5,
		"pts": [[11.0167, 73.6612], [10.9071, 73.9078], [10.6879, 73.8804], [10.6057, 73.6338], [10.7153, 73.4146], [10.9071, 73.4420]],
	},
	"minicoy": {
		"name": "Minicoy Island", "group": "lakshadweep", "max_h": 6.0,
		"pts": [[8.5192, 73.0412], [8.4096, 73.2878], [8.1904, 73.2604], [8.0808, 73.0138], [8.1904, 72.7946], [8.4096, 72.8220]],
	},
}

# Major Indian Rivers & Kerala Backwaters (polyline [lat, lon] + half_width in metres).
# Note: The central village river (river_center(x)) flows continuously through Bihar Village [-800..+800]
# into Neel Tal Lake / Narmada (west) and Hooghly / Sundarbans Delta (east).
const MAJOR_RIVERS_LATLON := {
	"ganga": {
		"name": "Ganga River", "half_w": 25.0,
		"pts": [
			[30.10, 78.30], [29.40, 78.15], [28.35, 78.75], [27.20, 79.85], [26.45, 80.55],
			[25.60, 81.95], [25.55, 83.10], [25.82, 85.10], [25.58, 86.75], [25.10, 88.05],
			[24.10, 88.55], [22.85, 88.62], [21.62, 88.25],
		],
	},
	"brahmaputra": {
		"name": "Brahmaputra River", "half_w": 26.0,
		"pts": [
			[28.10, 95.30], [27.45, 94.60], [26.85, 93.40], [26.36, 91.75],
			[26.08, 90.05], [25.10, 89.75], [23.60, 90.20], [22.25, 90.85],
		],
	},
	"godavari": {
		"name": "Godavari River", "half_w": 24.0,
		"pts": [
			[19.95, 73.85], [19.45, 75.40], [18.95, 77.65], [18.65, 79.45],
			[17.70, 80.95], [17.00, 81.80], [16.65, 82.35],
		],
	},
	"kaveri": {
		"name": "Kaveri River", "half_w": 21.0,
		"pts": [
			[12.40, 75.75], [12.42, 76.68], [12.10, 77.75], [11.10, 78.20],
			[10.85, 79.10], [10.78, 79.90],
		],
	},
	"kerala_backwaters": {
		"name": "Kerala Backwaters", "half_w": 18.0,
		"pts": [
			[10.22, 76.22], [9.93, 76.28], [9.62, 76.38], [9.45, 76.40], [9.22, 76.48],
		],
	},
}

# Static caches built once on main thread before workers start.
static var _geo_ready := false
static var _shoreline := PackedVector2Array()
static var _frontier := PackedVector2Array()
static var _land_polygon := PackedVector2Array()
static var _india_polygon := PackedVector2Array()
static var _coast_segments: Dictionary = {} # tid -> Array[int]
static var _coast_sign := PackedFloat32Array() # +1 land, -1 ocean per cell center
static var _india_cell_sign := PackedByteArray() # 1 if cell center in India

static var _island_polygons: Dictionary = {} # id -> PackedVector2Array
static var _island_centers: Dictionary = {}  # id -> Vector2
static var _island_max_h: Dictionary = {}    # id -> float
static var _island_cell_ids: Dictionary = {} # tid -> Array[String] of nearby islands

static var _river_polylines: Dictionary = {} # id -> PackedVector2Array
static var _river_segments: Array = []       # [Vector2 a, Vector2 b, float half_w, String river_id]
static var _tile_rivers: Dictionary = {}     # tid -> Array[int]

# Western lake ("Neel Tal") elliptical basin in Central-West Satpura woodland.
const LAKE_CENTER := Vector2(-11390.725, 841.579)
const LAKE_RX := 1193.2
const LAKE_RZ := 728.29

# Eastern irrigation canals branching off the eastern river corridor in Bengal/Jharkhand plains.
const CANALS := [
	{"id": "canal_north", "x0": 4467.65, "x1": 8442.32, "z": 1877.37, "half_w": 8.5},
	{"id": "canal_south", "x0": 5083.88, "x1": 8812.05, "z": 2977.89, "half_w": 8.0},
]

# Region / biome IDs (11 distinct Indian regions; legacy aliases preserved for compatibility).
const BIOME_VILLAGE := 0
const BIOME_HIMALAYAS := 1
const BIOME_NORTH_PLAINS := 2
const BIOME_THAR_DESERT := 3
const BIOME_GUJARAT_COAST := 4
const BIOME_CENTRAL_FOREST := 5
const BIOME_EAST_DELTA := 6
const BIOME_NORTHEAST_HILLS := 7
const BIOME_WESTERN_GHATS := 8
const BIOME_DECCAN_SOUTH := 9
const BIOME_ISLANDS := 10

# Legacy biome constant aliases (for compatibility with older callers/tests)
const BIOME_NORTH_FOOTHILLS := BIOME_HIMALAYAS
const BIOME_EAST_FARMLAND := BIOME_EAST_DELTA
const BIOME_SOUTH_SETTLEMENT := BIOME_DECCAN_SOUTH
const BIOME_WEST_WOODLAND := BIOME_CENTRAL_FOREST

# Lightweight 30-City Future Registry (reserved flat pads & highway junctions; built=false for this phase).
const FUTURE_CITIES_SPEC := {
	"delhi":              {"name": "Delhi",              "region": "North India",         "lat": 28.61, "lon": 77.21, "tier": "metro",    "radius": 115.0},
	"mumbai":             {"name": "Mumbai",             "region": "Maharashtra Coast",   "lat": 19.08, "lon": 73.02, "tier": "metro",    "radius": 110.0},
	"kolkata":            {"name": "Kolkata",            "region": "West Bengal",         "lat": 22.57, "lon": 88.36, "tier": "metro",    "radius": 110.0},
	"chennai":            {"name": "Chennai",            "region": "Tamil Nadu Coast",    "lat": 13.08, "lon": 80.12, "tier": "metro",    "radius": 105.0},
	"bengaluru":          {"name": "Bengaluru",          "region": "Karnataka",           "lat": 12.97, "lon": 77.59, "tier": "metro",    "radius": 110.0},
	"hyderabad":          {"name": "Hyderabad",          "region": "Telangana",           "lat": 17.39, "lon": 78.49, "tier": "metro",    "radius": 105.0},
	"patna":              {"name": "Patna",              "region": "Bihar",               "lat": 25.60, "lon": 85.14, "tier": "major",    "radius": 95.0},
	"lucknow":            {"name": "Lucknow",            "region": "Uttar Pradesh",       "lat": 26.85, "lon": 80.95, "tier": "major",    "radius": 95.0},
	"jaipur":             {"name": "Jaipur",             "region": "Rajasthan",           "lat": 26.91, "lon": 75.79, "tier": "major",    "radius": 95.0},
	"ahmedabad":          {"name": "Ahmedabad",          "region": "Gujarat",             "lat": 23.02, "lon": 72.57, "tier": "major",    "radius": 95.0},
	"pune":               {"name": "Pune",               "region": "Maharashtra",         "lat": 18.52, "lon": 73.86, "tier": "major",    "radius": 90.0},
	"varanasi":           {"name": "Varanasi",           "region": "Uttar Pradesh",       "lat": 25.32, "lon": 82.97, "tier": "major",    "radius": 85.0},
	"agra":               {"name": "Agra",               "region": "Uttar Pradesh",       "lat": 27.18, "lon": 78.01, "tier": "major",    "radius": 85.0},
	"amritsar":           {"name": "Amritsar",           "region": "Punjab",              "lat": 31.63, "lon": 74.87, "tier": "major",    "radius": 85.0},
	"chandigarh":         {"name": "Chandigarh",         "region": "Punjab / Shivaliks",  "lat": 30.73, "lon": 76.78, "tier": "major",    "radius": 85.0},
	"srinagar":           {"name": "Srinagar",           "region": "Kashmir Valley",      "lat": 34.08, "lon": 74.80, "tier": "major",    "radius": 90.0},
	"manali":             {"name": "Manali",             "region": "Himachal Himalayas",  "lat": 32.24, "lon": 77.19, "tier": "regional", "radius": 78.0},
	"leh":                {"name": "Leh",                "region": "Ladakh",              "lat": 34.15, "lon": 77.58, "tier": "regional", "radius": 85.0},
	"bhopal":             {"name": "Bhopal",             "region": "Madhya Pradesh",      "lat": 23.26, "lon": 77.41, "tier": "major",    "radius": 90.0},
	"indore":             {"name": "Indore",             "region": "Madhya Pradesh",      "lat": 22.72, "lon": 75.86, "tier": "regional", "radius": 85.0},
	"surat":              {"name": "Surat",              "region": "Gujarat Coast",       "lat": 21.17, "lon": 72.92, "tier": "regional", "radius": 85.0},
	"kochi":              {"name": "Kochi",              "region": "Kerala Coast",        "lat": 9.93,  "lon": 76.42, "tier": "major",    "radius": 85.0},
	"thiruvananthapuram": {"name": "Thiruvananthapuram", "region": "Kerala",              "lat": 8.55,  "lon": 77.10, "tier": "regional", "radius": 80.0},
	"guwahati":           {"name": "Guwahati",           "region": "Assam / Northeast",   "lat": 26.14, "lon": 91.74, "tier": "major",    "radius": 90.0},
	"bhubaneswar":        {"name": "Bhubaneswar",        "region": "Odisha",              "lat": 20.30, "lon": 85.82, "tier": "major",    "radius": 85.0},
	"ranchi":             {"name": "Ranchi",             "region": "Jharkhand",           "lat": 23.34, "lon": 85.31, "tier": "regional", "radius": 80.0},
	"raipur":             {"name": "Raipur",             "region": "Chhattisgarh",        "lat": 21.12, "lon": 81.63, "tier": "regional", "radius": 80.0},
	"nagpur":             {"name": "Nagpur",             "region": "Central India",       "lat": 21.15, "lon": 79.09, "tier": "major",    "radius": 85.0},
	"mysuru":             {"name": "Mysuru",             "region": "Karnataka",           "lat": 12.30, "lon": 76.64, "tier": "regional", "radius": 80.0},
	"panaji":             {"name": "Panaji",             "region": "Goa Coast",           "lat": 15.50, "lon": 73.98, "tier": "major",    "radius": 80.0},
}
static var _future_cities: Dictionary = {} # city_id -> {id, name, region, lat, lon, pos: Vector2, radius, tier, built: false}

# All playable destinations (original 5 Bihar Village spawns preserved verbatim + 4 legacy regional hubs +
# new iconic Indian regions covering Himalayas, Thar Desert, Goa, Kerala, Kanyakumari, Northeast & Islands).
const DESTINATIONS := {
	# Original village hub spawns (exact coordinates preserved!)
	"aangan": {
		"title": "Aangan Home",
		"desc": "Original courtyard, stairs & parked vehicles",
		"region": "Bihar Village Hub",
		"pos": Vector3(1.0, 0.15, 16.0),
		"is_village": true,
		"color": "82f3ce",
	},
	"east_bridge": {
		"title": "East Bridge",
		"desc": "62m concrete river bridge",
		"region": "Bihar Village Hub",
		"pos": Vector3(140.0, 3.5, -159.3),
		"is_village": true,
		"color": "e2e8f0",
	},
	"pond": {
		"title": "Village Pond",
		"desc": "Shaded grove & pond banks",
		"region": "Bihar Village Hub",
		"pos": Vector3(43.0, 0.35, -15.9),
		"is_village": true,
		"color": "ffd166",
	},
	"riverside": {
		"title": "Riverside House",
		"desc": "Red-roofed far-bank cottage",
		"region": "Bihar Village Hub",
		"pos": Vector3(24.9, 0.90, -332.4),
		"is_village": true,
		"color": "fb7185",
	},
	"west_bridge": {
		"title": "West Bridge",
		"desc": "West bridge crossing",
		"region": "Bihar Village Hub",
		"pos": Vector3(-230.0, 3.5, -165.0),
		"is_village": true,
		"color": "e2e8f0",
	},
	# 4 Core Regional Destinations (updated to authentic dry Indian coordinates!)
	"north_pass": {
		"title": "Shivalik Pass",
		"desc": "Himalayan pine foothills, watchtower & snow peaks",
		"region": "Himalayas",
		"pos": Vector3(-8750.969, 0.0, -17271.268),
		"is_village": false,
		"color": "4ade80",
	},
	"east_mandi": {
		"title": "Greenfield Mandi",
		"desc": "Eastern Bengal farmland, canals & grain market",
		"region": "East India",
		"pos": Vector3(8812.892, 0.0, -738.824),
		"is_village": false,
		"color": "facc15",
	},
	"south_bazaar": {
		"title": "Dakshinpura Bazaar",
		"desc": "South Indian market town, plaza & water tower",
		"region": "South India",
		"pos": Vector3(-7666.139, 0.0, 16715.152),
		"is_village": false,
		"color": "fb923c",
	},
	"west_lake": {
		"title": "Neel Tal Lake",
		"desc": "Satpura woodland, timber jetty & valley lake",
		"region": "Central-West India",
		"pos": Vector3(-10052.766, 0.0, 1246.184),
		"is_village": false,
		"color": "38bdf8",
	},
	# Iconic New Indian Regional Explorations
	"kashmir_valley": {
		"title": "Kashmir Valley",
		"desc": "Deodar forests & towering snow Himalayas",
		"region": "Kashmir & Ladakh",
		"pos": Vector3(-14782.629, 0.0, -20897.859),
		"is_village": false,
		"color": "93c5fd",
	},
	"thar_desert": {
		"title": "Thar Desert",
		"desc": "Golden Rajasthan dunes, acacia & desert highway",
		"region": "Rajasthan",
		"pos": Vector3(-21300.791, 0.0, -7634.510),
		"is_village": false,
		"color": "fbbf24",
	},
	"goa_coast": {
		"title": "Goa Beach",
		"desc": "Golden Konkan sands, palms & Arabian Sea surf",
		"region": "Goa / West Coast",
		"pos": Vector3(-17275.961, 0.0, 13973.485),
		"is_village": false,
		"color": "2dd4bf",
	},
	"kanyakumari": {
		"title": "Kanyakumari Cape",
		"desc": "Southern tip where three seas meet",
		"region": "Tamil Nadu / South Cape",
		"pos": Vector3(-9492.271, 0.0, 23028.145),
		"is_village": false,
		"color": "f472b6",
	},
	"assam_hills": {
		"title": "Assam Bamboo Hills",
		"desc": "Lush Northeast hills, bamboo & Brahmaputra valley",
		"region": "Northeast India",
		"pos": Vector3(15668.467, 0.0, -6458.549),
		"is_village": false,
		"color": "34d399",
	},
	"andaman_islands": {
		"title": "Andaman Islands",
		"desc": "Port Blair tropical beaches in the Bay of Bengal",
		"region": "Andaman & Nicobar",
		"pos": Vector3(18042.594, 0.0, 19783.966),
		"is_village": false,
		"color": "22d3ee",
	},
	"lakshadweep": {
		"title": "Lakshadweep",
		"desc": "Kavaratti coral atoll & turquoise Arabian lagoon",
		"region": "Lakshadweep Islands",
		"pos": Vector3(-20404.619, 0.0, 20921.535),
		"is_village": false,
		"color": "67e8f9",
	},
	"patna_ganga": {
		"title": "Patna Ganga Ghat",
		"desc": "Bihar Ganga riverfront steps, mandap & ferry jetty",
		"region": "Bihar",
		"pos": Vector3(4322.4, 2.0, -5846.0),
		"is_village": false,
		"color": "38bdf8",
	},
}

# Landmarks & settlement footprints excluded from random vegetation and flattened cleanly.
const LANDMARK_ZONES := [
	{"id": "north_pass",     "center": Vector2(-8750.969, -17271.268), "radius": 52.0, "biome": BIOME_HIMALAYAS},
	{"id": "east_mandi",     "center": Vector2(8812.892, -738.824),   "radius": 62.0, "biome": BIOME_EAST_DELTA},
	{"id": "south_bazaar",   "center": Vector2(-7666.139, 16715.152),  "radius": 78.0, "biome": BIOME_DECCAN_SOUTH},
	{"id": "west_lake",      "center": Vector2(-10052.766, 1246.184),   "radius": 52.0, "biome": BIOME_CENTRAL_FOREST},
	{"id": "kashmir_valley", "center": Vector2(-14782.629, -20897.859), "radius": 55.0, "biome": BIOME_HIMALAYAS},
	{"id": "thar_desert",    "center": Vector2(-21300.791, -7634.510), "radius": 48.0, "biome": BIOME_THAR_DESERT},
	{"id": "goa_coast",      "center": Vector2(-17275.961, 13973.485),  "radius": 44.0, "biome": BIOME_WESTERN_GHATS},
	{"id": "kanyakumari",    "center": Vector2(-9492.271, 23028.145),  "radius": 44.0, "biome": BIOME_DECCAN_SOUTH},
	{"id": "assam_hills",    "center": Vector2(15668.467, -6458.549),  "radius": 48.0, "biome": BIOME_NORTHEAST_HILLS},
	{"id": "andaman_islands","center": Vector2(18042.594, 19783.966),   "radius": 32.0, "biome": BIOME_ISLANDS},
	{"id": "lakshadweep",    "center": Vector2(-20404.619, 20921.535),  "radius": 30.0, "biome": BIOME_ISLANDS},
	{"id": "patna_ganga",    "center": Vector2(4322.4, -5846.0),        "radius": 42.0, "biome": BIOME_NORTH_PLAINS},
	{"id": "ne_outpost",     "center": Vector2(21259.752, -9285.714),  "radius": 34.0, "biome": BIOME_NORTHEAST_HILLS},
	{"id": "se_farmstead",   "center": Vector2(-4628.612, 18847.335),  "radius": 38.0, "biome": BIOME_DECCAN_SOUTH},
	{"id": "sw_timber_camp", "center": Vector2(-11390.725, 20597.441),  "radius": 34.0, "biome": BIOME_WESTERN_GHATS},
	{"id": "nw_overlook",    "center": Vector2(-9445.261, -20983.493), "radius": 42.0, "biome": BIOME_HIMALAYAS},
]

# Global connected Indian National Highway & Scenic Road Network.
# All 4 cardinal highways join directly to the existing Bihar Village road loop at exact perimeter links.
# Every road remains strictly on dry land (rivers/canals crossed automatically via solid concrete bridges!).
const ROAD_CONTROLS := {
	# 1. Village North Exit -> Varanasi -> Lucknow -> Agra -> Delhi -> Chandigarh -> Amritsar
	"north_highway": [
		Vector2(140.0, -278.0),
		Vector2(145.0, -560.0),
		Vector2(150.0, -830.0),
		Vector2(172.0, -1130.0),
		Vector2(248.0, -1690.0), Vector2(415.0, -2810.0),
		Vector2(770.284, -5002.451),  # Varanasi
		Vector2(-1012.509, -6526.275),
		Vector2(-2976.053, -7717.627), # Lucknow
		Vector2(-5858.086, -8280.714),
		Vector2(-8620.790, -8553.500), # Agra
		Vector2(-10154.017, -12169.030), # Delhi
		Vector2(-10559.021, -14418.182),
		Vector2(-10982.105, -16538.606), # Chandigarh
		Vector2(-12873.327, -17399.718),
		Vector2(-14648.834, -17874.986), # Amritsar
	],
	# 2. Village East Exit -> Ranchi -> Greenfield Mandi -> Kolkata -> Siliguri Corridor -> Guwahati -> Upper Assam
	"east_highway": [
		Vector2(140.0, -226.0),
		Vector2(450.0, -228.0),
		Vector2(800.0, -228.0),
		Vector2(1140.0, -228.0),
		Vector2(1700.0, -324.0),
		Vector2(3204.689, -708.039),
		Vector2(4597.495, -1489.961),  # Ranchi
		Vector2(6717.519, -1077.451),
		Vector2(8812.892, -738.824),  # Greenfield Mandi
		Vector2(9883.063, -123.137),   # Kolkata
	],
	# 3. Village South Exit -> Raipur -> Nagpur -> Hyderabad -> Dakshinpura Bazaar -> Bengaluru -> Mysuru -> Kanyakumari
	"south_highway": [
		Vector2(32.0, 22.0),
		Vector2(46.0, 280.0),
		Vector2(52.0, 570.0),
		Vector2(-60.0, 825.0),
		Vector2(-352.0, 1290.0), Vector2(-1670.639, 2573.289),   # Raipur
		Vector2(-4267.002, 2557.105),
		Vector2(-6545.147, 2518.263),  # Nagpur
		Vector2(-7159.884, 5955.789),
		Vector2(-7698.683, 9532.500), # Hyderabad
		Vector2(-7666.139, 16715.152), # Dakshinpura Bazaar
		Vector2(-9427.181, 18672.324), # Bengaluru
		Vector2(-9112.580, 20273.348),
		Vector2(-8967.936, 21796.588),
		Vector2(-9492.271, 23028.145), # Kanyakumari
	],
	# 4. Village West Exit -> Neel Tal Lake -> Bhopal -> Indore -> Ahmedabad -> Kutch
	"west_highway": [
		Vector2(-230.0, -226.0),
		Vector2(-520.0, -228.0),
		Vector2(-800.0, -228.0),
		Vector2(-1140.0, -232.0),
		Vector2(-1650.0, -290.0), Vector2(-2670.0, -430.0),
		Vector2(-5351.832, -738.824),
		Vector2(-7304.528, -492.549),
		Vector2(-7810.783, 938.684),
		Vector2(-9112.580, 1262.368),
		Vector2(-10052.766, 1246.184),  # Neel Tal Lake
		Vector2(-9546.512, 129.474),
		Vector2(-9770.711, -1348.353), # Bhopal
		Vector2(-12746.763, -390.961), # Indore
		Vector2(-16361.817, -677.255),
		Vector2(-20553.089, -849.647), # Ahmedabad
		Vector2(-22086.613, -1600.784), # Kutch highway (north of Gulf of Kutch)
		Vector2(-23206.827, -1292.941), # Bhuj / Kutch
	],
	# 5. West Coastal Highway: Ahmedabad -> Surat -> Mumbai -> Pune -> Goa -> Mangalore -> Kochi -> Thiruvananthapuram -> Kanyakumari
	"west_coast_highway": [
		Vector2(-20553.089, -849.647), # Ahmedabad
		Vector2(-19622.142, 776.842),
		Vector2(-19806.726, 2479.421),  # Surat
		Vector2(-19622.142, 4466.842),
		Vector2(-19590.040, 6379.816), # Mumbai
		Vector2(-18819.600, 8901.316), # Konkan
		Vector2(-18122.392, 11070.000),
		Vector2(-17275.961, 13973.485), # Panaji / Goa
		Vector2(-15241.874, 17486.141), # Karwar / Coastal Karnataka
		Vector2(-14319.768, 18652.878), # Mangalore inland
		Vector2(-13090.293, 19916.844), # Kozhikode inland
		Vector2(-11672.781, 21511.386), # Kochi
		Vector2(-10992.953, 22217.910),
		Vector2(-10367.367, 22801.279), # Thiruvananthapuram
		Vector2(-9492.271, 23028.145), # Kanyakumari
	],
	# 6. East Coastal Highway: Kolkata -> Bhubaneswar -> Visakhapatnam -> Vijayawada -> Chennai -> Puducherry -> Kanyakumari
	"east_coast_highway": [
		Vector2(9883.063, -123.137),   # Kolkata
		Vector2(7580.321, 1230.000),
		Vector2(6286.119, 2848.421),
		Vector2(5429.482, 4104.316),  # Bhubaneswar
		Vector2(3266.316, 6408.947),
		Vector2(862.800, 8868.947),   # Visakhapatnam inland
		Vector2(-1518.763, 10552.105),  # Rajahmundry / Godavari crossing
		Vector2(-4483.967, 12584.848), # Vijayawada inland
		Vector2(-5424.154, 17194.456), # Nellore inland
		Vector2(-5134.867, 18004.691), # Pulicat inland
		Vector2(-4570.754, 18570.235), # Chennai
		Vector2(-5713.443, 19852.026), # Puducherry inland
		Vector2(-6798.274, 21180.810), # Thanjavur / Madurai
		Vector2(-8100.071, 22217.910),
		Vector2(-9492.271, 23028.145), # Kanyakumari
	],
	# 7. Rajasthan Thar Desert & Golden Triangle Highway: Delhi -> Jaipur -> Thar Desert -> Ahmedabad
	"rajasthan_highway": [
		Vector2(-10154.017, -12169.030), # Delhi
		Vector2(-12880.559, -7825.373), # Jaipur
		Vector2(-17851.534, -7634.510), # Jodhpur
		Vector2(-21300.791, -7634.510), # Jaisalmer / Thar Desert
		Vector2(-20866.081, -5171.765), # Barmer
		Vector2(-20183.920, -2955.294),  # Abu Road
		Vector2(-20553.089, -849.647),  # Ahmedabad
	],
	# 8. Himalayan Mountain Highway: Chandigarh -> Shivalik Pass -> Manali -> Leh + Kashmir Valley branch
	"himalaya_highway": [
		Vector2(-10982.105, -16538.606), # Chandigarh
		Vector2(-8750.969, -17271.268), # Shivalik Pass
		Vector2(-10193.795, -18626.423), # Manali
		Vector2(-9835.801, -19840.282), # Rohtang / Keylong pass
		Vector2(-9445.261, -20983.493), # Leh (Ladakh)
		Vector2(-12077.784, -20932.113), # Kargil / Zoji La
		Vector2(-14782.629, -20897.859), # Srinagar (Kashmir Valley)
		Vector2(-15042.988, -19412.113), # Jammu
		Vector2(-14648.834, -17874.986), # Amritsar
	],
	# 9. Bihar-Bengal-Siliguri-Northeast Corridor: Varanasi -> Patna -> Siliguri Corridor -> Guwahati -> Upper Assam
	"northeast_highway": [

		Vector2(770.284, -5002.451),   # Varanasi
		Vector2(2526.774, -5110.196),
		Vector2(4317.085, -5501.157),  # Patna
		Vector2(7272.177, -6526.275),  # Purnia
		Vector2(10019.967, -7326.667),  # Siliguri Corridor!
		Vector2(12650.407, -6926.471),  # Bongaigaon
		Vector2(15668.467, -6458.549),  # Guwahati
		Vector2(19036.043, -7449.804),  # Jorhat
		Vector2(21259.752, -9285.714),  # Dibrugarh, dry bank south of the Brahmaputra
	],
	# 10. Cross-Peninsula Connectors: Mumbai-Pune-Hyderabad, Bengaluru-Chennai, Bengaluru-Mysuru-Kochi, Kolkata-Siliguri, Patna-Ranchi
	"deccan_cross": [
		Vector2(-19590.040, 6379.816), # Mumbai
		Vector2(-17492.648, 7425.316), # Pune
		Vector2(-12222.428, 8577.632), # Solapur
		Vector2(-7698.683, 9532.500), # Hyderabad
		Vector2(-4483.967, 12584.848), # Vijayawada
	],
	"south_cross": [
		Vector2(-4570.754, 18570.235), # Chennai
		Vector2(-7015.240, 18620.469),
		Vector2(-9427.181, 18672.324), # Bengaluru
		Vector2(-11249.697, 19297.825), # Mysuru
		Vector2(-11390.725, 20597.441), # Coimbatore / Nilgiri pass
		Vector2(-11672.781, 21511.386), # Kochi
	],
	"bengal_north_link": [
		Vector2(9883.063, -123.137),   # Kolkata
		Vector2(9170.217, -3632.549), # Bardhaman / Malda west of Hooghly
		Vector2(10019.967, -7326.667), # Siliguri Corridor
	],
	"bihar_link": [
		Vector2(4317.085, -5501.157), # Patna
		Vector2(4468.075, -3509.412), # Gaya / Hazaribagh
		Vector2(4597.495, -1489.961),  # Ranchi
	],
	"central_link": [
		Vector2(-9770.711, -1348.353), # Bhopal
		Vector2(-8497.842, -1062.059),
		Vector2(-6798.274, -61.569),
		Vector2(-6545.147, 2518.263),  # Nagpur
	],
	"jaipur_indore_link": [
		Vector2(-12880.559, -7825.373), # Jaipur
		Vector2(-12945.649, -4125.098), # Kota
		Vector2(-12746.763, -390.961),  # Indore
	],
	# 11. Scenic lakeside drive skirting Neel Tal Lake
	"lake_loop": [
		Vector2(-10052.766, 1246.184),
		Vector2(-10631.343, 2006.842),
		Vector2(-12511.717, 1877.368),
		Vector2(-13234.937, 776.842),
		Vector2(-12511.717, -153.922),
		Vector2(-9546.512, 129.474), # Rejoin West Highway instead of ending short of it.
	],
}

# Precomputed sampled road polylines & bridge locations (cached statically once).
static var _roads_built := false
static var _road_polylines: Dictionary = {} # road_id -> PackedVector2Array
static var _road_segments: Array = []       # Array of [Vector2 a, Vector2 b, String road_id, float half_w]
static var _tile_roads: Dictionary = {}     # tile_id -> Array of segment indices
static var _bridges: Array[Dictionary] = [] # {id, name, road_id, center: Vector2, dir: Vector2, length: float, half_width: float, deck_y: float}


# --- Geographical Projection Helpers ---

# Piecewise game projection. Coordinates inside the original village stay authored.
const X_IN = [-7700.0,-5300.0,-4700.0,-4300.0,0.0,2930.0,3440.0,4600.0,5250.0,6900.0,7950.0]
const X_OUT = [-24678.153524,-20665.445634,-18257.820900,-15549.243074,0.000000,9028.592753,11436.217487,14044.477615,17505.438170,22270.528790,24778.471221]
const Z_IN = [-8450.0,-4900.0,-3250.0,-2550.0,0.0,3800.0,4460.0,9150.0]
const Z_OUT = [-24700.0,-17100.0,-11200.0,-7850.0,0.0,12300.0,17000.0,24600.0]

static func _axis(v: float, src: Array, dst: Array) -> float:
	var i := 1
	while i < src.size()-1 and v > src[i]:
		i += 1
	return lerpf(dst[i-1],dst[i],inverse_lerp(src[i-1],src[i],v))

static func expand(p: Vector2) -> Vector2:
	return Vector2(_axis(p.x,X_IN,X_OUT),_axis(p.y,Z_IN,Z_OUT))

static func latlon_to_world(lat: float, lon: float) -> Vector2:
	return expand(_original(lat,lon))

static func _original(lat: float, lon: float) -> Vector2:
	return Vector2(
		(lon - GEO_LON_ORIGIN) * M_PER_DEG_LON,
		-(lat - GEO_LAT_ORIGIN) * M_PER_DEG_LAT
	)


static func world_to_latlon(x: float, z: float) -> Vector2:
	# Returns Vector2(lat, lon)
	return Vector2(
		GEO_LAT_ORIGIN - _axis(z,Z_OUT,Z_IN) / M_PER_DEG_LAT,
		GEO_LON_ORIGIN + _axis(x,X_OUT,X_IN) / M_PER_DEG_LON
	)


# --- Coordinate & Cell Grid Conversion (Strict Edge Handling for 200x200 = 40000 cells) ---

static func is_inside_world(x: float, z: float) -> bool:
	return x >= WORLD_MIN_X and x <= WORLD_MAX_X and z >= WORLD_MIN_Z and z <= WORLD_MAX_Z


static func world_to_cell(x: float, z: float) -> Vector2i:
	if not is_inside_world(x, z):
		return INVALID_CELL
	var cx: int = (GRID_COLS - 1) if x == WORLD_MAX_X else int(floor((x - WORLD_MIN_X) / TILE_SIZE))
	var cz: int = (GRID_ROWS - 1) if z == WORLD_MAX_Z else int(floor((z - WORLD_MIN_Z) / TILE_SIZE))
	return Vector2i(clampi(cx, 0, GRID_COLS - 1), clampi(cz, 0, GRID_ROWS - 1))


static func world_to_cell_id(x: float, z: float) -> int:
	return cell_to_id(world_to_cell(x, z))


static func cell_to_id(cell: Vector2i) -> int:
	if cell.x < 0 or cell.x >= GRID_COLS or cell.y < 0 or cell.y >= GRID_ROWS:
		return -1
	return cell.y * GRID_COLS + cell.x


static func id_to_cell(cell_id: int) -> Vector2i:
	if cell_id < 0 or cell_id >= TOTAL_CELLS:
		return INVALID_CELL
	return Vector2i(cell_id % GRID_COLS, floori(float(cell_id) / float(GRID_COLS)))


static func cell_to_signed_chunk(cell: Vector2i) -> Vector2i:
	# Maps 0..199 cell indices to WorldChunkHelper's origin-centered -100..+99 chunk indices.
	return Vector2i(cell.x - HALF_GRID_COLS, cell.y - HALF_GRID_ROWS)


static func signed_chunk_to_cell(sc: Vector2i) -> Vector2i:
	var c := Vector2i(sc.x + HALF_GRID_COLS, sc.y + HALF_GRID_ROWS)
	if c.x < 0 or c.x >= GRID_COLS or c.y < 0 or c.y >= GRID_ROWS:
		return INVALID_CELL
	return c


static func cell_origin(cell: Vector2i) -> Vector3:
	return Vector3(WORLD_MIN_X + float(cell.x) * TILE_SIZE, 0.0, WORLD_MIN_Z + float(cell.y) * TILE_SIZE)


static func cell_center(cell: Vector2i) -> Vector3:
	return Vector3(
		WORLD_MIN_X + (float(cell.x) + 0.5) * TILE_SIZE,
		0.0,
		WORLD_MIN_Z + (float(cell.y) + 0.5) * TILE_SIZE
	)


static func cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(
		WORLD_MIN_X + float(cell.x) * TILE_SIZE,
		WORLD_MIN_Z + float(cell.y) * TILE_SIZE,
		TILE_SIZE,
		TILE_SIZE
	)


static func is_inside_village(x: float, z: float) -> bool:
	return x >= VILLAGE_MIN_X and x <= VILLAGE_MAX_X and z >= VILLAGE_MIN_Z and z <= VILLAGE_MAX_Z


static func distance_outside_village(x: float, z: float) -> float:
	var dx := maxf(0.0, maxf(VILLAGE_MIN_X - x, x - VILLAGE_MAX_X))
	var dz := maxf(0.0, maxf(VILLAGE_MIN_Z - z, z - VILLAGE_MAX_Z))
	return sqrt(dx * dx + dz * dz)


static func cell_village_relation(cell: Vector2i) -> int:
	var r := cell_rect(cell)
	var x0 := r.position.x
	var x1 := r.end.x
	var z0 := r.position.y
	var z1 := r.end.y
	if x1 <= VILLAGE_MIN_X or x0 >= VILLAGE_MAX_X or z1 <= VILLAGE_MIN_Z or z0 >= VILLAGE_MAX_Z:
		return VILLAGE_NONE
	if x0 >= VILLAGE_MIN_X and x1 <= VILLAGE_MAX_X and z0 >= VILLAGE_MIN_Z and z1 <= VILLAGE_MAX_Z:
		return VILLAGE_FULL
	return VILLAGE_PARTIAL


# --- Coastline, India Outline, Islands & Rivers Initialization ---

static func _ensure_geo() -> void:
	if _geo_ready:
		return
	_geo_ready = true

	# 1. Convert COAST_LATLON to world metres + 1 pass Chaikin rounding + natural coastal bays/headlands.
	var raw_coast := PackedVector2Array()
	for ll_pt: Array in COAST_LATLON:
		raw_coast.append(_original(float(ll_pt[0]), float(ll_pt[1])))
	raw_coast[0].x = -10000.0
	raw_coast[raw_coast.size() - 1].x = 10000.0

	var rounded := PackedVector2Array([raw_coast[0]])
	for i in range(raw_coast.size() - 1):
		rounded.append(raw_coast[i].lerp(raw_coast[i + 1], 0.25))
		rounded.append(raw_coast[i].lerp(raw_coast[i + 1], 0.75))
	rounded.append(raw_coast[raw_coast.size() - 1])
	for i in range(1, rounded.size() - 1):
		var normal := (rounded[i + 1] - rounded[i - 1]).normalized().orthogonal()
		var fade := smoothstep(0.0, 4.0, float(mini(i, rounded.size() - 1 - i)))
		rounded[i] += normal * (14.0 * sin(float(i) * 1.41) + 7.0 * cos(float(i) * 2.37)) * fade
	for i in rounded.size():
		rounded[i] = expand(rounded[i])
		rounded[i].x = clampf(rounded[i].x,WORLD_MIN_X,WORLD_MAX_X)
	_shoreline = rounded

	# 2. Mainland polygon (everything north of coastline up to Z = -25000 is continuous land!).
	_land_polygon = _shoreline.duplicate()
	_land_polygon.append(Vector2(WORLD_MAX_X + 2.0, WORLD_MIN_Z - 2.0))
	_land_polygon.append(Vector2(WORLD_MIN_X - 2.0, WORLD_MIN_Z - 2.0))

	# 3. Authoritative India national outline (frontier + Indian coastline segment).
	_frontier = PackedVector2Array()
	for ll_pt: Array in INDIA_FRONTIER_LATLON:
		_frontier.append(latlon_to_world(float(ll_pt[0]), float(ll_pt[1])))
	var sir_creek_pt := expand(raw_coast[5])
	var sundarbans_pt := expand(raw_coast[72])
	_frontier[0] = sir_creek_pt
	_frontier[_frontier.size() - 1] = sundarbans_pt

	# Find nearest indices on rounded shoreline for Sir Creek and Sundarbans to close India polygon seamlessly.
	var idx_west := 0
	var best_w := INF
	var idx_east := _shoreline.size() - 1
	var best_e := INF
	for i in range(_shoreline.size()):
		var dw := _shoreline[i].distance_squared_to(sir_creek_pt)
		if dw < best_w:
			best_w = dw
			idx_west = i
		var de := _shoreline[i].distance_squared_to(sundarbans_pt)
		if de < best_e:
			best_e = de
			idx_east = i
	_india_polygon = _frontier.duplicate()
	for i in range(idx_east, idx_west - 1, -1):
		_india_polygon.append(_shoreline[i])

	# 4. Precompute offshore islands (Chaikin-smoothed coral/tropical polygons + cell index).
	_island_polygons.clear()
	_island_centers.clear()
	_island_max_h.clear()
	_island_cell_ids.clear()
	for isl_id: String in ISLAND_SPECS:
		var spec: Dictionary = ISLAND_SPECS[isl_id]
		var pts_raw := PackedVector2Array()
		for ll_pt: Array in spec["pts"]:
			pts_raw.append(_original(float(ll_pt[0]), float(ll_pt[1])))
		# Closed Chaikin rounding for natural curved island coastlines
		var sm := PackedVector2Array()
		var n := pts_raw.size()
		for i in range(n):
			var a := pts_raw[i]
			var b := pts_raw[(i + 1) % n]
			sm.append(a.lerp(b, 0.25))
			sm.append(a.lerp(b, 0.75))
		for i in sm.size(): sm[i] = expand(sm[i])
		_island_polygons[isl_id] = sm
		_island_max_h[isl_id] = float(spec["max_h"])
		var ctr := Vector2.ZERO
		var bounds := Rect2(sm[0], Vector2.ZERO)
		for p: Vector2 in sm:
			ctr += p
			bounds = bounds.expand(p)
		_island_centers[isl_id] = ctr / float(sm.size())
		var padded := bounds.grow(COAST_INDEX_BAND)
		var lo := world_to_cell(clampf(padded.position.x, WORLD_MIN_X, WORLD_MAX_X), clampf(padded.position.y, WORLD_MIN_Z, WORLD_MAX_Z))
		var hi := world_to_cell(clampf(padded.end.x, WORLD_MIN_X, WORLD_MAX_X), clampf(padded.end.y, WORLD_MIN_Z, WORLD_MAX_Z))
		for row in range(lo.y, hi.y + 1):
			for col in range(lo.x, hi.x + 1):
				var tid := row * GRID_COLS + col
				if not _island_cell_ids.has(tid):
					_island_cell_ids[tid] = []
				(_island_cell_ids[tid] as Array).append(isl_id)

	# 5. Precompute per-cell land/ocean sign & India membership for O(1) queries across 40000 cells!
	_coast_sign.resize(TOTAL_CELLS)
	_india_cell_sign.resize(TOTAL_CELLS)
	for tid in range(TOTAL_CELLS):
		var ctr := cell_center(id_to_cell(tid))
		var p2 := Vector2(ctr.x, ctr.z)
		var on_main := Geometry2D.is_point_in_polygon(p2, _land_polygon)
		_coast_sign[tid] = 1.0 if on_main else -1.0
		var in_ind := on_main and Geometry2D.is_point_in_polygon(p2, _india_polygon)
		if not in_ind and _island_cell_ids.has(tid):
			for isl_id: String in _island_cell_ids[tid]:
				if Geometry2D.is_point_in_polygon(p2, _island_polygons[isl_id]):
					in_ind = true
					break
		_india_cell_sign[tid] = 1 if in_ind else 0

	# 6. Index coastline segments into cells within COAST_INDEX_BAND (280 m).
	_coast_segments.clear()
	for i in range(_shoreline.size() - 1):
		var bounds := Rect2(_shoreline[i], Vector2.ZERO).expand(_shoreline[i + 1]).grow(COAST_INDEX_BAND)
		var lo := world_to_cell(clampf(bounds.position.x, WORLD_MIN_X, WORLD_MAX_X), clampf(bounds.position.y, WORLD_MIN_Z, WORLD_MAX_Z))
		var hi := world_to_cell(clampf(bounds.end.x, WORLD_MIN_X, WORLD_MAX_X), clampf(bounds.end.y, WORLD_MIN_Z, WORLD_MAX_Z))
		for row in range(lo.y, hi.y + 1):
			for col in range(lo.x, hi.x + 1):
				var tid := row * GRID_COLS + col
				if not _coast_segments.has(tid):
					_coast_segments[tid] = []
				(_coast_segments[tid] as Array).append(i)

	# 7. Build spatial index for major regional Indian rivers!
	_river_polylines.clear()
	_river_segments.clear()
	_tile_rivers.clear()
	for rid: String in MAJOR_RIVERS_LATLON:
		var rspec: Dictionary = MAJOR_RIVERS_LATLON[rid]
		var hw: float = float(rspec["half_w"])
		var ctrl: Array = []
		for ll_pt: Array in rspec["pts"]:
			ctrl.append(latlon_to_world(float(ll_pt[0]), float(ll_pt[1])))
		var sampled := _sample_catmull_rom_2d(ctrl, 65.0)
		_river_polylines[rid] = sampled
		for i in range(sampled.size() - 1):
			var a := sampled[i]
			var b := sampled[i + 1]
			var s_idx := _river_segments.size()
			_river_segments.append([a, b, hw, rid])
			var rpad := hw + 90.0
			var lo := world_to_cell(clampf(minf(a.x, b.x) - rpad, WORLD_MIN_X, WORLD_MAX_X), clampf(minf(a.y, b.y) - rpad, WORLD_MIN_Z, WORLD_MAX_Z))
			var hi := world_to_cell(clampf(maxf(a.x, b.x) + rpad, WORLD_MIN_X, WORLD_MAX_X), clampf(maxf(a.y, b.y) + rpad, WORLD_MIN_Z, WORLD_MAX_Z))
			if lo != INVALID_CELL and hi != INVALID_CELL:
				for row in range(lo.y, hi.y + 1):
					for col in range(lo.x, hi.x + 1):
						var tid := row * GRID_COLS + col
						if not _tile_rivers.has(tid):
							_tile_rivers[tid] = []
						(_tile_rivers[tid] as Array).append(s_idx)

	# 8. Populate lightweight 30-City Future Registry with exact world XZ positions!
	_future_cities.clear()
	for cid: String in FUTURE_CITIES_SPEC:
		var sp: Dictionary = FUTURE_CITIES_SPEC[cid]
		var wp := latlon_to_world(float(sp["lat"]), float(sp["lon"]))
		_future_cities[cid] = {
			"id": cid,
			"name": String(sp["name"]),
			"region": String(sp["region"]),
			"lat": float(sp["lat"]),
			"lon": float(sp["lon"]),
			"pos": wp,
			"radius": float(sp["radius"]),
			"tier": String(sp["tier"]),
			"built": false,
		}


static func shoreline() -> PackedVector2Array:
	_ensure_geo()
	return _shoreline


static func india_frontier() -> PackedVector2Array:
	_ensure_geo()
	return _frontier


static func india_polygon() -> PackedVector2Array:
	_ensure_geo()
	return _india_polygon


static func island_polygons() -> Dictionary:
	_ensure_geo()
	return _island_polygons


static func major_river_polylines() -> Dictionary:
	_ensure_geo()
	return _river_polylines


static func get_future_cities() -> Dictionary:
	_ensure_geo()
	return _future_cities


static func is_inside_india(x: float, z: float) -> bool:
	_ensure_geo()
	var p := Vector2(x, z)
	if Geometry2D.is_point_in_polygon(p, _india_polygon):
		return true
	var tid := world_to_cell_id(x, z)
	if tid >= 0 and _island_cell_ids.has(tid):
		for isl_id: String in _island_cell_ids[tid]:
			if Geometry2D.is_point_in_polygon(p, _island_polygons[isl_id]):
				return true
	return false


static func island_info_at(x: float, z: float) -> Dictionary:
	_ensure_geo()
	var tid := world_to_cell_id(x, z)
	if tid < 0 or not _island_cell_ids.has(tid):
		return {}
	var p := Vector2(x, z)
	for isl_id: String in _island_cell_ids[tid]:
		if Geometry2D.is_point_in_polygon(p, _island_polygons[isl_id]):
			return {
				"id": isl_id,
				"name": String(ISLAND_SPECS[isl_id]["name"]),
				"group": String(ISLAND_SPECS[isl_id]["group"]),
				"max_h": float(_island_max_h[isl_id]),
				"center": _island_centers[isl_id],
			}
	return {}


static func _polygon_signed_distance(p: Vector2, poly: PackedVector2Array) -> float:
	var best_sq := COAST_INDEX_BAND * COAST_INDEX_BAND
	var n := poly.size()
	for i in range(n):
		var q := Geometry2D.get_closest_point_to_segment(p, poly[i], poly[(i + 1) % n])
		best_sq = minf(best_sq, p.distance_squared_to(q))
	var d := sqrt(best_sq)
	return d if Geometry2D.is_point_in_polygon(p, poly) else -d


static func ocean_signed_distance(x: float, z: float) -> float:
	# Signed metres within the 280 m coastal band (positive = dry land/island, negative = ocean).
	_ensure_geo()
	var tid := world_to_cell_id(x, z)
	if tid < 0:
		return COAST_INDEX_BAND if z < WORLD_MIN_Z else -COAST_INDEX_BAND

	var p := Vector2(x, z)
	var d_main: float
	if not _coast_segments.has(tid):
		d_main = COAST_INDEX_BAND * _coast_sign[tid]
	else:
		var best_sq := COAST_INDEX_BAND * COAST_INDEX_BAND
		for i: int in _coast_segments[tid]:
			var q := Geometry2D.get_closest_point_to_segment(p, _shoreline[i], _shoreline[i + 1])
			best_sq = minf(best_sq, p.distance_squared_to(q))
		if best_sq >= COAST_INDEX_BAND * COAST_INDEX_BAND:
			d_main = COAST_INDEX_BAND * _coast_sign[tid]
		else:
			var dist := sqrt(best_sq)
			d_main = dist if Geometry2D.is_point_in_polygon(p, _land_polygon) else -dist

	if _island_cell_ids.has(tid):
		for isl_id: String in _island_cell_ids[tid]:
			var d_isl := _polygon_signed_distance(p, _island_polygons[isl_id])
			if d_isl > d_main:
				d_main = d_isl

	return d_main


static func sea_name(x: float, z: float) -> String:
	x = _axis(x,X_OUT,X_IN)
	z = _axis(z,Z_OUT,Z_IN)
	if z >= 7600.0 and x > -4600.0 and x < 3600.0:
		return "Indian Ocean"
	if z >= 8350.0:
		return "Indian Ocean"
	return "Arabian Sea" if x < -2650.0 else "Bay of Bengal"


static func is_in_ocean(x: float, z: float) -> bool:
	return ocean_signed_distance(x, z) < 0.0


# --- Continuous Central River, Major Indian Rivers, Neel Tal Lake & Canals ---

static func _village_river_z(x: float) -> float:
	return -186.0 + 7.0 * sin(x * 0.014) + 3.0 * sin(x * 0.031)


static func river_center(x: float) -> float:
	# Preserved verbatim inside Bihar Village [-800..+800], C1-continuous across +-800!
	# Flows east toward West Bengal / Hooghly estuary and west through Neel Tal Lake / Narmada into Gulf of Khambhat.
	var base := _village_river_z(x)
	if x >= VILLAGE_MIN_X and x <= VILLAGE_MAX_X:
		return base
	if x > VILLAGE_MAX_X:
		var dx := x - VILLAGE_MAX_X
		var bend := 440.0 * smoothstep(0.0, 2600.0, dx) + 210.0 * smoothstep(2600.0, 4200.0, dx)
		var ripple := 52.0 * sin(dx * 0.0019) * smoothstep(0.0, 600.0, dx)
		return base + bend + ripple
	var wdx := VILLAGE_MIN_X - x
	var wbend := 445.0 * smoothstep(0.0, 2350.0, wdx) + 215.0 * smoothstep(2350.0, 4600.0, wdx)
	var wripple := 38.0 * sin(wdx * 0.0021) * smoothstep(0.0, 700.0, wdx)
	return base + wbend + wripple


static func major_river_signed_distance(x: float, z: float) -> float:
	_ensure_geo()
	if is_inside_village(x, z):
		return 260.0
	var tid := world_to_cell_id(x, z)
	if tid < 0 or not _tile_rivers.has(tid):
		return 260.0
	var p := Vector2(x, z)
	var best := 260.0
	for s_idx: int in _tile_rivers[tid]:
		var seg: Array = _river_segments[s_idx]
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var hw: float = float(seg[2])
		var q := Geometry2D.get_closest_point_to_segment(p, a, b)
		var d := p.distance_to(q) - hw
		if d < best:
			best = d
	return best


static func lake_normalized_dist(x: float, z: float) -> float:
	var nx := (x - LAKE_CENTER.x) / LAKE_RX
	var nz := (z - LAKE_CENTER.y) / LAKE_RZ
	var ang := atan2(nz, nx)
	var wobble := 1.0 + 0.08 * sin(ang * 3.0 + 0.7) + 0.05 * cos(ang * 5.0 - 0.4)
	return sqrt(nx * nx + nz * nz) / wobble


static func is_in_lake(x: float, z: float) -> bool:
	return lake_normalized_dist(x, z) < 1.0


static func canal_bank_distance(x: float, z: float) -> float:
	var best := 1e9
	for c: Dictionary in CANALS:
		var x0: float = float(c["x0"])
		var x1: float = float(c["x1"])
		var cz: float = float(c["z"])
		var hw: float = float(c["half_w"])
		var dx := maxf(0.0, maxf(x0 - x, x - x1))
		var dz := maxf(0.0, absf(z - cz) - hw)
		var d := sqrt(dx * dx + dz * dz)
		if d < best:
			best = d
	return best


static func water_signed_distance(x: float, z: float, coast_m := INF) -> float:
	# Negative = inside water body (village/Narmada river, major Indian rivers, Neel Tal Lake,
	# irrigation canals, or surrounding ocean), 0 = shoreline, positive = dry land.
	var oc := ocean_signed_distance(x, z) if coast_m == INF else coast_m
	var d := oc
	# Central village/Narmada/Hooghly river stays active strictly between Gulf of Khambhat and Sundarbans
	if x > -21200.0 and x < 13000.0:
		var d_river := absf(z - river_center(x)) - RIVER_HALF_WIDTH
		d = minf(d, d_river)
	# Major Indian polyline rivers (O(1) cell-indexed!)
	var d_mr := major_river_signed_distance(x, z)
	if d_mr < d:
		d = d_mr
	# Neel Tal Lake
	if absf(x-LAKE_CENTER.x)<1700 and absf(z-LAKE_CENTER.y)<1050:
		var lnd := lake_normalized_dist(x, z)
		var d_lake := (lnd - 1.0) * 260.0
		d = minf(d, d_lake)
	# Eastern Irrigation Canals
	if x > 4300 and x < 9000 and z > 1750 and z < 3100:
		for c: Dictionary in CANALS:
			var x0: float = float(c["x0"])
			var x1: float = float(c["x1"])
			var cz: float = float(c["z"])
			var hw: float = float(c["half_w"])
			if x >= x0 - 20.0 and x <= x1 + 20.0:
				var end_d := maxf(0.0, maxf(x0 - x, x - x1))
				var dc := (absf(z - cz) - hw) if end_d <= 0.0 else sqrt(end_d * end_d + maxf(0.0, absf(z - cz) - hw) * maxf(0.0, absf(z - cz) - hw))
				d = minf(d, dc)
	return d


static func is_in_water_body(x: float, z: float) -> bool:
	return water_signed_distance(x, z) < 0.0


# --- Authentic Regional Indian Biome Classification & Smooth Blending ---

static func dominant_biome(x: float, z: float) -> int:
	if is_inside_village(x, z):
		return BIOME_VILLAGE
	if not island_info_at(x, z).is_empty():
		return BIOME_ISLANDS
	var ll := world_to_latlon(x, z) # Vector2(lat, lon)
	var lat := ll.x
	var lon := ll.y

	# 1. Himalayas & Northern Mountains (Kashmir, Ladakh, Himachal, Uttarakhand, Sikkim, high Arunachal)
	var him_lat := 30.2 - 0.16 * clampf(lon - 77.0, 0.0, 18.0) # arcs slightly south toward Nepal/Bhutan/Arunachal
	if lat >= him_lat or (lon >= 92.0 and lat >= 27.6):
		return BIOME_HIMALAYAS

	# 2. Northeast India (Siliguri Corridor, Assam, Meghalaya, Nagaland, Manipur, Mizoram, Tripura)
	if lon >= 88.2 and lat >= 22.0:
		return BIOME_NORTHEAST_HILLS

	# 3. Rajasthan Thar Desert (Western Rajasthan west of Aravallis)
	if lon <= 75.2 and lat >= 24.5 and lat < 29.8:
		return BIOME_THAR_DESERT

	# 4. Gujarat & Kutch Coastal Plains / Salt Flats
	if lon <= 74.2 and lat >= 20.3 and lat < 24.5:
		return BIOME_GUJARAT_COAST

	# 5. Indo-Gangetic & Punjab Plains (Punjab, Haryana, Delhi, UP, Bihar)
	if lat >= 24.6 and lon >= 74.2 and lon < 88.2:
		return BIOME_NORTH_PLAINS

	# 6. Eastern Plains, Odisha & West Bengal Delta
	if lon >= 84.5 and lat >= 19.2 and lat < 24.6:
		return BIOME_EAST_DELTA

	# 7. Western Ghats, Konkan, Goa & Kerala Coast
	# Runs closely parallel to west coast from Maharashtra (72.8E at 20N) to Kerala (77.0E at 8.5N)
	var ghat_lon := lerpf(73.1, 77.0, clampf((20.3 - lat) / 12.0, 0.0, 1.0))
	if lat < 20.3 and lon <= ghat_lon + 1.35:
		return BIOME_WESTERN_GHATS

	# 8. Central India Highlands (MP, Vindhya/Satpura, Chhattisgarh, Jharkhand, Vidarbha)
	if lat >= 20.0 and lat < 24.6 and lon > 74.2 and lon < 84.5:
		return BIOME_CENTRAL_FOREST

	# 9. Deccan Plateau & South India (Telangana, Andhra, Karnataka, Tamil Nadu, Kanyakumari)
	return BIOME_DECCAN_SOUTH


static func biome_weights(x: float, z: float) -> Vector4:
	# Smooth shader weights packed into vertex COLOR:
	#   x (R) = Himalayas / Alpine Mountain tint
	#   y (G) = Lush Green Plains / Farmland / Northeast / Tropical Kerala tint
	#   z (B) = Warm Arid / Thar Desert / Gujarat / Ochre Deccan tint
	#   w (A) = Deep Woodland / Western Ghats / Central Highland Forest tint
	var ll := world_to_latlon(x, z)
	var lat := ll.x
	var lon := ll.y

	var him_line := 29.6 - 0.14 * clampf(lon - 77.0, 0.0, 18.0)
	var w_him := smoothstep(him_line - 1.4, him_line + 1.8, lat)

	# Thar desert + Gujarat dry western belt
	var w_thar := (1.0 - smoothstep(73.5, 76.5, lon)) * smoothstep(23.5, 25.4, lat) * (1.0 - smoothstep(28.8, 30.6, lat))
	var w_guj := (1.0 - smoothstep(72.6, 75.0, lon)) * smoothstep(20.0, 21.8, lat) * (1.0 - smoothstep(24.0, 25.4, lat))
	var w_deccan_dry := smoothstep(10.0, 16.5, lat) * (1.0 - smoothstep(19.5, 22.0, lat)) * smoothstep(75.5, 77.5, lon) * (1.0 - smoothstep(79.5, 81.2, lon))
	var w_arid := clampf(w_thar + w_guj * 0.72 + w_deccan_dry * 0.42, 0.0, 1.0)

	# Lush green belt: Gangetic plains, East Bengal/Odisha delta, Northeast India, Kerala/Konkan tropical coast
	var w_gangetic := smoothstep(23.6, 25.4, lat) * (1.0 - smoothstep(28.5, 30.8, lat)) * smoothstep(75.0, 78.5, lon) * (1.0 - smoothstep(88.2, 89.5, lon))
	var w_east := smoothstep(84.2, 86.4, lon) * smoothstep(18.8, 21.2, lat) * (1.0 - smoothstep(27.5, 29.5, lat))
	var w_ne := smoothstep(88.0, 90.2, lon) * smoothstep(22.0, 24.5, lat) * (1.0 - smoothstep(28.5, 30.5, lat))
	var ghat_lon := lerpf(73.1, 77.0, clampf((20.3 - lat) / 12.0, 0.0, 1.0))
	var w_kerala := (1.0 - smoothstep(ghat_lon + 0.3, ghat_lon + 1.4, lon)) * (1.0 - smoothstep(15.5, 19.5, lat))
	var w_lush := clampf(maxf(maxf(w_gangetic * 0.85, w_east), maxf(w_ne, w_kerala * 0.90)), 0.0, 1.0)

	# Rocky forested highlands: Western Ghats ridge, Central Satpura/Vindhya, Eastern Ghats
	var w_ghats := (1.0 - smoothstep(0.0, 1.35, absf(lon - (ghat_lon + 0.55)))) * (1.0 - smoothstep(19.5, 21.2, lat))
	var w_central := smoothstep(19.5, 21.4, lat) * (1.0 - smoothstep(23.8, 25.2, lat)) * smoothstep(75.0, 77.0, lon) * (1.0 - smoothstep(83.5, 85.5, lon))
	var w_wood := clampf(maxf(w_ghats, w_central * 0.85) + 0.12, 0.0, 1.0)

	var total := w_him + w_lush + w_arid + w_wood
	if total < 1e-4:
		return Vector4(0.0, 0.5, 0.2, 0.3)
	return Vector4(w_him / total, w_lush / total, w_arid / total, w_wood / total)


static func desert_and_snow_factor(x: float, z: float, elevation: float) -> float:
	# Encoded into terrain UV2.y:
	#   Positive (+0.0 .. +1.0): Thar sand dunes (0..0.75) & Kutch salt-flat whiteness (>0.75..1.0)
	#   Negative (-1.0 .. -0.0): Himalayan alpine snow & glaciers on high peaks
	var ll := world_to_latlon(x, z)
	var lat := ll.x
	var lon := ll.y

	# Snow on northern Himalayas (Kashmir, Ladakh, Himachal, Uttarakhand, Sikkim, Arunachal)
	var him_zone := smoothstep(27.2, 31.2, lat)
	var snow := smoothstep(82.0, 138.0, elevation) * him_zone
	if snow > 0.02:
		return -clampf(snow, 0.0, 1.0)

	# Rann of Kutch salt flats (23.4N..24.5N, 68.5E..71.4E) -> encoded in [+0.76 .. +1.0]
	var kutch := smoothstep(23.1, 23.6, lat) * (1.0 - smoothstep(24.2, 24.8, lat)) * smoothstep(68.2, 69.0, lon) * (1.0 - smoothstep(70.8, 71.8, lon))
	if kutch > 0.15 and elevation < 8.0:
		return lerpf(0.0, 1.0, kutch)

	# Rajasthan Thar Desert sand dunes (24.5N..29.2N, 69.2E..74.8E) -> encoded in [0.0 .. +0.72]
	var thar := smoothstep(24.3, 25.4, lat) * (1.0 - smoothstep(28.4, 29.8, lat)) * (1.0 - smoothstep(73.2, 75.5, lon))
	return clampf(thar * 0.72, 0.0, 0.72)


static func biome_label(biome_id: int) -> String:
	match biome_id:
		BIOME_VILLAGE: return "Bihar Village"
		BIOME_HIMALAYAS: return "Himalayas"
		BIOME_NORTH_PLAINS: return "Indo-Gangetic Plains"
		BIOME_THAR_DESERT: return "Thar Desert"
		BIOME_GUJARAT_COAST: return "Gujarat & Kutch"
		BIOME_CENTRAL_FOREST: return "Central Highlands"
		BIOME_EAST_DELTA: return "Bengal Delta & East Plains"
		BIOME_NORTHEAST_HILLS: return "Northeast Hills"
		BIOME_WESTERN_GHATS: return "Western Ghats & Coast"
		BIOME_DECCAN_SOUTH: return "Deccan & South India"
		BIOME_ISLANDS: return "Indian Islands"
		_: return "India Countryside"


static func area_name_at(pos: Vector3, village_spawn: Vector3 = Vector3(1.0, 0.15, 16.0)) -> String:
	var p2 := Vector2(pos.x, pos.z)
	# 1. Check active playable destinations first
	for lid: String in DESTINATIONS:
		var info: Dictionary = DESTINATIONS[lid]
		if bool(info.get("is_village", false)):
			continue
		var dp: Vector3 = info["pos"]
		if p2.distance_to(Vector2(dp.x, dp.z)) < 160.0:
			return String(info["title"])

	# 2. Check islands
	var isl := island_info_at(pos.x, pos.z)
	if not isl.is_empty():
		return String(isl["name"])

	# 3. Ocean & coastal beaches
	if is_in_ocean(pos.x, pos.z):
		return sea_name(pos.x, pos.z)
	if ocean_signed_distance(pos.x, pos.z) < 120.0:
		var ll := world_to_latlon(pos.x, pos.z)
		if ll.x < 8.7: return "Kanyakumari Coast"
		if ll.y < 73.0 and ll.x > 20.4: return "Gujarat Coast"
		if ll.y < 74.2 and ll.x > 14.8: return "Konkan / Goa Beach"
		if ll.y < 77.2: return "Kerala Malabar Coast"
		if ll.x < 14.5: return "Coromandel Beach"
		if ll.x < 21.3: return "Odisha / Andhra Coast"
		return "Bengal Delta Coast"

	# 4. Neel Tal Lake
	if is_in_lake(pos.x, pos.z):
		return "Neel Tal Lake"

	# 5. Original Bihar Village interior
	if is_inside_village(pos.x, pos.z):
		if absf(pos.z - river_center(pos.x)) < 32.0:
			if absf(pos.x - 140.0) < 6.0: return "East bridge"
			if absf(pos.x + 230.0) < 6.0: return "West bridge"
			return "Riverbank"
		if pos.z < river_center(pos.x): return "Far meadow"
		if pos.y > 9.0: return "Hill road"
		if pos.distance_to(village_spawn) < 70.0: return "Aangan"
		return "Countryside"

	# 6. Bridges outside village
	ensure_roads_built()
	for br: Dictionary in _bridges:
		var bc: Vector2 = br["center"]
		if p2.distance_to(bc) < float(br["length"]) * 0.55:
			return String(br["name"])

	# 7. Reserved future city sites (clearly labeled as Region / Site)
	for cid: String in _future_cities:
		var cinfo: Dictionary = _future_cities[cid]
		if p2.distance_to(cinfo["pos"] as Vector2) < float(cinfo["radius"]) + 85.0:
			return "%s Region" % String(cinfo["name"])

	# 8. Rivers & canals
	if major_river_signed_distance(pos.x, pos.z) < 20.0 or (pos.x > -21200.0 and pos.x < 13000.0 and absf(pos.z - river_center(pos.x)) < 34.0):
		return "River Valley"
	if canal_bank_distance(pos.x, pos.z) < 16.0:
		return "Irrigation Canal"

	return biome_label(dominant_biome(pos.x, pos.z))


# --- Deterministic Global Road Network Sampling & Spatial Tile Index ---

static func ensure_roads_built() -> void:
	if _roads_built:
		return
	_ensure_geo()
	_roads_built = true
	_road_polylines.clear()
	_road_segments.clear()
	_tile_roads.clear()
	_bridges.clear()

	for road_id: String in ROAD_CONTROLS:
		var ctrl: Array = ROAD_CONTROLS[road_id]
		var sampled := _sample_catmull_rom_2d(ctrl, 14.0)
		_road_polylines[road_id] = sampled
	_detect_bridges()
	# Ease each curved approach onto the straight deck before building the shared
	# index. Otherwise a rail can cut across a lane by as much as three metres.
	for br: Dictionary in _bridges:
		var pts: PackedVector2Array = _road_polylines[br.road_id]
		var dir: Vector2 = br.dir
		var half_span: float = 0.5*br.length
		for i in pts.size():
			var rel: Vector2 = pts[i]-br.center
			if rel.length_squared() > (half_span+60.0)*(half_span+60.0): continue
			var d := rel.dot(dir)
			pts[i] = pts[i].lerp(br.center + dir*d,1.0-smoothstep(half_span+5.0,half_span+46.0,absf(d)))
	for road_id: String in _road_polylines:
		var sampled: PackedVector2Array = _road_polylines[road_id]
		var half_w := 3.8 if road_id.ends_with("_highway") else 3.0
		for i in range(sampled.size() - 1):
			var a := sampled[i]
			var b := sampled[i + 1]
			var seg_idx := _road_segments.size()
			_road_segments.append([a, b, road_id, half_w, i])
			_index_segment_into_tiles(seg_idx, a, b, 60.0)

static func _sample_catmull_rom_2d(ctrl: Array, step_m: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := ctrl.size()
	if n < 2:
		return out
	var closed := (ctrl[0] as Vector2).distance_to(ctrl[n - 1] as Vector2) < 1.0
	for i in range(n - 1):
		var p0: Vector2 = ctrl[(i - 1 + n - 1) % (n - 1)] if closed else ctrl[maxi(0, i - 1)]
		var p1: Vector2 = ctrl[i]
		var p2: Vector2 = ctrl[i + 1]
		var p3: Vector2 = ctrl[(i + 2) % (n - 1)] if closed else ctrl[mini(n - 1, i + 2)]
		var seg_len := p1.distance_to(p2)
		var tangent_bound := maxf((p2-p0).length(),(p3-p1).length())*0.5
		var steps := maxi(2, ceili(maxf(seg_len,tangent_bound*0.60) / step_m))
		for s in range(steps):
			var t := float(s) / float(steps)
			var t2 := t * t
			var t3 := t2 * t
			var pt := 0.5 * (
				2.0 * p1
				+ (-p0 + p2) * t
				+ (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
				+ (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3
			)
			out.append(pt)
	out.append(ctrl[n - 1])
	return out


static func _index_segment_into_tiles(seg_idx: int, a: Vector2, b: Vector2, pad: float) -> void:
	var min_x := clampf(minf(a.x, b.x) - pad, WORLD_MIN_X, WORLD_MAX_X)
	var max_x := clampf(maxf(a.x, b.x) + pad, WORLD_MIN_X, WORLD_MAX_X)
	var min_z := clampf(minf(a.y, b.y) - pad, WORLD_MIN_Z, WORLD_MAX_Z)
	var max_z := clampf(maxf(a.y, b.y) + pad, WORLD_MIN_Z, WORLD_MAX_Z)
	var c0 := world_to_cell(min_x, min_z)
	var c1 := world_to_cell(max_x, max_z)
	if c0 == INVALID_CELL or c1 == INVALID_CELL:
		return
	for cz in range(c0.y, c1.y + 1):
		for cx in range(c0.x, c1.x + 1):
			var tid := cz * GRID_COLS + cx
			if not _tile_roads.has(tid):
				_tile_roads[tid] = []
			(_tile_roads[tid] as Array).append(seg_idx)


static func _detect_bridges() -> void:
	var bridge_idx := 0
	for road_id: String in _road_polylines:
		var pts: PackedVector2Array = _road_polylines[road_id]
		var in_water := false
		var enter_pt := Vector2.ZERO
		for i in range(pts.size()):
			var p := pts[i]
			if is_inside_village(p.x, p.y):
				in_water = false
				continue
			var wet := water_signed_distance(p.x, p.y) < 3.5
			if wet and not in_water:
				in_water = true
				enter_pt = pts[maxi(0, i - 1)]
			elif not wet and in_water:
				in_water = false
				var exit_pt := p
				var span := enter_pt.distance_to(exit_pt)
				if span >= 12.0:
					bridge_idx += 1
					var center := (enter_pt + exit_pt) * 0.5
					var dir := (exit_pt - enter_pt).normalized()
					var bname := "River Bridge"
					if center.x > 1400.0 and center.y > 450.0 and center.y < 1020.0:
						bname = "Canal Bridge"
					elif center.y < -1200.0 and center.x < 10500.0:
						bname = "Ganga Bridge"
					elif center.x > 10500.0:
						bname = "Brahmaputra Bridge"
					elif center.x > 3500.0:
						bname = "River Bridge"
					elif center.y > 5500.0:
						bname = "Kaveri Bridge"
					elif center.y > 2200.0:
						bname = "Godavari Bridge"
					elif center.x < -1000.0:
						bname = "Narmada Valley Bridge"
					_bridges.append({
						"id": "bridge_%d" % bridge_idx,
						"name": bname,
						"road_id": road_id,
						"center": center,
						"dir": dir,
						"length": maxf(span + 12.0, 30.0),
						"half_width": 4.2,
						"deck_y": 3.4 if span > 35.0 else 2.4,
					})


static func get_road_polylines() -> Dictionary:
	ensure_roads_built()
	return _road_polylines


static func get_total_road_length_km() -> float:
	ensure_roads_built()
	var total_m := 0.0
	for rid: String in _road_polylines:
		var pts: PackedVector2Array = _road_polylines[rid]
		for i in range(pts.size() - 1):
			total_m += pts[i].distance_to(pts[i + 1])
	return total_m / 1000.0


static func get_bridges() -> Array[Dictionary]:
	ensure_roads_built()
	return _bridges


static func get_tile_road_segment_ids(tile_id: int) -> Array:
	ensure_roads_built()
	if _tile_roads.has(tile_id):
		return _tile_roads[tile_id]
	return []


static func get_road_segment(seg_idx: int) -> Array:
	ensure_roads_built()
	return _road_segments[seg_idx]


static func distance_to_road(x: float, z: float) -> float:
	return nearest_road(x,z).x


# Distance, segment index and interpolation along segment. Also used for terrain grading.
static func nearest_road(x: float, z: float) -> Vector3:
	ensure_roads_built()
	var cell := world_to_cell(x, z)
	if cell == INVALID_CELL:
		return Vector3(999,-1,0)
	var tid := cell.y * GRID_COLS + cell.x
	if not _tile_roads.has(tid):
		return Vector3(999,-1,0)
	var p := Vector2(x, z)
	var best_sq := 999.0 * 999.0
	var nearest := -1
	var along := 0.0
	var seg_ids: Array = _tile_roads[tid]
	for idx: int in seg_ids:
		var seg: Array = _road_segments[idx]
		var a: Vector2 = seg[0]
		var b: Vector2 = seg[1]
		var ab := b - a
		var len_sq := ab.length_squared()
		var t := clampf((p - a).dot(ab) / maxf(len_sq, 1e-4), 0.0, 1.0)
		var d_sq := p.distance_squared_to(a + ab * t)
		if d_sq < best_sq:
			best_sq = d_sq
			nearest = idx
			along = t
	return Vector3(sqrt(best_sq),nearest,along)


static func nearest_bridge_info(x: float, z: float) -> Dictionary:
	ensure_roads_built()
	var p := Vector2(x, z)
	for br: Dictionary in _bridges:
		var c: Vector2 = br["center"]
		var d: Vector2 = br["dir"]
		var half_len := float(br["length"]) * 0.5
		var rel := p - c
		var along := rel.dot(d)
		var perp := absf(rel.x * -d.y + rel.y * d.x)
		if absf(along) <= half_len + 26.0 and perp <= float(br["half_width"]) + 6.0:
			return {
				"bridge": br,
				"along": along,
				"perp": perp,
				"half_len": half_len,
			}
	return {}
