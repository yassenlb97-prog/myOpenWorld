extends Node3D
## Generates Pinewatch Citadel (seven districts, outer ring wall, canal, and
## bridges) and three outer settlements: Mistlake Village, Cinder Canyon, and
## Highwatch Monastery. Every family is built from code with shared meshes and
## materials. Windows, lanterns, and street lights turn on at dusk and off at
## dawn with TimeOfDayManager.

const Layout = preload("res://scripts/WorldLayout.gd")

var building_count: int = 0
var citadel_count: int = 0
var settlement_count: int = 0
var dock_count: int = 0
var lighthouse_count: int = 0
var bazaar_count: int = 0
var riverfront_count: int = 0
var noble_count: int = 0
var slum_count: int = 0
var outer_gate_count: int = 0
var lantern_count: int = 0
var window_count: int = 0
var smoke_count: int = 0

var _terrain: Node = null
var _tod: Node = null
var _rng := RandomNumberGenerator.new()
var _mats: Dictionary = {}
var _box_meshes: Dictionary = {}
var _window_mat: ShaderMaterial = null
var _road_shader_mat: ShaderMaterial = null
var _lantern_mat: StandardMaterial3D = null
var _ember_mat: StandardMaterial3D = null
var _lights: Array[OmniLight3D] = []
var _windmill_rotors: Array[Node3D] = []
var _lamp_factor: float = -1.0
# Road / asphalt materials that look wetter in rain (PBR clearcoat sheen).
var _wet_materials: Array[StandardMaterial3D] = []
var _wet_strength: float = -1.0


func _ready() -> void:
	add_to_group("city")
	_terrain = get_node_or_null("../Terrain")
	_tod = get_tree().get_first_node_in_group("time_of_day")
	_rng.seed = 20261223
	_build_materials()
	_build_roads()
	_build_citadel()
	_build_outer_expansion()
	_build_settlement("mistlake")
	_build_settlement("cinder")
	_build_settlement("highwatch")
	_build_docks()
	_process(0.0)
	print("CityGenerator: built %d buildings (%d citadel, %d settlements, %d docks, %d lighthouse), %d outer gates, bazaar %d, riverfront %d, noble %d, slums %d, %d lanterns, %d windows, %d smoke chimneys" % [building_count, citadel_count, settlement_count, dock_count, lighthouse_count, outer_gate_count, bazaar_count, riverfront_count, noble_count, slum_count, lantern_count, window_count, smoke_count])


func _process(delta: float) -> void:
	for rotor in _windmill_rotors:
		if rotor != null:
			rotor.rotate_object_local(Vector3(0.0, 0.0, 1.0), delta * 0.62)
	var night_value := _tod_float(&"night")
	var twilight_value := _tod_float(&"twilight")
	var target := smoothstep(0.22, 0.62, clampf(night_value + twilight_value * 0.75, 0.0, 1.0))
	if absf(target - _lamp_factor) > 0.004:
		_lamp_factor = target
		_apply_lamp_factor()


func _tod_float(property_name: StringName) -> float:
	if _tod == null:
		return 0.0
	var value: Variant = _tod.get(property_name)
	if typeof(value) == TYPE_FLOAT or typeof(value) == TYPE_INT:
		return float(value)
	return 0.0


func _apply_lamp_factor() -> void:
	var f := clampf(_lamp_factor, 0.0, 1.0)
	if _window_mat != null:
		_window_mat.set_shader_parameter("night_glow", 0.03 + f * 1.15)
	if _lantern_mat != null:
		_lantern_mat.emission_energy_multiplier = 0.12 + f * 5.6
	if _ember_mat != null:
		_ember_mat.emission_energy_multiplier = 0.7 + f * 2.2
	for light in _lights:
		if light == null:
			continue
		var base_energy: float = float(light.get_meta("base_energy", 1.6))
		light.light_energy = base_energy * f
		light.visible = f > 0.04


## True when night lights are on (used by tests and HUD hints).
func are_night_lights_on() -> bool:
	return _lamp_factor > 0.5


## WeatherSystem calls this with the current wetness (0 dry .. 1 rain): roads
## get darker albedo, lower roughness and a stronger clearcoat sheen.
func apply_weather_wetness(amount: float, rain: float = 0.0) -> void:
	var w := clampf(amount, 0.0, 1.0)
	if _road_shader_mat != null:
		_road_shader_mat.set_shader_parameter("wetness", w)
		_road_shader_mat.set_shader_parameter("rain_amount", clampf(rain, 0.0, 1.0))
	if absf(w - _wet_strength) < 0.01:
		return
	_wet_strength = w
	for mat in _wet_materials:
		if mat == null:
			continue
		mat.roughness = lerpf(0.72, 0.12, w)
		mat.clearcoat = lerpf(0.25, 0.85, w)
		mat.clearcoat_roughness = lerpf(0.30, 0.08, w)
		var dry: Color = mat.get_meta("dry_color", mat.albedo_color) as Color
		mat.albedo_color = dry.darkened(0.35 * w)


# =============================================================================
# Materials, mesh caches, and primitive helpers
# =============================================================================

func _build_materials() -> void:
	# Reflective window glass with a recessed, candle-lit interior pattern.
	var window_shader := load("res://shaders/window_glass.gdshader") as Shader
	_window_mat = ShaderMaterial.new()
	if window_shader != null:
		_window_mat.shader = window_shader
		_window_mat.set_shader_parameter("night_glow", 0.03)
	else:
		push_error("CityGenerator: window_glass.gdshader could not be loaded.")
	_mats["window"] = _window_mat

	_lantern_mat = StandardMaterial3D.new()
	_lantern_mat.albedo_color = Color(1.0, 0.74, 0.42)
	_lantern_mat.roughness = 0.35
	_lantern_mat.emission_enabled = true
	_lantern_mat.emission = Color(1.0, 0.60, 0.26)
	_lantern_mat.emission_energy_multiplier = 0.12
	_mats["lantern"] = _lantern_mat

	_ember_mat = StandardMaterial3D.new()
	_ember_mat.albedo_color = Color(0.42, 0.12, 0.04)
	_ember_mat.roughness = 0.7
	_ember_mat.emission_enabled = true
	_ember_mat.emission = Color(1.0, 0.30, 0.06)
	_ember_mat.emission_energy_multiplier = 0.7
	_mats["ember"] = _ember_mat

	_mat("stone", Color(0.43, 0.42, 0.40), 0.92)
	_mat("stone_light", Color(0.56, 0.54, 0.50), 0.88)
	_mat("stone_dark", Color(0.25, 0.25, 0.27), 0.93)
	_mat("plaster", Color(0.76, 0.68, 0.55), 0.88)
	_mat("plaster_cool", Color(0.65, 0.68, 0.68), 0.88)
	_mat("timber", Color(0.35, 0.23, 0.14), 0.86)
	_mat("timber_dark", Color(0.21, 0.14, 0.09), 0.88)
	_mat("timber_green", Color(0.24, 0.30, 0.21), 0.86)
	_mat("roof_slate", Color(0.16, 0.20, 0.28), 0.72)
	_mat("roof_red", Color(0.43, 0.18, 0.12), 0.78)
	_mat("roof_moss", Color(0.23, 0.31, 0.20), 0.84)
	_mat("roof_harbor", Color(0.22, 0.27, 0.32), 0.72)
	_mat("iron", Color(0.16, 0.17, 0.19), 0.42, 0.75)
	_mat("gold", Color(0.78, 0.60, 0.22), 0.36, 0.72)
	_mat("cloth_red", Color(0.55, 0.13, 0.10), 0.9)
	_mat("cloth_cream", Color(0.85, 0.77, 0.60), 0.92)
	_mat("cloth_green", Color(0.17, 0.36, 0.25), 0.9)
	_mat("cloth_blue", Color(0.16, 0.27, 0.48), 0.9)
	_mat("dock_wood", Color(0.30, 0.22, 0.14), 0.93)
	_mat("dock_dark", Color(0.17, 0.13, 0.09), 0.94)
	_mat("crate", Color(0.45, 0.33, 0.19), 0.92)
	_mat("straw", Color(0.66, 0.54, 0.28), 0.95)
	_mat("fruit_red", Color(0.68, 0.18, 0.12), 0.6)
	_mat("fruit_gold", Color(0.82, 0.63, 0.20), 0.6)
	_mat("dark", Color(0.08, 0.07, 0.07), 0.9)
	# Wet-look asphalt road: low roughness + clearcoat gives soft reflections.
	var road_mat := _mat("road", Color(0.24, 0.19, 0.14), 0.72)
	road_mat.metallic_specular = 0.62
	road_mat.clearcoat_enabled = true
	road_mat.clearcoat = 0.25
	road_mat.clearcoat_roughness = 0.30
	road_mat.set_meta("dry_color", road_mat.albedo_color)
	_wet_materials.append(road_mat)
	_mat("wheat", Color(0.68, 0.56, 0.24), 0.94)
	_mat("wheat_green", Color(0.47, 0.49, 0.22), 0.94)
	var canal_mat := _mat("canal_water", Color(0.08, 0.25, 0.33), 0.12, 0.2)
	canal_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	# Subtle stylized rim light on walls and roofs.
	for key in ["stone", "stone_light", "stone_dark", "plaster", "plaster_cool", "roof_slate", "roof_red", "roof_moss", "roof_harbor"]:
		var wall := _mats.get(key) as StandardMaterial3D
		if wall != null:
			wall.rim_enabled = true
			wall.rim = 0.22
			wall.rim_tint = 0.55
			wall.metallic_specular = 0.42


func _mat(key: String, color: Color, roughness: float = 0.86, metallic: float = 0.0) -> StandardMaterial3D:
	if _mats.has(key):
		return _mats[key] as StandardMaterial3D
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	material.roughness = roughness
	material.metallic = metallic
	material.metallic_specular = 0.5
	# Calibrated metals: brighter highlights, tighter reflections.
	if key == "iron":
		material.roughness = 0.34
		material.metallic = 0.85
		material.metallic_specular = 0.75
	elif key == "gold":
		material.roughness = 0.24
		material.metallic = 0.92
		material.metallic_specular = 0.85
	_mats[key] = material
	return material


func _box_mesh(box_size: Vector3) -> BoxMesh:
	var key := "%.2f_%.2f_%.2f" % [box_size.x, box_size.y, box_size.z]
	if _box_meshes.has(key):
		return _box_meshes[key] as BoxMesh
	var mesh := BoxMesh.new()
	mesh.size = box_size
	_box_meshes[key] = mesh
	return mesh


