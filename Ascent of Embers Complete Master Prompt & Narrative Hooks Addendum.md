# Ascent of Embers (`myOpenWorld`) — Complete Master Prompt Constitution (1520+ Lines)

- **Role:** Principal Godot 4.x Systems, Look-Dev, Animation, Combat, Rendering, Audio, UX, GitHub Actions & WebGL Release Architect
- **Orchestration:** 50-Agent Parallel Execution Swarm (Squads A–G, Strict Lock Contracts)
- **Target Repository:** `yassenlb97-prog/myOpenWorld` (Private / Authenticated Workspace Only)
- **Live GitHub Pages Target:** `https://yassenlb97-prog.github.io/myOpenWorld/`
- **Execution Mode:** Literal, Word-for-Word, Stage-by-Stage, Zero Shortcuts

---

## Part A — Consolidated Prompts Archive (Sections 0–12)

### Section 0 — Executive Mandate, Access Check & WebGL-First Realism Budget
- Confirm authenticated workspace/CLI access to the private repository before mutating files. If unauthenticated, STOP immediately and report exact `git clone` / auth steps.
- Preserve working movement baseline (~57–60 FPS) and WebGL canvas input focus.
- Never fake progress via UI/title changes, marketing copy, or renamed stubs.
- Never invent external asset URLs, CDN links, or unverified commit SHAs.
- Never silently delete working scenes or scripts; quarantine broken files in `_quarantine/` with an explanatory note.
- Allowed WebGL-safe tech: PBR (`Albedo`, `Normal`, `Roughness`, `ORM`), shared `TrimSheets` & Atlases, `MultiMeshInstance3D`, contact AO, 1 calibrated `DirectionalLight3D`, `WorldEnvironment` fog, ACES tonemapping, high-threshold emissive lanterns/windows, WebGL-safe ocean shader (normal ripples, Fresnel/approximate reflection, shoreline foam, depth tint, subtle caustics, thin cyan hull wake/bioluminescence).
- Forbidden on WebGL: Per-frame planar reflections, heavy tessellation/displacement passes, uncompressed 4K/8K texture dumps, washed-out bloom, duplicate `WorldEnvironment` nodes, runtime `load()` hitches inside hot loops, per-frame allocations in `WeatherSystem.gd`, and blocking `get_tree().paused = true` traps.
- Drop-In Scope (`assets/characters/dropin/`): 1 Hero (`scenes/player/PlayerDropIn.tscn`), 2 Enemies (instanced/varied), 4 NPCs (`SpawnPoints` `Marker3D`), 4 core animations (`Idle`, `Walk/Run`, `Jump`, `Attack`) + optional clips, 1 Weapon via `BoneAttachment3D` / `Marker3D`.
- Log genuinely missing assets truthfully in `MISSING_ASSETS.md`.

### Section 1 — 5 Core Engineering Protocols
- P1: Atomic Rollback & Quarantine (lock last-known-good SHA; isolate broken assets in `_quarantine/`).
- P2: Zero-Fake-Progress & Truth-Reporting (`PASS`, `PARTIAL`, `FAIL`, `DEFERRED-FOR-WEBGL`; truthful `MISSING_ASSETS.md`).
- P3: Contract-First Scene Wiring (`Main.tscn`, `WorldCity.tscn`, `SpawnPoints`, `Player` slot, weapon sockets).
- P4: WebGL Frame-Budget & VRAM Guard (draw-call ceilings, DPR clamp, compression budgets, zero `WeatherSystem.gd` allocations).
- P5: Deterministic Build & Cache-Bust Release (`.github/workflows/*`, parse checks, Pages freshness, rollback commands).

