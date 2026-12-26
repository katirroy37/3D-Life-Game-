# Changelog

All notable changes to **3D Life City** are documented in this file.
This project follows [Semantic Versioning](https://semver.org/).

## [1.4.0] - 2026-12-26

### Added
- **50 km × 50 km (2,500 km²) Realistic India Open World** (`world_10km_config.gd`, `world_10km_generator.gd`, `world_10km_streamer.gd`) built on a `200 × 200` (40,000-cell) streaming grid with seamless 0.000 m seam stitching around the original Bihar Village.
- **Game-Built Satellite Terrain India Map** (`environment/india_relief_map.png`, `1024 × 1024` RGB8, dark game UI): Baked reproducibly via `tools/bake_india_relief.gd` from the game's 3D India topography using true undistorted Survey of India proportions — featuring jagged Himalayan snow peaks, organic Thar Desert dunes, Rann of Kutch salt flats, Western Ghats, Deccan Plateau, Northeast hills, Andaman & Nicobar, Lakshadweep coral halos, and deep ocean bathymetry, with a dark-UI vector fallback when Satellite is toggled off.
- **Interactive Atlas Toolbar & Layer Controls** (`ui/india_map_atlas_ui.gd`, `ui/village_map_view.gd`): toggleable Satellite, States, Biomes, Frontier, Roads, Bridges, Rivers, Cities, Outposts, Pins, Labels, Grid, Coordinate Readout, Search Directory, Copy Vec3, and Multi-point Distance Measure mode.
- **Sagar Dynamic Ocean Simulation** (`environment/ocean/`): Arabian Sea, Bay of Bengal, and Indian Ocean with synchronized CPU/GPU waves, shore surf, beach caustics, and positional breaker audio.
- **Coral Boat Fleet** (`added/boat_fleet.gd`, `added/boat_logic.gd`, `ui/boat_hud.gd`): 7 playable boats placed across Bihar River, Neel Tal Lake, Goa Arabian Sea, Kanyakumari Indian Ocean, Andaman Bay of Bengal, and Lakshadweep lagoon.
- **Kestrel 04 Transforming Vehicle** (`added/kestrel_logic.gd`, `ui/kestrel_hud.gd`): 4-in-1 Car / Bike / Helicopter / Boat with rotor audio and smooth morphing.
- **Regional Indian Flora & Rivers**: 13 authentic regional Indian tree species (strictly zero Oak Trees), 5 major rivers (Ganga, Brahmaputra, Godavari, Kaveri, Kerala Backwaters), **273.5 km** connected National Highway network, and **18** auto-detected concrete bridges.
- **Desh Nav-Radar Mini-Map & 360° Compass HUD** (`ui/mini_map_hud.gd`, `ui/nav_compass_hud.gd`) with draggable layout, smart auto-zoom, waypoint beacon, and live Indian state banner (`ui/india_regions.gd`, `environment/india_states.res`).
- **Modular Architecture & Persistence**: `core/`, `platform/`, `state/`, `app/`, `features/`, `content/`, `world/`, `tools/`, `WorldState` v2 atomic `SaveStore` with `.bak` recovery, `ControlSession` ownership handoff, and `tools/validate_content.gd`.
- **30 Reserved Future City Sites** flattened and connected to national highways.
- **Full Open-Source Release Suite**: MIT `LICENSE`, `README.md`, `ROADMAP.md`, `CONTRIBUTING.md`, `CODE_OF_CONDUCT.md`, `SECURITY.md`, `THIRD_PARTY_LICENSES.md`, `.github/` templates, and 6 high-resolution showcase screenshots in `docs/screenshots/`.

### Changed
- Default map view switched to Satellite-Physical Relief mode with translucent crisp state borders and lat/lon graticule labels.
- Updated `HomeScreen` badge to `"India Open World"` and map titles to reflect the `50 km × 50 km (2,500 km²)` realistic India world.
- Expanded `export_presets.cfg` (Android, Windows Desktop, Web) to include `india_relief_map.png` and all open-world modules.

### Removed
- Removed unused empty scene `node_3d.tscn`.

## [1.2.0] - 2026-12
- Added **Indian Tractor** and attachable **Rotavator** with tilling and crop-cutting mechanics.
- Added car door animations, realistic river water shader, faster Android boot, and mobile audio & 42–60 FPS optimizations.

## [1.1.0] - 2026-12
- Added **Apache RTR 160** Bike Cockpit HUD, switchgear (headlight, horn, parking stand), and 120 km/h Sport mode.

## [1.0.0] - 2026-12
- Initial open-world Godot 4.8 release featuring the Bihar Village hub, groundcover, character animations, horizontal Home Screen UI, biking/swimming, far shadows, and map boundary clamping.