func _add_box(parent: Node3D, node_name: String, box_size: Vector3, at: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = _box_mesh(box_size)
	instance.material_override = mat
	instance.position = at
	instance.rotation = rot
	parent.add_child(instance)
	return instance


func _add_cylinder(parent: Node3D, node_name: String, top_radius: float, bottom_radius: float, height: float, at: Vector3, mat: Material, sides: int = 12) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = top_radius
	mesh.bottom_radius = bottom_radius
	mesh.height = height
	mesh.radial_segments = sides
	mesh.rings = 1
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = at
	parent.add_child(instance)
	return instance


func _add_sphere(parent: Node3D, node_name: String, radius: float, at: Vector3, mat: Material, segments: int = 10) -> MeshInstance3D:
	var mesh := SphereMesh.new()
	mesh.radius = radius
	mesh.height = radius * 2.0
	mesh.radial_segments = segments
	mesh.rings = maxi(segments / 2, 4)
	var instance := MeshInstance3D.new()
	instance.name = node_name
	instance.mesh = mesh
	instance.material_override = mat
	instance.position = at
	parent.add_child(instance)
	return instance


func _add_collision(parent: Node3D, box_size: Vector3, at: Vector3, rot: Vector3 = Vector3.ZERO) -> StaticBody3D:
	var body := StaticBody3D.new()
	body.name = "Collision"
	body.collision_layer = 1
	body.collision_mask = 0
	body.position = at
	body.rotation = rot
	var shape_node := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = box_size
	shape_node.shape = shape
	body.add_child(shape_node)
	parent.add_child(body)
	return body


func _add_window_band(root: Node3D, at: Vector3, width: float, height: float, facing_z: bool = true) -> void:
	var size := Vector3(width, height, 0.14) if facing_z else Vector3(0.14, height, width)
	_add_box(root, "Window", size, at, _window_mat)
	# Dark mullions break the glowing band into panes.
	if width > 1.8:
		var offset := size.x * 0.5 if facing_z else size.z * 0.5
		if facing_z:
			_add_box(root, "Mullion", Vector3(0.10, height + 0.08, 0.18), at + Vector3(-offset * 0.34, 0.0, 0.0), _mats["timber_dark"])
			_add_box(root, "Mullion", Vector3(0.10, height + 0.08, 0.18), at + Vector3(offset * 0.34, 0.0, 0.0), _mats["timber_dark"])
			_add_box(root, "Mullion", Vector3(width + 0.08, 0.10, 0.18), at, _mats["timber_dark"])
		else:
			_add_box(root, "Mullion", Vector3(0.18, height + 0.08, 0.10), at + Vector3(0.0, 0.0, -offset * 0.34), _mats["timber_dark"])
			_add_box(root, "Mullion", Vector3(0.18, height + 0.08, 0.10), at + Vector3(0.0, 0.0, offset * 0.34), _mats["timber_dark"])
			_add_box(root, "Mullion", Vector3(0.18, 0.10, width + 0.08), at, _mats["timber_dark"])
	window_count += 1


func _add_field_lantern(parent: Node3D, base_local: Vector3, with_light: bool, energy: float = 1.7, light_range: float = 10.0) -> void:
	_add_box(parent, "LanternPole", Vector3(0.11, 2.55, 0.11), base_local + Vector3(0.0, 1.275, 0.0), _mats["iron"])
	_add_box(parent, "LanternCap", Vector3(0.44, 0.09, 0.44), base_local + Vector3(0.0, 2.72, 0.0), _mats["iron"])
	_add_box(parent, "LanternBar", Vector3(0.10, 0.10, 0.10), base_local + Vector3(0.0, 2.88, 0.0), _mats["gold"])
	_add_sphere(parent, "LanternGlow", 0.17, base_local + Vector3(0.0, 2.53, 0.0), _lantern_mat, 10)
	lantern_count += 1
	if with_light:
		_add_light(parent, base_local + Vector3(0.0, 2.50, 0.0), energy, light_range)


func _add_light(parent: Node3D, local_pos: Vector3, energy: float, light_range: float) -> void:
	var light := OmniLight3D.new()
	light.name = "WarmLight"
	light.position = local_pos
	light.light_color = Color(1.0, 0.64, 0.34)
	light.light_energy = 0.0
	light.light_specular = 0.55
	light.omni_range = light_range
	light.omni_attenuation = 1.35
	light.shadow_enabled = false
	light.visible = false
	light.set_meta("base_energy", energy)
	parent.add_child(light)
	_lights.append(light)


func _add_smoke(parent: Node3D, local_pos: Vector3) -> void:
	var smoke := GPUParticles3D.new()
	smoke.name = "ChimneySmoke"
	smoke.amount = 22
	smoke.lifetime = 4.5
	smoke.preprocess = 2.0
	smoke.randomness = 0.5
	smoke.fixed_fps = 0
	smoke.local_coords = false
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	smoke.visibility_aabb = AABB(Vector3(-5.0, -1.0, -5.0), Vector3(10.0, 12.0, 10.0))
	smoke.position = local_pos

	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.35
	process.direction = Vector3(0.24, 1.0, 0.10)
	process.spread = 16.0
	process.initial_velocity_min = 0.8
	process.initial_velocity_max = 1.7
	process.gravity = Vector3(0.30, 0.24, 0.08)
	process.scale_min = 0.8
	process.scale_max = 1.9
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.66, 0.65, 0.64, 0.42))
	ramp.set_color(1, Color(0.45, 0.45, 0.47, 0.0))
	var ramp_texture := GradientTexture1D.new()
	ramp_texture.gradient = ramp
	process.color_ramp = ramp_texture
	smoke.process_material = process

	var quad := QuadMesh.new()
	quad.size = Vector2(1.6, 1.6)
	var smoke_mat := StandardMaterial3D.new()
	smoke_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke_mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	smoke_mat.vertex_color_use_as_albedo = true
	smoke_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	smoke_mat.billboard_keep_scale = true
	smoke_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	smoke_mat.disable_receive_shadows = true
	quad.material = smoke_mat
	smoke.draw_pass_1 = quad

	parent.add_child(smoke)
	smoke_count += 1


# =============================================================================
# Roads
# =============================================================================

func _build_roads() -> void:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	var road_half_width := 1.75
	for road in Layout.ROADS:
		var points: Array = road
		var samples: Array[Vector3] = []
		for i in range(points.size() - 1):
			var a: Vector2 = points[i]
			var b: Vector2 = points[i + 1]
			var seg_len := a.distance_to(b)
			var steps := maxi(int(ceil(seg_len / 3.0)), 1)
			for k in range(steps):
				var t := float(k) / float(steps)
				var p := a.lerp(b, t)
				var pa := a.lerp(b, maxf(t - 0.01, 0.0))
				var pb := a.lerp(b, minf(t + 0.01, 1.0))
				var tangent := (pb - pa).normalized()
				var side := Vector2(-tangent.y, tangent.x) * road_half_width
				var left := p + side
				var right := p - side
				var base_index := vertices.size()
				var ly := _height_at(left.x, left.y) + 0.075
				var ry := _height_at(right.x, right.y) + 0.075
				vertices.append(Vector3(left.x, ly, left.y))
				vertices.append(Vector3(right.x, ry, right.y))
				normals.append(Vector3.UP)
				normals.append(Vector3.UP)
				if k > 0:
					indices.append(base_index - 2)
					indices.append(base_index - 1)
					indices.append(base_index)
					indices.append(base_index - 1)
					indices.append(base_index + 1)
					indices.append(base_index)
			# Add the segment end once so the next segment connects cleanly.
			var p_end := b
			var tangent_end := (b - a).normalized()
			var side_end := Vector2(-tangent_end.y, tangent_end.x) * road_half_width
			var le := p_end + side_end
			var re := p_end - side_end
			var end_index := vertices.size()
			vertices.append(Vector3(le.x, _height_at(le.x, le.y) + 0.075, le.y))
			vertices.append(Vector3(re.x, _height_at(re.x, re.y) + 0.075, re.y))
			normals.append(Vector3.UP)
			normals.append(Vector3.UP)
			if samples.size() >= 0 and end_index >= 2:
				indices.append(end_index - 2)
				indices.append(end_index - 1)
				indices.append(end_index)
				indices.append(end_index - 1)
				indices.append(end_index + 1)
				indices.append(end_index)
	# The per-segment end and next-segment start overlap slightly; that is hidden
	# by vertex heights and the opaque road material.
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	# Procedural worn road shader: aggregate, wheel tracks, puddles in rain.
	var road_shader := load("res://shaders/road_pbr.gdshader") as Shader
	if road_shader != null:
		_road_shader_mat = ShaderMaterial.new()
		_road_shader_mat.shader = road_shader
		_road_shader_mat.set_shader_parameter("wetness", 0.0)
		_road_shader_mat.set_shader_parameter("rain_amount", 0.0)
		mesh.surface_set_material(0, _road_shader_mat)
	else:
		var road_material := StandardMaterial3D.new()
		road_material.albedo_color = Color(0.24, 0.19, 0.14)
		road_material.roughness = 0.72
		road_material.metallic_specular = 0.62
		road_material.cull_mode = BaseMaterial3D.CULL_DISABLED
		mesh.surface_set_material(0, road_material)
	var instance := MeshInstance3D.new()
	instance.name = "DirtRoads"
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(instance)


func _height_at(x: float, z: float) -> float:
	if _terrain != null and _terrain.has_method("get_height_at"):
		return float(_terrain.call("get_height_at", x, z))
	return 9.0


# =============================================================================
# Modular building families
# =============================================================================

func _new_building_root(parent: Node3D, prefix: String, local_xz: Vector2, yaw: float) -> Node3D:
	var root := Node3D.new()
	root.name = "%s_%03d" % [prefix, building_count + 1]
	root.position = Vector3(local_xz.x, 0.0, local_xz.y)
	root.rotation.y = yaw
	parent.add_child(root)
	return root


