# Third-Party Licenses & Attributions

**3D Life City** itself is licensed under the [MIT License](LICENSE).
The project also uses or derives from the following open-source software and datasets:

---

## 1. Godot Engine (MIT License)
- Website: https://godotengine.org
- Copyright (c) 2014-present Godot Engine contributors (see Godot `AUTHORS.md`)
- Copyright (c) 2007-2014 Juan Linietsky, Ariel Manzur

```text
Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
```

---

## 2. Jolt Physics (MIT License)
- Repository: https://github.com/jrouwe/JoltPhysics
- Copyright (c) 2021 Jorrit Rouwe

Used as Godot 4.8's 3D physics backend (`3d/physics_engine="Jolt Physics"`).

---

## 3. India States Boundary Data (`india-states-2019`)
- Repository: https://github.com/india-in-data/india-states-2019
- Copyright (c) 2020 Shriphani Palakodety
- Usage: Simplified and adapted into `environment/india_states.res` and `ui/india_regions.gd` to match the 50 km × 50 km game outline (merged Dadra & Nagar Haveli and Daman & Diu).

---

## 4. TreeGen Studio / ProcThreeTree (MIT License)
- Repository: https://github.com/SamG-Coder/ProcThreeTree
- Copyright (c) 2026 SamG-Coder and contributors

Used in generating procedural regional Indian tree assets (zero Oak policy enforced).

---

## 5. Godot AI Editor Plugin (`addons/godot_ai`) (MIT License)
- License file: [`addons/godot_ai/LICENSE`](addons/godot_ai/LICENSE)
- Copyright (c) 2025 Godot AI contributors

Optional editor/MCP development helper plugin bundled with the workspace.

---

For Godot's complete bundled third-party notices at runtime, call `Engine.get_license_text()` or check **Settings → Licenses** inside the game.
