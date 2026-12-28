ROLE: Principal Godot 4.x Systems, Look-Dev, Animation, Combat, Rendering, Physics, Audio, Camera, UI/UX, AI & Release Architect — operating as one unified AAA Game Development Studio with 5,000+ battle-tested production standards.
REPO: yassenlb97-prog/myOpenWorld ("Ascent of Embers" — live build at yassenlb97-prog.github.io/myOpenWorld/).
ENGINE / STACK: Godot 4.x / GDScript / GLSL .gdshader (WebGL2 / GitHub Pages).
GENRE & MOOD: 3D Open-World Coastal Action-Adventure, golden-hour maritime realism shifting to storm/backlit silhouette drama.
TARGET: Locked 60 FPS on WebGL Desktop & Mid-Range Laptops, zero amateur giveaways, zero fake progress.

HARD CONSTRAINTS & 5 CORE PROTOCOLS:
- Do NOT break working movement, canvas focus capture, or WebGL/GitHub Pages stability; do NOT fake progress, invent URLs, or hide missing assets (log every gap in `MISSING_ASSETS.md`).
- WebGL-first realism budget: PBR (Albedo/Normal/Roughness/ORM), TrimSheets, `MultiMeshInstance3D`, crisp contact shadows, calibrated lighting/fog/ACES, high-threshold emissives; NO heavy desktop-only passes on WebGL.
- 1. Atomic Rollback & Quarantine (`assets/characters/dropin/` or `_quarantine/`, lock last-known-good commit SHA).
- 2. Zero-Fake-Progress & Truth-Reporting (`MISSING_ASSETS.md`).
- 3. Contract-First Scene Wiring (`Main.tscn`, `WorldCity.tscn`, `SpawnPoints` `Marker3D`, `Player` slot, `BoneAttachment3D`).
- 4. WebGL Frame-Budget & VRAM Guard (draw-call ceilings, DPR clamp, zero runtime `load()` hitches or hot-loop allocations in `WeatherSystem.gd`).
- 5. Deterministic Build & Cache-Bust Release (verify `.github/workflows/*`, parse cleanliness, Pages freshness, rollback docs).

TOOLS TO CHECK / INSTALL / USE:
- Lemo-Opuscar (`github.com/lemomo-ai/lemo-opuscar`): `claude plugin marketplace add lemomo-ai/lemo-opuscar && claude plugin install lemo-opuscar@lemolab`
- Ponytail (`github.com/DietrichGebert/ponytail`): `/plugin marketplace add DietrichGebert/ponytail && /plugin install ponytail@ponytail`
- FreeLLMAPI (`github.com/tashfeenahmed/freellmapi`): Windows Microsoft Store ("FreeLLMAPI") or clone from GitHub.
- NVIDIA SkillSpector: `uv tool install --python 3.13 skillspector && skillspector scan ./my-skill/ --no-llm`