func _make_house(parent: Node3D, local_xz: Vector2, yaw: float, stories: int, width: float, depth: float, style: String, variant: String = "") -> Node3D:
	var root := _new_building_root(parent, "Building", local_xz, yaw)
	var ground_mat: StandardMaterial3D = _mats["stone"]
	var upper_mat: StandardMaterial3D = _mats["timber"]
	var roof_mat: StandardMaterial3D = _mats["roof_slate"]
	var ground_h := 2.8
	var upper_h := 2.45
	var roof_rise := 1.75
	if style == "market":
		ground_mat = _mats["plaster"]
		upper_mat = _mats["timber"]
		roof_mat = _mats["roof_red"] if _rng.randf() < 0.6 else _mats["roof_moss"]
	elif style == "timber":
		ground_mat = _mats["stone"]
		upper_mat = _mats["timber"] if _rng.randf() < 0.55 else _mats["timber_green"]
		roof_mat = _mats["roof_moss"] if _rng.randf() < 0.5 else _mats["roof_red"]
	elif style == "harbor":
		ground_mat = _mats["stone_dark"]
		upper_mat = _mats["timber_dark"] if _rng.randf() < 0.5 else _mats["timber"]
		roof_mat = _mats["roof_harbor"]
	elif style == "forge":
		ground_mat = _mats["stone_dark"]
		upper_mat = _mats["timber_dark"]
		roof_mat = _mats["roof_slate"]
	elif style == "stone":
		ground_mat = _mats["stone"]
		upper_mat = _mats["stone_light"]
		roof_mat = _mats["roof_slate"] if _rng.randf() < 0.6 else _mats["roof_harbor"]
	elif style == "chapel":
		ground_mat = _mats["stone_light"]
		upper_mat = _mats["stone"]
		roof_mat = _mats["roof_slate"]
	elif style == "noble":
		ground_mat = _mats["stone_light"]
		upper_mat = _mats["plaster_cool"] if _rng.randf() < 0.5 else _mats["plaster"]
		roof_mat = _mats["roof_slate"]
		roof_rise = 2.25
	elif style == "barn":
		ground_mat = _mats["timber"]
		upper_mat = _mats["timber_dark"]
		roof_mat = _mats["roof_red"]
		ground_h = 3.1
		upper_h = 2.3
		roof_rise = 2.0
	elif style == "farm":
		ground_mat = _mats["plaster"]
		upper_mat = _mats["timber"]
		roof_mat = _mats["roof_red"] if _rng.randf() < 0.5 else _mats["roof_moss"]
		roof_rise = 1.9

	var eave := 0.9 + ground_h + upper_h * float(maxi(stories - 1, 0))
	# Foundation and collision volume.
	_add_box(root, "Foundation", Vector3(width + 0.5, 0.9, depth + 0.5), Vector3(0.0, 0.45, 0.0), _mats["stone_dark"])
	_add_collision(root, Vector3(width + 0.3, eave + 0.7, depth + 0.3), Vector3(0.0, (eave + 0.7) * 0.5, 0.0))
	# Ground floor.
	_add_box(root, "GroundFloor", Vector3(width, ground_h, depth), Vector3(0.0, 0.9 + ground_h * 0.5, 0.0), ground_mat)
	# Corner timber posts (two visible on the front).
	_add_box(root, "PostL", Vector3(0.16, ground_h, 0.16), Vector3(-width * 0.5 + 0.08, 0.9 + ground_h * 0.5, depth * 0.5 + 0.04), _mats["timber_dark"])
	_add_box(root, "PostR", Vector3(0.16, ground_h, 0.16), Vector3(width * 0.5 - 0.08, 0.9 + ground_h * 0.5, depth * 0.5 + 0.04), _mats["timber_dark"])
	# Front door on the -Z face (faces the street or radial lane).
	_add_box(root, "Door", Vector3(minf(1.05, width * 0.26), 1.95, 0.16), Vector3(0.0, 0.9 + 0.98, -depth * 0.5 - 0.05), _mats["timber_dark"])
	_add_box(root, "DoorLintel", Vector3(minf(1.35, width * 0.36), 0.16, 0.22), Vector3(0.0, 0.9 + 2.02, -depth * 0.5 - 0.06), _mats["timber"])
	# Ground-floor windows on front and back.
	var front_window_y := 0.9 + ground_h * 0.58 + 0.2
	var ground_window_w := clampf(width * 0.52, 1.3, 2.5)
	_add_window_band(root, Vector3(0.0, front_window_y, depth * 0.5 + 0.06), ground_window_w, 0.95)
	_add_window_band(root, Vector3(-width * 0.27, front_window_y, -depth * 0.5 - 0.06), clampf(width * 0.25, 0.8, 1.4), 0.95)
	# Timber-framed upper stories with slight overhang.
	for s in range(1, stories):
		var floor_y := 0.9 + ground_h + upper_h * float(s - 1)
		var up_w := width + 0.36
		var up_d := depth + 0.36
		_add_box(root, "UpperFloor", Vector3(up_w, upper_h, up_d), Vector3(0.0, floor_y + upper_h * 0.5, 0.0), upper_mat)
		_add_box(root, "FloorBeam", Vector3(up_w + 0.22, 0.22, up_d + 0.22), Vector3(0.0, floor_y + 0.06, 0.0), _mats["timber_dark"])
		_add_box(root, "UpperPostL", Vector3(0.15, upper_h, 0.15), Vector3(-up_w * 0.5 + 0.08, floor_y + upper_h * 0.5, up_d * 0.5 + 0.03), _mats["timber_dark"])
		_add_box(root, "UpperPostR", Vector3(0.15, upper_h, 0.15), Vector3(up_w * 0.5 - 0.08, floor_y + upper_h * 0.5, up_d * 0.5 + 0.03), _mats["timber_dark"])
		var upper_window_y := floor_y + upper_h * 0.55
		_add_window_band(root, Vector3(0.0, upper_window_y, up_d * 0.5 + 0.06), clampf(up_w * 0.46, 1.2, 2.4), 1.0)
		_add_window_band(root, Vector3(0.0, upper_window_y, -up_d * 0.5 - 0.06), clampf(up_w * 0.40, 1.1, 2.1), 1.0)
	# Side windows for wider houses (facing the lane).
	if depth > 4.8:
		_add_window_band(root, Vector3(width * 0.5 + 0.06, front_window_y, 0.0), clampf(depth * 0.34, 1.0, 1.8), 0.9, false)
		_add_window_band(root, Vector3(-width * 0.5 - 0.06, front_window_y, 0.0), clampf(depth * 0.34, 1.0, 1.8), 0.9, false)
	# Gable roof: two slabs meeting at a ridge along local Z.
	var half_w := (width + 0.36) * 0.5 + 0.42
	var slope_len := sqrt(half_w * half_w + roof_rise * roof_rise)
	var slope_angle := atan2(roof_rise, half_w)
	_add_box(root, "RoofLeft", Vector3(slope_len, 0.2, depth + 1.0), Vector3(-half_w * 0.5, eave + roof_rise * 0.5, 0.0), roof_mat, Vector3(0.0, 0.0, slope_angle))
	_add_box(root, "RoofRight", Vector3(slope_len, 0.2, depth + 1.0), Vector3(half_w * 0.5, eave + roof_rise * 0.5, 0.0), roof_mat, Vector3(0.0, 0.0, -slope_angle))
	_add_box(root, "Ridge", Vector3(0.28, 0.24, depth + 1.06), Vector3(0.0, eave + roof_rise + 0.05, 0.0), _mats["timber_dark"])
	# Gable end walls (triangular look approximated by stacked blocks).
	_add_box(root, "GableFront", Vector3(width * 0.42, roof_rise * 0.55, 0.18), Vector3(0.0, eave + roof_rise * 0.28, depth * 0.5 + 0.08), upper_mat)
	_add_box(root, "GableBack", Vector3(width * 0.42, roof_rise * 0.55, 0.18), Vector3(0.0, eave + roof_rise * 0.28, -depth * 0.5 - 0.08), upper_mat)
	# Chimney on most homes.
	if _rng.randf() < 0.62:
		_add_box(root, "Chimney", Vector3(0.72, 2.4, 0.72), Vector3(width * 0.26, eave + roof_rise * 0.85, depth * 0.18), _mats["stone_dark"])

	if variant == "inn":
		_add_box(root, "InnSignBracket", Vector3(1.2, 0.10, 0.10), Vector3(0.0, 4.0, -depth * 0.5 - 0.48), _mats["iron"])
		_add_box(root, "InnSign", Vector3(0.95, 0.68, 0.10), Vector3(0.0, 3.55, -depth * 0.5 - 0.95), _mats["gold"])
		_add_field_lantern(root, Vector3(width * 0.5 - 0.7, 0.0, -depth * 0.5 - 0.9), true, 1.8, 10.0)
	elif variant == "barracks":
		_add_box(root, "Banner", Vector3(0.75, 1.9, 0.08), Vector3(-width * 0.26, 4.6, -depth * 0.5 - 0.26), _mats["cloth_blue"])
		_add_box(root, "BannerMark", Vector3(0.34, 0.34, 0.10), Vector3(-width * 0.26, 4.9, -depth * 0.5 - 0.30), _mats["gold"])
	elif variant == "storehouse":
		_add_box(root, "BigDoorFrame", Vector3(minf(2.6, width * 0.54), 2.7, 0.2), Vector3(0.0, 2.25, -depth * 0.5 - 0.07), _mats["timber_dark"])
	elif variant == "library":
		_add_box(root, "StarOrnament", Vector3(1.1, 1.1, 0.14), Vector3(0.0, 7.2, -depth * 0.5 - 0.30), _mats["gold"], Vector3(0.0, 0.0, PI * 0.25))
	elif variant == "tavern":
		_add_field_lantern(root, Vector3(-width * 0.5 + 0.7, 0.0, -depth * 0.5 - 0.9), true, 1.8, 10.0)
	elif variant == "manor":
		_add_box(root, "Balcony", Vector3(minf(width * 0.62, 4.8), 0.22, 0.9), Vector3(0.0, 4.4, -depth * 0.5 - 0.46), _mats["stone_light"])
		_add_box(root, "BalconyRail", Vector3(minf(width * 0.62, 4.8), 0.16, 0.12), Vector3(0.0, 5.1, -depth * 0.5 - 0.86), _mats["stone_light"])
		_add_box(root, "ManorCrest", Vector3(0.8, 0.8, 0.16), Vector3(0.0, eave + roof_rise * 0.42, -depth * 0.5 - 0.52), _mats["gold"], Vector3(0.0, 0.0, PI * 0.25))
		_add_field_lantern(root, Vector3(-width * 0.5 + 0.65, 0.0, -depth * 0.5 - 0.95), false)
	elif variant == "barn":
		_add_box(root, "BarnDoor", Vector3(width * 0.5, 2.9, 0.18), Vector3(0.0, 0.9 + 1.45, -depth * 0.5 - 0.06), _mats["timber_dark"])
		_add_box(root, "BarnDoorBeam", Vector3(width * 0.5 + 0.24, 0.18, 0.22), Vector3(0.0, 0.9 + 2.95, -depth * 0.5 - 0.07), _mats["timber"])
		_add_box(root, "BarnCrossA", Vector3(width * 0.44, 0.15, 0.2), Vector3(0.0, 2.4, -depth * 0.5 - 0.16), _mats["timber"], Vector3(0.0, 0.0, 0.62))
		_add_box(root, "BarnLoft", Vector3(1.2, 1.15, 0.18), Vector3(0.0, eave - 0.2, -depth * 0.5 - 0.26), _mats["timber_dark"])

	building_count += 1
	return root


func _make_keep(parent: Node3D) -> void:
	var root := _new_building_root(parent, "CitadelKeep", Vector2.ZERO, 0.0)
	# Elevated stone platform with a broad stair on the east side.
	_add_box(root, "Platform", Vector3(15.0, 3.2, 12.0), Vector3(0.0, 1.6, 0.0), _mats["stone"])
	_add_box(root, "PlatformTrim", Vector3(15.5, 0.35, 12.5), Vector3(0.0, 3.15, 0.0), _mats["stone_light"])
	_add_collision(root, Vector3(15.0, 3.2, 12.0), Vector3(0.0, 1.6, 0.0))
	for i in range(6):
		var step_top := 3.2 - float(i + 1) * 0.45
		var step_x := 7.95 + float(i) * 0.88
		_add_box(root, "Step", Vector3(0.96, step_top, 3.2), Vector3(step_x, step_top * 0.5, 0.0), _mats["stone_light"])
	# A smooth sloped collision ramp over the steps lets the player walk up
	# onto the keep platform without a stair-climbing controller.
	var ramp_length := sqrt(5.3 * 5.3 + 3.2 * 3.2)
	var ramp_angle := atan2(3.2, 5.3)
	_add_collision(root, Vector3(ramp_length, 0.25, 3.2), Vector3(10.15, 1.52, 0.0), Vector3(0.0, 0.0, -ramp_angle))
	# Central keep body: stone base, two timber-clad floors, slate roof.
	var base_top := 3.2
	var body_h := 9.6
	_add_box(root, "KeepBase", Vector3(8.6, body_h, 7.6), Vector3(0.0, base_top + body_h * 0.5, 0.0), _mats["stone"])
	_add_box(root, "KeepUpper", Vector3(9.0, 2.6, 8.0), Vector3(0.0, base_top + body_h + 1.3, 0.0), _mats["stone_light"])
	for corner_x in [-4.3, 4.3]:
		for corner_z in [-3.8, 3.8]:
			_add_box(root, "Buttress", Vector3(1.0, body_h + 0.6, 1.0), Vector3(float(corner_x), base_top + (body_h + 0.6) * 0.5, float(corner_z)), _mats["stone_dark"])
	_add_collision(root, Vector3(9.0, body_h + 2.6, 8.0), Vector3(0.0, base_top + (body_h + 2.6) * 0.5, 0.0))
	# Tall spire roof.
	var roof_y := base_top + body_h + 2.6
	var spire := _add_cylinder(root, "Spire", 0.25, 7.4, 4.6, Vector3(0.0, roof_y + 2.3, 0.0), _mats["roof_slate"], 4)
	spire.rotation.y = PI * 0.25
	# Great door on the west-facing stair side and banners on the front.
	_add_box(root, "GreatDoor", Vector3(0.22, 3.0, 2.2), Vector3(4.40, base_top + 1.55, 0.0), _mats["timber_dark"])
	_add_box(root, "DoorArch", Vector3(0.34, 0.50, 2.8), Vector3(4.42, base_top + 3.15, 0.0), _mats["stone_light"])
	_add_box(root, "BannerL", Vector3(1.15, 4.3, 0.12), Vector3(-1.5, base_top + 6.8, 3.90), _mats["cloth_blue"])
	_add_box(root, "BannerR", Vector3(1.15, 4.3, 0.12), Vector3(1.5, base_top + 6.8, 3.90), _mats["cloth_blue"])
	_add_box(root, "BannerCrestL", Vector3(0.55, 0.55, 0.16), Vector3(-1.5, base_top + 7.7, 3.95), _mats["gold"], Vector3(0.0, 0.0, PI * 0.25))
	_add_box(root, "BannerCrestR", Vector3(0.55, 0.55, 0.16), Vector3(1.5, base_top + 7.7, 3.95), _mats["gold"], Vector3(0.0, 0.0, PI * 0.25))
	# Rows of glowing windows on all four faces.
	var win_rows := [5.4, 8.6, 11.6, 14.2]
	for row_y_value in win_rows:
		var row_y := float(row_y_value)
		_add_window_band(root, Vector3(0.0, row_y, 3.88), 4.6, 1.35)
		_add_window_band(root, Vector3(0.0, row_y, -3.88), 4.6, 1.35)
		_add_window_band(root, Vector3(4.38, row_y, -1.1), 1.5, 1.2, false)
		_add_window_band(root, Vector3(-4.38, row_y, -1.1), 1.5, 1.2, false)
	_add_sphere(root, "KeepBeacon", 0.32, Vector3(0.0, roof_y + 4.7, 0.0), _lantern_mat, 12)
	lantern_count += 1
	_add_light(root, Vector3(10.6, 3.6, 2.4), 2.2, 12.0)
	_add_light(root, Vector3(10.6, 3.6, -2.4), 2.2, 12.0)
	_add_field_lantern(root, Vector3(6.4, 3.25, 4.8), false)
	_add_field_lantern(root, Vector3(6.4, 3.25, -4.8), false)
	_add_field_lantern(root, Vector3(-6.4, 3.25, 4.8), false)
	_add_field_lantern(root, Vector3(-6.4, 3.25, -4.8), false)
	building_count += 1
	citadel_count += 1


