extends Node3D
## Spawns 132 living NPCs: 12 named story characters and 120 townsfolk,
## merchants, guards, dockworkers, farmers, patrols, and tavern patrons across
## the seven Pinewatch districts, three outer settlements, and outer roads.
## Three LOD tiers: full detail within 60 m, throttled walking and hidden small
## details from 60 m to 180 m, and hidden/frozen beyond 180 m.

const Layout = preload("res://scripts/WorldLayout.gd")
const NPCControllerScript = preload("res://scripts/NPCController.gd")

const LOD_DISTANCE := 60.0
const DORMANT_DISTANCE := 180.0
const MAJOR_COUNT_EXPECTED := 12
const TOWNSFOLK_COUNT := 120

## Safe walking corridor between the inner wall (45.0 m) and outer buildings.
const RING_STREET_RADIUS := 45.72

const TOWNSFOLK_NAMES: Array[String] = [
	"Ada", "Bram", "Cora", "Dain", "Eda", "Finn", "Greta", "Hale", "Iris", "Jory", "Kira",
	"Liam", "Mina", "Nolan", "Orla", "Pell", "Quin", "Rhea", "Soren", "Talia", "Ulric", "Vera",
	"Wynn", "Yara", "Zeke", "Ansel", "Bryn", "Calla", "Doran", "Elsa", "Fenn", "Gilda", "Hugo",
	"Ines", "Joss", "Kaela", "Lorne", "Mira", "Ned", "Opal", "Pieta", "Quill", "Ronan", "Sage",
	"Tova", "Una", "Vance", "Willa", "Enid", "Tobin", "Maren", "Oswin", "Lysa", "Corin"
]

const SURNAMES: Array[String] = [
	"Ashford", "Briar", "Crane", "Dunmore", "Eldwyn", "Farrow", "Greaves", "Holloway",
	"Ironwood", "Juniper", "Kestrel", "Lancaster", "Moss", "Northgate", "Oakhart", "Pike",
	"Quarry", "Redfern", "Stonebrook", "Thorn", "Underhill", "Vale", "Whitlock", "Ymber"
]

## Safe open-air spots on the Citadel lanes and plazas (offset from city center).
const CITY_WORK_LANES: Array[Vector2] = [
	Vector2(15.5, 1.3), Vector2(-15.5, 1.3), Vector2(21.0, 1.3), Vector2(-21.0, 1.3),
	Vector2(27.0, 1.3), Vector2(-27.0, 1.3), Vector2(33.0, 1.3), Vector2(-33.0, 1.3),
	Vector2(39.0, 1.1), Vector2(-39.0, 1.1),
	Vector2(1.4, 8.6), Vector2(-1.4, 8.6), Vector2(1.4, 18.8), Vector2(-1.4, 18.8),
	Vector2(1.4, -8.6), Vector2(-1.4, -8.6), Vector2(1.4, -18.6), Vector2(-1.4, -18.6),
	Vector2(13.4, 3.6), Vector2(11.6, 6.0), Vector2(6.2, 10.2), Vector2(9.4, 10.6),
	Vector2(-12.6, 6.2), Vector2(-11.2, 9.4)
]

const CITY_EVENING_SLOTS: Array[Vector2] = [
	Vector2(23.2, -1.2), Vector2(25.3, -1.2), Vector2(24.3, 0.7), Vector2(22.0, 0.8), Vector2(26.4, 0.5),
	Vector2(28.0, -1.2), Vector2(29.4, 0.6), Vector2(20.4, -1.0), Vector2(20.8, 0.9), Vector2(18.4, 0.7),
	Vector2(31.0, -1.1), Vector2(32.4, 0.7), Vector2(16.2, 0.8), Vector2(17.6, -1.1), Vector2(33.8, -0.4),
	Vector2(14.2, 0.9)
]

const NAMED_CITY_WORK := {
	"maren_voss": Vector2(13.8, 1.3),
	"cassian_vey": Vector2(15.4, -1.3),
	"tamsin_quickcoin": Vector2(10.8, 5.2),
	"torren_ash": Vector2(-11.8, 8.4),
	"seraphine_dusk": Vector2(24.4, -1.2)
}

const SETTLEMENT_ARCHETYPES := {
	"mistlake": ["fisher", "dockhand", "market_vendor", "fisher", "dockhand", "wanderer", "merchant", "fisher"],
	"cinder": ["canyon_miner", "citadel_guard", "canyon_miner", "market_vendor", "wanderer", "canyon_miner", "blacksmith_apprentice"],
	"highwatch": ["monk", "monk", "monk", "citadel_guard", "wanderer", "monk"]
}