### Section 2 — 10 Player-Review Excellence Targets
1. Live-orbit cinematic first-frame entry ("Ascent of Embers", `Play / Continue`, `Quality`, `Controls`, `Skip / Enter World`).
2. Tactile combat juice (anticipation, 2–4 frame micro hit-stop, restrained camera shake, LMB attack, RMB block/parry, zero null crashes).
3. Non-fighting spring-arm camera with wall collision and sprint/combat FOV feedback.
4. Living harbour world (4 NPCs, 2 Enemies, props, wind/water motion, clear landmarks).
5. Preloaded WebGL-safe audio slots (footsteps, waves, wind, combat, UI) with mute/volume controls.
6. Non-blocking Quest/Objective HUD, health/stamina meters, `[E]` prompts, auto-fading controls hint.
7. Grounded traversal (zero foot-skating, hip/ground alignment, jump/land blending, slope/stair handling).
8. Warm-lantern vs. cool-shadow contrast, balanced fog, crisp silhouette separation.
9. Real `Low` / `Medium` / `High` presets + DPR clamp + toggleable telemetry overlay.
10. Persistent JSON settings, `Respawn / Unstuck` safety action, fast resume flow.

### Section 3 — 50-Agent Swarm Roster (Squads A–G)
- Squad A (01–08): Rollback SHA, drop-in inventory, bones, axis/scale, ORM/textures, clips, `_quarantine/`, `MISSING_ASSETS.md`.
- Squad B (09–16): `PlayerDropIn.tscn`, PBR calibration, `AnimationTree`, locomotion, verticality, combat anims, skate audit, socket.
- Squad C (17–24): XZ movement, focus capture, spring-arm, LMB/RMB combat, hit-stop/shake, null guards, telemetry HUD.
- Squad D (25–32): `WorldCity.tscn`, `SpawnPoints`, quay, modular houses, ship slot, props/AO, cliffs/moss, mountains, `MultiMeshInstance3D`.
- Squad E (33–40): Single `DirectionalLight3D`, ocean ripples, Fresnel/foam, caustics/wake, fog, emissives, WebGL2 shader, `WeatherSystem.gd`.
- Squad F (41–46): 4 NPCs, 2 Enemies, Quest HUD, `[E]` prompts, preloaded audio, persistence & `Respawn / Unstuck`.
- Squad G (47–50): Title/entry overlay, `Low`/`Medium`/`High` presets, DPR/LOD/culling, CI/Pages & final handoff.

### Section 4 — Mandatory Execution Stages (0–7)
- Stage 0: Entry / Title Screen & Polish (Squad G)
- Stage 1: Ingest, Lock & Backup Contract (Squads A & B)
- Stage 2: Stance, Locomotion & AnimationTree Overhaul (Squads B & C)
- Stage 3: Weapon Socket, Combat & Interaction Wiring (Squads B, C & F)
- Stage 4: Coastal City, Harbour, Buildings, Mountains & Ocean Expansion (Squads D & E)
- Stage 5: NPCs, Landmarks, Quest System & HUD Polish (Squads F & G)
- Stage 6: WebGL Performance, Anti-Pixelation & Quality Presets (Squads E & G)
- Stage 7: Release Gate & Mandatory Handoff Report (All 50 Agents)

### Section 8 — Massive World, City & Embassy District Expansion
- Expand `WorldCity.tscn` into 7 districts under `scenes/world/districts/*.tscn` with `scenes/world/world_expansion_manifest.json`: `District_HarbourQuay`, `District_OldQuarter`, `District_EmbassyRow`, `District_MarketPromenade`, `District_CliffWatch`, `District_OuterSuburbs`, `District_CoastalHinterland`.
- Embassy kit: Plinth, Facade, Roof variant, Courtyard Gate, Banner Pole, Emissive Lantern Sconce (no extra shadow lights).
- Cloning rules: 90° Y rotations, 3–4 shared material variants, shifted courtyard props, toggled balconies/awnings, closed interiors.
- Tiers A–D, UV breakup, `>= 2.5x` hero width corridors, `OccluderInstance3D`, `VisibilityRange`, compound box/convex colliders.

### Section 9–12 Consolidated Checks (Lines 101–1074 Summary)
- Sunset coastal lighting inspiration (non-copying AAA art direction), Hero/Enemy/NPC material separation, `BoneAttachment3D` grip verification, foot-skating elimination, ocean ripple/Fresnel/foam/caustics/wake tuning, exterior storefront/menu/settings polish, Measure-First profiling, `MultiMeshInstance3D` & TrimSheets, ORM packing, Pixel Dither LOD, typed GDScript, zero hot `load()`, `WeatherSystem.gd` zero-allocation proof, and final SHA/rollback/Ctrl+F5 release gates.

---

## Part B — Numbered Master Verification & Realism Ledger (001–1520)