func _make_tower(parent: Node3D, local_xz: Vector2, yaw: float, prefix: String = "Watchtower") -> Node3D:
	var root := _new_building_root(parent, prefix, local_xz, yaw)
	_add_box(root, "TowerBase", Vector3(3.5, 1.0, 3.5), Vector3(0.0, 0.5, 0.0), _mats["stone_dark"])
	_add_box(root, "TowerShaft", Vector3(3.1, 10.4, 3.1), Vector3(0.0, 5.2, 0.0), _mats["stone"])
	_add_box(root, "TowerBand", Vector3(3.45, 0.35, 3.45), Vector3(0.0, 6.2, 0.0), _mats["stone_light"])
	_add_box(root, "TowerGallery", Vector3(3.9, 0.55, 3.9), Vector3(0.0, 10.55, 0.0), _mats["stone_light"])
	_add_box(root, "TowerWatchRoom", Vector3(3.3, 2.0, 3.3), Vector3(0.0, 11.75, 0.0), _mats["timber"])
	for bx in [-1.85, 1.85]:
		for bz in [-1.85, 1.85]:
			_add_box(root, "Crenel", Vector3(0.55, 0.72, 0.55), Vector3(float(bx), 11.18, float(bz)), _mats["stone"])
	var roof := _add_cylinder(root, "TowerRoof", 0.10, 2.8, 2.9, Vector3(0.0, 14.2, 0.0), _mats["roof_slate"], 8)
	roof.rotation.y = PI * 0.125
	_add_box(root, "TowerDoor", Vector3(1.0, 1.95, 0.18), Vector3(0.0, 1.95, -1.62), _mats["timber_dark"])
	_add_window_band(root, Vector3(0.0, 5.9, 1.62), 1.0, 1.25)
	_add_window_band(root, Vector3(1.62, 5.9, 0.0), 1.0, 1.25, false)
	_add_window_band(root, Vector3(0.0, 11.8, 1.72), 1.5, 1.1)
	_add_window_band(root, Vector3(1.72, 11.8, 0.0), 1.5, 1.1, false)
	_add_window_band(root, Vector3(-1.72, 11.8, 0.0), 1.5, 1.1, false)
	_add_box(root, "BeaconPost", Vector3(0.14, 0.8, 0.14), Vector3(0.0, 15.8, 0.0), _mats["iron"])
	_add_sphere(root, "Beacon", 0.26, Vector3(0.0, 16.25, 0.0), _lantern_mat, 10)
	lantern_count += 1
	_add_collision(root, Vector3(3.3, 12.6, 3.3), Vector3(0.0, 6.3, 0.0))
	if prefix == "Watchtower":
		_add_light(root, Vector3(0.0, 11.6, 0.0), 1.5, 9.0)
	building_count += 1
	return root


func _make_gatehouse(parent: Node3D, local_xz: Vector2, yaw: float) -> void:
	var root := _new_building_root(parent, "Gatehouse", local_xz, yaw)
	for side in [-1.0, 1.0]:
		var sz := float(side) * 2.62
		_add_box(root, "GateTower", Vector3(2.9, 6.8, 2.55), Vector3(0.0, 3.4, sz), _mats["stone"])
		_add_box(root, "GateTowerTrim", Vector3(3.15, 0.36, 2.8), Vector3(0.0, 6.85, sz), _mats["stone_light"])
		_add_collision(root, Vector3(2.9, 6.8, 2.55), Vector3(0.0, 3.4, sz))
		_add_box(root, "GateCap", Vector3(3.5, 0.3, 3.15), Vector3(0.0, 7.02, sz), _mats["roof_slate"])
		_add_window_band(root, Vector3(-1.48, 4.9, sz), 1.1, 1.0, false)
		_add_window_band(root, Vector3(1.48, 4.9, sz), 1.1, 1.0, false)
		_add_field_lantern(root, Vector3(-1.65, 0.0, float(side) * 1.15), false)
	# Arch lintel above the opening. Bottom edge is at y=4.55, wide enough to walk under.
	_add_box(root, "ArchLintel", Vector3(2.95, 1.5, 6.0), Vector3(0.0, 5.3, 0.0), _mats["stone_light"])
	_add_box(root, "ArchKeystone", Vector3(3.2, 0.55, 1.0), Vector3(0.0, 6.1, 0.0), _mats["gold"])
	_add_box(root, "GateBeam", Vector3(0.35, 0.35, 5.3), Vector3(0.0, 4.48, 0.0), _mats["timber_dark"])
	_add_collision(root, Vector3(2.95, 1.5, 6.0), Vector3(0.0, 5.3, 0.0))
	_add_sphere(root, "GateLantern", 0.26, Vector3(-1.4, 4.15, 0.0), _lantern_mat, 10)
	lantern_count += 1
	_add_light(root, Vector3(-1.9, 3.9, 0.0), 2.0, 11.0)
	building_count += 1
	citadel_count += 1


func _make_chapel(parent: Node3D, local_xz: Vector2, yaw: float, variant: String = "chapel") -> void:
	var width := 6.6 if variant != "monastery" else 8.2
	var depth := 8.8 if variant != "monastery" else 10.4
	var root := _make_house(parent, local_xz, yaw, 2, width, depth, "chapel", variant if variant == "library" else "")
	# Stone bell-cote over the entrance.
	_add_box(root, "BellCote", Vector3(1.4, 3.2, 1.2), Vector3(0.0, 9.5, -depth * 0.5 + 0.7), _mats["stone_light"])
	var top_roof := _add_cylinder(root, "BellCoteRoof", 0.05, 1.3, 1.2, Vector3(0.0, 11.65, -depth * 0.5 + 0.7), _mats["roof_slate"], 4)
	top_roof.rotation.y = PI * 0.25
	_add_sphere(root, "Bell", 0.32, Vector3(0.0, 10.6, -depth * 0.5 + 0.7), _mats["gold"], 10)
	_add_window_band(root, Vector3(0.0, 5.6, -depth * 0.5 - 0.34), 1.4, 2.0)
	_add_window_band(root, Vector3(0.0, 5.6, depth * 0.5 + 0.34), 1.4, 2.0)
	_add_box(root, "Banner", Vector3(0.9, 2.5, 0.10), Vector3(width * 0.31, 4.9, -depth * 0.5 - 0.34), _mats["cloth_blue"] if variant != "monastery" else _mats["cloth_cream"])


func _make_forge(parent: Node3D, local_xz: Vector2, yaw: float, with_smoke: bool = true) -> Node3D:
	var root := _make_house(parent, local_xz, yaw, 2, 4.8, 5.8, "forge")
	var chimney_x := -1.55
	var chimney_z := -1.55
	_add_box(root, "ForgeChimney", Vector3(1.15, 11.0, 1.15), Vector3(chimney_x, 5.5, chimney_z), _mats["stone_dark"])
	_add_box(root, "ChimneyCap", Vector3(1.45, 0.3, 1.45), Vector3(chimney_x, 11.15, chimney_z), _mats["iron"])
	_add_box(root, "ForgeOpening", Vector3(1.8, 1.7, 0.16), Vector3(0.7, 1.65, -2.99), _mats["ember"])
	_add_sphere(root, "ForgeEmber", 0.34, Vector3(0.7, 1.15, -3.15), _ember_mat, 10)
	if with_smoke:
		_add_smoke(root, Vector3(chimney_x, 11.4, chimney_z))
	return root


func _make_stall(parent: Node3D, local_xz: Vector2, yaw: float, cloth: StandardMaterial3D) -> void:
	var root := _new_building_root(parent, "MarketStall", local_xz, yaw)
	for px in [-1.45, 1.45]:
		for pz in [-1.0, 1.0]:
			_add_box(root, "StallPost", Vector3(0.12, 2.55, 0.12), Vector3(float(px), 1.275, float(pz)), _mats["timber_dark"])
	_add_box(root, "StallCounter", Vector3(2.9, 0.95, 1.25), Vector3(0.0, 0.62, 0.0), _mats["timber"])
	_add_collision(root, Vector3(2.9, 1.1, 1.3), Vector3(0.0, 0.55, 0.0))
	_add_box(root, "StallCanopyA", Vector3(1.85, 0.12, 2.75), Vector3(-0.88, 2.72, 0.0), cloth, Vector3(0.0, 0.0, 0.24))
	_add_box(root, "StallCanopyB", Vector3(1.85, 0.12, 2.75), Vector3(0.88, 2.72, 0.0), _mats["cloth_cream"], Vector3(0.0, 0.0, -0.24))
	_add_box(root, "CrateA", Vector3(0.55, 0.5, 0.55), Vector3(-0.95, 1.35, 0.15), _mats["crate"])
	_add_box(root, "CrateB", Vector3(0.45, 0.42, 0.45), Vector3(-0.9, 1.82, 0.12), _mats["crate"])
	_add_sphere(root, "GoodsApple", 0.13, Vector3(0.25, 1.22, -0.05), _mats["fruit_red"], 8)
	_add_sphere(root, "GoodsPear", 0.13, Vector3(0.52, 1.22, 0.06), _mats["fruit_gold"], 8)
	_add_sphere(root, "GoodsBread", 0.15, Vector3(0.86, 1.22, -0.06), _mats["straw"], 8)
	building_count += 1


