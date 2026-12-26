# Contributing to 3D Life City

Thank you for helping build **3D Life City**! Whether you are fixing bugs, optimizing Android FPS, creating Mid-Low Poly Indian 3D assets, improving the India open-world map, or polishing docs, your contributions are welcome.

---

## Ground Rules

1. **Read [`AGENTS.md`](AGENTS.md) & [`ARCHITECTURE.md`](ARCHITECTURE.md)** before making structural or performance changes.
2. **Android-First Performance:** Preserve `GL Compatibility`, `Jolt Physics`, mobile MSAA off, and the `1024` mobile directional shadow atlas unless explicitly profiling a single change. Always keep Desktop and Web fallbacks working.
3. **Zero Oak Trees Policy:** This project models authentic Indian flora only. Never add Oak tree assets or references (`core/identity/entity_id.gd` and `tools/validate_content.gd` enforce this).
4. **No Large Source Files in Runtime Repo:** Keep `.blend`, `.psd`, and high-poly sculpting sources outside the project folder; commit optimized Mid-Low Poly `.glb` / `.res` assets (start small props at `256–512 px` textures and regular props at `1024 px`).
5. **Respect Third-Party Licenses:** Only contribute original or properly licensed assets (CC0 / MIT / compatible). Document attributions in [`THIRD_PARTY_LICENSES.md`](THIRD_PARTY_LICENSES.md).

---

## Development Setup

1. Install **Godot 4.8 (standard)** from [godotengine.org](https://godotengine.org).
2. Fork and clone the repository:
   ```bash
   git clone https://github.com/<your-username>/3D-Life-Game-.git
   cd 3D-Life-Game-
   ```
3. Open `project.godot` in Godot 4.8 and let the initial asset import complete.
4. For Android APK exports, install the Godot 4.8 Export Templates, Android SDK (Build Tools / Platform Tools), and OpenJDK 17.

---

## Adding New Vehicles or Content

Follow the modular contract documented in [`ARCHITECTURE.md`](ARCHITECTURE.md):

1. Import your `.glb` under `added/<vehicle>/`.
2. Create or duplicate a resource definition under `content/vehicles/<type>/<name>/` with a **unique `content_id`** (never rename existing IDs — saves depend on them!).
3. Register authored world placements under `world/india/placements/`.
4. Add every new script, scene, and asset path to **all three** `export_files` presets in `export_presets.cfg` (Android, Windows Desktop, Web).
5. Run `tools/validate_content.gd` to confirm IDs, anchors, colliders, and zero-Oak compliance.

---

## Regenerating the Realistic India Relief Map

If you update terrain topography or regional biome colors in `environment/world_10km_config.gd` or `tools/bake_india_relief.gd`, re-bake the map with:

```bash
godot --headless --path . --script res://tools/bake_india_relief.gd
godot --headless --path . --import
```

---

## Running Automated Tests (Required Before PR)

Run the relevant headless test scripts from the repository root and make sure they print `failures=0` and exit with code `0`:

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

*(On Windows, replace `godot` with the full path to `Godot_v4.8-stable_win64_console.exe`.)*

---

## Pull Request Workflow

1. Create a focused branch (`git checkout -b feat/your-feature` or `fix/your-bug`).
2. Keep commits small and clearly described.
3. Never claim phone FPS numbers from editor tests — mark unmeasured real-device metrics honestly as `UNVERIFIED`.
4. Fill out the Pull Request template and attach screenshots for any visual or UI change.
5. Be respectful and follow our [`CODE_OF_CONDUCT.md`](CODE_OF_CONDUCT.md).
