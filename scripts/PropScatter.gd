extends Node3D
## Scatters GPU-instanced pines, broadleaf trees, boulders, and grass tufts.
## All meshes are generated in code with vertex colors, so no assets are needed.

const Layout = preload("res://scripts/WorldLayout.gd")

const WORLD_HALF := 512.0
const WATER_LEVEL := 0.0
const SPAWN_XZ := Vector2(14.0, 26.0)
const LAKE_CENTER := Vector2(-18.0, -14.0)
const LAKE_RADIUS := 52.0

@export_category("Scatter")
@export var scatter_seed: int = 20261222
@export_range(0, 6000, 10) var pine_count: int = 1100
@export_range(0, 4000, 10) var broadleaf_count: int = 420
@export_range(0, 40000, 50) var grass_count: int = 8000
@export_range(0, 3000, 10) var boulder_count: int = 260
@export_range(20.0, 90.0, 1.0) var grass_focus_radius: float = 82.0


class MeshBuilder:
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

	## Adds a smooth-shaded triangle. Winding is fixed automatically with a hint.
	func add_triangle(a: Vector3, b: Vector3, c: Vector3, na: Vector3, nb: Vector3, nc: Vector3, ca: Color, cb: Color, cc: Color, outward_hint: Vector3 = Vector3.ZERO) -> void:
		if outward_hint == Vector3.ZERO:
			outward_hint = na + nb + nc
		var geometric := (c - a).cross(b - a)
		if geometric.length_squared() < 0.0000000001:
			return
		if geometric.dot(outward_hint) < 0.0:
			var tmp_v := b
			b = c
			c = tmp_v
			var tmp_n := nb
			nb = nc
			nc = tmp_n
			var tmp_c := cb
			cb = cc
			cc = tmp_c
		vertices.append(a)
		vertices.append(b)
		vertices.append(c)
		normals.append(na.normalized())
		normals.append(nb.normalized())
		normals.append(nc.normalized())
		colors.append(ca)
		colors.append(cb)
		colors.append(cc)

	## Adds a flat-shaded triangle (used for boulders).
	func add_flat_triangle(a: Vector3, b: Vector3, c: Vector3, ca: Color, cb: Color, cc: Color, outward_hint: Vector3) -> void:
		var geometric := (c - a).cross(b - a)
		if geometric.length_squared() < 0.0000000001:
			return
		if geometric.dot(outward_hint) < 0.0:
			var tmp_v := b
			b = c
			c = tmp_v
			var tmp_c := cb
			cb = cc
			cc = tmp_c
			geometric = -geometric
		var n := geometric.normalized()
		vertices.append(a)
		vertices.append(b)
		vertices.append(c)
		normals.append(n)
		normals.append(n)
		normals.append(n)
		colors.append(ca)
		colors.append(cb)
		colors.append(cc)

	func commit(mesh_name: String) -> ArrayMesh:
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = vertices
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.resource_name = mesh_name
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		return mesh


var _terrain: Node = null
var _water_level: float = WATER_LEVEL
var _snow_line: float = 68.0
var _forest_noise: FastNoiseLite = null
var _meadow_noise: FastNoiseLite = null
var _grass_instance: MultiMeshInstance3D = null
var _grass_available: int = 0
var generated_counts: Dictionary = {"pines": 0, "broadleaf": 0, "boulders": 0, "grass": 0}


func _ready() -> void:
	add_to_group("props")
	_terrain = get_node_or_null("../Terrain")
	if _terrain == null or not _terrain.has_method("get_height_at"):
		push_error("PropScatter: Terrain is missing or not ready.")
		return
	_water_level = float(_terrain.call("get_water_level"))
	_snow_line = float(_terrain.call("get_snow_line"))
	_setup_noise()

	var start_ms := Time.get_ticks_msec()
	_build_pines()
	_build_broadleaf()
	_build_boulders()
	_build_grass()
	var total_trees: int = int(generated_counts["pines"]) + int(generated_counts["broadleaf"])
	print("PropScatter: generated %d trees (%d pine, %d broadleaf), %d boulders, %d grass in %d ms" % [total_trees, int(generated_counts["pines"]), int(generated_counts["broadleaf"]), int(generated_counts["boulders"]), int(generated_counts["grass"]), Time.get_ticks_msec() - start_ms])
	var time_of_day := get_tree().get_first_node_in_group("time_of_day")
	if time_of_day != null and time_of_day.has_method("refresh_quality"):
		time_of_day.call("refresh_quality")