func _make_campfire(parent: Node3D, local_xz: Vector2) -> void:
	var root := _new_building_root(parent, "Campfire", local_xz, 0.0)
	for i in range(7):
		var angle := TAU * float(i) / 7.0
		_add_box(root, "Stone", Vector3(0.42, 0.30, 0.36), Vector3(cos(angle) * 0.9, 0.16, sin(angle) * 0.9), _mats["stone_dark"], Vector3(0.0, angle, 0.0))
	for i in range(3):
		var angle := TAU * float(i) / 3.0 + 0.4
		_add_box(root, "Log", Vector3(1.15, 0.2, 0.22), Vector3(cos(angle) * 0.33, 0.30, sin(angle) * 0.33), _mats["timber_dark"], Vector3(0.0, angle, 0.22))
	_add_box(root, "Embers", Vector3(0.85, 0.20, 0.85), Vector3(0.0, 0.14, 0.0), _ember_mat)
	_add_sphere(root, "Flame", 0.30, Vector3(0.0, 0.50, 0.0), _ember_mat, 8)
	_add_sparks(root, Vector3(0.0, 0.55, 0.0), 16, 1.0)
	_add_light(root, Vector3(0.0, 1.15, 0.0), 2.3, 11.0)


func _add_sparks(parent: Node3D, local_pos: Vector3, amount: int = 14, energy_scale: float = 1.0) -> GPUParticles3D:
	var sparks := GPUParticles3D.new()
	sparks.name = "Sparks"
	sparks.amount = amount
	sparks.lifetime = 1.3
	sparks.preprocess = 0.2
	sparks.randomness = 0.6
	sparks.local_coords = false
	sparks.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sparks.visibility_aabb = AABB(Vector3(-3.0, -1.0, -3.0), Vector3(6.0, 7.0, 6.0))
	sparks.position = local_pos
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.28
	process.direction = Vector3(0.0, 1.0, 0.0)
	process.spread = 38.0
	process.initial_velocity_min = 0.8 * energy_scale
	process.initial_velocity_max = 2.8 * energy_scale
	process.gravity = Vector3(0.35, 1.6, 0.15)
	process.scale_min = 0.5
	process.scale_max = 1.2
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.85, 0.45, 1.0))
	ramp.set_color(1, Color(1.0, 0.25, 0.05, 0.0))
	var ramp_texture := GradientTexture1D.new()
	ramp_texture.gradient = ramp
	process.color_ramp = ramp_texture
	sparks.process_material = process
	var quad := QuadMesh.new()
	quad.size = Vector2(0.09, 0.09)
	var spark_mat := _mat("spark", Color(1.0, 0.62, 0.22, 1.0), 0.4)
	spark_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	spark_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	spark_mat.billboard_keep_scale = true
	spark_mat.vertex_color_use_as_albedo = true
	spark_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	spark_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	spark_mat.disable_receive_shadows = true
	quad.material = spark_mat
	sparks.draw_pass_1 = quad
	parent.add_child(sparks)
	return sparks


# =============================================================================
# Expanded outer city: canal, outer wall, bridges, and outer districts
# =============================================================================

func _make_canal(root: Node3D) -> void:
	var inner := Layout.CANAL_RADIUS - Layout.CANAL_HALF_WIDTH
	var outer := Layout.CANAL_RADIUS + Layout.CANAL_HALF_WIDTH
	var segments := 128
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var indices := PackedInt32Array()
	for i in range(segments):
		var angle := TAU * float(i) / float(segments)
		var dir := Vector2(cos(angle), sin(angle))
		vertices.append(Vector3(dir.x * inner, 0.05, dir.y * inner))
		vertices.append(Vector3(dir.x * outer, 0.05, dir.y * outer))
		normals.append(Vector3.UP)
		normals.append(Vector3.UP)
	for i in range(segments):
		var a0 := i * 2
		var a1 := a0 + 1
		var b0 := ((i + 1) % segments) * 2
		var b1 := b0 + 1
		indices.append(a0)
		indices.append(b0)
		indices.append(a1)
		indices.append(a1)
		indices.append(b0)
		indices.append(b1)
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _mats["canal_water"])
	var instance := MeshInstance3D.new()
	instance.name = "OuterCanal"
	instance.mesh = mesh
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(instance)


func _make_bridge(root: Node3D, angle: float, bridge_name: String, grand: bool) -> void:
	var width := 8.4 if grand else 6.4
	var bridge := Node3D.new()
	bridge.name = bridge_name
	bridge.position = Vector3(cos(angle), 0.0, sin(angle)) * Layout.CANAL_RADIUS
	bridge.rotation.y = -angle
	root.add_child(bridge)
	_add_box(bridge, "Deck", Vector3(10.2, 0.16, width), Vector3(0.0, 0.02, 0.0), _mats["stone_light"])
	_add_box(bridge, "DeckRoad", Vector3(9.8, 0.05, width - 1.4), Vector3(0.0, 0.12, 0.0), _mats["road"])
	for side in [-1.0, 1.0]:
		var z := float(side) * (width * 0.5 - 0.18)
		_add_box(bridge, "Railing", Vector3(10.2, 0.16, 0.18), Vector3(0.0, 1.08, z), _mats["timber_dark"])
		for k in range(6):
			var x := -4.5 + float(k) * 1.8
			_add_box(bridge, "Post", Vector3(0.24, 1.0, 0.24), Vector3(x, 0.55, z), _mats["stone_light"] if grand else _mats["stone"])
		_add_collision(bridge, Vector3(10.0, 1.2, 0.22), Vector3(0.0, 0.6, z))
	if grand:
		for x in [-4.3, 4.3]:
			for side in [-1.0, 1.0]:
				_add_field_lantern(bridge, Vector3(float(x), 0.0, float(side) * (width * 0.5 - 0.3)), false)


func _make_outer_wall(root: Node3D) -> void:
	var segments := 64
	var radius := Layout.OUTER_WALL_RADIUS
	var wall_len := 2.0 * radius * sin(PI / float(segments)) + 0.18
	var chord_radius := radius * cos(PI / float(segments))
	for i in range(segments):
		var angle := TAU * float(i) / float(segments)
		if i % 16 == 0:
			_make_gatehouse(root, Vector2(cos(angle), sin(angle)) * Layout.OUTER_GATE_RADIUS, -angle)
			outer_gate_count += 1
			_make_bridge(root, angle, "GrandBridge_%d" % i if (i == 0 or i == 48) else "CanalBridge_%d" % i, i == 0 or i == 48)
			continue
		var px := cos(angle) * chord_radius
		var pz := sin(angle) * chord_radius
		var yaw := -angle - PI * 0.5
		_add_box(root, "OuterWall", Vector3(wall_len, 5.4, 2.2), Vector3(px, 2.7, pz), _mats["stone"], Vector3(0.0, yaw, 0.0))
		_add_box(root, "OuterWallTop", Vector3(wall_len + 0.14, 0.42, 2.5), Vector3(px, 5.6, pz), _mats["stone_dark"], Vector3(0.0, yaw, 0.0))
		_add_collision(root, Vector3(wall_len, 5.4, 2.2), Vector3(px, 2.7, pz), Vector3(0.0, yaw, 0.0))


func _make_slum_home(parent: Node3D, local_xz: Vector2, yaw: float, width: float, depth: float) -> Node3D:
	var root := _new_building_root(parent, "SlumHome", local_xz, yaw)
	var ground_mat: StandardMaterial3D = _mats["timber"] if _rng.randf() < 0.45 else _mats["plaster_cool"]
	var upper_mat: StandardMaterial3D = _mats["timber"] if _rng.randf() < 0.55 else _mats["timber_green"]
	var roof_mat: StandardMaterial3D = _mats["roof_moss"] if _rng.randf() < 0.62 else _mats["roof_red"]
	_add_box(root, "Foundation", Vector3(width + 0.18, 0.55, depth + 0.18), Vector3(0.0, 0.275, 0.0), _mats["stone_dark"])
	_add_box(root, "LowerFloor", Vector3(width, 2.55, depth), Vector3(0.0, 1.825, 0.0), ground_mat)
	_add_box(root, "UpperFloor", Vector3(width + 0.28, 2.25, depth + 0.28), Vector3(0.0, 4.225, 0.0), upper_mat)
	_add_box(root, "Beam", Vector3(width + 0.42, 0.16, depth + 0.42), Vector3(0.0, 3.10, 0.0), _mats["timber_dark"])
	_add_box(root, "Door", Vector3(0.85, 1.8, 0.12), Vector3(0.0, 1.45, -depth * 0.5 - 0.045), _mats["timber_dark"])
	_add_window_band(root, Vector3(0.0, 4.25, (depth + 0.28) * 0.5 + 0.045), 1.2, 0.9)
	_add_window_band(root, Vector3(width * 0.27, 1.85, -depth * 0.5 - 0.045), 0.8, 0.85)
	var eave := 3.10 + 2.25
	var roof_rise := 1.45
	var half_w := (width + 0.28) * 0.5 + 0.28
	var slope_len := sqrt(half_w * half_w + roof_rise * roof_rise)
	var slope_angle := atan2(roof_rise, half_w)
	_add_box(root, "RoofLeft", Vector3(slope_len, 0.16, depth + 0.85), Vector3(-half_w * 0.5, eave + roof_rise * 0.5, 0.0), roof_mat, Vector3(0.0, 0.0, slope_angle))
	_add_box(root, "RoofRight", Vector3(slope_len, 0.16, depth + 0.85), Vector3(half_w * 0.5, eave + roof_rise * 0.5, 0.0), roof_mat, Vector3(0.0, 0.0, -slope_angle))
	_add_box(root, "Ridge", Vector3(0.22, 0.2, depth + 0.9), Vector3(0.0, eave + roof_rise + 0.03, 0.0), _mats["timber_dark"])
	_add_collision(root, Vector3(width, eave + 0.6, depth), Vector3(0.0, (eave + 0.6) * 0.5, 0.0))
	building_count += 1
	return root


func _make_windmill(parent: Node3D, local_xz: Vector2, yaw: float) -> Node3D:
	var root := _new_building_root(parent, "Windmill", local_xz, yaw)
	_add_cylinder(root, "MillBase", 2.25, 2.9, 3.0, Vector3(0.0, 1.5, 0.0), _mats["stone"], 12)
	_add_cylinder(root, "MillTower", 1.6, 2.25, 7.0, Vector3(0.0, 6.5, 0.0), _mats["plaster"], 12)
	_add_cylinder(root, "MillGallery", 2.3, 2.3, 0.25, Vector3(0.0, 9.85, 0.0), _mats["stone_dark"], 12)
	_add_cylinder(root, "MillCap", 0.05, 2.0, 2.6, Vector3(0.0, 11.3, 0.0), _mats["roof_slate"], 12)
	_add_box(root, "MillDoor", Vector3(1.1, 2.0, 0.2), Vector3(0.0, 1.9, -2.72), _mats["timber_dark"])
	_add_window_band(root, Vector3(2.05, 6.2, 0.0), 1.0, 1.1, false)
	_add_window_band(root, Vector3(-2.05, 6.2, 0.0), 1.0, 1.1, false)
	_add_collision(root, Vector3(4.4, 9.0, 4.4), Vector3(0.0, 4.5, 0.0))
	var rotor := Node3D.new()
	rotor.name = "MillRotor"
	rotor.position = Vector3(0.0, 8.0, -2.15)
	root.add_child(rotor)
	_add_sphere(rotor, "Hub", 0.35, Vector3.ZERO, _mats["timber_dark"], 10)
	for i in range(4):
		var blade_angle := float(i) * PI * 0.5 + PI * 0.25
		var blade_offset := Vector3(0.0, 3.05, 0.0).rotated(Vector3(0.0, 0.0, 1.0), blade_angle)
		_add_box(rotor, "Blade", Vector3(1.05, 5.9, 0.14), blade_offset, _mats["cloth_cream"], Vector3(0.0, 0.0, blade_angle))
	_windmill_rotors.append(rotor)
	building_count += 1
	return root