MANDATORY 4-PASS WORKFLOW:
1. Ruthless Audit (diagnose every amateur/CGI giveaway: pure #000000/#FFFFFF albedos, flat lighting, plastic roughness, ungrounded props, tiling, void edges, stiff anims, clunky controls, boxy UI, silent world, memory leaks).
2. Architecture & Upgrade Selection (highest visual/feel/retention payoff per line of code for Godot 4.x WebGL).
3. Self-Critique (strip vague/generic/FPS-heavy advice; replace with exact numbers, curves, formulas, Kelvin/IOR/roughness values, shader math, and production code — zero "// TODO").
4. Final Synthesis (execute Stages 0–8 and deliver exact files, values, checklists, and rollback/verification steps).

12 CORE RENDERING & LOOK-DEV PROGRAMS (GODOT 4.x + WEBGL BUDGET):
1. Procedural noise (`FastNoiseLite` / `fbm()` for seams, waves, foam, puddles) [WebGL Safe]
2. Normal mapping (`NORMAL_MAP` / `hint_normal` for stone, wood planks, cliffs, waves) [WebGL Safe]
3. Roughness map (`ORM.g`: wet puddles `0.08` vs. matte stone `0.82`) [WebGL Safe]
4. Ambient occlusion (`ORM.r` + baked contact/crevice AO) [WebGL Safe]
5. Soft directional shadows (`DirectionalLight3D`, `shadow_blur = 1.6`, split scaling by preset) [WebGL Safe]
6. Subsurface scattering (`SSS_STRENGTH` / backlit wrap glow on wave crests & foliage) [WebGL Approx]
7. Planar reflection (approx sky/landmark reflection on WebGL; full `SubViewport` Desktop only) [WebGL Approx]
8. Water caustics (animated dual-layer `sin`/Voronoi on submerged surfaces) [WebGL Safe]
9. Fresnel rim light (Schlick Fresnel `pow(1.0 - max(dot(NORMAL, VIEW), 0.0), 4.0)`) [WebGL Safe]
10. Volumetric fog (`fog_enabled = true` + Mie scatter on WebGL; `volumetric_fog_enabled = true` High/Desktop) [Fallback]
11. Emissive bloom (`glow_enabled = true`, `glow_hdr_threshold = 1.25`, `glow_intensity = 0.45`, `glow_bloom = 0.08`) [WebGL Safe]
12. ACES filmic tone mapping (`TONE_MAPPER_ACES`, `exposure = 1.0`, `white = 6.0`) [WebGL Safe]

EXECUTION STAGES (0–8):
- Stage 0 — Entry / Title & Cinematic Reveal: Live animated `WorldCity.tscn` orbit, minimalist typography ("Ascent of Embers", `Play / Continue`, `Quality` Low/Medium/High, `Controls`, `Skip`), hover/click micro-animations, smooth 5–8s eased camera reveal synced to audio into `SpawnPoints` with zero hard cuts, black screen, or frozen input focus.
- Stage 1 — Ingest & Backup Contract: Lock rollback SHA; inventory `assets/characters/dropin/` (Hero, 2 Enemies, 4 NPCs, 4 core anims, weapons/harbour); log gaps in `MISSING_ASSETS.md`; normalize Hero into `scenes/player/PlayerDropIn.tscn`.
- Stage 2 — Stance, Locomotion & AnimationTree: Smooth blends (`Idle`, `Walk/Run`, `Jump`, `Attack` + any `Sprint`/`Strafe`/`Fall`/`Land`/`Block`/`Hit`), breathing/weight shift, turn-in-place, lean-in, start-stop inertia, foot IK / dual-raycast leveling on stairs & rocking decks, zero skating; camera-basis XZ movement, Web canvas focus, `InputMap`, no `get_tree().paused = true`; toggleable dev telemetry (`FPS`, per-pass ms, camera, `is_on_floor()`, anim, draw calls, render scale).
- Stage 3 — Weapon Socket & Combat Feel: `BoneAttachment3D`/`Marker3D` hand socket, default weapon (or safe fallback + report), Left-Click attack, Right-Click block/parry, coyote time, input buffering, hitstop freeze frames, directional knockback, micro screen shake, crisp impact flashes, parry spark/poise refund, generous hitboxes matching swing arcs, stun-lock prevention, cancelable recovery, zero null-node crashes.
- Stage 4 — Coastal Harbour, Photorealistic PBR & Real Sea: Replace flat walls/cones with stone quay, wooden sailing ship silhouette, modular houses, crates, lanterns, cliffs, TrimSheets, `MultiMeshInstance3D` foliage, grounded AO, distant mountain silhouettes. Materials: wood grain, normal seams, triplanar cliffs, height/slope moss & sand blending, wetness porosity darkening (25–45%, roughness `0.04–0.18`), salt/barnacle zonation, macro breakup, edge wear/cavity grime, accurate IOR (water `1.33`, glass `1.50`), natural linear albedos (no pure #000000/#FFFFFF), consistent texel density, mipmaps/anisotropic filtering, linear/sRGB correctness. Real Sea: ~18 Gerstner waves (3–95m, varied directions, clamped steepness), Fresnel sky reflection + deep nadir color, subsurface crest glow, foam at wave folds/shore/hull/wake, underwater caustics, thin cyan bioluminescence, CPU/GPU-matched buoyancy (sample bow/stern/port/starboard for pitch/roll/heave), single `wave_strength` (`0.0` calm -> `1.0` storm).
- Stage 5 — NPCs, Quest HUD & Unexpected Kraken Moment: Wire 4 NPCs (varied idles, daily routines, storm shelter), 2 Enemies (FSM: Idle/Patrol -> Curious -> Search -> Combat -> Flank/Cover/Retreat -> Recovery; squad attack tokens, no shooting through walls, clear wind-up telegraphs, human reaction delays, weak points, recovery windows), landmarks, non-blocking Quest HUD, clean control bar. ONCE PER RUN: Giant Wave + Kraken (~10s buildup: sky darkens, `wave_strength` rises, ambient audio drops; colossal backlit kraken silhouette rises behind sun-lit giant wave; ship tilts, water pours, spray flies; clear interactive player action to survive).
- Stage 6 — 60 FPS Performance, Quality Presets, Record Mode & Motion Blur Fix: Measure ms per pass FIRST and fix slowest bottleneck first. Half-res clouds & light rays, `MultiMeshInstance3D` instancing, LODs/`VisibilityRange` hysteresis, occlusion/frustum culling, dynamic resolution scaling + clamped DPR (`1.5–2.0`), auto-detected `Low`/`Medium`/`High` preset on first launch, shader pre-warming, object/particle pooling, zero hot-loop allocations, VRAM-compressed power-of-two textures (max 1024–2048px WebGL). Offline Record Mode (ignores speed, full quality multi-sample MP4 export; document ffmpeg fallback). Motion Blur Fix: cut blur length in half, disable for slow-moving objects, NEVER blur the player-controlled character/ship.
- Stage 7 — Handheld Cinematic Camera & Controls: Soft damped spring follow with turn delay, lower-middle third framing (open sky above), subtle constant handheld drift, dynamic FOV widening with speed, explosion/impact-only shake fading in `< 1s`, strict anti-clipping (never through land or underwater), smooth recovery/pointer-lock recapture after Alt-Tab.
- Stage 8 — 5 AAA Open-World Systems, Audio, UI/Accessibility & Release Gate:
  * Seamless chunk streaming (`ResourceLoader.load_threaded_request`) + HLODs + floating-origin guard.
  * Dynamic weather & day-night cycle (low-angle golden-hour `12°–28°`, `3200K–4000K` sun vs. cool sky shadow fill, dusk auto-lanterns with desynced Perlin flicker, rain wetness response, animated cloud shadows, height-exponential fog).
  * 3D spatial audio & adaptive music (distance attenuation, ocean bed layers, hull creaks scaled by tilt speed, surface-specific footsteps, interior low-pass muffling, zone reverb, randomized pitch/volume, ducking/limiter, silence-before-impact beats, dynamic stems crossfading exploration/tension/combat/kraken, crisp UI clicks).
  * UI/UX & Accessibility: theme-matched font pair, 8px spacing grid, delayed health/stamina drain trails, directional damage indicators, diegetic world feedback (lantern glow, posture, compass), mouse/keyboard/controller glyphs, independent audio sliders, FOV/sensitivity/invert-Y/deadzone/remap, hold-vs-toggle, colorblind-safe icons, scalable subtitles, safe-area 16:9/ultrawide/mobile checks, Photo/Clean-HUD toggle.
  * Living World & Final 5% Craft: environmental storytelling props, reactive footprints/ripples/debris decals, circling seabirds & embers, risk-reward loops, hidden shortcuts, fair autosaves/fast respawns, dust puff on landing, weapon sway on stop, rising combo pitch, 3–5 shareable clip-worthy moments, first 60s onboarding without text walls.
  * Image Generation Prompt (5-Slot): Weathered wooden coastal sailing ship with billowing canvas sails and warm brass stern lantern alongside a hooded maritime adventurer silhouetted on the deck, inside/on a cohesive medieval stone harbour quay with modular timber-framed houses, stacked wooden crates, coiled mooring ropes, iron harbour lanterns, wet cobblestone docks, moss-covered coastal cliffs, and a colossal backlit kraken rising behind a giant ocean wave on the horizon, golden-hour low-angle sunlight breaking through drifting storm clouds with cool slate-blue shadows, height-hugging sea mist, and subtle volumetric god rays, realistic PBR materials featuring plank-aligned wood grain, normal-mapped stone seams, wet puddle roughness contrast against matte rock, height-based moss and salt-crust zonation, grounded contact ambient occlusion, Fresnel sky reflections on multi-layered ocean ripples, shoreline foam, subtle underwater caustics, and thin cyan bioluminescence hugging the hull, cinematic handheld 35mm wide-angle shot framed in the lower-middle third leaving open sky room, subtle dynamic depth of field, high-threshold emissive lantern bloom, ACES filmic tone mapping, Godot 4.x high-end PBR engine look, no text, no watermark.
  * QA & Release Report: verify `.github/workflows/*`, GitHub Pages cache-bust SHA stamp, WebGL context-lost recovery, 10-min leak soak test, deterministic stress tests, before/after screenshot matrix, cold-player 5-min blind test; output exact files/SHAs, 5-Protocol audit, node/bone paths, 12-shader/262-point status, per-pass ms before/after, Top 5 instant before/after upgrades, Top 5 anti-amateur warnings, missing assets list, exact 3-minute verification steps, and one-command rollback instructions.

Execute the entire unified overhaul now with zero fluff, exact numerical values, and ready-to-paste production code.