## Graphics Quality preset uses this to scale grass density on mid-range GPUs.
func set_grass_density_scale(scale: float) -> void:
	if _grass_instance == null or _grass_instance.multimesh == null:
		return
	var visible_count := clampi(int(round(float(_grass_available) * clampf(scale, 0.02, 1.0))), 1, _grass_available)
	_grass_instance.multimesh.visible_instance_count = visible_count


func get_grass_density_ratio() -> float:
	if _grass_instance == null or _grass_instance.multimesh == null or _grass_available <= 0:
		return 1.0
	var shown := _grass_instance.multimesh.visible_instance_count
	if shown < 0:
		shown = _grass_available
	return float(shown) / float(_grass_available)


func _setup_noise() -> void:
	_forest_noise = FastNoiseLite.new()
	_forest_noise.seed = scatter_seed + 41
	_forest_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_forest_noise.frequency = 0.0085
	_forest_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_forest_noise.fractal_octaves = 3
	_forest_noise.fractal_gain = 0.5

	_meadow_noise = FastNoiseLite.new()
	_meadow_noise.seed = scatter_seed + 59
	_meadow_noise.noise_type = FastNoiseLite.TYPE_SIMPLEX
	_meadow_noise.frequency = 0.02
	_meadow_noise.fractal_type = FastNoiseLite.FRACTAL_FBM
	_meadow_noise.fractal_octaves = 2


