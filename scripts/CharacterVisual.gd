extends RefCounted
## Shared loader for the rigged FBX characters in res://assets/characters.
## It builds a small wrapper node, normalizes the model height so the feet sit
## on the ground (y = 0), and borrows Mixamo animation clips from the
## animation-only FBX files (Idle, Walking, Running, Sword And Shield Slash,
## Hit Reaction, Taking Item, Talking Phone Pacing).
##
## Everything here is defensive: when an FBX file is not imported yet (for
## example before Godot opens the project once), create() returns null and the
## caller keeps its procedural fallback shape.

const CHARACTER_DIR := "res://assets/characters/"

const CHARACTER_FILES := {
	"paladin": "Paladin J Nordstrom.fbx",
	"warrok": "Warrok W Kurniawan.fbx",
	"maria": "Maria J J Ong.fbx",
	"maw": "Maw J Laygo.fbx",
	"mutant": "Mutant.fbx",
	"skeleton": "Skeletonzombie T Avelange.fbx"
}

const ANIMATION_FILES := {
	"idle": "Idle.fbx",
	"walk": "Walking.fbx",
	"run": "Running.fbx",
	"attack": "Sword And Shield Slash.fbx",
	"hit": "Hit Reaction.fbx",
	"item": "Taking Item.fbx",
	"talk": "Talking Phone Pacing.fbx"
}

const LOOPING_ANIMATIONS: Array[String] = ["idle", "walk", "run", "talk"]

## Character pool for townsfolk when no specific role applies.
const TOWNSFOLK_CHARACTERS: Array[String] = ["maria", "maw", "warrok", "maria", "maw", "paladin"]
## Guards, patrols, and soldiers.
const SOLDIER_CHARACTERS: Array[String] = ["paladin", "warrok", "paladin"]
## Named story characters.
const STORY_CHARACTERS: Array[String] = ["paladin", "maria", "maw", "warrok"]

const SOLDIER_ARCHETYPES: Array[String] = ["citadel_guard", "street_patrol"]
const SOLDIER_ROLE_WORDS: Array[String] = ["guard", "warden", "captain", "knight", "soldier", "patrol", "sentinel", "sergeant", "watch"]

## Fixed model per named story character.
const MAJOR_CHARACTERS := {
	"maren_voss": "paladin",
	"elowen_rime": "maria",
	"cassian_vey": "maw",
	"torren_ash": "warrok",
	"nyx_draven": "maw",
	"sable_morrow": "maria",
	"kael_thornwood": "paladin",
	"zarah_cinder": "maria",
	"orrin_vale": "maw",
	"seraphine_dusk": "maria",
	"tamsin_quickcoin": "maw",
	"brannoch_stone": "warrok"
}

## Enemy character key -> standing height in meters.
const ENEMY_HEIGHTS := {
	"mutant": 2.35,
	"skeleton": 1.85,
	"paladin": 1.84,
	"warrok": 1.82,
	"maria": 1.70,
	"maw": 1.74
}

static var _scene_cache: Dictionary = {}
static var fbx_instances: int = 0
static var fallback_instances: int = 0
static var _animations: Dictionary = {}
static var _animations_loaded: bool = false
static var _warned: Dictionary = {}


static func character_path(character_key: String) -> String:
	if not CHARACTER_FILES.has(character_key):
		return ""
	return CHARACTER_DIR + String(CHARACTER_FILES[character_key])


static func is_soldier(archetype_id: String, role: String = "") -> bool:
	if SOLDIER_ARCHETYPES.has(archetype_id):
		return true
	var role_lower := role.to_lower()
	for word in SOLDIER_ROLE_WORDS:
		if role_lower.contains(String(word)):
			return true
	return false


