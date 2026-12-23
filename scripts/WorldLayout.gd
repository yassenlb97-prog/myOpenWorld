extends RefCounted
## Shared world layout used by terrain, scatter, city, NPC, map, and dialogue.
## All coordinates are world X/Z in meters. North is -Z.

const WORLD_HALF := 512.0
const WATER_LEVEL := 0.0
const SPAWN_XZ := Vector2(14.0, 26.0)
const LAKE_CENTER := Vector2(-18.0, -14.0)
const LAKE_RADIUS := 52.0

const CITY_ID := "pinewatch"
const CITY_CENTER := Vector2(108.0, 62.0)
const CITY_RADIUS := 44.0
const CITY_WALL_RADIUS := 44.0
const GATE_WEST_XZ := Vector2(64.0, 62.0)
const GATE_EAST_XZ := Vector2(152.0, 62.0)

## Expanded outer city (doubled footprint: outer wall radius 64 vs inner 44).
const OUTER_WALL_RADIUS := 64.0
const OUTER_GATE_RADIUS := 64.6
const CANAL_RADIUS := 68.5
const CANAL_HALF_WIDTH := 1.9
const CITY_PAD_RADIUS := 72.0

## Flattened building pads. Terrain blends to the pad height inside radius.
const PADS: Array[Dictionary] = [
	{"id": "pinewatch", "name": "Pinewatch Citadel", "center": Vector2(108.0, 62.0), "radius": 72.0, "blend": 14.0, "height": 11.0},
	{"id": "mistlake", "name": "Mistlake Village", "center": Vector2(-92.0, 44.0), "radius": 20.0, "blend": 12.0, "height": 9.2},
	{"id": "cinder", "name": "Cinder Canyon", "center": Vector2(192.0, -122.0), "radius": 22.0, "blend": 14.0, "height": 22.0},
	{"id": "highwatch", "name": "Highwatch Monastery", "center": Vector2(-206.0, -156.0), "radius": 15.0, "blend": 34.0, "height": 48.0},
]

## Seven districts of Pinewatch Citadel (offset from CITY_CENTER).
const CITY_DISTRICTS: Array[Dictionary] = [
	{"id": "keep", "name": "Citadel Keep", "offset": Vector2(0.0, 0.0), "radius": 13.0},
	{"id": "bazaar", "name": "Merchant Bazaar Quarter", "offset": Vector2(33.0, 33.0), "radius": 18.0},
	{"id": "forge", "name": "Forge Row", "offset": Vector2(-11.0, 11.0), "radius": 12.0},
	{"id": "riverfront", "name": "Riverfront Mill & Farms", "offset": Vector2(-34.0, 36.0), "radius": 16.0},
	{"id": "noble", "name": "Noble Terraces", "offset": Vector2(-34.0, -34.0), "radius": 16.0},
	{"id": "slums", "name": "Timber Ward & Slums", "offset": Vector2(32.0, -35.0), "radius": 16.0},
	{"id": "harbor", "name": "Harbor Lighthouse & Docks", "offset": Vector2(-11.0, -11.0), "radius": 14.0},
]

## Dirt roads. First point to last point, straight segments between points.
## Avenues continue inside the walls; bridges carry the north, east, and west
## roads across the canal ring.
const ROADS: Array = [
	# Spawn -> west bridge -> outer west gate -> inner west gate -> keep steps.
	[Vector2(14.0, 26.0), Vector2(24.0, 40.0), Vector2(31.0, 53.0), Vector2(34.5, 62.0), Vector2(44.5, 62.0), Vector2(63.4, 62.0), Vector2(100.5, 62.0)],
	# Spawn -> Mistlake Village.
	[Vector2(14.0, 26.0), Vector2(-10.0, 46.0), Vector2(-40.0, 52.0), Vector2(-68.0, 48.0), Vector2(-92.0, 44.0)],
	# Inner east avenue -> east bridge -> outer east gate -> Cinder Canyon.
	[Vector2(115.5, 62.0), Vector2(152.6, 62.0), Vector2(171.5, 62.0), Vector2(181.5, 62.0), Vector2(190.0, 46.0), Vector2(195.0, 8.0), Vector2(195.0, -40.0), Vector2(193.0, -90.0), Vector2(192.0, -122.0)],
	# Cinder Canyon -> Highwatch Monastery.
	[Vector2(192.0, -122.0), Vector2(150.0, -160.0), Vector2(60.0, -185.0), Vector2(-40.0, -195.0), Vector2(-130.0, -185.0), Vector2(-176.0, -170.0), Vector2(-206.0, -156.0)],
	# Spawn -> north bridge -> outer north gate -> north avenue to the keep.
	[Vector2(14.0, 26.0), Vector2(36.0, 6.0), Vector2(62.0, -12.0), Vector2(84.0, -8.0), Vector2(98.0, -12.0), Vector2(108.0, -11.5), Vector2(108.0, -1.5), Vector2(108.0, 56.0)],
	# South avenue -> south bridge -> outer south gate.
	[Vector2(108.0, 68.0), Vector2(108.0, 125.5), Vector2(108.0, 135.5)],
]


static func get_pad(pad_id: String) -> Dictionary:
	for pad in PADS:
		if String(pad["id"]) == pad_id:
			return pad
	return {}


static func get_pad_center(pad_id: String) -> Vector2:
	var pad := get_pad(pad_id)
	if pad.is_empty():
		return Vector2.ZERO
	return pad["center"] as Vector2


static func get_pad_height(pad_id: String) -> float:
	var pad := get_pad(pad_id)
	if pad.is_empty():
		return 9.0
	return float(pad["height"])


static func is_inside_any_pad(x: float, z: float, margin: float = 0.0) -> bool:
	var point := Vector2(x, z)
	for pad in PADS:
		var center: Vector2 = pad["center"]
		if point.distance_to(center) < float(pad["radius"]) + margin:
			return true
	return false


static func distance_to_roads(x: float, z: float) -> float:
	var point := Vector2(x, z)
	var best := 100000.0
	for road in ROADS:
		var points: Array = road
		for i in range(points.size() - 1):
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			var ab := b - a
			var len_sq := ab.length_squared()
			var t := 0.0
			if len_sq > 0.0001:
				t = clampf((point - a).dot(ab) / len_sq, 0.0, 1.0)
			var closest := a + ab * t
			best = minf(best, point.distance_to(closest))
	return best


static func is_cleared(x: float, z: float, road_clearance: float = 4.2, pad_margin: float = 1.5) -> bool:
	if is_inside_any_pad(x, z, pad_margin):
		return true
	return distance_to_roads(x, z) < road_clearance


static func city_offset(angle: float, radius: float) -> Vector2:
	return Vector2(cos(angle), sin(angle)) * radius


static func district_for_angle(angle: float) -> String:
	var a := wrapf(angle, -PI, PI)
	if a >= 0.11 and a < 1.56:
		return "bazaar"
	if a >= 1.56 and a < 3.03:
		return "forge"
	if a < -1.58 and a > -3.03:
		return "harbor"
	return "slums"


static func district_name(district_id: String) -> String:
	for district in CITY_DISTRICTS:
		if String(district["id"]) == district_id:
			return String(district["name"])
	return "Citadel Ward"