func _make_rng(seed_offset: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = scatter_seed + seed_offset
	return rng


func _terrain_height(x: float, z: float) -> float:
	return float(_terrain.call("get_height_at", x, z))


func _terrain_normal(x: float, z: float) -> Vector3:
	return _terrain.call("get_normal_at", x, z) as Vector3


# =============================================================================
# Mesh and material construction
# =============================================================================

func _build_pines() -> void:
	var material := _make_foliage_material(
		Color(0.24, 0.16, 0.10),
		Color(0.045, 0.150, 0.065),
		Color(0.160, 0.320, 0.110),
		0.40, 0.9, 0.88
	)
	var mesh := _build_pine_mesh()
	var transforms := _scatter_pines(pine_count)
	generated_counts["pines"] = transforms.size()
	_add_multimesh("Pines", mesh, material, transforms, true, 6.0)


func _build_broadleaf() -> void:
	var material := _make_foliage_material(
		Color(0.27, 0.19, 0.12),
		Color(0.080, 0.220, 0.065),
		Color(0.320, 0.450, 0.110),
		0.34, 0.8, 0.85
	)
	var mesh := _build_broadleaf_mesh()
	var transforms := _scatter_broadleaf(broadleaf_count)
	generated_counts["broadleaf"] = transforms.size()
	_add_multimesh("BroadleafTrees", mesh, material, transforms, true, 6.0)


func _build_boulders() -> void:
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(1.0, 1.0, 1.0)
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.roughness = 0.92
	material.metallic = 0.0
	material.metallic_specular = 0.35
	var mesh := _build_boulder_mesh()
	var transforms := _scatter_boulders(boulder_count)
	generated_counts["boulders"] = transforms.size()
	_add_multimesh("Boulders", mesh, material, transforms, true, 2.0)


func _build_grass() -> void:
	var material := _make_foliage_material(
		Color(0.14, 0.24, 0.07),
		Color(0.140, 0.280, 0.070),
		Color(0.50, 0.52, 0.17),
		0.42, 1.25, 0.90
	)
	var mesh := _build_grass_mesh()
	var transforms := _scatter_grass(grass_count)
	generated_counts["grass"] = transforms.size()
	_grass_available = transforms.size()
	_grass_instance = _add_multimesh("GrassTufts", mesh, material, transforms, false, 1.5)


func _make_foliage_material(trunk_col: Color, leaf_col: Color, tip_col: Color, wind_strength: float, wind_speed: float, roughness: float) -> ShaderMaterial:
	var shader := load("res://shaders/foliage_wind.gdshader") as Shader
	if shader == null:
		push_error("PropScatter: foliage_wind.gdshader could not be loaded.")
		return null
	var material := ShaderMaterial.new()
	material.shader = shader
	material.set_shader_parameter("trunk_color", trunk_col)
	material.set_shader_parameter("leaf_color", leaf_col)
	material.set_shader_parameter("leaf_tip_color", tip_col)
	material.set_shader_parameter("u_wind_dir", Vector2(0.82, 0.57))
	material.set_shader_parameter("u_time", 0.0)
	material.set_shader_parameter("wind_strength", wind_strength)
	material.set_shader_parameter("wind_speed", wind_speed)
	material.set_shader_parameter("wetness", 0.0)
	material.set_shader_parameter("leaf_roughness", roughness)
	return material


func _add_multimesh(node_name: String, mesh: ArrayMesh, material: Material, transforms: Array[Transform3D], cast_shadow: bool, cull_margin: float) -> MultiMeshInstance3D:
	if mesh == null or transforms.is_empty():
		return null
	var multimesh := MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.mesh = mesh
	multimesh.instance_count = transforms.size()
	for i in range(transforms.size()):
		multimesh.set_instance_transform(i, transforms[i])
	# WebGL: show fewer shadow-casting trees and boulders to keep the frame rate up.
	if cast_shadow and RenderingServer.get_current_rendering_method() == "gl_compatibility" and transforms.size() > 8:
		multimesh.visible_instance_count = maxi(int(float(transforms.size()) * 0.55), 8)

	var instance := MultiMeshInstance3D.new()
	instance.name = node_name
	instance.multimesh = multimesh
	if material != null:
		instance.material_override = material
	instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if cast_shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	instance.extra_cull_margin = cull_margin
	instance.visibility_range_begin = 0.0
	instance.visibility_range_end = 260.0 if cast_shadow else 150.0
	instance.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
	add_child(instance)
	return instance


func _hash01(n: float) -> float:
	return fposmod(sin(n * 127.1 + 311.7) * 43758.5453, 1.0)


func _foliage_color(leaf: float, sway: float, tint: float) -> Color:
	return Color(clampf(leaf, 0.0, 1.0), clampf(sway, 0.0, 1.0), clampf(tint, 0.0, 1.0), 1.0)


func _add_cylinder(b: MeshBuilder, base: Vector3, top: Vector3, r0: float, r1: float, sides: int, sway0: float, sway1: float, tint0: float, tint1: float) -> void:
	var axis := (top - base).normalized()
	var reference := Vector3.UP if absf(axis.y) < 0.92 else Vector3.RIGHT
	var u := axis.cross(reference).normalized()
	var v := axis.cross(u).normalized()
	for i in range(sides):
		var a0 := TAU * float(i) / float(sides)
		var a1 := TAU * float(i + 1) / float(sides)
		var d0 := u * cos(a0) + v * sin(a0)
		var d1 := u * cos(a1) + v * sin(a1)
		var p00 := base + d0 * r0
		var p01 := base + d1 * r0
		var p10 := top + d0 * r1
		var p11 := top + d1 * r1
		var c00 := _foliage_color(0.0, sway0, tint0)
		var c01 := _foliage_color(0.0, sway0, tint0)
		var c10 := _foliage_color(0.0, sway1, tint1)
		var c11 := _foliage_color(0.0, sway1, tint1)
		b.add_triangle(p00, p01, p10, d0, d1, d0, c00, c01, c10, d0 + d1)
		b.add_triangle(p01, p11, p10, d1, d1, d0, c01, c11, c10, d0 + d1)


func _add_cone_tier(b: MeshBuilder, offset: Vector2, base_y: float, radius: float, height: float, sides: int, sway_base: float, sway_top: float, seed_offset: float) -> void:
	var center := Vector3(offset.x, 0.0, offset.y)
	var apex := center + Vector3(0.0, base_y + height, 0.0)
	var apex_tint := 0.72 + 0.18 * _hash01(seed_offset + 1.7)
	var apex_color := _foliage_color(1.0, sway_top, apex_tint)
	for i in range(sides):
		var a0 := TAU * float(i) / float(sides) + seed_offset
		var a1 := TAU * float(i + 1) / float(sides) + seed_offset
		var r0 := radius * (0.86 + 0.26 * _hash01(seed_offset + float(i) * 3.1))
		var r1 := radius * (0.86 + 0.26 * _hash01(seed_offset + float(i + 1) * 3.1))
		var y0 := base_y - 0.22 * _hash01(seed_offset + float(i) * 5.7)
		var y1 := base_y - 0.22 * _hash01(seed_offset + float(i + 1) * 5.7)
		var p0 := center + Vector3(cos(a0) * r0, y0, sin(a0) * r0)
		var p1 := center + Vector3(cos(a1) * r1, y1, sin(a1) * r1)
		var n0 := Vector3(cos(a0) * 0.82, 0.60, sin(a0) * 0.82).normalized()
		var n1 := Vector3(cos(a1) * 0.82, 0.60, sin(a1) * 0.82).normalized()
		var t0 := 0.30 + 0.22 * _hash01(seed_offset + float(i) * 7.3)
		var t1 := 0.30 + 0.22 * _hash01(seed_offset + float(i + 1) * 7.3)
		var c0 := _foliage_color(1.0, sway_base, t0)
		var c1 := _foliage_color(1.0, sway_base, t1)
		var hint := Vector3(0.0, 0.40, 0.0) + (p0 + p1 - center * 2.0).normalized() * 0.65
		b.add_triangle(apex, p0, p1, Vector3.UP, n0, n1, apex_color, c0, c1, hint)


func _build_pine_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	_add_cylinder(b, Vector3(0.0, -0.25, 0.0), Vector3(0.04, 4.35, 0.0), 0.255, 0.09, 7, 0.0, 0.18, 0.40, 0.55)
	_add_cone_tier(b, Vector2(0.04, 0.0), 2.15, 2.05, 3.40, 10, 0.35, 0.70, 0.30)
	_add_cone_tier(b, Vector2(0.17, -0.08), 3.65, 1.75, 3.20, 10, 0.45, 0.82, 1.70)
	_add_cone_tier(b, Vector2(-0.08, 0.10), 5.10, 1.38, 2.90, 9, 0.58, 0.92, 3.10)
	_add_cone_tier(b, Vector2(0.02, 0.04), 6.45, 0.94, 2.68, 8, 0.72, 1.00, 4.90)
	return b.commit("PineTree")


func _blob_point(center: Vector3, radius: float, seed: float, lat: float, lon: float, squash: float) -> Vector3:
	var base := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
	var wobble := 1.0
	wobble += 0.11 * sin(lon * 3.0 + seed)
	wobble += 0.08 * sin(lat * 5.0 + seed * 1.7)
	wobble += 0.10 * (_hash01(seed + lat * 11.3 + lon * 17.7) - 0.5)
	return center + Vector3(base.x, base.y * squash, base.z) * radius * wobble


func _blob_normal(lat: float, lon: float, squash: float) -> Vector3:
	var base := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
	return Vector3(base.x, base.y / squash, base.z).normalized()


func _blob_color(p: Vector3, seed: float) -> Color:
	var h := clampf((p.y - 4.0) / 4.2, 0.0, 1.0)
	var tint := clampf(0.28 + 0.42 * h + 0.25 * _hash01(seed + p.x * 3.1 + p.z * 2.3 + p.y * 1.7), 0.0, 1.0)
	var sway := clampf(0.55 + 0.45 * clampf(p.y / 8.2, 0.0, 1.0), 0.0, 1.0)
	return _foliage_color(1.0, sway, tint)


func _add_blob(b: MeshBuilder, center: Vector3, radius: float, seed: float, stacks: int = 5, slices: int = 8) -> void:
	var squash := 0.82
	var top := _blob_point(center, radius, seed, PI * 0.5, 0.0, squash)
	var bottom := _blob_point(center, radius, seed, -PI * 0.5, 0.0, squash)
	var top_color := _blob_color(top, seed)
	var bottom_color := _blob_color(bottom, seed)

	for s in range(stacks):
		var lat_a := PI * 0.5 - PI * float(s) / float(stacks)
		var lat_b := PI * 0.5 - PI * float(s + 1) / float(stacks)
		for k in range(slices):
			var lon0 := TAU * float(k) / float(slices)
			var lon1 := TAU * float(k + 1) / float(slices)
			var is_top := s == 0
			var is_bottom := s == stacks - 1

			var a0: Vector3 = top if is_top else _blob_point(center, radius, seed, lat_a, lon0, squash)
			var a1: Vector3 = top if is_top else _blob_point(center, radius, seed, lat_a, lon1, squash)
			var b0: Vector3 = bottom if is_bottom else _blob_point(center, radius, seed, lat_b, lon0, squash)
			var b1: Vector3 = bottom if is_bottom else _blob_point(center, radius, seed, lat_b, lon1, squash)

			var na0: Vector3 = Vector3.UP if is_top else _blob_normal(lat_a, lon0, squash)
			var na1: Vector3 = Vector3.UP if is_top else _blob_normal(lat_a, lon1, squash)
			var nb0: Vector3 = Vector3.DOWN if is_bottom else _blob_normal(lat_b, lon0, squash)
			var nb1: Vector3 = Vector3.DOWN if is_bottom else _blob_normal(lat_b, lon1, squash)

			var ca0: Color = top_color if is_top else _blob_color(a0, seed)
			var ca1: Color = top_color if is_top else _blob_color(a1, seed)
			var cb0: Color = bottom_color if is_bottom else _blob_color(b0, seed)
			var cb1: Color = bottom_color if is_bottom else _blob_color(b1, seed)

			var hint0 := (a0 + a1 + b0) / 3.0 - center
			b.add_triangle(a0, a1, b0, na0, na1, nb0, ca0, ca1, cb0, hint0)
			if not is_bottom:
				var hint1 := (a1 + b1 + b0) / 3.0 - center
				b.add_triangle(a1, b1, b0, na1, nb1, nb0, ca1, cb1, cb0, hint1)


func _build_broadleaf_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	_add_cylinder(b, Vector3(0.0, -0.25, 0.0), Vector3(0.05, 3.15, 0.0), 0.30, 0.16, 8, 0.0, 0.12, 0.40, 0.55)
	_add_cylinder(b, Vector3(0.02, 2.55, 0.0), Vector3(1.45, 4.75, 0.20), 0.14, 0.055, 6, 0.15, 0.58, 0.44, 0.55)
	_add_cylinder(b, Vector3(0.0, 2.45, 0.0), Vector3(-1.25, 4.60, 0.55), 0.13, 0.05, 6, 0.16, 0.58, 0.44, 0.55)
	_add_cylinder(b, Vector3(0.02, 2.80, 0.0), Vector3(0.25, 5.15, -1.15), 0.12, 0.05, 6, 0.15, 0.60, 0.44, 0.55)
	_add_cylinder(b, Vector3(0.0, 3.00, 0.0), Vector3(0.95, 5.55, -0.35), 0.10, 0.04, 6, 0.18, 0.62, 0.44, 0.55)
	_add_cylinder(b, Vector3(0.0, 3.20, 0.0), Vector3(-0.85, 5.85, -0.55), 0.09, 0.035, 6, 0.20, 0.64, 0.44, 0.55)

	_add_blob(b, Vector3(0.0, 6.25, 0.0), 1.85, 5.5)
	_add_blob(b, Vector3(1.55, 5.45, 0.15), 1.45, 7.3)
	_add_blob(b, Vector3(-1.35, 5.35, 0.45), 1.40, 8.9)
	_add_blob(b, Vector3(0.25, 5.25, -1.25), 1.35, 10.1)
	_add_blob(b, Vector3(0.35, 4.85, 1.35), 1.25, 12.7)
	_add_blob(b, Vector3(-0.70, 6.90, -0.40), 1.15, 14.3)
	return b.commit("BroadleafTree")


func _build_grass_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	var blade_count := 4
	for i in range(blade_count):
		var fi := float(i)
		var angle := TAU * fi / float(blade_count) + _hash01(fi * 2.3 + 0.7) * 0.9
		var outward := Vector3(cos(angle), 0.0, sin(angle))
		var side := Vector3(-sin(angle), 0.0, cos(angle))
		var root := outward * (0.03 + 0.12 * _hash01(fi * 5.1 + 1.4))
		var height := 0.38 + 0.30 * _hash01(fi * 3.7 + 2.2)
		var bend := 0.15 + 0.17 * _hash01(fi * 4.9 + 0.3)
		var w0 := 0.032 + 0.020 * _hash01(fi * 7.7 + 4.1)
		var wm := w0 * 0.60

		var base_l := root - side * w0
		var base_r := root + side * w0
		var mid_center := root + outward * bend * 0.42 + Vector3(0.0, height * 0.56, 0.0)
		var mid_l := mid_center - side * wm
		var mid_r := mid_center + side * wm
		var tip := root + outward * bend + Vector3(0.02 * sin(fi * 2.0), height, 0.02 * cos(fi * 1.7))

		var n_base := Vector3(0.0, 1.0, 0.0)
		var n_mid := (Vector3.UP + outward * 0.20).normalized()
		var n_tip := (Vector3.UP + outward * 0.35).normalized()
		var c_base := _foliage_color(1.0, 0.0, 0.10 + 0.10 * _hash01(fi + 8.0))
		var c_mid := _foliage_color(1.0, 0.50, 0.42 + 0.12 * _hash01(fi + 10.0))
		var c_tip := _foliage_color(1.0, 1.0, 0.76 + 0.20 * _hash01(fi + 12.0))

		b.add_triangle(base_l, base_r, mid_r, n_base, n_base, n_mid, c_base, c_base, c_mid, outward + Vector3.UP * 0.2)
		b.add_triangle(base_l, mid_r, mid_l, n_base, n_mid, n_mid, c_base, c_mid, c_mid, outward + Vector3.UP * 0.2)
		b.add_triangle(mid_l, mid_r, tip, n_mid, n_mid, n_tip, c_mid, c_mid, c_tip, outward + Vector3.UP * 0.3)
	return b.commit("GrassTuft")


func _boulder_color(p: Vector3, seed: float) -> Color:
	var tone := 0.5 + 0.5 * sin(seed * 1.3 + p.x * 3.7 + p.z * 4.1)
	var base := Color(0.33, 0.32, 0.30).lerp(Color(0.47, 0.45, 0.41), tone)
	var h := clampf((p.y + 0.8) / 1.6, 0.0, 1.0)
	var moss := clampf(smoothstep(0.45, 0.95, h) * (0.25 + 0.55 * _hash01(seed + p.x * 2.0 + p.z * 2.6)), 0.0, 0.6)
	base = base.lerp(Color(0.24, 0.30, 0.16), moss)
	var factor := 0.72 + 0.42 * h
	return Color(clampf(base.r * factor, 0.0, 1.0), clampf(base.g * factor, 0.0, 1.0), clampf(base.b * factor, 0.0, 1.0), 1.0)


func _build_boulder_mesh() -> ArrayMesh:
	var b := MeshBuilder.new()
	var stacks := 3
	var slices := 5
	var rows: Array = []
	for s in range(stacks + 1):
		var lat := PI * 0.5 - PI * float(s) / float(stacks)
		var row: Array[Vector3] = []
		for k in range(slices):
			var lon := TAU * float(k) / float(slices)
			var dir := Vector3(cos(lat) * cos(lon), sin(lat), cos(lat) * sin(lon))
			var noise_val := 0.86
			if s > 0 and s < stacks:
				noise_val = 0.78 + 0.28 * _hash01(float(s) * 13.1 + float(k) * 7.7 + 3.3) + 0.08 * sin(lon * 2.0 + lat * 3.0)
			row.append(Vector3(dir.x * noise_val, dir.y * noise_val * 0.78, dir.z * noise_val * 1.08))
		rows.append(row)

	for s in range(stacks):
		for k in range(slices):
			var k1 := (k + 1) % slices
			var row_a: Array[Vector3] = rows[s]
			var row_b: Array[Vector3] = rows[s + 1]
			var a: Vector3 = row_a[k]
			var b_: Vector3 = row_b[k]
			var c: Vector3 = row_b[k1]
			var d: Vector3 = row_a[k1]
			var seed := 3.7 + float(s) * 2.1 + float(k) * 1.3
			b.add_flat_triangle(a, b_, c, _boulder_color(a, seed), _boulder_color(b_, seed), _boulder_color(c, seed), (a + b_ + c) / 3.0)
			b.add_flat_triangle(a, c, d, _boulder_color(a, seed + 0.7), _boulder_color(c, seed + 0.7), _boulder_color(d, seed + 0.7), (a + c + d) / 3.0)
	return b.commit("Boulder")


# =============================================================================
# Placement
# =============================================================================

## Keeps the opening view across the lake clear of tall trees.
func _in_spawn_vista(x: float, z: float, min_dist: float, max_dist: float, half_angle_deg: float) -> bool:
	var to := Vector2(x, z) - SPAWN_XZ
	var dist := to.length()
	if dist < min_dist or dist > max_dist:
		return false
	var forward := (LAKE_CENTER - SPAWN_XZ).normalized()
	return to.normalized().dot(forward) > cos(deg_to_rad(half_angle_deg))


func _scatter_pines(count: int) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	if count <= 0:
		return result
	var rng := _make_rng(11)
	var attempts := 0
	var max_attempts := maxi(count * 45, 2000)
	var half := WORLD_HALF - 24.0
	while result.size() < count and attempts < max_attempts:
		attempts += 1
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		var pos2 := Vector2(x, z)
		if pos2.distance_to(SPAWN_XZ) < 16.0 or _in_spawn_vista(x, z, 16.0, 68.0, 26.0):
			continue
		if Layout.is_cleared(x, z, 4.6, 2.0):
			continue
		var h := _terrain_height(x, z)
		if h < _water_level + 1.6 or h > _snow_line - 6.0:
			continue
		var n := _terrain_normal(x, z)
		if n.y < 0.78:
			continue

		var density := smoothstep(-0.18, 0.32, _forest_noise.get_noise_2d(x, z))
		var lake_dist := pos2.distance_to(LAKE_CENTER)
		if lake_dist > LAKE_RADIUS * 0.92 and lake_dist < LAKE_RADIUS + 30.0:
			density = minf(density + 0.38, 1.0)
		density *= 1.0 - smoothstep(_snow_line - 18.0, _snow_line - 6.0, h) * 0.75
		if rng.randf() > density:
			continue

		var scale := rng.randf_range(0.82, 1.38)
		var stretch := rng.randf_range(0.92, 1.14)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(scale, scale * stretch, scale))
		result.append(Transform3D(basis, Vector3(x, h - 0.06, z)))

	# Deterministic fill keeps the target count even after city and road clearing.
	attempts = 0
	max_attempts = maxi(count * 60, 4000)
	while result.size() < count and attempts < max_attempts:
		attempts += 1
		var fx := rng.randf_range(-half, half)
		var fz := rng.randf_range(-half, half)
		if Vector2(fx, fz).distance_to(SPAWN_XZ) < 16.0 or _in_spawn_vista(fx, fz, 16.0, 68.0, 26.0):
			continue
		if Layout.is_cleared(fx, fz, 4.6, 2.0):
			continue
		var fh := _terrain_height(fx, fz)
		if fh < _water_level + 1.6 or fh > _snow_line - 6.0:
			continue
		if _terrain_normal(fx, fz).y < 0.78:
			continue
		var fscale := rng.randf_range(0.82, 1.38)
		var fstretch := rng.randf_range(0.92, 1.14)
		var fbasis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(fscale, fscale * fstretch, fscale))
		result.append(Transform3D(fbasis, Vector3(fx, fh - 0.06, fz)))
	return result