## Picks which FBX character to show for an NPC.
static func pick_npc_character(archetype_id: String, role: String, is_major: bool, seed_value: int, npc_id: String = "") -> String:
	if MAJOR_CHARACTERS.has(npc_id):
		return String(MAJOR_CHARACTERS[npc_id])
	if is_soldier(archetype_id, role):
		return SOLDIER_CHARACTERS[absi(seed_value) % SOLDIER_CHARACTERS.size()]
	if is_major:
		if role.to_lower().contains("monk") or role.to_lower().contains("priest"):
			return "maria"
		return STORY_CHARACTERS[absi(seed_value) % STORY_CHARACTERS.size()]
	match archetype_id:
		"noble_servant", "tavern_patron", "market_vendor", "merchant":
			return ["maria", "maw"][absi(seed_value) % 2]
		"blacksmith_apprentice", "carpenter", "canyon_miner", "farmer", "stablehand", "teamster", "dockhand":
			return ["warrok", "maw", "paladin"][absi(seed_value) % 3]
	return TOWNSFOLK_CHARACTERS[absi(seed_value) % TOWNSFOLK_CHARACTERS.size()]


static func can_load(character_key: String) -> bool:
	var path := character_path(character_key)
	return path != "" and ResourceLoader.exists(path)


## True when Godot has imported the FBX character files (opening the project in
## the editor imports them once and writes the import cache).
static func models_imported() -> bool:
	return can_load("paladin")


## Returns a ready-to-use visual wrapper (Node3D) or null when the FBX is not
## available. target_height is the standing height in meters.
## face_negative_z rotates the model to face -Z (the player controller
## convention). NPC and enemy controllers steer toward +Z, which is the
## Mixamo model forward, so they keep the default.
static func create(character_key: String, target_height: float = 1.8, face_negative_z: bool = false) -> Node3D:
	var path := character_path(character_key)
	if path == "" or not ResourceLoader.exists(path):
		if not _warned.has(character_key):
			_warned[character_key] = true
			push_warning("CharacterVisual: FBX not available yet (open the project in the Godot editor once to import it): " + path)
		fallback_instances += 1
		return null
	var scene: PackedScene = null
	if _scene_cache.has(character_key):
		scene = _scene_cache[character_key] as PackedScene
	else:
		var res: Resource = load(path)
		if res is PackedScene:
			scene = res as PackedScene
			_scene_cache[character_key] = scene
	if scene == null:
		return null
	var instance := scene.instantiate() as Node3D
	if instance == null:
		return null
	var holder := Node3D.new()
	holder.name = "CharacterVisual"
	var pivot := Node3D.new()
	pivot.name = "Pivot"
	holder.add_child(pivot)
	pivot.add_child(instance)
	# Silence any animation player that came with the model file so only our
	# merged clip player drives the skeleton.
	for old_player in _find_all_animation_players(instance):
		if old_player != null:
			old_player.stop()
			old_player.set("active", false)
	_normalize(pivot, instance, target_height, face_negative_z)
	_setup_animations(holder)
	fbx_instances += 1
	return holder


static func find_animation_player(root: Node) -> AnimationPlayer:
	if root == null:
		return null
	if root is AnimationPlayer:
		return root as AnimationPlayer
	for child in root.get_children():
		var found := find_animation_player(child)
		if found != null:
			return found
	return null


static func find_skeleton(root: Node) -> Skeleton3D:
	if root == null:
		return null
	if root is Skeleton3D:
		return root as Skeleton3D
	for child in root.get_children():
		var found := find_skeleton(child)
		if found != null:
			return found
	return null


static func _find_all_animation_players(root: Node) -> Array[AnimationPlayer]:
	var result: Array[AnimationPlayer] = []
	if root == null:
		return result
	if root is AnimationPlayer:
		result.append(root as AnimationPlayer)
	for child in root.get_children():
		result.append_array(_find_all_animation_players(child))
	return result


static func _normalize(pivot: Node3D, instance: Node3D, target_height: float, face_negative_z: bool) -> void:
	var acc := {"valid": false, "box": AABB()}
	_collect_aabb(instance, Transform3D.IDENTITY, acc)
	if not bool(acc.get("valid", false)):
		pivot.rotation.y = PI if face_negative_z else 0.0
		return
	var box: AABB = acc["box"] as AABB
	if box.size.y <= 0.001:
		return
	var factor := target_height / box.size.y
	# Center the body on the pivot origin, then scale and drop the feet to y = 0.
	instance.position = Vector3(
		-(box.position.x + box.size.x * 0.5),
		0.0,
		-(box.position.z + box.size.z * 0.5)
	)
	pivot.scale = Vector3.ONE * factor
	pivot.position = Vector3(0.0, -box.position.y * factor, 0.0)
	pivot.rotation.y = PI if face_negative_z else 0.0


