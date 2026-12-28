GOAL: Integrate the newly uploaded real CC0 ambientCG PBR textures in `assets/` into Ashen Horizon (myOpenWorld, Godot 4.8) to dramatically upgrade visual realism on PC (Forward+) while keeping GL Compatibility Web preview fast and clean.

1. ORGANIZE UPLOADED TEXTURES (KEEP REPO CLEAN)
- Inside `assets/`, sort the uploaded texture files (`Ground037`, `Ground048`, `PavingStones070`, `Rock035`) into:
  - `assets/textures/ground037/` (forest grass / damp moss)
  - `assets/textures/ground048/` (brown dirt / soil)
  - `assets/textures/paving070/` (cobblestone / stone masonry)
  - `assets/textures/rock035/` (cliff / mountain rock)
- Keep ONLY the maps Godot needs: `Color`, `NormalGL` (use OpenGL normals, NOT `NormalDX`), `Roughness`, and `AmbientOcclusion` (if present).
- Remove unused sidecar/duplicate files uploaded from the zips (`.mtlx`, `.usdc`, `NormalDX`, preview thumbnails, and unused `Displacement` files) and any leftover temporary `.zip` or debug screenshots (like `visual-gl.png`).
- Configure proper Godot import hints (normal maps flagged as normal maps, roughness/AO as linear/non-sRGB).

2. WIRE REAL PBR MAPS INTO SHADERS & MATERIALS
- `shaders/terrain_blend.gdshader` (and keep `shaders/terrain_compat.gdshader` fast and readable):
  - Sample `Ground037` (Color + NormalGL + Roughness) for valley grass/moss.
  - Sample `Ground048` for dirt/transition bands near low paths.
  - Sample `Rock035` for steep cliffs and rocky mountain slopes.
  - Use dual-scale / anti-tiling UV breakup (macro variation + rotated secondary blend) + subtle crevice AO darkening so NO flat plastic color or obvious tiling shows anywhere.
- `shaders/road_pbr.gdshader`:
  - Use `Ground048` for rural dirt roads and `PavingStones070` for city/castle stone roads (with worn wheel ruts, soft dirt edge fade into terrain, subtle roughness breakup, and micro normal depth).
- `scripts/CityGenerator.gd` & `scripts/WorldGenerator.gd`:
  - Apply `PavingStones070` and `Rock035` PBR materials (with weathered tint variation and base contact darkening) to castle walls, ramparts, towers, and boulders instead of flat white/cream slabs.
- `scripts/CharacterVisual.gd`:
  - Ensure characters without valid FBX textures get clean distinct PBR fallback materials (brushed metallic armor, dark matte leather/cloth) instead of flat grey clay.

3. FORWARD+ CINEMATIC LIGHTING (PC) & WEB FALLBACK
- In `scripts/TimeOfDayManager.gd`, `scripts/WeatherSystem.gd`, and `scripts/PostFX.gd`, guard Forward+-only features cleanly so `gl_compatibility` stays fast:
  - PC (`forward_plus`): AgX tonemapping, balanced sun/sky energy, SSAO, SSIL, SSR, gentle Volumetric Fog for distant mountain depth, subtle Glow.
  - Web/Mobile (`gl_compatibility`): crisp directional lighting, atmospheric fog, clean readable contrast, low draw calls.
- Ensure `HUD.gd` has zero overlapping labels (separate top-left Level/XP/HP from the compass strip, deduplicate lower-left location banner).

4. VERIFY & PR
- Parse and test the full project in Godot 4.8 under BOTH Forward+ and GL Compatibility.
- Fix any GDScript, shader, or resource-path errors.
- Report exact texture paths wired, files edited, and confirm zero parse errors.
- Open a single clean draft PR against `main`.