## 91 city townsfolk spread over the seven districts. 22 + 12 + 20 + 10 + 8 + 7 + 12 = 91.
const CITY_ZONES: Array[Dictionary] = [
	{"id": "bazaar", "count": 22, "archetypes": ["market_vendor", "merchant", "dockhand", "merchant", "market_vendor", "wanderer", "merchant"]},
	{"id": "noble", "count": 12, "archetypes": ["noble_servant", "citadel_guard", "noble_servant", "wanderer"]},
	{"id": "slums", "count": 20, "archetypes": ["wanderer", "carpenter", "street_patrol", "wanderer", "tavern_patron", "carpenter"]},
	{"id": "farms", "count": 10, "archetypes": ["farmer", "farmer", "stablehand", "farmer", "wanderer"]},
	{"id": "harbor", "count": 8, "archetypes": ["dockhand", "dockhand", "fisher", "merchant"]},
	{"id": "forge", "count": 7, "archetypes": ["blacksmith_apprentice", "citadel_guard", "blacksmith_apprentice", "wanderer"]},
	{"id": "core", "count": 12, "archetypes": ["citadel_guard", "tavern_patron", "wanderer", "market_vendor", "street_patrol", "stablehand"]}
]

## Road teamsters and patrols. Point ranges stay outside the city walls.
const ROAD_ROUTES: Array[Dictionary] = [
	{"road": 0, "start": 0, "end": 4},
	{"road": 1, "start": 0, "end": 4},
	{"road": 2, "start": 3, "end": 8},
	{"road": 4, "start": 0, "end": 4}
]

const ROAD_ARCHETYPES: Array[String] = ["teamster", "teamster", "street_patrol", "merchant", "teamster", "street_patrol", "teamster", "merchant"]

var npcs: Array = []
var lod_distance: float = LOD_DISTANCE
var dormant_distance: float = DORMANT_DISTANCE
var major_count: int = 0
var townsfolk_count: int = 0
var lod_tier_counts: Dictionary = {0: 0, 1: 0, 2: 0}
var _by_id: Dictionary = {}
var _terrain: Node = null
var _characters: Array = []
var _archetypes: Array = []
var _archetype_by_id: Dictionary = {}
var _lod_timer: float = 0.0


static func _web_light() -> bool:
	return RenderingServer.get_current_rendering_method() == "gl_compatibility"


func _ready() -> void:
	add_to_group("npc_manager")
	if _web_light():
		# WebGL: keep the named characters and half of the townsfolk, with
		# shorter draw distances, so the frame rate stays usable.
		lod_distance = 38.0
		dormant_distance = 78.0
	_terrain = get_node_or_null("../Terrain")
	_load_characters()
	if _characters.is_empty():
		push_error("NPCManager: characters.json is missing or empty.")
	_spawn_major_characters()
	_spawn_townsfolk()
	print("NPCManager: spawned %d NPCs (%d major, %d townsfolk), Pinewatch districts 7 + outer roads, LOD full<=%dm throttled<=%dm hidden>%dm" % [npcs.size(), major_count, townsfolk_count, int(lod_distance), int(dormant_distance), int(dormant_distance)])


func _load_characters() -> void:
	var file := FileAccess.open("res://data/characters.json", FileAccess.READ)
	if file == null:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	if not parsed is Dictionary:
		return
	var data := parsed as Dictionary
	var majors_value: Variant = data.get("major_characters", [])
	var archetypes_value: Variant = data.get("townsfolk_archetypes", [])
	if majors_value is Array:
		_characters = majors_value as Array
	if archetypes_value is Array:
		_archetypes = archetypes_value as Array
	for item in _archetypes:
		if item is Dictionary:
			var archetype := item as Dictionary
			_archetype_by_id[String(archetype.get("id", ""))] = archetype


func _ground_position(pad_id: String, offset: Vector2) -> Vector3:
	var x := 0.0
	var z := 0.0
	var y := Layout.get_pad_height("pinewatch")
	if pad_id == "roads":
		x = Layout.CITY_CENTER.x + offset.x
		z = Layout.CITY_CENTER.y + offset.y
	else:
		var center := Layout.get_pad_center(pad_id)
		x = center.x + offset.x
		z = center.y + offset.y
		y = Layout.get_pad_height(pad_id)
	if _terrain != null and _terrain.has_method("get_height_at"):
		y = float(_terrain.call("get_height_at", x, z))
	return Vector3(x, y + 0.06, z)


