@tool
class_name Clay
extends RefCounted

## Shared modelling pieces. The game looks down the Y axis, with -Z forward.
const IVORY := Color("fff0cb")
const TOMATO := Color("ed5342")
const HONEY := Color("ffb341")
const INK := Color("373055")
const MINT := Color("7fdace")
const GLASS := Color("20537b")

# Keep shared meshes and materials on a separate class so the @tool
# script can unload alongside the level scripts that reference it.
class Cache:
	static var ball: SphereMesh
	static var paints := {}
	static var stars := {}


static func paint(color: Color) -> Material:
	if not Cache.paints.has(color):
		if color == GLASS:
			var glass := StandardMaterial3D.new()
			glass.albedo_color = color
			glass.roughness = 0.29
			Cache.paints[color] = glass
		else:
			var material := ShaderMaterial.new()
			material.shader = preload("res://resources/shaders/clay.gdshader")
			material.set_shader_parameter("pigment", color)
			Cache.paints[color] = material
	return Cache.paints[color]


static func part(parent: Node3D, mesh: Mesh, pos: Vector3, color: Color) -> MeshInstance3D:
	var piece := MeshInstance3D.new()
	piece.mesh = mesh
	piece.position = pos
	piece.material_override = paint(color)
	parent.add_child(piece)
	return piece


static func ball(parent: Node3D, pos: Vector3, radii: Vector3, color: Color) -> MeshInstance3D:
	if not Cache.ball:
		Cache.ball = SphereMesh.new()
		Cache.ball.radius = 1.0
		Cache.ball.height = 2.0
		Cache.ball.radial_segments = 48
		Cache.ball.rings = 24
	var piece := part(parent, Cache.ball, pos, color)
	piece.scale = radii
	return piece


static func ring(parent: Node3D, pos: Vector3, radius: float, tube: float, color: Color) -> MeshInstance3D:
	var mesh := TorusMesh.new()
	mesh.inner_radius = radius - tube
	mesh.outer_radius = radius + tube
	mesh.rings = 96 if radius / tube > 8 else 48
	mesh.ring_segments = 16
	return part(parent, mesh, pos, color)


## Quadratic arcs round the tips and valleys. Nest successively smaller
## contours to make two puffed halves, with a continuous normal at each seam.
static func star(points: int = 5, small: bool = false) -> ArrayMesh:
	# Distant wall decorations only span a few pixels. Use fewer contours
	# and share vertices for the hundreds of instances in each patch.
	var key := Vector2i(points, int(small))
	if Cache.stars.has(key):
		return Cache.stars[key]
	var rings := 3 if small else 6
	var corners := PackedVector3Array()
	for i in points * 2:
		var angle := PI * i / points - PI * 0.5
		var radius := 1.17 if i % 2 == 0 else (0.50 if points == 5 else 0.34)
		corners.append(Vector3(cos(angle), 0.0, sin(angle)) * radius)
	var rim := PackedVector3Array()
	for i in corners.size():
		var corner := corners[i]
		var start := corner.lerp(corners[i - 1], 0.48)
		var end := corner.lerp(corners[(i + 1) % corners.size()], 0.48)
		for j in 5:
			var t := j * 0.25
			rim.append(start.lerp(corner, t).lerp(corner.lerp(end, t), t))
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for side: float in [1.0, -1.0]:
		var last := PackedVector3Array()
		var last_normals := PackedVector3Array()
		for step in rings + 1:
			var angle := step * PI * 0.5 / rings
			var width := sin(angle)
			var height := 0.34 * cos(angle) * side
			var row := PackedVector3Array()
			var row_normals := PackedVector3Array()
			for i in rim.size():
				var tangent := rim[(i + 1) % rim.size()] - rim[i - 1]
				var slope := rim[i] * cos(angle) - Vector3.UP * 0.34 * width * side
				var normal := tangent.cross(slope).normalized() * side
				normal.y = side * maxf(absf(normal.y), 0.001)
				row.append(rim[i] * width + Vector3.UP * height)
				row_normals.append(normal.normalized())
			if step > 0:
				for i in rim.size():
					var a := i if side > 0 else i - 1
					var b := i - 1 if side > 0 else i
					vertices.append_array([last[b], row[b], row[a]])
					normals.append_array([last_normals[b], row_normals[b], row_normals[a]])
					if step > 1:
						vertices.append_array([last[b], row[a], last[a]])
						normals.append_array([last_normals[b], row_normals[a], last_normals[a]])
			last = row
			last_normals = row_normals
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	if small:
		var surface := SurfaceTool.new()
		surface.create_from(mesh, 0)
		surface.index()
		mesh = surface.commit()
	Cache.stars[key] = mesh
	return mesh


## A rounded box with independently controllable corner and edge radii.
## Each row follows a rounded rectangle. Its inset sweeps a quarter circle
## at the front and back edges, so even flat keys pick up soft highlights.
static func block(parent: Node3D, pos: Vector3, size: Vector3, corner: float, color: Color) -> MeshInstance3D:
	var half := size * 0.5
	corner = minf(corner, minf(half.x, half.z))
	var bevel := minf(half.y, corner * 0.95)
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var columns := 36
	for row in 12:
		var theta := (mini(row, 5) + maxi(row - 6, 0) - 5) * PI / 10.0
		var y := (half.y - bevel) * (-1 if row < 6 else 1) + sin(theta) * bevel
		var radius := corner - bevel * (1.0 - cos(theta))
		for i in columns:
			var quadrant := i / 9
			var angle := (quadrant + (i % 9) / 8.0) * PI * 0.5
			var center := Vector3((half.x - corner) * (1 if quadrant in [0, 3] else -1), y,
					(half.z - corner) * (1 if quadrant < 2 else -1))
			var outward := Vector3(cos(angle), 0, sin(angle))
			surface.set_normal(outward * cos(theta) + Vector3.UP * sin(theta))
			surface.add_vertex(center + outward * radius)
			var a := row * columns + i
			var b := row * columns + (i + 1) % columns
			if row > 0:
				for index in [a - columns, b - columns, a, a, b - columns, b]:
					surface.add_index(index)
			if i > 0 and i < columns - 1 and (row == 0 or row == 11):
				for index in [row * columns, a if row else a + 1, a + 1 if row else a]:
					surface.add_index(index)
	return part(parent, surface.commit(), pos, color)


## The event horizon should stay dark even in the cockpit's studio lights.
static func event_horizon(parent: Node3D, radius: float) -> void:
	var core := ball(parent, Vector3.ZERO, Vector3.ONE * radius, INK)
	var velvet := StandardMaterial3D.new()
	velvet.albedo_color = Color("100d25")
	velvet.roughness = 1.0
	velvet.metallic_specular = 0.0
	core.material_override = velvet


static func planet_material(striped: bool, phase: float) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = preload("res://resources/shaders/toy_planet.gdshader")
	material.set_shader_parameter("phase", phase)
	material.set_shader_parameter("striped", striped)
	if striped:
		material.set_shader_parameter("ocean", Color("e97754"))
		material.set_shader_parameter("land", Color("ffb762"))
		material.set_shader_parameter("sand", IVORY)
	return material
