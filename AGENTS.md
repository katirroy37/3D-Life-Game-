# TG-Plan | Mobile Optimization Standard

## 01 / Optimize before expanding

Pehle phone par FPS naapna hai. Map aur naye features ka kaam baad mein hoga.

### Scope and priority
- Apply these rules to every agent working anywhere under tg-plan. Read this file before edits. Work on optimization, profiling and fixes first. Defer map growth, new gameplay and decorative assets until the user resumes expansion.
- This file is the source of truth. Keep output/pdf/Mobile-Optimization-Standard.pdf in sync when rules change. These instructions guide agents. They do not enforce runtime limits.

### Establish the Android baseline
- Check project.godot and the Android export preset before testing. Preserve GL Compatibility, Jolt, mobile MSAA off and the 1024 mobile directional shadow atlas unless explicitly testing one setting. Keep desktop and Web behavior intact.
- Use the same phone, build type, resolution, quality, FPS cap, route, camera positions and similar thermal conditions before and after. Record phone model, OS, build ID and settings. Do not use another project's FPS as this baseline.
- Warm up for 60 seconds. Run three 30-second samples per view at a fixed spot facing sky, ground, dense trees and hills. Repeat a fixed drive across sector boundaries. Use the sky as a control. Repeat a 10-minute drive for sustained performance before release.

### Measure and decide
- Capture median FPS and p95 frame time per run. Also log CPU and GPU frame times, draw calls, visible triangles and peak memory where available. Mark missing counters unavailable. Investigate spikes and sustained memory growth.
- Default target on the test phone is 30 FPS or better with p95 frame time at most 33.4 ms in each gameplay run. Aim for 45-60 FPS when supported. These are project targets, not measured results or engine limits.
- Mark PASS only when every gameplay run meets both targets and functional checks pass. Mark FAIL for a missed target or broken behavior. Mark UNVERIFIED for missing required measurements. Report partial gains separately. Never claim a phone result from editor tests.

## 02 / Keep every change measurable

Ek baar mein ek badlav karein. FPS ke saath graphics aur gameplay bhi check karein.

### Environment and assets
- Inspect environment/world_sector_streamer.gd before changing visibility. Reuse sector activation and MultiMesh batches. Preserve the native helper and GDScript fallback. Verify walking, fast driving, teleporting and returning to unloaded sectors.
- Audit touched assets for duplicates, triangles per LOD, material slots, texture size, compression, mipmaps, shadows, collision and visibility range. Check dynamic loads and export references before removing anything. Preserve original source files.
- Start small props at 256-512 px and regular textures at 1024 px. Justify larger textures with a close-up and memory cost. Use simple colliders, lower-detail distant trees and hills, and spatially grouped grass. Check for popping, gaps and missing collisions.

### Isolate the cost
- Change one variable per comparison. Test grass range or density first, then tree LOD, shadow distance, terrain shader cost and render scale separately. Restore each trial before the next. Keep only measured wins that preserve usable visuals.
- Check transparent foliage overlap, double-sided surfaces and expensive per-pixel noise. Avoid full-world scans, repeated resource loads and unnecessary per-frame work. Never hide roads, obstacles or gameplay objects just to raise FPS.

### Verify and hand off
- Run affected Godot tests from the project root. For world changes use godot --headless --path . --script res://tests/world_logic_test.gd with the installed Godot executable. Run travel and vehicle tests when relevant. Check Android export and launch.
- Compare matching screenshots and verify controls, camera, vehicles, terrain, water and sector transitions. Revert your own regressions. Never overwrite unrelated user edits, edit .godot caches manually or discard assets based on filenames alone.
- Report changed files, hypothesis, device and build, per-view before/after FPS and p95, memory, tests, visual tradeoffs, rollback steps and PASS / FAIL / UNVERIFIED. If a phone is unavailable, finish safe local checks and list pending phone tests.