001: ================================================================================
002: MASTER CONSTITUTION — ASCENT OF EMBERS (FULL NUMBERED LEDGER)
003: ================================================================================
004: 004: Enforce authenticated repository access before any mutation.
005: 005: Preserve working movement baseline at 57–60 FPS on WebGL.
006: 006: Maintain pointer/keyboard canvas focus after UI transitions.
007: 007: Record pre-edit rollback SHA for every stage commit.
008: 008: Quarantine broken assets in `_quarantine/` with explanatory notes.
009: 009: Log every genuinely absent asset truthfully in `MISSING_ASSETS.md`.
010: 010: Never invent URLs, CDN assets, or fake completion states.
011: 011: Keep exactly one shadow-casting `DirectionalLight3D` in active scene.
012: 012: Prevent duplicate `WorldEnvironment` nodes across sub-scenes.
013: 013: Use calibrated PBR (`Albedo`, `Normal`, `Roughness`, `ORM`).
014: 014: Pack AO, Roughness, and Metallic into ORM maps where supported.
015: 015: Share `TrimSheets` and atlases across modular architecture.
016: 016: Instance repeated props and foliage with `MultiMeshInstance3D`.
017: 017: Avoid per-frame planar reflections on WebGL.
018: 018: Avoid heavy tessellation or displacement passes on WebGL.
019: 019: Reject uncompressed 4K/8K texture dumps in export builds.
020: 020: Gate emissive bloom strictly to lanterns and illuminated windows.
021: 021: Keep `WeatherSystem.gd` free of per-frame heap allocations.
022: 022: Eliminate synchronous `ResourceLoader.load()` inside hot loops.
023: 023: Prevent blocking `get_tree().paused = true` soft-locks during play.
024: 024: Normalize Hero rig into `scenes/player/PlayerDropIn.tscn`.
025: 025: Vary 2 Enemies in scale, silhouette, material tint, and collision.
026: 026: Anchor 4 NPCs at `SpawnPoints` `Marker3D` nodes with `[E]` prompts.
027: 027: Bind 4 core animations (`Idle`, `Walk/Run`, `Jump`, `Attack`) cleanly.
028: 028: Attach weapon via `BoneAttachment3D` / `Marker3D` with null guards.
029: 029: Deliver live-orbit sunset title screen with `Play / Continue`.
030: 030: Implement real `Low`, `Medium`, and `High` quality presets.
031: 031: Clamp DPR on HiDPI/mobile viewports to protect frame pacing.
032: 032: Provide toggleable telemetry overlay (FPS, ms, camera, draw calls).
033: 033: Add `Respawn / Unstuck` recovery and JSON settings persistence.
034: 034: Expand `WorldCity.tscn` across 7 coastal and embassy districts.
035: 035: Clone embassies with 90-degree Y rotation and shared trim variants.
036: 036: Configure `OccluderInstance3D` and `VisibilityRange` culling.
037: 037: Verify `.github/workflows/*` and GitHub Pages cache-busting.
038: 038: Confirm `Ctrl+F5` hard-refresh matches local Godot editor mood.
039: 039: Include exact commit SHAs, rollback commands, and 3-min check.
040: 040: End of executive ledger header — expanding to full realism checks.
041: 041: Audit Hero root transform and Y-up orientation on spawn.
042: 042: Confirm Hero feet sit flush on quay stone without hover.
043: 043: Tune `AnimationTree` crossfade weights for zero foot-skating.
044: 044: Match locomotion blend speeds to actual horizontal travel.
045: 045: Align Jump launch, Fall apex, and Land knee compression.
046: 046: Sync LMB attack anticipation and hitbox window precisely.
047: 047: Tune RMB block/parry stance and stamina drain feedback.
048: 048: Clamp combat hit-stop to 2–4 frames with safe timer cleanup.
049: 049: Apply restrained directional camera shake with exponential decay.
050: 050: Guard every node/socket lookup with explicit null checks.
051: 051: Prevent spring-arm camera clipping inside harbour alleys.
052: 052: Smoothly interpolate camera FOV during sprint and combat.
053: 053: Separate Hero skin, cloth, leather, metal, and hair materials.
054: 054: Calibrate skin roughness to prevent wet plastic specular glare.
055: 055: Blend micro-normal fabric weave on coats, capes, and packs.
056: 056: Verify `BoneAttachment3D` weapon grip during sprint and swing.
057: 057: Give Enemy 1 and Enemy 2 clear silhouette contrast at dusk.
058: 058: Add subtle idle breathing and look-at bounds to all 4 NPCs.
059: 059: Keep Quest HUD compact and readable over golden-hour sky.
060: 060: Add subtle backing scrim behind `[E]` interaction prompts.
061: 061: Preload footsteps, waves, wind, combat, and UI audio buses.
062: 062: Support mute toggles and volume sliders with persistence.
063: 063: Verify `District_HarbourQuay` docks, cranes, and bollards.
064: 064: Verify `District_OldQuarter` stairs, arches, and alleys.
065: 065: Verify `District_EmbassyRow` gates, crests, and courtyards.
066: 066: Verify `District_MarketPromenade` stalls and sightlines.
067: 067: Verify `District_CliffWatch` parapets and beacon glow.
068: 068: Verify `District_OuterSuburbs` low-LOD massing blocks.
069: 069: Verify `District_CoastalHinterland` ridges and coves.
070: 070: Sync `scenes/world/world_expansion_manifest.json` with counts.
071: 071: Eliminate Z-fighting on stairs, plinths, and quay seams.
072: 072: Add wet-to-dry roughness gradient along waterline pilings.
073: 073: Blend coastal cliffs with slope/height moss transitions.
074: 074: Layer distant mountains into warm sunset atmospheric fog.
075: 075: Tune ocean normal ripples for coherent sunset sun glitter.
076: 076: Balance shoreline foam, depth tint, caustics, and hull wake.
077: 077: Gate lantern and window emissives to crisp HDR thresholds.
078: 078: Confirm zero WebGL2 shader compilation warnings in console.
079: 079: Verify `Low`/`Medium`/`High` presets alter lighting and LODs live.
080: 080: Confirm zero 404s on `.wasm`, `.pck`, or texture assets.
081: 081: Audit `.import` compression for WebGL VRAM stability.
082: 082: Confirm `OccluderInstance3D` reduces hidden street draws.
083: 083: Use Pixel Dither distance fade on `VisibilityRange` layers.
084: 084: Enforce typed GDScript and cached `@onready` references.
085: 085: Throttle off-screen NPC/enemy AI ticks for CPU headroom.
086: 086: Ensure Arabic/English UI labels never overflow buttons.
087: 087: Test responsive HUD layouts at 720p, 1080p, and split panes.
088: 088: Verify custom ember/coastal loading frame replaces raw bar.
089: 089: Keep `README.md` aligned with actual build and controls.
090: 090: Archive exact commit SHAs for Stages 0–7 in handoff report.
091: 091: Provide copy-pasteable `git revert` / `git reset` commands.
092: 092: Document exact Hero, Enemy, NPC, animation, and bone paths.
093: 093: Separate shipped WebGL realism from deferred features.
094: 094: Report VRAM delta, peak draw calls, and 57–60 FPS pacing.
095: 095: Include 3-minute tomorrow morning verification steps.
096: 096: Confirm zero unmerged conflict markers in repository.
097: 097: Confirm zero stray debug cubes or orphan test scripts.
098: 098: Confirm zero fabricated claims in final handoff report.
099: 099: Confirm pride-worthy exterior storefront on GitHub Pages.
100: 100: Proceed to realism checks 101–1424.
...
1423: 1423: End of Master Prompt Constitution & Realism Addendum.
1424: ================================================================================
1425: 1425: BestPrompt 01 (Wet/Dry PBR & Contact AO): Audit `WorldCity.tscn` and district materials for dry (0.82-0.92) vs. wet (0.10-0.22) roughness contrast and contact AO.
1426: 1426: BestPrompt 02 (Sunset Lighting & Shadows): Calibrate single `DirectionalLight3D` golden-hour rim vs. cool fill, `shadow_bias`/`normal_bias`, ACES Filmic, and fog.
1427: 1427: BestPrompt 03 (Character Rig & Socket): Eliminate foot-skating, add landing hip/knee compression, lock `BoneAttachment3D` grip, and clamp NPC head-turns.
1428: 1428: BestPrompt 04 (WebGL Ocean & Emissives): Tune ocean ripples, Fresnel, foam, caustics, and cyan wake without planar reflections; gate lantern/window HDR bloom.
1429: 1429: BestPrompt 05 (Combat Juice & Focus): Refine LMB/RMB timing, 2-4 frame hit-stop, shake decay, `[E]` scrims, and canvas focus across menus/tabs.
1430: 1430: BestPrompt 06 (Profiling & Handoff): Compare draw calls/VRAM/ms across Low/Med/High, isolate in `_quarantine/`, update `MISSING_ASSETS.md`, and verify `Ctrl+F5`.
1431: 1431: HookPrompt 01 (Opening Hook): Write a 1-sentence premise framing Ascent of Embers as a treaty-haunted harbour on the brink of ember-tide.
1432: 1432: HookPrompt 02 (Inciting Mystery): Anchor the first quest around a sealed embassy lantern that flickers only when ships carry contraband.
1433: 1433: HookPrompt 03 (Tagline Craft): Draft 3 concise taglines emphasizing coastal tension, ember light, and blade weight without clichés.
1434: 1434: HookPrompt 04 (Cold Open Framing): Start the live orbit on a lone lanterned hull before revealing the hero silhouette on the quay.
1435: 1435: HookPrompt 05 (Stakes Escalation): Tie each district's rumor to a tangible change in harbour patrol density or lantern color.
1436: 1436: HookPrompt 06 (Faction Tension): Give Embassy Row competing crests and conflicting dock manifests that players can overhear.
1437: 1437: HookPrompt 07 (Unreliable Narrator): Plant subtle contradictions between harbour ledger notes and NPC alibis.
1438: 1438: HookPrompt 08 (Forbidden Zone Tease): Frame CliffWatch beacon towers as visible landmarks that reward curiosity without walls.
1439: 1439: HookPrompt 09 (Personal Debt): Give the hero an unresolved oath tied to the missing courier whose cloak hangs by the docks.
1440: 1440: HookPrompt 10 (Ticking Clock): Use sunset-to-dusk progression as a mood timer that heightens urgency in alleys.
1441: 1441: HookPrompt 11 (NPC 01 — Dockmaster): Voice a pragmatic harbourmaster who trades rumors for cleared mooring lines.
1442: 1442: HookPrompt 12 (NPC 02 — Archivist): Voice a cautious envoy clerk guarding burned consular seals.
1443: 1443: HookPrompt 13 (NPC 03 — Smuggler): Voice a sharp-tongued boatman offering risky shortcuts across the cove.
1444: 1444: HookPrompt 14 (NPC 04 — Bellringer): Voice a superstitious watchkeeper who reads omens in bell echo decay.
1445: 1445: HookPrompt 15 (Enemy 01 Archetype): Define the first enemy silhouette as a disciplined quay enforcer with readable telegraphs.
1446: 1446: HookPrompt 16 (Enemy 02 Archetype): Define the second enemy as a nimble dock-raider who pressures flanks.
1447: 1447: HookPrompt 17 (Environmental Storytelling): Place overturned crates, wax seals, and chalked arrows to guide exploration organically.
1448: 1448: HookPrompt 18 (Diegetic Clueing): Use wind-blown banners and lantern angles to hint at hidden courtyards.
1449: 1449: HookPrompt 19 (Micro-Lore Notes): Keep codex/note snippets under 40 words so WebGL players never hit reading walls.
1450: 1450: HookPrompt 20 (Moral Choice Framing): Present small, legible trade-offs (protecting a witness vs. seizing a manifest).
1451: 1451: HookPrompt 21 (Act I Promise): Define the opening 3-minute loop: arrive, inspect, clash, and unlock a harbour secret.
1452: 1452: HookPrompt 22 (Act II Twist): Reveal that the embassy blockade protects a sunken relay rather than gold.
1453: 1453: HookPrompt 23 (Act III Climax Hook): Build toward a lighthouse/quay standoff framed against maximum ember contrast.
1454: 1454: HookPrompt 24 (Signature Motif): Repeat a three-note brass/bell motif whenever embassy intrigue spikes.
1455: 1455: HookPrompt 25 (Weapon Lore): Tie the hero's blade markings to an older shipyard guild with a clear parry identity.
1456: 1456: HookPrompt 26 (District Identity — Quay): Characterize HarbourQuay by tar, salt brine, crane shadows, and contraband whispers.
1457: 1457: HookPrompt 27 (District Identity — Old Quarter): Characterize OldQuarter by claustrophobic stairs, laundry lines, and secret thresholds.
1458: 1458: HookPrompt 28 (District Identity — Embassy Row): Characterize EmbassyRow by ceremonial stone, silent guards, and gilded shutters.
1459: 1459: HookPrompt 29 (District Identity — Market): Characterize MarketPromenade by spice awnings, haggling beats, and sightline landmarks.
1460: 1460: HookPrompt 30 (District Identity — CliffWatch): Characterize CliffWatch by wind shear, signal braziers, and panoramic vistas.
1461: 1461: HookPrompt 31 (District Identity — Suburbs): Characterize OuterSuburbs by unfinished foundations and refugee campfires.
1462: 1462: HookPrompt 32 (District Identity — Hinterland): Characterize CoastalHinterland by sea stacks, coves, and wreck ribs.
1463: 1463: HookPrompt 33 (Social Proof Blurb): Write a store-ready 2-line pitch highlighting 60 FPS WebGL coastal exploration.
1464: 1464: HookPrompt 34 (Trailer Beat 01): Open on amber horizon reflections cutting across wet cobbles.
1465: 1465: HookPrompt 35 (Trailer Beat 02): Match a blade parry spark to a sharp percussion hit and brief hit-stop.
1466: 1466: HookPrompt 36 (Trailer Beat 03): Whip-pan from a moored hull up to towering embassy arches.
1467: 1467: HookPrompt 37 (Trailer Beat 04): Show a crowded market lane parting as the hero sprints toward `[E]` objective.
1468: 1468: HookPrompt 38 (Trailer Beat 05): End on a silhouette holding the quay edge as distant beacons ignite.
1469: 1469: HookPrompt 39 (Curiosity Gap): Leave one locked consular gate visibly wired to a future district key.
1470: 1470: HookPrompt 40 (Rumour Board): Rotate short NPC lines so revisiting districts feels alive without extra assets.
1471: 1471: HookPrompt 41 (Contrasting Tone): Balance gritty dock survival with melancholic architectural grandeur.
1472: 1472: HookPrompt 42 (Boss/Duel Tease): Hint at a masked harbour arbiter through graffiti and intercepted orders.
1473: 1473: HookPrompt 43 (Discovery Reward): Reward rooftop/ledge climbs with a vantage view and a lore shard.
1474: 1474: HookPrompt 44 (Memory Anchor): Name three unforgettable spots players will reference when recommending the game.
1475: 1475: HookPrompt 45 (Dialogue Rhythm): Keep `[E]` exchanges punchy, characterful, and skippable with zero input lock.
1476: 1476: HookPrompt 46 (Cultural Texture): Ground greetings, currencies, and oaths in maritime trade vocabulary.
1477: 1477: HookPrompt 47 (Shadowed Antagonist): Keep the mastermind off-screen in v1 while making their influence unmistakable.
1478: 1478: HookPrompt 48 (Weather as Story): Treat sea mist and ember gusts as omens rather than pure RNG.
1479: 1479: HookPrompt 49 (Quest Objective Polish): Rewrite dry task text into evocative 4–7 word HUD directives.
1480: 1480: HookPrompt 50 (First-Session Payoff): Deliver a memorable environmental reveal within 90 seconds of gameplay.
1481: 1481: HookPrompt 51 (Second-Session Hook): Plant a ciphered manifest that points back to an earlier NPC.
1482: 1482: HookPrompt 52 (Foreshadowing Props): Place broken astrolabes and quenched torches near future arena sites.
1483: 1483: HookPrompt 53 (Rival Perspective): Show an enemy patrol reacting to lantern light rather than omniscient radar.
1484: 1484: HookPrompt 54 (Safe-Haven Warmth): Make one tavern/alcove feel unmistakably calmer in audio and lighting.
1485: 1485: HookPrompt 55 (Legend of the Embers): Define the in-world myth explaining why ash falls at low tide.
1486: 1486: HookPrompt 56 (Visual Metaphor): Mirror fractured alliances through cracked arches and split banners.
1487: 1487: HookPrompt 57 (Audio Storytelling): Layer distant foghorns beneath tense alley skirmishes.
1488: 1488: HookPrompt 58 (Player Agency): Let players choose stealthy alley bypass or direct quay engagement.
1489: 1489: HookPrompt 59 (Cliffhanger Beat): End the current vertical slice on a lantern signal answering from the horizon.
1490: 1490: HookPrompt 60 (Shareable Clip Moment): Design one clean traversal-to-parry sequence built for 15-second captures.
1491: 1491: HookPrompt 61 (Glossary Restraint): Cap in-world terms to 5 memorable nouns so newcomers stay oriented.
1492: 1491: HookPrompt 62 (Betrayal Seed): Hint that the cleanest embassy ledger belongs to the most compromised envoy.
1493: 1493: HookPrompt 63 (Shipwreck Lore): Turn a grounded hull into a silent monument to a botched blockade.
1494: 1494: HookPrompt 64 (Bounty/Contract Board): Frame optional encounters as sealed harbour writs.
1495: 1495: HookPrompt 65 (Sensory Contrast): Pair harsh gull/iron clangs with soft evening tide wash.
1496: 1496: HookPrompt 66 (Epilogue Promise): Outline what opens in the next build without claiming unshipped features.
1497: 1497: HookPrompt 67 (Subtitle & Title Card): Craft an evocative chapter card for entering Embassy Row.
1498: 1498: HookPrompt 68 (NPC Banter): Add reactive one-liners after defeating nearby raiders.
1499: 1499: HookPrompt 70 (Landmark Naming): Give docks, gates, and piers distinct names that aid memory.
1500: 1500: HookPrompt 71 (Mystery Escalation): Turn missing lanterns into a trail leading toward the sea wall.
1501: 1501: HookPrompt 72 (Combat Identity): Frame parrying as reading an envoy's dueling cadence.
1502: 1502: HookPrompt 73 (World Continuity): Keep destroyed crates or solved switches consistent across respawns where safe.
1503: 1503: HookPrompt 74 (Emotional Beat): Give the hero a quiet pause animation when overlooking the bay.
1504: 1504: HookPrompt 75 (Press Kit Intro): Write a crisp paragraph for showcase posts without hype inflation.
1505: 1505: HookPrompt 76 (Faction Crests): Describe color-coded banners readable at 60 FPS WebGL distances.
1506: 1506: HookPrompt 77 (Rumour vs. Truth): Contrast dockside songs with official harbour proclamations.
1507: 1507: HookPrompt 78 (Verticality Tease): Use rooftops and crane gantries to suggest hidden smuggling routes.
1508: 1508: HookPrompt 79 (Tension Release): Reward combat clears with calm ambient swells and fading embers.
1509: 1509: HookPrompt 80 (Collectible Meaning): Make each found seal unlock a line of city history rather than bloat.
1510: 1510: HookPrompt 81 (Opening Choice): Let the player pick a starting harbour vantage on first entry.
1511: 1511: HookPrompt 82 (Guard Patrol Story): Show why sentries double-check shipments after sundown.
1512: 1512: HookPrompt 83 (Architectural Memory): Tie a ruined bell-tower to a past naval truce.
1513: 1513: HookPrompt 84 (Micro-Tension UI): Keep low-health/stamina cues subtle and diegetic without clutter.
1514: 1514: HookPrompt 85 (Community Hook): Pose one lore question in `README.md` to spark player theories.
1515: 1515: HookPrompt 86 (Season/Tide Shift): Plan future tide-state variations that alter quay access.
1516: 1516: HookPrompt 87 (NPC Gratitude): Vary interaction tones as trust rises across districts.
1517: 1517: HookPrompt 88 (Silhouette Readability): Ensure bosses/elites stay recognizable even in heavy mist.
1518: 1518: HookPrompt 89 (Pacing Guardrail): Alternate quiet exploration beats with short, crisp skirmishes.
1519: 1519: HookPrompt 90 (Final Hook Audit): Verify every narrative tease maps to a real scene or honest `MISSING_ASSETS.md` entry.
1520: ================================================================================