func _ring_offset(angle: float, radius: float) -> Vector2:
	return Vector2(cos(angle), sin(angle)) * radius


func _settlement_ring(index: int, radius: float, phase: float = 0.0) -> Vector2:
	var angle := TAU * float(index % 12) / 12.0 + phase
	return Vector2(cos(angle), sin(angle)) * radius


func _city_slot(index: int) -> Vector2:
	return CITY_WORK_LANES[index % CITY_WORK_LANES.size()]


func _city_zone_work_offset(zone_id: String, index: int, count: int) -> Vector2:
	match zone_id:
		"bazaar":
			var half_count := 11
			var pair_index := index / 2
			var t := (float(pair_index) + 0.5) / float(half_count)
			if index % 2 == 0:
				return _ring_offset(lerpf(0.24, 1.46, t), 51.55)
			return _ring_offset(lerpf(0.26, 1.44, t), RING_STREET_RADIUS)
		"noble":
			return _ring_offset(lerpf(3.40, 4.42, (float(index) + 0.5) / float(count)), RING_STREET_RADIUS)
		"slums":
			return _ring_offset(lerpf(4.90, 6.04, (float(index) + 0.5) / float(count)), RING_STREET_RADIUS)
		"farms":
			return _ring_offset(lerpf(1.80, 2.86, (float(index) + 0.5) / float(count)), 52.7)
		"harbor":
			return _ring_offset(lerpf(3.42, 4.52, (float(index) + 0.5) / float(count)), 16.8)
		"forge":
			return _ring_offset(lerpf(1.98, 2.88, (float(index) + 0.5) / float(count)), 16.8)
		_:
			return CITY_WORK_LANES[index % CITY_WORK_LANES.size()]


func _city_patrol_points() -> Array[Vector3]:
	var points: Array[Vector3] = []
	for i in range(12):
		var angle := TAU * float(i) / 12.0 + 0.08
		points.append(_ground_position("pinewatch", _ring_offset(angle, RING_STREET_RADIUS)))
	return points


func _settlement_work_offset(pad_id: String, index: int) -> Vector2:
	var radius := 3.2 + float(index % 3) * 0.45
	return _settlement_ring(index, radius, 0.35 + float(index % 5) * 0.13)


func _settlement_evening_offset(index: int) -> Vector2:
	return _settlement_ring(index, 2.45 + float(index % 2) * 0.30, 0.20)


func _settlement_home_offset(index: int) -> Vector2:
	return _settlement_ring(index, 4.0 + float(index % 3) * 0.25 + 0.35, 0.45)


func _make_config(npc_id: String, display_name: String, role: String, faction: String, archetype_id: String, is_major: bool, pad_id: String, index: int, work_offset: Vector2, evening_offset: Vector2, home_offset: Vector2, extra: Dictionary = {}) -> Dictionary:
	var config := {
		"id": npc_id,
		"display_name": display_name,
		"role": role,
		"faction": faction,
		"archetype_id": archetype_id,
		"is_major": is_major,
		"settlement_id": pad_id,
		"work_pos": _ground_position(pad_id, work_offset),
		"evening_pos": _ground_position(pad_id, evening_offset),
		"home_pos": _ground_position(pad_id, home_offset),
		"terrain": _terrain,
		"phase": float(index) * 0.61
	}
	for key in extra.keys():
		config[key] = extra[key]
	return config


func _spawn_major_characters() -> void:
	for i in range(_characters.size()):
		var item: Variant = _characters[i]
		if not item is Dictionary:
			continue
		var character := item as Dictionary
		var npc_id := String(character.get("id", "major_%d" % i))
		var pad_id := String(character.get("settlement", "pinewatch"))
		var work_offset := Vector2.ZERO
		var evening_offset := Vector2.ZERO
		var home_offset := Vector2.ZERO
		if pad_id == "pinewatch":
			work_offset = NAMED_CITY_WORK.get(npc_id, _city_slot(i)) as Vector2
			evening_offset = CITY_EVENING_SLOTS[i % CITY_EVENING_SLOTS.size()]
			home_offset = work_offset + Vector2(0.8, 0.5)
		else:
			work_offset = _settlement_work_offset(pad_id, i + 1)
			evening_offset = _settlement_evening_offset(i + 1)
			home_offset = _settlement_home_offset(i + 1)
		var config := _make_config(
			npc_id,
			String(character.get("name", npc_id)),
			String(character.get("role", "Story Character")),
			String(character.get("faction", "")),
			"",
			true,
			pad_id,
			i,
			work_offset,
			evening_offset,
			home_offset,
			{
				"greeting": String(character.get("greeting", "")),
				"description": String(character.get("description", "")),
				"luck": "story"
			}
		)
		_spawn_npc(config)
		major_count += 1


