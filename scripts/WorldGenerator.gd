extends Node3D
## Builds a seamless 1024 m x 1024 m island with rolling hills, a lake, snowy
## mountain ridges, a procedural triplanar material, and physics collision.

const Layout = preload("res://scripts/WorldLayout.gd")

const WORLD_SIZE := 1024.0
const WATER_LEVEL := 0.0
const SPAWN_XZ := Vector2(14.0, 26.0)
const SPAWN_HEIGHT := 8.0
const LAKE_CENTER := Vector2(-18.0, -14.0)
const LAKE_RADIUS := 52.0

@export_category("World")
@export var world_seed: int = 20261222
@export_range(128, 512, 16) var grid_cells: int = 192
@export_range(30.0, 70.0, 0.5) var snow_line: float = 68.0
@export var generate_collision: bool = true
@export var collision_layer: int = 1

@export_category("Material")
@export var grass_color: Color = Color(0.16, 0.32, 0.08)
@export var grass_dry_color: Color = Color(0.36, 0.34, 0.13)
@export var dirt_color: Color = Color(0.30, 0.20, 0.12)
@export var rock_color: Color = Color(0.36, 0.345, 0.33)
@export var snow_color: Color = Color(0.86, 0.90, 0.96)
@export_range(0.0, 1.0, 0.01) var detail_normal_strength: float = 0.75

var terrain_material: ShaderMaterial = null
var height_grid: PackedFloat32Array = PackedFloat32Array()

var _stride: int = 0
var _step: float = 1.0
var _hills: FastNoiseLite = null
var _detail: FastNoiseLite = null
var _region: FastNoiseLite = null
var _ridge: FastNoiseLite = null


func _ready() -> void:
	add_to_group("terrain")
	_setup_noise()
	_rebuild_world()


func _setup_noise() -> void:
	_hills = FastNoiseLite.new()
	_hills.seed = world_seed
	_hills.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_hills.frequency = 0.0030
	_hills.fractal_type = FastNoiseLite.FRACTAL_FBM
	_hills.fractal_octaves = 3
	_hills.fractal_gain = 0.48
	_hills.fractal_lacunarity = 2.0

	_detail = FastNoiseLite.new()
	_detail.seed = world_seed + 101
	_detail.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_detail.frequency = 0.018
	_detail.fractal_type = FastNoiseLite.FRACTAL_FBM
	_detail.fractal_octaves = 2
	_detail.fractal_gain = 0.45
	_detail.fractal_lacunarity = 2.05

	_region = FastNoiseLite.new()
	_region.seed = world_seed + 202
	_region.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_region.frequency = 0.0014
	_region.fractal_type = FastNoiseLite.FRACTAL_FBM
	_region.fractal_octaves = 2
	_region.fractal_gain = 0.5

	_ridge = FastNoiseLite.new()
	_ridge.seed = world_seed + 303
	_ridge.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_ridge.frequency = 0.0026
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves = 3
	_ridge.fractal_gain = 0.52
	_ridge.fractal_lacunarity = 2.05


func _rebuild_world() -> void:
	_generate_heights()
	_build_material()
	var terrain_mesh := _build_terrain_mesh()
	if terrain_mesh == null:
		return
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "TerrainMesh"
	mesh_instance.mesh = terrain_mesh
	mesh_instance.material_override = terrain_material
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mesh_instance.extra_cull_margin = 4.0
	add_child(mesh_instance)
	if generate_collision:
		_build_collision(terrain_mesh)


