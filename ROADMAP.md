# Roadmap — 3D Life City (India Open World)

This public roadmap tracks completed milestones and planned development for **3D Life City**, an open-source 50 km × 50 km India-themed open-world life simulator built with **Godot 4.8**, **Jolt Physics**, and **C++ GDExtension**, targeting both **Android** and **Desktop (Windows / Linux)**.

---

## ✅ Completed Milestones

### v1.0.0 — Core Village Foundation
- Authored Bihar Village hub (`Aangan Home`, courtyard, stairs, pond, farmlands, dirt lanes, river & twin bridges).
- Third-person character controller with walking, sprinting, jumping, swimming, sitting, and dance emotes.
- Responsive horizontal **Home Screen** UI with live 3D showcase, Morning Glass & Warm Terracotta themes, Spawn selector, Settings, and Controls drawers.
- GL Compatibility rendering pipeline with Jolt Physics and automated headless test harness.

### v1.1.0 — Apache RTR 160 Bike & Cockpit HUD
- Rideable motorcycle with steering, braking, reverse, headlight, horn, parking stand, and Sport mode (up to 120 km/h).
- Customizable Bike HUD (size, opacity, L/R arrows, steer stick, swap sides, switchgear toggles).

### v1.2.0 — Indian Cars, Tractor & Rotavator Farming
- **Silver VANTA E01** and **Blue EV** cars with door animations, headlights, horn, and smooth suspension/driving.
- **Indian Tractor** with attachable **Rotavator** implement supporting real-time field tilling and crop cutting.
- Realistic river water shader, fast Android launch, audio tuning, and 42–60 FPS mobile optimizations.

### v1.3.0 — Modular Architecture & Native C++ Streaming Core
- Clean layered architecture (`core/`, `platform/`, `state/`, `app/`, `features/`, `content/`, `world/`, `tools/`).
- `WorldState` v2 atomic `SaveStore` with `.bak` recovery and legacy v1 config migration.
- `ControlSession` unified player/vehicle handoff ownership.
- `lifecity_core` C++ GDExtension (`WorldChunkHelper`) with bit-for-bit verified GDScript fallback.

### v1.4.0 — 50 km × 50 km Realistic India Open World *(Current)*
- Continuous **50 km × 50 km (2,500 km²)** India-shaped world (`200 × 200 = 40,000` logical 250 m cells) with zero-seam stitching to the original Bihar Village.
- **Photorealistic Satellite-Physical Relief India Map** (`1024 × 1024` RGB8 baked via `tools/bake_india_relief.gd`) with toggleable Satellite/Political States, Biomes, Frontier, Roads, Bridges, Rivers, Cities, Outposts, Pins, Labels, Grid, and live Measure mode.
- **11 authentic Indian biomes** (Himalayas, Thar Desert, Rann of Kutch, Indo-Gangetic Plains, Bengal Delta, Northeast Hills, Central Highlands, Western Ghats & Coast, Deccan & South India, Indian Islands, Bihar Village).
- **13 authentic regional Indian tree species** with strict zero-Oak policy.
- **273.5 km connected National Highway network**, **18 concrete bridges**, **5 major rivers**, Neel Tal Lake, and irrigation canals.
- **Sagar dynamic ocean simulation** (Arabian Sea, Bay of Bengal, Indian Ocean) with surf waves, beach caustics, positional breaker audio, and wave-synced swimming & boats.
- **7-boat Coral Fleet**, **Kestrel 04** (4-in-1 transforming Car / Bike / Helicopter / Boat), and soaring eagles.
- **Desh Nav-Radar** draggable mini-map + **360° Compass HUD** + live Indian state banner (`india_states.res`).
- **30 reserved future city sites** flattened and linked to national highways.
- Full open-source release package (MIT License, documentation, templates, screenshots, and reproducible tests).

---

## 🚧 Next Up (Planned)

### v1.5.0 — Major Indian Cities, Landmarks & Living NPCs
- [ ] Populate first wave of reserved city pads: **Patna**, **Varanasi**, **Delhi**, **Mumbai**, **Jaipur**, and **Goa**.
- [ ] Iconic regional architecture (ghats, bazaars, forts, coastal huts, mountain lodges) built as modular Mid-Low Poly PBR assets.
- [ ] Lightweight pedestrian NPCs & ambient village/highway AI traffic tuned for mobile budgets.
- [ ] Fuel stations, garages, and fast-travel bus/train signposts.

### v1.6.0 — Farming, Economy & Life Simulation
- [ ] Full farming loop: plow (Rotavator) → sow → grow → harvest → sell crops at **Greenfield Mandi** & **Dakshinpura Bazaar**.
- [ ] Currency, vehicle ownership/customization, house upgrades, and daily mini-quests/careers.
- [ ] Day-to-day life needs & interactive world props (shops, chai stalls, resting benches, courtyard beds).

### v1.7.0 — Dynamic Weather & Full Day/Night Cycle
- [ ] Smooth sunrise → noon → golden hour → night cycle driving `Sagar` daylight tint and streetlights/headlights.
- [ ] Regional weather: Indian Monsoon rainstorms, coastal sea breeze, Himalayan mountain mist, and Thar desert heat haze.
- [ ] Optimized mobile wet-road reflections and rain particle pooling.

### v1.8.0 — Cross-Platform Performance & Build Pipeline
- [ ] Automated GitHub Actions CI for headless tests (`validate_content.gd`, `architecture_test.gd`, `world_10km_test.gd`, etc.).
- [ ] Linux & macOS builds of `lifecity_core` GDExtension.
- [ ] Further mobile profiling & FPS telemetry pass per [`AGENTS.md`](AGENTS.md) targeting sustained 50–60 FPS on mid-range Android devices.
- [ ] Enhanced Web (HTML5) export compatibility and graphics presets.

### v2.0.0 — Modding SDK & Co-op Multiplayer
- [ ] Documented custom vehicle/building content pack importer (`content/*.tres` modding workflow).
- [ ] Optional LAN / peer-to-peer co-op free-roam exploration across the 50 × 50 km India map.
- [ ] Community map landmark submissions & asset gallery.

---

> Have an idea? Open a [Feature Request](https://github.com/katirroy37/3D-Life-Game-/issues/new?template=feature_request.md) or check [`CONTRIBUTING.md`](CONTRIBUTING.md)!