func _archetype_info(archetype_id: String, pick_index: int) -> Dictionary:
	var archetype: Dictionary = _archetype_by_id.get(archetype_id, {}) as Dictionary
	var archetype_name := String(archetype.get("name", "Townsfolk"))
	var factions_value: Variant = archetype.get("factions", [])
	var faction := ""
	if factions_value is Array:
		var factions := factions_value as Array
		if not factions.is_empty():
			faction = String(factions[pick_index % factions.size()])
	var lines_value: Variant = archetype.get("lines", [])
	var lines: Array = []
	if lines_value is Array:
		lines = lines_value as Array
	return {"name": archetype_name, "faction": faction, "lines": lines}


func _townsfolk_name(seed_value: int, local_index: int) -> String:
	var first_name: String = TOWNSFOLK_NAMES[(seed_value * 7 + local_index * 3) % TOWNSFOLK_NAMES.size()]
	var surname: String = SURNAMES[(seed_value * 5 + local_index * 2 + 3) % SURNAMES.size()]
	return "%s %s" % [first_name, surname]


func _spawn_townsfolk() -> void:
	# 120 townsfolk: 91 city + 8 outer roads + 21 in outer settlements.
	var city_index := 0
	for zone in CITY_ZONES:
		var zone_id := String(zone.get("id", "core"))
		var zone_count := int(zone.get("count", 0))
		var archetype_list: Array = zone.get("archetypes", []) as Array
		for local_index in range(zone_count):
			var archetype_id := "wanderer"
			if not archetype_list.is_empty():
				archetype_id = String(archetype_list[local_index % archetype_list.size()])
			var info := _archetype_info(archetype_id, local_index)
			var archetype_name := String(info["name"])
			var lines: Array = info["lines"] as Array
			var work_offset := _city_zone_work_offset(zone_id, local_index, zone_count)
			var evening_slot: Vector2 = CITY_EVENING_SLOTS[(city_index + 3) % CITY_EVENING_SLOTS.size()]
			evening_slot += Vector2(0.16 * float(city_index % 3), 0.12 * float(city_index % 2))
			var home_offset := work_offset + Vector2(0.85, 0.65)
			var extra := {"lines": lines}
			if archetype_id == "street_patrol":
				extra["patrol_points"] = _city_patrol_points()
			var config := _make_config(
				"townsfolk_pinewatch_%02d" % (city_index + 1),
				_townsfolk_name(city_index, local_index),
				archetype_name,
				String(info["faction"]),
				archetype_id,
				false,
				"pinewatch",
				city_index + 20,
				work_offset,
				evening_slot,
				home_offset,
				extra
			)
			if not _web_light() or city_index % 2 == 0:
				_spawn_npc(config)
				townsfolk_count += 1
			city_index += 1

	# Eight teamsters and patrols walking the outer roads.
	for i in range(ROAD_ARCHETYPES.size()):
		var route: Dictionary = ROAD_ROUTES[i % ROAD_ROUTES.size()]
		var road: Array = Layout.ROADS[int(route.get("road", 0))] as Array
		var start_i := int(route.get("start", 0))
		var end_i := int(route.get("end", road.size() - 1))
		var world_points: Array[Vector2] = []
		for point_i in range(start_i, end_i + 1):
			world_points.append(road[point_i] as Vector2)
		if world_points.size() < 2:
			continue
		var offsets: Array[Vector2] = []
		for world_point in world_points:
			offsets.append(world_point - Layout.CITY_CENTER)
		var patrol_world: Array[Vector3] = []
		for offset in offsets:
			patrol_world.append(_ground_position("roads", offset))
		var archetype_id := ROAD_ARCHETYPES[i]
		var info := _archetype_info(archetype_id, i)
		var config := _make_config(
			"townsfolk_roads_%02d" % (i + 1),
			_townsfolk_name(i + 50, i),
			String(info["name"]),
			String(info["faction"]),
			archetype_id,
			false,
			"roads",
			100 + i,
			offsets[0],
			offsets[offsets.size() - 1],
			offsets[0],
			{"lines": info["lines"], "patrol_points": patrol_world}
		)
		if not _web_light() or i % 2 == 0:
			_spawn_npc(config)
			townsfolk_count += 1

	# Outer settlements: Mistlake 8, Cinder Canyon 7, Highwatch 6.
	var settlement_plan: Array[String] = []
	for i in range(8):
		settlement_plan.append("mistlake")
	for i in range(7):
		settlement_plan.append("cinder")
	for i in range(6):
		settlement_plan.append("highwatch")
	var per_pad_index: Dictionary = {"mistlake": 0, "cinder": 0, "highwatch": 0}
	for i in range(settlement_plan.size()):
		var pad_id: String = settlement_plan[i]
		var local_index: int = int(per_pad_index.get(pad_id, 0))
		per_pad_index[pad_id] = local_index + 1
		var archetype_id := "wanderer"
		var list_value: Variant = SETTLEMENT_ARCHETYPES.get(pad_id, [])
		if list_value is Array:
			var list := list_value as Array
			if not list.is_empty():
				archetype_id = String(list[local_index % list.size()])
		var info := _archetype_info(archetype_id, local_index)
		var config := _make_config(
			"townsfolk_%s_%02d" % [pad_id, local_index + 1],
			_townsfolk_name(i + 70, local_index),
			String(info["name"]),
			String(info["faction"]),
			archetype_id,
			false,
			pad_id,
			i + 130,
			_settlement_work_offset(pad_id, local_index + 3),
			_settlement_evening_offset(local_index + 3),
			_settlement_home_offset(local_index + 3),
			{"lines": info["lines"]}
		)
		if not _web_light() or i % 2 == 0:
			_spawn_npc(config)
			townsfolk_count += 1


