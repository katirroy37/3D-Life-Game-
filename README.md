<div align="center">

# 3D Life City — India Open World

**An open-source 50 km × 50 km (2,500 km²) realistic India-inspired 3D open-world life simulator built with Godot 4.8, Jolt Physics, and C++ GDExtension — for both Android & Desktop.**

[![License: MIT](https://img.shields.io/badge/License-MIT-82f3ce.svg)](LICENSE)
[![Engine: Godot 4.8](https://img.shields.io/badge/Godot-4.8-478cbf.svg?logo=godotengine&logoColor=white)](https://godotengine.org)
[![Physics: Jolt](https://img.shields.io/badge/Physics-Jolt-orange.svg)](https://github.com/jrouwe/JoltPhysics)
[![Platforms: Android & Desktop](https://img.shields.io/badge/Platforms-Android%20%7C%20Windows%20%7C%20Linux%20%7C%20Web-2ec4b6.svg)](#-cross-platform-support-android--desktop)
[![Release](https://img.shields.io/github/v/release/katirroy37/3D-Life-Game-?label=Release&color=fbbf24)](https://github.com/katirroy37/3D-Life-Game-/releases)

[Download Android APK](#-download-android-apk) · [Screenshots](#-screenshots) · [India Map](#-realistic-50-km--50-km-india-open-world) · [Roadmap](ROADMAP.md) · [Contributing](CONTRIBUTING.md)

<br />

<img src="docs/screenshots/01_india_realistic_map.png" alt="Game-Built 50x50 km Realistic India Satellite Terrain Map" width="900" />

</div>

---

## 📱 Cross-Platform Support (Android & Desktop)

**3D Life City** is engineered from day one to run smoothly on **both Android phones and Desktop PCs** from the exact same Godot 4.8 codebase:

| Platform | Status | Renderer & Physics | Controls | Notes |
| --- | --- | --- | --- | --- |
| **Android** (`arm64-v8a`) | ✅ Supported (Primary) | GL Compatibility + Jolt Physics | Full Touch HUD, Steer Stick / Arrows, Drag Radar | Mobile-first `Low-End Mobile` preset (MSAA off, 1024px shadow atlas, native `lifecity_core` ARM64 `.so`, offline zero-permission APK) |
| **Windows Desktop** (`x86_64`) | ✅ Supported | GL Compatibility + Jolt Physics | Keyboard + Mouse + Optional Touch Preview | `Balanced` / `High` presets (2× MSAA, 2048px shadows, 140 m shadow distance, native `lifecity_core` Windows `.dll`) |
| **Linux Desktop** | ✅ Source Run | GL Compatibility + Jolt Physics | Keyboard + Mouse | Automatic GDScript streaming fallback when `.so` isn't compiled |
| **Web (HTML5)** | 🧪 Fallback Preset | GL Compatibility | Keyboard + Mouse / Touch | Export preset included in `export_presets.cfg` |

---

## 📦 Download Android APK

Get the pre-built Android APK directly from **GitHub Releases**:

- **Latest Releases Page:** https://github.com/katirroy37/3D-Life-Game-/releases
- **Direct v1.4.0 Release:** https://github.com/katirroy37/3D-Life-Game-/releases/tag/v1.4.0
- **Asset filename:** `LifeCity-v1.4.0-android-arm64.apk`
- **Requirements:** Android 8.0+ (`arm64-v8a`), ~120 MB free storage, **zero internet or dangerous permissions required** (100% offline!).

> [!TIP]
> On Android, if you haven't installed APKs outside the Play Store before, allow **"Install unknown apps"** for your browser or file manager when prompted.
> Desktop users can clone the repo and run directly in **Godot 4.8** or export `builds/Desktop/LifeCity.exe` using the included `Windows Desktop` preset.

---

## 🗺️ Realistic 50 km × 50 km India Open World

The entire map (`[-25,000..+25,000]` m × `[-25,000..+25,000]` m = **2,500 km²**, divided into **40,000** logical 250 m tiles) is driven by a single shared geography config (`environment/world_10km_config.gd`) so the **2D interactive atlas** and the **3D playable terrain** match 1:1:

- **Game-Built Satellite Terrain India Map (Default Dark Game UI):** Reproducibly baked `1024 × 1024` RGB8 relief atlas (`environment/india_relief_map.png` via `tools/bake_india_relief.gd`) from the game's 3D India topography using true undistorted Survey of India proportions — featuring jagged Himalayan snow peaks, organic Thar Desert sand dunes, Rann of Kutch salt flats, Western Ghats escarpments, Deccan Plateau, Northeast rainforest hills, coastal coral reefs, and deep ocean bathymetry.
- **Toggleable Atlas Layers:** Switch instantly between **Satellite Terrain** and dark-UI **Vector Mode**, plus `States` (`india_states.res`), `Biomes`, `Frontier`, `Roads`, `Bridges`, `Rivers`, `Cities`, `Outposts`, `Pins`, `Labels`, `Grid` (with °N / °E graticule), live **X/Z + Lat/Lon readout**, searchable **Directory**, **Copy Vec3**, and multi-point **Measure** tool.
- **11 Distinct Indian Biomes:** Bihar Village Hub (original authored courtyard & farmlands), Himalayas, Indo-Gangetic Plains, Thar Desert, Gujarat & Kutch, Central Highlands, Bengal Delta & East Plains, Northeast Hills, Western Ghats & Coast, Deccan & South India, and Offshore Indian Islands.
- **13 Authentic Regional Indian Tree Species (Strict Zero-Oak Policy):** Mango, Neem, Palm, Bamboo, Banyan, Pine, Deodar, Acacia, Date Palm, Banana, Teak, Peepal, and Casuarina — enforced automatically by `tools/validate_content.gd`.
- **Connected Highways & Bridges:** **273.5 km** of continuous National Highways linked seamlessly to the Bihar Village roads, **18** auto-detected concrete river & canal bridges, **16** playable destinations, **4** secondary outposts, and **30** reserved flat city pads (Delhi, Mumbai, Kolkata, Chennai, Bengaluru, Hyderabad, Patna, Lucknow, Jaipur, Ahmedabad, Pune, Varanasi, Srinagar, Leh, Goa, Kochi, Guwahati, and more).
- **Dynamic Sagar Ocean & Major Rivers:** Arabian Sea, Bay of Bengal, and Indian Ocean with synchronized CPU/GPU waves, shore surf, beach caustics, and positional breaker audio — plus Ganga, Brahmaputra, Godavari, Kaveri, Kerala Backwaters, central Bihar river, Neel Tal Lake, and irrigation canals.
- **Offshore Playable Archipelagos:** **Andaman & Nicobar Islands** (Port Blair, Indira Point) and **Lakshadweep Islands** (Kavaratti, Agatti, Andrott, Minicoy).

---

## 📸 Screenshots

| Home Screen Showcase (3D Bihar Village) | Village Courtyard, Vehicles & Desh Nav-Radar HUD |
| :---: | :---: |
| ![Home Screen Showcase](docs/screenshots/02_home_screen_showcase.png) | ![Bihar Village Vehicles](docs/screenshots/03_bihar_village_vehicles.png) |
| **Kashmir Valley & Snow-Capped Himalayas** | **Thar Desert — Rajasthan Golden Dunes** |
| ![Kashmir Valley Himalayas](docs/screenshots/04_himalayas_kashmir.png) | ![Thar Desert Rajasthan](docs/screenshots/05_thar_desert_rajasthan.png) |
| **Goa Beach & Sagar Dynamic Arabian Sea** | **Game-Built 50×50 km India Satellite Terrain Map** |
| ![Goa Coast Sagar Ocean](docs/screenshots/06_goa_coast_sagar_ocean.png) | ![India Satellite Terrain Map](docs/screenshots/01_india_realistic_map.png) |

---

## 🚗 Vehicles & Gameplay Features

- **Apache RTR 160 Motorcycle:** Full cockpit HUD, customizable size/opacity/steering mode, switchgear (headlight, horn, parking stand), braking, reverse, and **120 km/h Sport mode**.
- **Cars (Silver VANTA E01 & Blue EV):** Door animations, headlights, horn, smooth steering, and highway cruising across India.
- **Indian Tractor + Attachable Rotavator:** Diesel audio, hitching, real-time field tilling, and crop cutting.
- **Coral Boat Fleet (7 Playable Boats):** Wave-synced buoyancy & wake audio across Bihar River, Neel Tal Lake, Goa Arabian Sea, Kanyakumari Indian Ocean, Andaman Bay of Bengal, and Lakshadweep lagoon.
- **Kestrel 04 Transforming Vehicle:** 4-in-1 **Car / Bike / Helicopter / Boat** with animated morphing, rotor loop, takeoff, flying, landing, and cruising.
- **Character Actions & Emotes:** Walk, sprint, jump, river/ocean swimming with wave camera safety, sit/stand, Samba & YMCA dances.
- **Desh Nav-Radar & 360° Compass HUD:** Draggable mini-map radar (circle/square, heading-up/north-up, smart auto-zoom for Walk/Drive/Fly, glowing waypoint beacon) + live Indian state crossing banner.
- **Persistent Saves (`WorldState` v2):** Atomic `SaveStore` with temp-write safety, `.bak` backup recovery, and legacy v1 config migration.

---

## 🎮 Controls

| Action | Desktop (PC) | Android (Touch) |
| --- | --- | --- |
| Move / Steer | `W` `A` `S` `D` | Virtual Stick / L/R Buttons |
| Sprint / Boost | `Shift` | Sprint / Sport Toggle |
| Jump / Brake | `Space` | Jump / Brake Button |
| Enter / Exit Vehicle | `E` | Contextual Vehicle Button |
| Swim in River / Ocean | Walk into water (`Z` / Bank shortcut) | Walk into water |
| Sit / Stand | `C` | Sit Button |
| Dance Emotes | `1` (Samba) / `2` (YMCA) | Emote Buttons |
| Full India Atlas Map | `M` / Tap Mini-Map | Tap Mini-Map Radar |
| Pause / Home Screen | `Esc` / `Tab` | Menu Button |

---

## 🚀 Quick Start (Run From Source)

### Prerequisites
- **[Godot Engine 4.8](https://godotengine.org)** (Standard build)
- Optional for Android export: Godot 4.8 Export Templates, Android SDK, OpenJDK 17

### Clone & Run
```bash
git clone https://github.com/katirroy37/3D-Life-Game-.git
cd 3D-Life-Game-
```
Open `project.godot` in Godot 4.8 and press **F5** (Play).

### Export Builds From CLI
```bash
# Android APK (arm64-v8a)
godot --headless --path . --export-debug "Android" "builds/Android/LifeCity.apk"

# Windows Desktop
godot --headless --path . --export-debug "Windows Desktop" "builds/Desktop/LifeCity.exe"

# Re-bake the 1024x1024 Realistic India Relief Map (if topography changes)
godot --headless --path . --script res://tools/bake_india_relief.gd
godot --headless --path . --import
```

---

## ✅ Automated Tests

Run the headless verification suite from the project root (`failures=0` expected on every script):

```bash
godot --headless --path . --script res://tools/validate_content.gd
godot --headless --path . --script res://tests/architecture_test.gd
godot --headless --path . --script res://tests/world_10km_test.gd
godot --headless --path . --script res://tests/home_screen_test.gd
godot --headless --path . --script res://tests/world_logic_test.gd
godot --headless --path . --script res://tests/boat_test.gd
godot --headless --path . --script res://tests/kestrel_test.gd
godot --headless --path . --script res://tests/sagar_test.gd
godot --headless --path . --script res://tests/content_swap_test.gd
godot --headless --path . --script res://tests/travel_test.gd
```

---

## 🏗️ Project Architecture

```text
3D-Life-Game-/
├── core/            # Stable EntityId rules, ContentCatalog & shared contracts (zero Oak check)
├── platform/        # DeviceProfile separating visual presets from shared collision invariants
├── state/           # WorldState v2 spatial index & atomic SaveStore (.bak recovery)
├── app/             # ControlSession unified player/vehicle ownership handoff
├── features/        # Reusable vehicle specs & factories (boats, cars, kestrel)
├── content/         # Immutable .tres vehicle definitions
├── world/india/     # Authored vehicle & landmark placements across India
├── environment/     # 50x50 km config, terrain generator, streamer, Sagar ocean, highways, india_relief_map.png
├── added/           # Vehicle gameplay logic, boats, Kestrel 04, tractor/rotavator, soaring eagle
├── player/          # Orbit camera & Apache RTR 160 motorcycle controller
├── controls/        # PC & Mobile touch controls
├── ui/              # HomeScreen, IndiaMapAtlasUI, VillageMapView, MiniMapHUD, NavCompassHUD, vehicle HUDs
├── sound/           # BGM manager & theme audio
├── bin/             # lifecity_core C++ GDExtension (Android ARM64 + Windows x86_64)
├── tools/           # bake_india_relief.gd, bake_highways.gd, bake_sagar.gd, validate_content.gd
├── tests/           # 14 automated headless verification scripts
└── docs/screenshots # High-resolution showcase screenshots
```

See [`ARCHITECTURE.md`](ARCHITECTURE.md) for module ownership and [`AGENTS.md`](AGENTS.md) for mobile optimization standards.

---

## 🧭 Roadmap

See the full phase-by-phase plan in [`ROADMAP.md`](ROADMAP.md):
- **v1.4.0 (Current):** 50 × 50 km Realistic India Open World, Satellite-Relief Map, Sagar Ocean, Coral Boats, Kestrel 04, Open-Source Launch.
- **v1.5.0:** First major populated Indian cities (Patna, Varanasi, Delhi, Mumbai, Jaipur, Goa), NPCs & traffic.
- **v1.6.0:** Full farming, Mandi economy, jobs & life simulation.
- **v1.7.0:** Dynamic Indian monsoon weather & full day/night cycle.
- **v2.0.0:** Custom modding pack SDK & optional co-op exploration.

---

## 🤝 Contributing & Community

Contributions, bug reports, Indian landmarks, Mid-Low Poly assets, and mobile FPS optimizations are warmly welcome!
- Read [`CONTRIBUTING.md`](CONTRIBUTING.md) to get started
- Review our [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md)
- Report security issues via [`SECURITY.md`](SECURITY.md)
- Track release history in [`CHANGELOG.md`](CHANGELOG.md)

---

## 📄 License & Credits

- **3D Life City** is released under the **[MIT License](LICENSE)** — Copyright (c) 2026 Katir Roy (`katirroy37`).
- Third-party attributions (Godot Engine, Jolt Physics, `india-in-data/india-states-2019`, TreeGen Studio / ProcThreeTree, Godot AI) are documented in [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md).

<div align="center">
Made with ❤️ in India using Godot 4.8 & Blender
</div>
