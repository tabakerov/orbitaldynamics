class_name BonusStar
extends FloatingObject

## Score bonus pickup shaped like a faceted five-pointed star.

const STAR_POINTS: int = 5
const OUTER_RADIUS: float = 1.0
const INNER_RADIUS: float = 0.42
## How far the centre of the star stands above and below its rim.
const APEX_HEIGHT: float = 0.3
## Lean of the spinning star off the game plane, radians.
const SPIN_TILT: float = 0.3

## Visual spin around Y, degrees per second.
@export var spin_speed: float = 60.0


func _ready() -> void:
	super()
	var mesh_instance := $MeshInstance3D as MeshInstance3D
	if mesh_instance and not mesh_instance.mesh:
		mesh_instance.mesh = build_star_mesh()
	if mesh_instance:
		# Leaning a little off the game plane, so the spin turns each facet
		# through the light instead of keeping them all at one angle to it.
		mesh_instance.rotation.x = SPIN_TILT
		mesh_instance.rotate_y(randf() * TAU)


func _process(delta: float) -> void:
	var mesh_instance := $MeshInstance3D as MeshInstance3D
	if mesh_instance:
		mesh_instance.rotate_y(deg_to_rad(spin_speed) * delta)


func _on_ship_contact(_ship: Ship) -> void:
	collected.emit(self)
	queue_free()


# Static and public: the HUD collectible legend renders the same star for
# its icon (the scene file itself carries no mesh).
#
# A cut gem rather than a flat cut-out: the rim stays in the game plane and
# the centre rises to an apex above and below it, so each of the star's arms
# is a pair of facets that catch the light differently as it spins.
static func build_star_mesh() -> ArrayMesh:
	var rim := PackedVector3Array()
	for i in STAR_POINTS * 2:
		var radius := OUTER_RADIUS if i % 2 == 0 else INNER_RADIUS
		var angle := TAU * float(i) / float(STAR_POINTS * 2)
		rim.append(Vector3(cos(angle) * radius, 0.0, sin(angle) * radius))

	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	for apex: Vector3 in [Vector3(0.0, APEX_HEIGHT, 0.0), Vector3(0.0, -APEX_HEIGHT, 0.0)]:
		for i in rim.size():
			var points: Array[Vector3] = [apex, rim[i], rim[(i + 1) % rim.size()]]
			var normal := (points[1] - points[0]).cross(points[2] - points[0]).normalized()
			# Outward is whichever way the facet's own apex points.
			if normal.dot(apex) < 0.0:
				normal = -normal
			else:
				# Front faces wind clockwise; this one was the other way round.
				var swap := points[1]
				points[1] = points[2]
				points[2] = swap
			for point in points:
				vertices.append(point)
				normals.append(normal)

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