func _spawn_npc(config: Dictionary) -> void:
	var npc := NPCControllerScript.new() as Node3D
	npc.name = "NPC_" + String(config.get("id", "npc"))
	add_child(npc)
	npc.call("setup", config)
	# Start hidden and frozen until the first LOD pass assigns a tier.
	npc.call("set_lod_tier", 2)
	npcs.append(npc)
	_by_id[String(config.get("id", ""))] = npc


func _process(delta: float) -> void:
	_lod_timer -= delta
	if _lod_timer > 0.0:
		return
	_lod_timer = 0.3
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var player_pos := player.global_position
	var counts: Dictionary = {0: 0, 1: 0, 2: 0}
	for npc in npcs:
		if npc == null:
			continue
		var node := npc as Node3D
		var offset := node.global_position - player_pos
		offset.y = 0.0
		var distance := offset.length()
		var tier := 2
		if distance <= lod_distance:
			tier = 0
		elif distance <= dormant_distance:
			tier = 1
		counts[tier] = int(counts[tier]) + 1
		if int(node.call("get_lod_tier")) != tier:
			node.call("set_lod_tier", tier)
	lod_tier_counts = counts


func get_lod_tier_counts() -> Dictionary:
	return lod_tier_counts.duplicate()


func get_nearest_interactable(origin: Vector3, max_distance: float = 3.8) -> Node3D:
	var best: Node3D = null
	var best_distance := max_distance
	for npc in npcs:
		if npc == null:
			continue
		var node := npc as Node3D
		if not bool(node.call("can_interact")):
			continue
		var offset := node.global_position - origin
		offset.y *= 0.5
		var distance := offset.length()
		if distance < best_distance:
			best_distance = distance
			best = node
	return best


func get_npc(npc_id: String) -> Node3D:
	if _by_id.has(npc_id):
		var node := _by_id[npc_id] as Node3D
		if is_instance_valid(node):
			return node
	return null


func get_npc_position(npc_id: String) -> Vector3:
	var node := get_npc(npc_id)
	if node != null:
		return node.global_position
	for item in _characters:
		if item is Dictionary:
			var character := item as Dictionary
			if String(character.get("id", "")) == npc_id:
				var pad_id := String(character.get("settlement", "pinewatch"))
				var center := Layout.get_pad_center(pad_id)
				return Vector3(center.x, Layout.get_pad_height(pad_id), center.y)
	return Vector3(Layout.CITY_CENTER.x, Layout.get_pad_height("pinewatch"), Layout.CITY_CENTER.y)


func get_npc_schedule_counts() -> Dictionary:
	var counts: Dictionary = {"work": 0, "evening": 0, "indoors": 0}
	for npc in npcs:
		if npc == null:
			continue
		var node := npc as Node3D
		var state := String(node.call("get_schedule_name"))
		if state == "Indoors":
			counts["indoors"] = int(counts["indoors"]) + 1
		elif state == "Evening":
			counts["evening"] = int(counts["evening"]) + 1
		else:
			counts["work"] = int(counts["work"]) + 1
	return counts
