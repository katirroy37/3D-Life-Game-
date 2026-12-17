# River and bridge extension

Open `VillageEnvironment.tscn`, or run the project's main scene.

The original east road now descends around the mountain to a 62 m bridge over a
49 m wide river. One continuous road crosses the far-bank grassland and returns over a second western bridge. The map is 1600 by 1400 metres (x: -800..800, z: -830..570, 2.5 m terrain grid).
The western approach joins the original west road endpoint, completing a single circuit through the homes.
The generator also builds `RiversideHouse` (with collision), the red-roofed house beside the far-bank loop road at roughly (26, 1, -341).

Controls: WASD to walk, Shift to run, V for the river overview, M for the whole
map, B to start on the bridge, R to return home, and F to switch back to walking.

`extend_river.gd` rebuilds the extension from `source/VillageBeforeRiver.tscn`
and overwrites `VillageEnvironment.tscn` plus generated assets in `assets/river`.
Keep a copy of any later manual scene changes before rebuilding.

With Godot on PATH, run from the project directory:

```powershell
godot --headless --path . --script res://environment/extend_river.gd
godot --headless --path . --script res://environment/verify_river.gd
godot --headless --path . --script res://environment/verify_environment.gd
```

Verification covers road support and slopes, walking across the bridge and back
uphill, bridge side barriers, and the existing home, courtyard and terrace access.

## Road repair pass

The first generated route had several ugly spots, all fixed in `extend_river.gd`:

- **East mountain descent**: the old hairpin pinched to R = 1.6 m at (184, -146)
  so the two legs were only ~7–10 m apart and the shoulder ribbons overlapped the
  asphalt (black z-fighting blotches, broken centre dashes), and the bridge entry
  kinked at R = 6.1 m. It is now an explicit arc chain (`east_approach()`): a 45 m
  radius entry arc from the old road end (136.985, -97.03) heading -23.95° (the
  old road's exact end direction), a 46 m straight, a ~16.2 m-radius U-turn, a
  west straight and a 16 m quarter arc that joins x = 140 exactly south-bound at
  the bridge approach. Minimum radius 16 m, legs ~32 m apart, grade starts at
  18 % and eases to the constant 14 % within 28 m, 3.2 m at the deck.
- **Ridge junction (after the pond, where the old road climbs the mountain)**: the
  old mesh's last 16 m dove at ~40 % and met the flat new road as a dark ramp/wall
  with a different colour and a floating slab. `reprofile_ridge_ramp()` re-grades
  the old ramp mesh (surfaces 0 + 1, and its collider -> `assets/river/OldMountainRoad*.res`)
  with a Hermite profile that keeps the crest tangent and arrives at the junction at
  27.4 m with the new road's 18 % start grade (max ~32 % mid-ramp). Only the
  vertical shift is applied so the shoulder apron stays below the asphalt. Feeder
  samples let `fit_road()` shape the terrain under the old ramp too. The old
  street, the old mountain road and the new road now share one dark asphalt
  (`454943`) and sandy shoulder material, so there is no colour/width seam at
  either end junction.
- **West bridge kinks**: the old `x = -230` snap cut the Catmull-Rom overshoot at
  the snap-zone boundary and produced R = 2.1 m / 3.6 m S-wiggles. The snap is gone;
  the west approach now uses collinear controls along x = -230 across the whole
  bridge deck and exits straight over the deck.
- **Embankments**: `fit_road()` blends terrain to the road over a slope-shaped
  skirt (`outer = 4.5 + clamp(|road_y - y| * 2.2, 5.5, 42)`) instead of a fixed
  10 m, so tall fills/cuts get a broad ramp instead of a cliff/mesa edge.
  `in_road_zone` widened to x < 265 to cover the new east loop.
- Placeholder grass blades and far-bank oaks now sit on `terrain_mesh_y()` so
  they follow the reshaped embankments, and oaks keep 11 m from the centreline.

Before/after screenshots: `assets/river/road_check/before` and
`assets/river/road_check/after` (`n01`–`n13`: east junction, U-turn, bridge
approach, west bridge exit/approach, west junction, aerials), plus
`assets/river/road_check/junction_before` (`c`/`d` shots) and `junction_after`
(`e01`–`e14`: ridge junction top/side/close, ramp views, pond, climb from the
village, bridge view from the old ramp, west junction, village street).

## Grass layer (10 types)

`GrassLayer` (child of the scene root) holds 338 `MultiMeshInstance3D` chunks
(220 m cells, shadows off, visibility fade per type 430–850 m). Each chunk uses
exactly one of the 10 GLB meshes in `assets/grass/` — one grass type per file,
all materials double-sided. `extend_river.gd` builds this layer in
`build_grass_layer()` / `commit_grass()` (plus `build_village_layer()` for the
original village area); the scatter is deterministic (`rng.seed = 1756`).

| GLB | Short key | Instances | Where it is placed |
|---|---|---|---|
| `lawn_grass.glb` | `lawn` | 1105 | RiversideHouse yard slab (250) + cottage ring around the slab + original village home/street area + loop-road verge + far bank / south plain |
| `clover_patch.glb` | `clover` | 978 | RiversideHouse yard slab (66) + ring around the slab + original village home/street area + loop-road verge + far bank / south plain |
| `wildflower_grass.glb` | `wildflower` | 1365 | Yard slab (26) + ring around the slab + village home/street area + loop-road verge + far bank / south plain |
| `meadow_grass.glb` | `meadow` | 3292 | Ring around the house, village home/street area, loop-road fringe/drift, far-bank and south-plain drifts |
| `dry_golden_grass.glb` | `dry` | 1083 | South plain dry drifts (heavier) + far bank + road verge + a few village accents |
| `tall_wild_grass.glb` | `tall` | 1413 | Roadside verge/drift, village area, far bank and south-plain drifts |
| `fern_grass.glb` | `fern` | 463 | House ring, village area, loop-road drift, far-bank/south shade drifts |
| `pampas_grass.glb` | `pampas` | 133 | 13 around the RiversideHouse yard, every ~24 m along the far-bank loop road (alternating sides) + verge/plain accents |
| `paddy_grass.glb` | `paddy` | 1440 | Planted rows in the 58 x 36 m field x -72..-14, z -292..-256 inside the loop road (no oaks / scatter / placeholder blades inside) |
| `river_reeds.glb` | `reeds` | 545 | Both river banks 28.1–31.2 m from the river centreline (skips bridge zones and roads) |

Total 11,817 instances, ~5.50 M triangles. Zones added for the "ghar ke area /
road ke dono side" pass:

- **RiversideHouse ring** (`ring_grass()`): small lawn/meadow/clover/wildflower
  clumps on the terrain just outside the 13 x 12 m yard slab, plus ferns, tall
  wild grass, dry golden and pampas accents. The slab itself has 250 lawn, 66
  clover and 26 wildflower; nothing sits on the house, path or bushes.
- **Original village home / street** (`build_village_layer()`): 2,281 instances in
  the village area — a nearly continuous fringe of small grass/flowers on BOTH
  sides of the village street right beside the sandy shoulder, an outer drift
  with taller accents, dense scatter around the courtyard/street block and a
  lighter filler over the wider village (neighbour plots, pond banks, hillside).
- **Loop-road verge**: fringe + outer drift on both sides of the whole generated
  route (926 instances within 5.0–6.2 m of the centreline; 468 left / 458 right),
  skipping bridges and the river corridor.
- **Village built-surface mask** (`build_village_built_mask()`): the generated
  terrain is almost coplanar with the old village road mesh, so raycasts cannot
  tell street from ground. `RoadAndParking` (surfaces 0–4) and `RoadDetails`
  (stone/timber/concrete surfaces 0–2) are rasterised into a 0.5 m mask
  (`on_village_built()`); grass is rejected inside it and `build_village_roadside()`
  uses its 1 m dilated distance field to hug the street edges.

All terrain-placed grass sits on the rendered terrain surface (`terrain_mesh_y()`,
same 2.5 m grid + diagonal split as `ExtendedLandscape`) sunk 3 cm (reeds 4 cm);
village-layer grass uses a physics raycast and only accepts
`ExtendedLandscapeCollider` hits; yard grass sits on the yard slab. Yard grass has
no collider on the slab, so props use `HOUSE_POS.y + 0.05` as the yard top.

Source blend (not inside the project, Godot would try to import it):
`C:/3d game/source_assets/grass_assets.blend`; in-game screenshots:
`assets/grass/ingame/` (`08`–`12` cover the village street, village overview,
spawn view and the RiversideHouse ring).

```powershell
godot --headless --path . --script res://environment/verify_grass_assets.gd
godot --headless --path . --script res://environment/verify_grass_placement.gd
```

`verify_grass_assets.gd` checks each GLB (node name, origin at ground, height,
surface count, double-sided materials). `verify_grass_placement.gd` checks the
scene layer (each chunk uses its own GLB mesh, all 11,817 instances grounded
by raycast, zone rules for reeds/paddy/yard/road, both-side verge counts, and
that nothing sits on the village built-surface mask). Note: headless Godot uses a
dummy renderer where `MultiMesh.set_instance_transform()` is a no-op, so the
generator writes `mm.buffer` directly and the verifier decodes that buffer.

Open item: the earlier 1-triangle placeholder blades (`FarBankMeadowGrass` /
`MeadowGrass`) still cover the far bank, south plain and original village area;
they are skipped inside the paddy field only. They are the dark spikes visible in
close-ups and can be removed or lightened later if a cleaner look is wanted.