func _add_clock_face(root: Node3D, center: Vector3, facing_z: bool) -> void:
	var normal := Vector3(0.0, 0.0, 1.0) if facing_z else Vector3(1.0, 0.0, 0.0)
	var tangent := Vector3(1.0, 0.0, 0.0) if facing_z else Vector3(0.0, 0.0, 1.0)
	var face_size := Vector3(2.3, 2.3, 0.16) if facing_z else Vector3(0.16, 2.3, 2.3)
	_add_box(root, "ClockFace", face_size, center, _mats["iron"])
	var bar_h := Vector3(2.6, 0.16, 0.2) if facing_z else Vector3(0.2, 0.16, 2.6)
	var bar_v := Vector3(0.16, 2.6, 0.2) if facing_z else Vector3(0.2, 2.6, 0.16)
	_add_box(root, "ClockFrame", bar_h, center + Vector3(0.0, 1.2, 0.0) + normal * 0.02, _mats["gold"])
	_add_box(root, "ClockFrame", bar_h, center - Vector3(0.0, 1.2, 0.0) + normal * 0.02, _mats["gold"])
	_add_box(root, "ClockFrame", bar_v, center + tangent * 1.2 + normal * 0.02, _mats["gold"])
	_add_box(root, "ClockFrame", bar_v, center - tangent * 1.2 + normal * 0.02, _mats["gold"])
	var hand_angle := 0.55
	var hand_offset := Vector3(0.0, 1.0, 0.0).rotated(normal, hand_angle) * 0.38
	_add_box(root, "ClockHand", Vector3(0.12, 0.95, 0.12), center + normal * 0.13 + hand_offset, _mats["gold"], Vector3(0.0, 0.0, hand_angle) if facing_z else Vector3(hand_angle, 0.0, 0.0))
	var minute_angle := -1.35
	var minute_offset := Vector3(0.0, 1.0, 0.0).rotated(normal, minute_angle) * 0.26
	_add_box(root, "ClockHand", Vector3(0.10, 0.66, 0.12), center + normal * 0.15 + minute_offset, _mats["gold"], Vector3(0.0, 0.0, minute_angle) if facing_z else Vector3(minute_angle, 0.0, 0.0))


func _make_clock_tower(parent: Node3D, local_xz: Vector2, yaw: float) -> Node3D:
	var root := _new_building_root(parent, "ClockTower", local_xz, yaw)
	_add_box(root, "TowerBase", Vector3(4.5, 1.0, 4.5), Vector3(0.0, 0.5, 0.0), _mats["stone_dark"])
	_add_box(root, "TowerShaft", Vector3(3.8, 24.0, 3.8), Vector3(0.0, 13.0, 0.0), _mats["stone"])
	for band_y in [6.2, 12.5, 19.4]:
		_add_box(root, "TowerBand", Vector3(4.15, 0.42, 4.15), Vector3(0.0, float(band_y), 0.0), _mats["stone_light"])
	_add_box(root, "Door", Vector3(1.5, 2.7, 0.22), Vector3(0.0, 2.35, -1.98), _mats["timber_dark"])
	_add_window_band(root, Vector3(0.0, 10.0, 1.95), 1.1, 1.5)
	_add_window_band(root, Vector3(1.95, 15.5, 0.0), 1.1, 1.5, false)
	_add_window_band(root, Vector3(-1.95, 15.5, 0.0), 1.1, 1.5, false)
	_add_clock_face(root, Vector3(0.0, 21.6, -2.02), true)
	_add_clock_face(root, Vector3(0.0, 21.6, 2.02), true)
	_add_clock_face(root, Vector3(-2.02, 21.6, 0.0), false)
	_add_clock_face(root, Vector3(2.02, 21.6, 0.0), false)
	_add_box(root, "Gallery", Vector3(4.7, 0.45, 4.7), Vector3(0.0, 25.4, 0.0), _mats["stone_light"])
	_add_box(root, "Belfry", Vector3(2.7, 2.4, 2.7), Vector3(0.0, 26.8, 0.0), _mats["stone"])
	_add_window_band(root, Vector3(0.0, 26.9, 1.42), 1.4, 1.7)
	_add_window_band(root, Vector3(0.0, 26.9, -1.42), 1.4, 1.7)
	var spire := _add_cylinder(root, "Spire", 0.06, 3.4, 5.6, Vector3(0.0, 31.0, 0.0), _mats["roof_slate"], 4)
	spire.rotation.y = PI * 0.25
	_add_sphere(root, "SpireBeacon", 0.34, Vector3(0.0, 34.0, 0.0), _lantern_mat, 12)
	lantern_count += 1
	_add_collision(root, Vector3(4.0, 26.0, 4.0), Vector3(0.0, 13.0, 0.0))
	_add_light(root, Vector3(0.0, 24.8, -2.8), 2.6, 24.0)
	building_count += 1
	return root


func _make_cathedral(parent: Node3D, local_xz: Vector2, yaw: float) -> Node3D:
	var root := _new_building_root(parent, "GrandCathedral", local_xz, yaw)
	var width := 11.6
	var depth := 6.2
	var eave := 8.2
	_add_box(root, "Foundation", Vector3(width + 0.6, 0.9, depth + 0.6), Vector3(0.0, 0.45, 0.0), _mats["stone_dark"])
	_add_box(root, "Hall", Vector3(width, eave, depth), Vector3(0.0, eave * 0.5, 0.0), _mats["stone_light"])
	_add_collision(root, Vector3(width, eave + 1.0, depth), Vector3(0.0, (eave + 1.0) * 0.5, 0.0))
	var roof_rise := 2.5
	var half_w := width * 0.5 + 0.35
	var slope_len := sqrt(half_w * half_w + roof_rise * roof_rise)
	var slope_angle := atan2(roof_rise, half_w)
	_add_box(root, "RoofLeft", Vector3(slope_len, 0.2, depth + 0.8), Vector3(-half_w * 0.5, eave + roof_rise * 0.5, 0.0), _mats["roof_slate"], Vector3(0.0, 0.0, slope_angle))
	_add_box(root, "RoofRight", Vector3(slope_len, 0.2, depth + 0.8), Vector3(half_w * 0.5, eave + roof_rise * 0.5, 0.0), _mats["roof_slate"], Vector3(0.0, 0.0, -slope_angle))
	_add_box(root, "Ridge", Vector3(0.32, 0.26, depth + 0.9), Vector3(0.0, eave + roof_rise + 0.05, 0.0), _mats["gold"])
	for side in [-1.0, 1.0]:
		var sx := float(side) * (width * 0.5 - 1.05)
		_add_box(root, "SpireFront", Vector3(2.0, 16.0, 2.0), Vector3(sx, 8.6, -depth * 0.5 + 0.7), _mats["stone_light"])
		var cone := _add_cylinder(root, "SpireRoof", 0.05, 1.45, 4.8, Vector3(sx, 19.0, -depth * 0.5 + 0.7), _mats["roof_slate"], 8)
		cone.rotation.y = PI * 0.125
		_add_sphere(root, "SpireFinial", 0.2, Vector3(sx, 21.5, -depth * 0.5 + 0.7), _mats["gold"], 8)
		_add_collision(root, Vector3(2.0, 16.0, 2.0), Vector3(sx, 8.6, -depth * 0.5 + 0.7))
		_add_window_band(root, Vector3(sx, 13.2, -depth * 0.5 - 0.33), 1.0, 2.2)
	var rose_frame := _add_cylinder(root, "RoseFrame", 1.25, 1.25, 0.12, Vector3(0.0, 5.4, -depth * 0.5 - 0.09), _mats["gold"], 20)
	rose_frame.rotation.x = PI * 0.5
	var rose := _add_cylinder(root, "RoseWindow", 0.95, 0.95, 0.16, Vector3(0.0, 5.4, -depth * 0.5 - 0.15), _window_mat, 20)
	rose.rotation.x = PI * 0.5
	_add_box(root, "GreatDoor", Vector3(2.7, 3.9, 0.2), Vector3(0.0, 2.85, -depth * 0.5 - 0.08), _mats["timber_dark"])
	_add_box(root, "DoorArch", Vector3(3.2, 0.45, 0.3), Vector3(0.0, 4.9, -depth * 0.5 - 0.10), _mats["stone_light"])
	_add_window_band(root, Vector3(0.0, 4.7, depth * 0.5 + 0.34), 5.2, 2.8)
	_add_window_band(root, Vector3(width * 0.5 + 0.34, 4.8, 0.0), 3.2, 2.8, false)
	_add_window_band(root, Vector3(-width * 0.5 - 0.34, 4.8, 0.0), 3.2, 2.8, false)
	_add_box(root, "Banner", Vector3(1.0, 3.2, 0.12), Vector3(0.0, 11.0, -depth * 0.5 - 0.42), _mats["cloth_blue"])
	_add_field_lantern(root, Vector3(-width * 0.5 + 0.8, 0.0, -depth * 0.5 - 1.1), true, 2.0, 12.0)
	_add_field_lantern(root, Vector3(width * 0.5 - 0.8, 0.0, -depth * 0.5 - 1.1), false)
	building_count += 1
	return root


func _make_wheat_field(parent: Node3D, angle: float, radius: float, width: float, depth: float, with_fence: bool) -> Node3D:
	var root := Node3D.new()
	root.name = "WheatField"
	root.position = Vector3(cos(angle), 0.0, sin(angle)) * radius
	root.rotation.y = PI * 0.5 - angle
	parent.add_child(root)
	_add_box(root, "Soil", Vector3(width, 0.16, depth), Vector3(0.0, 0.07, 0.0), _mats["road"])
	for row in range(3):
		var z := (-0.32 + float(row) * 0.32) * depth
		var crop_mat: StandardMaterial3D = _mats["wheat"] if row % 2 == 0 else _mats["wheat_green"]
		_add_box(root, "CropRow", Vector3(width - 0.5, 0.36 + 0.05 * float(row % 2), depth * 0.20), Vector3(0.0, 0.34, z), crop_mat)
	if with_fence:
		for side in [-1.0, 1.0]:
			var fz := float(side) * depth * 0.5
			_add_box(root, "FenceRail", Vector3(width + 0.2, 0.10, 0.10), Vector3(0.0, 0.82, fz), _mats["timber"])
			_add_box(root, "FenceRailLow", Vector3(width + 0.2, 0.09, 0.09), Vector3(0.0, 0.48, fz), _mats["timber"])
			var fx := float(side) * width * 0.5
			_add_box(root, "FenceRail", Vector3(0.10, 0.10, depth + 0.2), Vector3(fx, 0.82, 0.0), _mats["timber"])
			_add_box(root, "FenceRailLow", Vector3(0.09, 0.09, depth + 0.2), Vector3(fx, 0.48, 0.0), _mats["timber"])
			for k in range(4):
				var t := -0.5 + (float(k) + 0.5) / 4.0
				_add_box(root, "FencePost", Vector3(0.16, 1.0, 0.16), Vector3(t * width, 0.5, fz), _mats["timber_dark"])
				_add_box(root, "FencePost", Vector3(0.16, 1.0, 0.16), Vector3(fx, 0.5, t * depth), _mats["timber_dark"])
	return root


