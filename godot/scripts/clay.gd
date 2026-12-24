@tool
class_name Clay
extends RefCounted

# Keep shared meshes and materials on a separate class so the @tool
# script can unload alongside the level scripts that reference it.
class Cache:
	static var stars := {}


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