func _compute_height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var hills := _hills.get_noise_2d(x, z)
	var detail := _detail.get_noise_2d(x, z)
	var region := _region.get_noise_2d(x, z)
	var radial := p.length() / (WORLD_SIZE * 0.5)

	# Rolling lowlands.
	var h := 9.8 + hills * 5.8 + detail * 1.7
	h += smoothstep(0.52, 0.85, radial) * 14.0

	# Ridged mountain ring around the island.
	var mountain_mask := smoothstep(0.48, 0.82, radial + region * 0.07)
	var ridge_raw := _ridge.get_noise_2d(x, z) * 0.5 + 0.5
	var ridge := smoothstep(0.20, 0.82, ridge_raw)
	ridge = pow(ridge, 1.35)
	h += mountain_mask * (ridge * 112.0 + 10.0)

	# Soft valleys in the lowlands.
	var valley := smoothstep(0.35, 0.90, -hills) * (1.0 - mountain_mask)
	h -= valley * 2.2

	# Fall into the surrounding sea at the island rim.
	var coast := smoothstep(0.885, 1.0, radial + region * 0.035)
	h = lerp(h, -14.0, coast)

	# Broad, gentle lake basin ahead of the spawn point. The basin is carved
	# from an explicit profile so the shoreline stays natural and sunlit.
	var lake_dist := p.distance_to(LAKE_CENTER)
	var lake_wobble := _detail.get_noise_2d(x * 0.6 + 300.0, z * 0.6 - 170.0) * 5.0
	var basin_r := lake_dist + lake_wobble
	var basin := 1.0 - smoothstep(0.58, 1.0, basin_r / 62.0)
	var basin_height: float = lerpf(-4.4, 8.6, smoothstep(18.0, 60.0, basin_r))
	h = lerp(h, basin_height, basin * 0.97)

	# Flattened city and settlement pads (also used for collision and scatter).
	for pad in Layout.PADS:
		var pad_center: Vector2 = pad["center"]
		var pad_radius := float(pad["radius"])
		var pad_blend := float(pad["blend"])
		var pad_weight := 1.0 - smoothstep(pad_radius, pad_radius + pad_blend, p.distance_to(pad_center))
		if pad_weight > 0.001:
			h = lerp(h, float(pad["height"]), pad_weight)

	# Flat, open clearing around the spawn point.
	var clearing := 1.0 - smoothstep(8.0, 22.0, p.distance_to(SPAWN_XZ))
	h = lerp(h, SPAWN_HEIGHT, clearing)
	return h


func _generate_heights() -> void:
	_stride = grid_cells + 1
	_step = WORLD_SIZE / float(grid_cells)
	height_grid.resize(_stride * _stride)
	var half := WORLD_SIZE * 0.5
	for iz in range(_stride):
		var z := -half + float(iz) * _step
		var row := iz * _stride
		for ix in range(_stride):
			var x := -half + float(ix) * _step
			height_grid[row + ix] = _compute_height(x, z)


func _build_material() -> void:
	# WebGL (Compatibility renderer) is much slower at per-pixel noise, so it
	# gets the lighter terrain shader with the same colours and blending.
	var shader_path := "res://shaders/terrain_blend.gdshader"
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		shader_path = "res://shaders/terrain_compat.gdshader"
	var shader := load(shader_path) as Shader
	if shader == null:
		push_error("WorldGenerator: terrain shader could not be loaded: " + shader_path)
		return
	terrain_material = ShaderMaterial.new()
	terrain_material.shader = shader
	terrain_material.set_shader_parameter("grass_color", grass_color)
	terrain_material.set_shader_parameter("grass_dry_color", grass_dry_color)
	terrain_material.set_shader_parameter("dirt_color", dirt_color)
	terrain_material.set_shader_parameter("mud_color", Color(0.13, 0.095, 0.065))
	terrain_material.set_shader_parameter("rock_color", rock_color)
	terrain_material.set_shader_parameter("rock_dark_color", Color(0.17, 0.17, 0.18))
	terrain_material.set_shader_parameter("snow_color", snow_color)
	terrain_material.set_shader_parameter("snow_shadow_color", Color(0.55, 0.66, 0.82))
	terrain_material.set_shader_parameter("water_level", WATER_LEVEL)
	terrain_material.set_shader_parameter("mud_height", 2.2)
	terrain_material.set_shader_parameter("snow_height", snow_line)
	terrain_material.set_shader_parameter("snow_fade", 16.0)
	terrain_material.set_shader_parameter("wetness", 0.0)
	terrain_material.set_shader_parameter("detail_normal_strength", detail_normal_strength)
	terrain_material.set_shader_parameter("rock_slope_start", 0.27)
	terrain_material.set_shader_parameter("rock_slope_end", 0.39)