func _build_outer_expansion() -> void:
	var root := get_node_or_null("PinewatchCitadel") as Node3D
	if root == null:
		return
	_make_canal(root)
	_make_outer_wall(root)

	# Merchant Bazaar Quarter: 26 covered stalls, 8 warehouses, plus the inner market.
	var stall_cloths: Array[StandardMaterial3D] = [_mats["cloth_red"], _mats["cloth_green"], _mats["cloth_blue"], _mats["cloth_cream"]]
	for row in range(2):
		var stall_radius := 49.0 if row == 0 else 54.2
		var stall_count := 13
		for i in range(stall_count):
			var t := (float(i) + 0.5) / float(stall_count)
			var angle := lerpf(0.21, 1.49, t)
			_make_stall(root, Vector2(cos(angle), sin(angle)) * stall_radius, PI * 0.5 - angle, stall_cloths[(i + row * 2) % stall_cloths.size()])
			citadel_count += 1
			bazaar_count += 1
	for i in range(8):
		var t := (float(i) + 0.5) / 8.0
		var angle := lerpf(0.23, 1.47, t)
		var spacing := (1.24 / 8.0) * 59.4
		var hw := clampf(spacing - 2.4, 6.0, 7.6)
		_make_house(root, Vector2(cos(angle), sin(angle)) * 59.4, PI * 0.5 - angle, 2, hw, 5.2, "harbor", "storehouse")
		citadel_count += 1
		bazaar_count += 1

	# Riverfront Mill & Farms: barns, farmhouses, windmills, and wheat fields.
	for i in range(5):
		var t := (float(i) + 0.5) / 5.0
		var angle := lerpf(1.66, 2.96, t)
		if i % 2 == 0:
			_make_house(root, Vector2(cos(angle), sin(angle)) * 49.1, PI * 0.5 - angle, 2, 7.0, 5.2, "barn", "barn")
		else:
			_make_house(root, Vector2(cos(angle), sin(angle)) * 49.1, PI * 0.5 - angle, 2, 5.4, 5.0, "farm")
		citadel_count += 1
		riverfront_count += 1
	for i in range(2):
		var angle := 1.74 if i == 0 else 2.90
		_make_windmill(root, Vector2(cos(angle), sin(angle)) * 51.8, PI * 0.5 - angle)
		citadel_count += 1
		riverfront_count += 1
	var field_angles: Array[float] = [1.97, 2.22, 2.47, 2.72]
	for i in range(field_angles.size()):
		_make_wheat_field(root, field_angles[i], 57.8, 8.2, 6.2, i % 2 == 0)

	# Noble Terraces: nine tall manors, a clock tower, and a cathedral hall.
	for i in range(6):
		var t := (float(i) + 0.5) / 6.0
		var angle := lerpf(3.30, 4.52, t)
		if i == 2:
			_make_clock_tower(root, Vector2(cos(angle), sin(angle)) * 50.5, PI * 0.5 - angle)
		else:
			var spacing := (1.22 / 6.0) * 50.5
			var hw := clampf(spacing - 1.8, 5.4, 8.2)
			_make_house(root, Vector2(cos(angle), sin(angle)) * 50.5, PI * 0.5 - angle, 3, hw, 6.0, "noble", "manor")
		citadel_count += 1
		noble_count += 1
	for i in range(5):
		var t := (float(i) + 0.5) / 5.0
		var angle := lerpf(3.30, 4.52, t)
		if i == 2:
			_make_cathedral(root, Vector2(cos(angle), sin(angle)) * 57.7, PI * 0.5 - angle)
		else:
			var spacing := (1.22 / 5.0) * 57.7
			var hw := clampf(spacing - 3.0, 6.0, 9.2)
			_make_house(root, Vector2(cos(angle), sin(angle)) * 57.7, PI * 0.5 - angle, 3, hw, 5.9, "noble", "manor")
		citadel_count += 1
		noble_count += 1

	# Timber Ward & Slums: 64 extra timber homes in four dense rings.
	var slum_rows: Array[Dictionary] = [
		{"radius": 48.9, "count": 14},
		{"radius": 52.9, "count": 15},
		{"radius": 56.9, "count": 17},
		{"radius": 60.9, "count": 18},
	]
	for row in slum_rows:
		var radius: float = float(row["radius"])
		var count: int = int(row["count"])
		var spacing := (1.30 / float(count)) * radius
		var hw := clampf(spacing - 0.95, 2.7, 3.7)
		for i in range(count):
			var t := (float(i) + 0.5) / float(count)
			var angle := lerpf(4.82, 6.12, t)
			_make_slum_home(root, Vector2(cos(angle), sin(angle)) * radius, PI * 0.5 - angle, hw, 3.25)
			citadel_count += 1
			slum_count += 1

	# Outer wall avenue lanterns and district gate lanterns.
	var gate_angles: Array[float] = [0.0, PI * 0.5, PI, PI * 1.5]
	for gi in range(gate_angles.size()):
		var a: float = gate_angles[gi]
		var radial := Vector2(cos(a), sin(a))
		var tangent := Vector2(-sin(a), cos(a))
		for side in [-1.0, 1.0]:
			var pos := radial * 60.2 + tangent * (float(side) * 2.7)
			_add_field_lantern(root, Vector3(pos.x, 0.0, pos.y), false)
	var district_lanterns: Array[Dictionary] = [
		{"angle": 0.21, "light": true, "energy": 2.0, "range": 12.0},
		{"angle": 1.49, "light": false, "energy": 1.5, "range": 9.0},
		{"angle": 1.67, "light": true, "energy": 1.9, "range": 11.0},
		{"angle": 2.95, "light": false, "energy": 1.5, "range": 9.0},
		{"angle": 3.31, "light": true, "energy": 1.9, "range": 11.0},
		{"angle": 4.51, "light": false, "energy": 1.5, "range": 9.0},
		{"angle": 4.83, "light": true, "energy": 1.9, "range": 11.0},
		{"angle": 6.11, "light": false, "energy": 1.5, "range": 9.0},
	]
	for spot in district_lanterns:
		var a: float = float(spot["angle"])
		var pos := Vector2(cos(a), sin(a)) * 46.25
		_add_field_lantern(root, Vector3(pos.x, 0.0, pos.y), bool(spot["light"]), float(spot["energy"]), float(spot["range"]))


# =============================================================================
# Citadel, settlements, walls, and docks
# =============================================================================

func _build_citadel() -> void:
	var root := Node3D.new()
	root.name = "PinewatchCitadel"
	root.position = Vector3(Layout.CITY_CENTER.x, Layout.get_pad_height("pinewatch"), Layout.CITY_CENTER.y)
	add_child(root)

	_make_keep(root)

	# Four watchtowers guard the elevated keep.
	for tower_pos in [Vector2(8.4, 7.0), Vector2(-8.4, 7.0), Vector2(8.4, -7.0), Vector2(-8.4, -7.0)]:
		var tp: Vector2 = tower_pos
		_make_tower(root, tp, 0.0)
		citadel_count += 1

	# Arch gates in the city wall on the east and west approaches.
	_make_gatehouse(root, Vector2(-44.6, 0.0), 0.0)
	_make_gatehouse(root, Vector2(44.6, 0.0), 0.0)

	# Chapel on the north lane.
	var chapel_root := _make_house(root, Vector2(0.0, 14.2), 0.0, 2, 6.2, 6.4, "chapel")
	_add_box(chapel_root, "ChapelBellCote", Vector3(1.3, 2.6, 1.1), Vector3(0.0, 10.0, -2.4), _mats["stone_light"])
	var cote_roof := _add_cylinder(chapel_root, "ChapelCoteRoof", 0.05, 1.15, 1.1, Vector3(0.0, 11.85, -2.4), _mats["roof_slate"], 4)
	cote_roof.rotation.y = PI * 0.25
	_add_sphere(chapel_root, "ChapelBell", 0.28, Vector3(0.0, 10.95, -2.4), _mats["gold"], 10)
	citadel_count += 1

	# Ring wall: 44 segments, with openings at the two gates (angles 0 and PI).
	var wall_segments := 44
	var wall_len := 2.0 * Layout.CITY_WALL_RADIUS * sin(PI / float(wall_segments)) + 0.16
	var wall_radius := Layout.CITY_WALL_RADIUS * cos(PI / float(wall_segments))
	for i in range(wall_segments):
		if i % 11 == 0:
			continue
		var angle := TAU * float(i) / float(wall_segments)
		var px := cos(angle) * wall_radius
		var pz := sin(angle) * wall_radius
		var yaw := -angle - PI * 0.5
		_add_box(root, "Wall", Vector3(wall_len, 4.2, 2.0), Vector3(px, 2.1, pz), _mats["stone"], Vector3(0.0, yaw, 0.0))
		_add_box(root, "WallTop", Vector3(wall_len + 0.12, 0.38, 2.28), Vector3(px, 4.4, pz), _mats["stone_dark"], Vector3(0.0, yaw, 0.0))
		_add_collision(root, Vector3(wall_len, 4.2, 2.0), Vector3(px, 2.1, pz), Vector3(0.0, yaw, 0.0))

	# Houses fill the four outer wards in two rings. Each ring is split into
	# fixed slots so the building count is the same on every run.
	var sectors: Array[Dictionary] = [
		{"id": "market", "start": 0.18, "end": 1.52, "inner": 6, "outer": 8, "style": "market"},
		{"id": "forge", "start": 1.64, "end": 2.98, "inner": 4, "outer": 7, "style": "forge"},
		{"id": "harbor", "start": 3.30, "end": 4.64, "inner": 4, "outer": 8, "style": "harbor"},
		{"id": "timber", "start": 4.76, "end": 6.10, "inner": 5, "outer": 8, "style": "timber"},
	]
	var inner_radius := 22.5
	var outer_radius := 35.6
	for sector in sectors:
		var s_start: float = float(sector["start"])
		var s_end: float = float(sector["end"])
		var s_span: float = s_end - s_start
		var s_style: String = String(sector["style"])
		var inner_n: int = int(sector["inner"])
		for i in range(inner_n):
			var t := (float(i) + 0.5) / float(inner_n)
			var angle := s_start + s_span * t
			var spacing := (s_span / float(inner_n)) * inner_radius
			var hw := clampf(spacing - _rng.randf_range(0.9, 1.25), 3.2, 6.2)
			var hd := _rng.randf_range(4.7, 5.6)
			var stories := 2 if _rng.randf() < 0.45 else 3
			_make_house(root, Vector2(cos(angle), sin(angle)) * inner_radius, PI * 0.5 - angle, stories, hw, hd, s_style)
			citadel_count += 1
		var outer_n: int = int(sector["outer"])
		for i in range(outer_n):
			var t := (float(i) + 0.5) / float(outer_n)
			var angle := s_start + s_span * t
			var spacing := (s_span / float(outer_n)) * outer_radius
			var hw := clampf(spacing - _rng.randf_range(0.85, 1.15), 3.3, 5.8)
			var hd := _rng.randf_range(4.5, 5.4)
			var stories := 2 if _rng.randf() < 0.62 else 3
			_make_house(root, Vector2(cos(angle), sin(angle)) * outer_radius, PI * 0.5 - angle, stories, hw, hd, s_style)
			citadel_count += 1

	# Market stalls: eight on two arc rows in Market Ward.
	var stall_cloths: Array[StandardMaterial3D] = [_mats["cloth_red"], _mats["cloth_green"], _mats["cloth_blue"], _mats["cloth_cream"]]
	var inner_stall_angles: Array[float] = [0.25, 0.50, 0.75, 1.00]
	for i in range(inner_stall_angles.size()):
		var a: float = inner_stall_angles[i]
		_make_stall(root, Vector2(cos(a), sin(a)) * 16.0, PI * 0.5 - a, stall_cloths[i % stall_cloths.size()])
		citadel_count += 1
	var outer_stall_angles: Array[float] = [0.375, 0.625, 0.875, 1.125]
	for i in range(outer_stall_angles.size()):
		var a: float = outer_stall_angles[i]
		_make_stall(root, Vector2(cos(a), sin(a)) * 18.3, PI * 0.5 - a, stall_cloths[(i + 1) % stall_cloths.size()])
		citadel_count += 1

	# Forge Row: six smoking forges between the housing rings.
	for i in range(6):
		var t := (float(i) + 0.5) / 6.0
		var a := lerpf(1.66, 2.96, t)
		_make_forge(root, Vector2(cos(a), sin(a)) * 29.0, PI * 0.5 - a, true)
		citadel_count += 1

	# Lantern Gate ward: four storehouses.
	for i in range(4):
		var t := (float(i) + 0.5) / 4.0
		var a := lerpf(3.32, 4.62, t)
		_make_house(root, Vector2(cos(a), sin(a)) * 29.2, PI * 0.5 - a, 2, 6.2, 5.2, "harbor", "storehouse")
		citadel_count += 1

	# Timber Ward: two inns and three barracks along the middle ring.
	var timber_special := ["inn", "barracks", "barracks", "inn", "barracks"]
	var timber_upper := ["timber", "stone", "stone", "market", "stone"]
	for i in range(5):
		var t := (float(i) + 0.5) / 5.0
		var a := lerpf(4.78, 6.08, t)
		_make_house(root, Vector2(cos(a), sin(a)) * 29.0, PI * 0.5 - a, 2, 5.4, 5.0, timber_upper[i], timber_special[i])
		citadel_count += 1

	# Street lanterns on the avenues and at plazas. A few cast real warm light.
	var lantern_spots: Array[Dictionary] = [
		{"xz": Vector2(42.2, 2.3), "light": true, "energy": 2.1, "range": 12.0},
		{"xz": Vector2(-42.2, 2.3), "light": true, "energy": 2.1, "range": 12.0},
		{"xz": Vector2(17.0, 2.3), "light": true, "energy": 1.7, "range": 10.0},
		{"xz": Vector2(-17.0, 2.3), "light": true, "energy": 1.7, "range": 10.0},
		{"xz": Vector2(2.3, 17.0), "light": true, "energy": 1.7, "range": 10.0},
		{"xz": Vector2(-2.3, -17.0), "light": false, "energy": 1.5, "range": 9.0},
		{"xz": Vector2(30.0, 2.3), "light": false, "energy": 1.5, "range": 9.0},
		{"xz": Vector2(-30.0, 2.3), "light": false, "energy": 1.5, "range": 9.0},
		{"xz": Vector2(2.3, -28.0), "light": false, "energy": 1.5, "range": 9.0},
		{"xz": Vector2(12.6, 12.8), "light": true, "energy": 1.9, "range": 11.0},
		{"xz": Vector2(-12.6, 12.4), "light": true, "energy": 1.9, "range": 11.0},
		{"xz": Vector2(24.0, -3.2), "light": true, "energy": 1.9, "range": 11.0},
		{"xz": Vector2(-18.0, -9.5), "light": false, "energy": 1.5, "range": 9.0},
	]
	for spot in lantern_spots:
		var lx: Vector2 = spot["xz"]
		_add_field_lantern(root, Vector3(lx.x, 0.0, lx.y), bool(spot["light"]), float(spot["energy"]), float(spot["range"]))

	# Small lantern clusters near the keep stairs.
	_add_field_lantern(root, Vector3(13.8, 0.0, 2.2), false)
	_add_field_lantern(root, Vector3(13.8, 0.0, -2.2), false)


