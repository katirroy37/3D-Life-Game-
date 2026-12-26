# 3D Life City | Modular open world

Godot 4.8 · Android first · Windows and Web fallback

## Working slice

HomeScreen → VillageEnvironment → explore.gd → added/boat_fleet.gd
    → world/india/placements/boats.gd → content/vehicles/boats/coral/coral.tres
    → features/vehicles/boats/boat_factory.gd → existing BoatLogic + ModelPivot + BoatCollision

A model type has one permanent content ID (boat.coral). Each parked boat has its own permanent placement ID (CoralBoat_AanganEast etc.). Keep both stable across visual upgrades. All seven placements share the definition. Each instance gets its own nodes and collider. Treat definitions as immutable during play.

## Folder ownership

| Folder | Responsibility | Status |
|---|---|---|
| `core/content` | Shared model scene, orientation, offset, scale, mobile shadow policy + lightweight `ContentCatalog` | **Live** |
| `core/identity` | Pure stable `EntityId` validation, legacy rename table & prohibited-asset check (zero Oak) | **Live** |
| `platform/profiles` | Single effective `DeviceProfile` separating visual presets from shared obstacle collision invariants | **Live** |
| `state/world_state` | Permanent `WorldState` (`schema_version = 2`) with cell spatial index (zero duplicate copies) | **Live** |
| `state/saves` | Atomic `SaveStore` (temp write, JSON validation, `.bak` recovery, legacy v1 `.cfg` migration) | **Live** |
| `app/session` | `ControlSession` single owner for active player/vehicle handoff & `control_changed` signals | **Live** |
| `features/vehicles/boats` | Boat dimensions, `Anchors` offsets, validation & assembly | **Live** |
| `features/vehicles/cars` | Car dimensions, `Anchors` (`DriverSeat`, `PassengerSeat`, `ExitLeft/Right`, `WheelFL..RR`) & factory | **Live** |
| `features/vehicles/kestrel` | Kestrel 04 definition, `Anchors` & factory | **Live** |
| `content/vehicles/{boats,cars,kestrel}` | Reusable `.tres` definitions (`boat.coral`, `car.silver_vanta`, `car.blue_ev`, `vehicle.kestrel04`) | **Live** |
| `world/india/placements` | Authored placement tables (`boats.gd`, `cars.gd`, `kestrel.gd`) | **Live** |
| `tools` | `validate_content.gd` (catalog, specs, anchors, placements uniqueness & zero-Oak audit) | **Live** |
| `environment` | Terrain config, generation (collision parity), sector selection & streaming lifecycle | **Live** |
| `environment/ocean` | Sagar clock, wave sampling, coastal mesh refinement, wave shader include, packed surf texture and 3D breaker loop | **Live** |
| `added`, `player`, `controls`, `ui`, `sound` | Existing gameplay, controls & presentation (signal-driven BGM ducking wired) | **Live** |
| `tests` | `architecture_test`, `content_swap_test`, `boat_test`, `kestrel_test`, `world_10km_test`, `world_logic_test`, `travel_test` | **Live** |
| `app/boot`, `features/{farming,education,careers}`, `world/india/regions` | Boot/menu session orchestration & future life systems | Planned |

Core cannot depend on a region, UI or vehicle. Features accept definitions and emit signals. World placements choose content. The session connects systems. Keep existing paths until each caller and export preset has migrated.

## Ocean

`explore.gd` owns one Sagar node per world. It drives the shared near-sand and ocean materials, swimmer, orbit camera, foot spray and Coral boats. The world generator refines only the LOD0 surf band on workers. Its UV.x is positive offshore, the opposite sign from the terrain's UV2.x. Keep the CPU wave profile and shader include synchronized. Change wind and cloud cover through `ocean.set_weather(wind_scale, cloud_cover)`. Daylight tint uses the device clock and affects the ocean only.

Run `godot --headless --path . --script res://tests/sagar_test.gd` for the Goa walk, swim and return path. Rebuild the two packed resources only when changing `tools/bake_sagar.gd`. Keep their paths and the shader include in all three selected-resource presets.

## Artist workflow

1. For a visual upgrade, import the new GLB alongside coral.tres. Keep Blender sources outside the runtime project. Open coral.tres in Inspector and assign Scene. Match +Z bow using Yaw Degrees, Offset and Uniform Scale. These affect visuals only.
2. Check the hull and steering position. Hull Size and Hull Center use metres in boat space. Seat and driving behaviour still live in added/boat_logic.gd. A different seating layout needs a seat adjustment there.
3. For another boat type, duplicate the resource into its own folder, set a unique content_id and assign a different scene. Preload it in world/india/placements/boats.gd and use it in a row with a new unique id. Reuse an existing row to change only that instance.
4. Include new resources and scripts in each selected-resources preset. Verify the exported remaps and imported meshes. Remove old export entries only after checking other references. Keep original art available for rollback.
5. Run content_swap_test, boat_test, travel_test and world_logic_test with Godot --headless --path . --script res://tests/<name>.gd. Inspect alignment and controls on device.

## Next migrations in order

1. Move car visuals behind the same model contract. Keep wheel sockets, suspension and physics in a car-specific assembly. Test boarding and exit before moving tractors or bikes. Use a shared driver session for input, HUD and camera ownership. A failed board restores the previous owner.
2. Split explore.gd by responsibility. Session owns transitions. HUD listens to vehicle state and sends actions. Vehicle physics never searches the UI tree. Keep the existing scene root as a compatibility adapter.
3. Keep the current native selector and GDScript fallback. For large regions store light ID-to-path manifests per cell. Preload only small always-resident sets like this fleet. Request distant resources asynchronously, discard stale completions by cell generation number, mount on main thread and release references on retirement. Batch vegetation by sector and species with MultiMesh.
4. Save schema version, world seed, placement ID, content ID and changed state only. Resolve renamed IDs through migration tables. Keep missing entries recoverable. Never serialize GLB filenames as identity.
5. For each migration compare matched phone runs per AGENTS.md. Track p95 frame time, FPS, memory, triangles and draw calls. Check rapid travel, teleport and return. Roll back a visual by restoring the previous Scene and transform. For the complete boat change restore the original fleet script first, then remove only the new preset entries and modules.