func _build_terrain_mesh() -> ArrayMesh:
	var vertex_count := _stride * _stride
	var cell_count := grid_cells * grid_cells
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var uvs := PackedVector2Array()
	var indices := PackedInt32Array()
	vertices.resize(vertex_count)
	normals.resize(vertex_count)
	uvs.resize(vertex_count)
	indices.resize(cell_count * 6)

	var half := WORLD_SIZE * 0.5
	var last := grid_cells

	for iz in range(_stride):
		var z := -half + float(iz) * _step
		var row := iz * _stride
		for ix in range(_stride):
			var idx := row + ix
			var x := -half + float(ix) * _step
			var h := height_grid[idx]
			vertices[idx] = Vector3(x, h, z)
			uvs[idx] = Vector2(float(ix) / float(last), float(iz) / float(last))

			var h_l := height_grid[idx - 1] if ix > 0 else h
			var h_r := height_grid[idx + 1] if ix < last else h
			var h_d := height_grid[idx - _stride] if iz > 0 else h
			var h_u := height_grid[idx + _stride] if iz < last else h
			normals[idx] = Vector3(h_l - h_r, 2.0 * _step, h_d - h_u).normalized()

			if ix < last and iz < last:
				var a := idx
				var b := idx + 1
				var c := idx + _stride
				var d := idx + _stride + 1
				var k := (iz * last + ix) * 6
				# Clockwise winding when seen from above = front face in Godot.
				indices[k] = a
				indices[k + 1] = b
				indices[k + 2] = c
				indices[k + 3] = b
				indices[k + 4] = d
				indices[k + 5] = c

	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if terrain_material != null:
		mesh.surface_set_material(0, terrain_material)
	return mesh


func _build_collision(terrain_mesh: ArrayMesh) -> void:
	var shape := terrain_mesh.create_trimesh_shape()
	if shape == null:
		push_error("WorldGenerator: could not create terrain collision shape.")
		return
	shape.backface_collision = true
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = collision_layer
	body.collision_mask = 0
	var shape_node := CollisionShape3D.new()
	shape_node.name = "TerrainShape"
	shape_node.shape = shape
	body.add_child(shape_node)
	add_child(body)


## Bilinear terrain height at any world position.
func get_height_at(x: float, z: float) -> float:
	if height_grid.is_empty():
		return 0.0
	var half := WORLD_SIZE * 0.5
	var fx := clampf((x + half) / _step, 0.0, float(grid_cells))
	var fz := clampf((z + half) / _step, 0.0, float(grid_cells))
	var ix := mini(int(fx), grid_cells - 1)
	var iz := mini(int(fz), grid_cells - 1)
	var tx := fx - float(ix)
	var tz := fz - float(iz)
	var i00 := iz * _stride + ix
	var h00 := height_grid[i00]
	var h10 := height_grid[i00 + 1]
	var h01 := height_grid[i00 + _stride]
	var h11 := height_grid[i00 + _stride + 1]
	return lerp(lerp(h00, h10, tx), lerp(h01, h11, tx), tz)


## Terrain normal from central differences. Used for slope-aware scatter.
func get_normal_at(x: float, z: float) -> Vector3:
	var eps := _step
	var hl := get_height_at(x - eps, z)
	var hr := get_height_at(x + eps, z)
	var hd := get_height_at(x, z - eps)
	var hu := get_height_at(x, z + eps)
	return Vector3((hl - hr) / (2.0 * eps), 1.0, (hd - hu) / (2.0 * eps)).normalized()


func get_spawn_xz() -> Vector2:
	return SPAWN_XZ


func get_lake_center() -> Vector2:
	return LAKE_CENTER


func get_lake_radius() -> float:
	return LAKE_RADIUS


func get_water_level() -> float:
	return WATER_LEVEL


func get_snow_line() -> float:
	return snow_line