func _build_settlement(pad_id: String) -> void:
	var pad: Dictionary = Layout.get_pad(pad_id)
	if pad.is_empty():
		return
	var center: Vector2 = pad["center"]
	var pad_radius: float = float(pad["radius"])
	var root := Node3D.new()
	root.name = "Settlement_" + pad_id.capitalize()
	root.position = Vector3(center.x, float(pad["height"]), center.y)
	add_child(root)

	var r_house := pad_radius * 0.48
	var r_special := pad_radius * 0.72
	var style := "timber"
	if pad_id == "mistlake":
		style = "harbor"
	elif pad_id == "cinder":
		style = "forge"
	elif pad_id == "highwatch":
		style = "stone"

	# Eight homes on a ring around an open central green.
	for i in range(8):
		var angle := TAU * float(i) / 8.0 + PI / 8.0
		var spacing := (TAU / 8.0) * r_house
		var hw := clampf(spacing - 1.05, 3.2, 4.8)
		var hd := 4.4
		var stories := 2 if (i % 3 != 0) else 3
		_make_house(root, Vector2(cos(angle), sin(angle)) * r_house, PI * 0.5 - angle, stories, hw, hd, style)
		settlement_count += 1

	# Four special buildings on the outer ring.
	for i in range(4):
		var angle := TAU * float(i) / 4.0
		var pos := Vector2(cos(angle), sin(angle)) * r_special
		var yaw := PI * 0.5 - angle
		if pad_id == "mistlake":
			if i == 0:
				_make_house(root, pos, yaw, 2, 5.2, 5.0, "harbor", "tavern")
			elif i == 1:
				_make_chapel(root, pos, yaw)
			elif i == 2:
				_make_house(root, pos, yaw, 2, 5.6, 4.9, "harbor", "storehouse")
			else:
				_make_tower(root, pos, yaw, "Watchtower")
		elif pad_id == "cinder":
			if i == 0:
				_make_forge(root, pos, yaw, true)
			elif i == 1:
				_make_house(root, pos, yaw, 2, 5.2, 5.0, "forge", "tavern")
			elif i == 2:
				_make_house(root, pos, yaw, 2, 5.4, 4.9, "forge", "storehouse")
			else:
				_make_tower(root, pos, yaw, "Watchtower")
		else:
			if i == 0:
				_make_chapel(root, pos, yaw, "monastery")
			elif i == 1:
				_make_chapel(root, pos, yaw)
			elif i == 2:
				_make_house(root, pos, yaw, 3, 5.2, 5.0, "stone", "library")
			else:
				_make_tower(root, pos, yaw, "BellTower")
		settlement_count += 1

	_make_campfire(root, Vector2.ZERO)
	_add_field_lantern(root, Vector3(r_house * 0.50, 0.0, 1.6), true, 1.9, 10.0)
	_add_field_lantern(root, Vector3(-r_house * 0.50, 0.0, 1.6), true, 1.9, 10.0)
	_add_field_lantern(root, Vector3(0.0, 0.0, -r_house * 0.60), false)
	# A dirt path from the pad edge to the green.
	var gate_yaw := 0.0
	if pad_id == "mistlake":
		gate_yaw = PI * 0.5
	_add_field_lantern(root, Vector3(sin(gate_yaw) * r_special * 0.95, 0.0, cos(gate_yaw) * r_special * 0.95) + Vector3(1.5, 0.0, 0.0), false)


func _build_docks() -> void:
	var lake_center := Layout.LAKE_CENTER
	var village_center := Layout.get_pad_center("mistlake")
	var to_village := village_center - lake_center
	var base_angle := atan2(to_village.y, to_village.x)
	# Eight lake piers in two clusters of four: the old harbor plus extra piers.
	var dock_offsets: Array[float] = [-0.080, -0.045, -0.010, 0.025, 0.155, 0.190, 0.225, 0.260]
	for i in range(dock_offsets.size()):
		var theta := base_angle + dock_offsets[i]
		var dir := Vector2(cos(theta), sin(theta))
		var edge := lake_center + dir * 36.5
		var yaw := atan2(dir.x, dir.y)
		var root := Node3D.new()
		root.name = "LakeDock_%d" % (i + 1)
		root.position = Vector3(edge.x, 0.55, edge.y)
		root.rotation.y = yaw
		add_child(root)
		# Deck runs from the shore end (local +Z) out into the lake (local -Z).
		_add_box(root, "Deck", Vector3(3.0, 0.24, 8.6), Vector3(0.0, 0.44, -3.6), _mats["dock_wood"])
		_add_collision(root, Vector3(3.0, 0.24, 8.6), Vector3(0.0, 0.44, -3.6))
		_add_box(root, "ShoreRamp", Vector3(3.0, 0.22, 2.0), Vector3(0.0, 0.48, 1.8), _mats["dock_wood"])
		for px in [-1.25, 1.25]:
			for pz in [-7.3, -3.6, 0.2]:
				_add_cylinder(root, "Piling", 0.16, 0.18, 4.8, Vector3(float(px), -1.7, float(pz)), _mats["dock_dark"], 8)
		_add_box(root, "Crate", Vector3(0.8, 0.8, 0.8), Vector3(0.7, 0.96, -1.8), _mats["crate"])
		_add_box(root, "CrateSmall", Vector3(0.55, 0.55, 0.55), Vector3(-0.7, 0.84, -4.4), _mats["crate"])
		_add_cylinder(root, "Barrel", 0.32, 0.36, 0.85, Vector3(0.75, 0.99, -5.2), _mats["timber_dark"], 10)
		_add_field_lantern(root, Vector3(-1.3, 0.56, 0.6), i < 2, 1.7, 9.0)
		building_count += 1
		dock_count += 1

	# Harbor lighthouse on the shore beside the piers.
	var light_angle := base_angle - 0.14
	var light_dir := Vector2(cos(light_angle), sin(light_angle))
	var light_xz := lake_center + light_dir * 41.5
	var light_root := Node3D.new()
	light_root.name = "HarborLighthouse"
	light_root.position = Vector3(light_xz.x, _height_at(light_xz.x, light_xz.y), light_xz.y)
	light_root.rotation.y = atan2(-light_dir.x, -light_dir.y)
	add_child(light_root)
	_add_cylinder(light_root, "LighthouseBase", 3.2, 3.5, 3.2, Vector3(0.0, 1.6, 0.0), _mats["stone_dark"], 14)
	_add_cylinder(light_root, "LighthouseTower", 2.1, 3.0, 14.5, Vector3(0.0, 10.45, 0.0), _mats["plaster"], 14)
	_add_cylinder(light_root, "RedBandLow", 2.72, 2.82, 1.0, Vector3(0.0, 7.5, 0.0), _mats["roof_red"], 14)
	_add_cylinder(light_root, "RedBandHigh", 2.34, 2.44, 1.0, Vector3(0.0, 13.0, 0.0), _mats["roof_red"], 14)
	_add_cylinder(light_root, "LighthouseGallery", 3.0, 2.6, 0.5, Vector3(0.0, 17.9, 0.0), _mats["stone_dark"], 14)
	_add_cylinder(light_root, "LanternRoom", 1.5, 1.5, 2.6, Vector3(0.0, 19.4, 0.0), _lantern_mat, 12)
	_add_cylinder(light_root, "LanternCap", 0.05, 1.9, 2.4, Vector3(0.0, 21.9, 0.0), _mats["roof_slate"], 12)
	_add_sphere(light_root, "LighthouseBeacon", 0.32, Vector3(0.0, 23.3, 0.0), _mats["gold"], 10)
	_add_box(light_root, "LighthouseDoor", Vector3(1.2, 2.2, 0.24), Vector3(0.0, 4.3, 2.90), _mats["timber_dark"])
	_add_window_band(light_root, Vector3(0.0, 9.4, -2.60), 0.9, 1.15)
	_add_window_band(light_root, Vector3(0.0, 12.0, 2.44), 0.9, 1.15)
	_add_window_band(light_root, Vector3(2.35, 15.0, 0.0), 0.9, 1.15, false)
	_add_window_band(light_root, Vector3(-2.35, 15.0, 0.0), 0.9, 1.15, false)
	_add_collision(light_root, Vector3(4.4, 16.0, 4.4), Vector3(0.0, 8.0, 0.0))
	_add_light(light_root, Vector3(0.0, 19.4, 0.0), 3.2, 30.0)
	building_count += 1
	lighthouse_count += 1