func _scatter_broadleaf(count: int) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	if count <= 0:
		return result
	var rng := _make_rng(23)
	var attempts := 0
	var max_attempts := maxi(count * 45, 2000)
	var half := WORLD_HALF - 24.0
	while result.size() < count and attempts < max_attempts:
		attempts += 1
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		var pos2 := Vector2(x, z)
		if pos2.distance_to(SPAWN_XZ) < 15.0 or _in_spawn_vista(x, z, 15.0, 68.0, 28.0):
			continue
		if Layout.is_cleared(x, z, 4.4, 2.0):
			continue
		var h := _terrain_height(x, z)
		if h < _water_level + 1.8 or h > 46.0:
			continue
		var n := _terrain_normal(x, z)
		if n.y < 0.82:
			continue

		var forest := _forest_noise.get_noise_2d(x, z)
		var density := 0.16 + 0.60 * smoothstep(-0.30, 0.15, forest) * (1.0 - smoothstep(0.12, 0.48, forest) * 0.72)
		var lake_dist := pos2.distance_to(LAKE_CENTER)
		if lake_dist > LAKE_RADIUS * 0.92 and lake_dist < LAKE_RADIUS + 28.0:
			density = minf(density + 0.32, 1.0)
		if rng.randf() > density:
			continue

		var scale := rng.randf_range(0.80, 1.28)
		var stretch := rng.randf_range(0.90, 1.12)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(scale, scale * stretch, scale))
		result.append(Transform3D(basis, Vector3(x, h - 0.06, z)))

	attempts = 0
	max_attempts = maxi(count * 60, 4000)
	while result.size() < count and attempts < max_attempts:
		attempts += 1
		var fx := rng.randf_range(-half, half)
		var fz := rng.randf_range(-half, half)
		if Vector2(fx, fz).distance_to(SPAWN_XZ) < 15.0 or _in_spawn_vista(fx, fz, 15.0, 68.0, 28.0):
			continue
		if Layout.is_cleared(fx, fz, 4.4, 2.0):
			continue
		var fh := _terrain_height(fx, fz)
		if fh < _water_level + 1.8 or fh > 46.0:
			continue
		if _terrain_normal(fx, fz).y < 0.82:
			continue
		var fscale := rng.randf_range(0.80, 1.28)
		var fstretch := rng.randf_range(0.90, 1.12)
		var fbasis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(fscale, fscale * fstretch, fscale))
		result.append(Transform3D(fbasis, Vector3(fx, fh - 0.06, fz)))
	return result