static func _collect_aabb(node: Node3D, parent_xform: Transform3D, acc: Dictionary) -> void:
	var local := parent_xform * node.transform
	if node is MeshInstance3D:
		var mesh_instance := node as MeshInstance3D
		if mesh_instance.mesh != null:
			var box := local * mesh_instance.get_aabb()
			if bool(acc.get("valid", false)):
				acc["box"] = (acc["box"] as AABB).merge(box)
			else:
				acc["valid"] = true
				acc["box"] = box
	for child in node.get_children():
		if child is Node3D:
			_collect_aabb(child as Node3D, local, acc)


static func _relative_path(root: Node, target: Node) -> String:
	var parts: PackedStringArray = PackedStringArray()
	var current: Node = target
	while current != null and current != root:
		parts.append(String(current.name))
		current = current.get_parent()
	if current != root:
		return ""
	var result := ""
	for i in range(parts.size() - 1, -1, -1):
		if result != "":
			result += "/"
		result += parts[i]
	return result


static func _load_animation_clips() -> Dictionary:
	if _animations_loaded:
		return _animations
	_animations_loaded = true
	for clip_name in ANIMATION_FILES.keys():
		var path := CHARACTER_DIR + String(ANIMATION_FILES[clip_name])
		if not ResourceLoader.exists(path):
			continue
		var res: Resource = load(path)
		if not (res is PackedScene):
			continue
		var temp := (res as PackedScene).instantiate()
		if temp == null:
			continue
		var source_player := find_animation_player(temp)
		if source_player == null:
			temp.free()
			continue
		var names := source_player.get_animation_list()
		if names.is_empty():
			temp.free()
			continue
		# Each animation-only FBX holds one clip (plus sometimes RESET). Take the
		# longest clip.
		var best_name := ""
		var best_length := -1.0
		for candidate in names:
			var candidate_anim := source_player.get_animation(candidate)
			if candidate_anim != null and candidate_anim.length > best_length:
				best_length = candidate_anim.length
				best_name = String(candidate)
		if best_name != "":
			var best_anim := source_player.get_animation(best_name)
			if best_anim != null:
				var copy := best_anim.duplicate(true) as Animation
				copy.loop_mode = Animation.LOOP_LINEAR if LOOPING_ANIMATIONS.has(String(clip_name)) else Animation.LOOP_NONE
				_animations[String(clip_name)] = copy
		temp.free()
	return _animations


static func _setup_animations(holder: Node3D) -> void:
	var skeleton := find_skeleton(holder)
	if skeleton == null:
		return
	var clips := _load_animation_clips()
	if clips.is_empty():
		return
	var skeleton_path := _relative_path(holder, skeleton)
	if skeleton_path == "":
		return
	var library := AnimationLibrary.new()
	for clip_name in clips.keys():
		var anim := (clips[clip_name] as Animation).duplicate(true) as Animation
		if _remap_tracks(anim, skeleton, skeleton_path):
			library.add_animation(String(clip_name), anim)
	if library.get_animation_list().is_empty():
		return
	var player := AnimationPlayer.new()
	player.name = "AnimationPlayer"
	holder.add_child(player)
	player.add_animation_library("", library)
	if player.has_animation("idle"):
		player.play("idle")


## Rewrites track paths so the clip drives the target skeleton, and drops
## tracks whose bones do not exist on that skeleton.
static func _remap_tracks(anim: Animation, skeleton: Skeleton3D, skeleton_path: String) -> bool:
	for i in range(anim.get_track_count() - 1, -1, -1):
		var track_type := anim.track_get_type(i)
		var keep := false
		if track_type == Animation.TYPE_POSITION_3D or track_type == Animation.TYPE_ROTATION_3D or track_type == Animation.TYPE_SCALE_3D:
			var path := anim.track_get_path(i)
			if path.get_subname_count() > 0:
				var bone_name := String(path.get_subname(0))
				if skeleton.find_bone(bone_name) >= 0:
					anim.track_set_path(i, NodePath(skeleton_path + ":" + bone_name))
					keep = true
		if not keep:
			anim.remove_track(i)
	return anim.get_track_count() > 0