func _scatter_boulders(count: int) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	if count <= 0:
		return result
	var rng := _make_rng(37)
	var attempts := 0
	var max_attempts := maxi(count * 60, 2000)
	var half := WORLD_HALF - 18.0
	while result.size() < count and attempts < max_attempts:
		attempts += 1
		var x := rng.randf_range(-half, half)
		var z := rng.randf_range(-half, half)
		var pos2 := Vector2(x, z)
		if pos2.distance_to(SPAWN_XZ) < 7.0:
			continue
		if Layout.is_cleared(x, z, 3.0, 2.5):
			continue
		var h := _terrain_height(x, z)
		if h < _water_level - 0.25 or h > _snow_line + 2.0:
			continue
		var n := _terrain_normal(x, z)
		if n.y < 0.60:
			continue

		var slope := 1.0 - n.y
		var density := 0.10 + 0.90 * smoothstep(0.025, 0.22, slope)
		if h < _water_level + 4.0:
			density += 0.26
		if rng.randf() > clampf(density, 0.0, 1.0):
			continue

		var s := rng.randf_range(0.42, 1.75)
		if rng.randf() < 0.10:
			s *= 1.45
		var sx := s * rng.randf_range(0.85, 1.35)
		var sy := s * rng.randf_range(0.62, 0.95)
		var sz := s * rng.randf_range(0.85, 1.35)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sx, sy, sz))
		result.append(Transform3D(basis, Vector3(x, h + sy * 0.28, z)))

	attempts = 0
	max_attempts = maxi(count * 80, 4000)
	while result.size() < count and attempts < max_attempts:
		attempts += 1
		var fx := rng.randf_range(-half, half)
		var fz := rng.randf_range(-half, half)
		if Vector2(fx, fz).distance_to(SPAWN_XZ) < 7.0 or Layout.is_cleared(fx, fz, 3.0, 2.5):
			continue
		var fh := _terrain_height(fx, fz)
		if fh < _water_level - 0.25 or fh > _snow_line + 2.0:
			continue
		if _terrain_normal(fx, fz).y < 0.60:
			continue
		var fs := rng.randf_range(0.42, 1.75)
		var fsx := fs * rng.randf_range(0.85, 1.35)
		var fsy := fs * rng.randf_range(0.62, 0.95)
		var fsz := fs * rng.randf_range(0.85, 1.35)
		var fbasis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(fsx, fsy, fsz))
		result.append(Transform3D(fbasis, Vector3(fx, fh + fsy * 0.28, fz)))
	return result


func _scatter_grass(count: int) -> Array[Transform3D]:
	var result: Array[Transform3D] = []
	if count <= 0:
		return result
	var rng := _make_rng(71)
	var focus_count := int(float(count) * 0.72)
	var half := WORLD_HALF - 10.0
	for i in range(count):
		var x := 0.0
		var z := 0.0
		if i < focus_count:
			# Dense meadow grass near the player spawn and around the lake.
			var center := SPAWN_XZ if i % 2 == 0 else LAKE_CENTER
			var angle := rng.randf_range(0.0, TAU)
			var radius := sqrt(rng.randf()) * grass_focus_radius
			x = center.x + cos(angle) * radius
			z = center.y + sin(angle) * radius
		else:
			x = rng.randf_range(-half, half)
			z = rng.randf_range(-half, half)

		if Layout.is_cleared(x, z, 1.6, 1.0):
			continue
		var h := _terrain_height(x, z)
		if h < _water_level + 0.55 or h > _snow_line - 10.0:
			continue
		var n := _terrain_normal(x, z)
		if n.y < 0.80:
			continue
		var meadow := 0.48 + 0.52 * smoothstep(-0.25, 0.30, _meadow_noise.get_noise_2d(x, z))
		if rng.randf() > meadow:
			continue

		var s := rng.randf_range(0.78, 1.36)
		var sxz := s * rng.randf_range(0.92, 1.25)
		var sy := s * rng.randf_range(0.76, 1.20)
		var basis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(sxz, sy, sxz))
		result.append(Transform3D(basis, Vector3(x, h + 0.01, z)))

	# Fill meadows up to the requested tuft count for the High preset.
	var attempts := 0
	var max_attempts := maxi(count * 20, 4000)
	var focus_center := SPAWN_XZ if rng.randf() < 0.5 else LAKE_CENTER
	while result.size() < count and attempts < max_attempts:
		attempts += 1
		var fx := 0.0
		var fz := 0.0
		if attempts % 4 != 0:
			var angle := rng.randf_range(0.0, TAU)
			var radius := sqrt(rng.randf()) * grass_focus_radius
			fx = focus_center.x + cos(angle) * radius
			fz = focus_center.y + sin(angle) * radius
		else:
			fx = rng.randf_range(-half, half)
			fz = rng.randf_range(-half, half)
		if Layout.is_cleared(fx, fz, 1.6, 1.0):
			continue
		var fh := _terrain_height(fx, fz)
		if fh < _water_level + 0.55 or fh > _snow_line - 10.0:
			continue
		if _terrain_normal(fx, fz).y < 0.80:
			continue
		var fs := rng.randf_range(0.78, 1.36)
		var fsxz := fs * rng.randf_range(0.92, 1.25)
		var fsy := fs * rng.randf_range(0.76, 1.20)
		var fbasis := Basis(Vector3.UP, rng.randf_range(0.0, TAU)).scaled(Vector3(fsxz, fsy, fsxz))
		result.append(Transform3D(fbasis, Vector3(fx, fh + 0.01, fz)))
	return result
