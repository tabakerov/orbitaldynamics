class_name Asteroid
extends FloatingObject

## Small hazard rock: tumbles visually, falls with gravity when enabled,
## and destroys the ship on contact.

## If true, contact destroys the ship.
@export var lethal: bool = true

## Max visual tumble speed, radians per second.
@export var tumble_speed_max: float = 1.2

## Random uniform scale spread (0.35 = ±35%).
@export var scale_variation: float = 0.35

## If two asteroids collide with a closing speed at or below this, they
## merge into one (combined mass and size) instead of bouncing apart —
## see AsteroidCollisions.
@export var merge_speed_threshold: float = 1.5

## Below this world-space collision radius a laser hit vaporizes the rock
## instead of splitting it further.
@export var min_split_radius: float = 0.6

var _spin_axis := Vector3.UP
var _spin_speed := 0.0

## World-space collision radius, cached after scale_variation is applied
## (see AsteroidCollisions, which resolves asteroid-vs-asteroid impacts).
var collision_radius: float = 0.0

## Unscaled radius of the collision/mesh shape, cached once — the reference
## point apply_merged_radius() scales from.
var _base_radius: float = 1.0


func _ready() -> void:
	super()
	_spin_axis = Vector3(randf() - 0.5, randf() - 0.5, randf() - 0.5)
	if _spin_axis.length_squared() < 0.001:
		_spin_axis = Vector3.UP
	_spin_axis = _spin_axis.normalized()
	_spin_speed = randf_range(tumble_speed_max * 0.25, tumble_speed_max)
	if scale_variation > 0.0:
		scale = Vector3.ONE * (1.0 + randf_range(-scale_variation, scale_variation))

	var collision := $CollisionShape3D as CollisionShape3D
	var sphere := collision.shape as SphereShape3D if collision else null
	_base_radius = sphere.radius if sphere else 1.0

	# Every rock gets one of a handful of irregular shapes instead of the
	# scene's placeholder sphere, so a field of them does not read as a set
	# of identical balls.
	var mesh_instance := get_node_or_null("MeshInstance3D") as MeshInstance3D
	if mesh_instance:
		mesh_instance.mesh = get_rock_mesh(randi() % ROCK_VARIANTS, _base_radius)
	collision_radius = _base_radius * scale.x
	AsteroidCollisions.register(self)


func _exit_tree() -> void:
	super()
	AsteroidCollisions.unregister(self)


func _process(delta: float) -> void:
	var mesh_instance := $MeshInstance3D as MeshInstance3D
	if mesh_instance:
		mesh_instance.rotate(_spin_axis, _spin_speed * delta)


func _on_ship_contact(ship: Ship) -> void:
	if lethal:
		ship.crash_at(ship.global_position)


## Resizes this asteroid to a new world-space collision radius (see
## AsteroidCollisions._merge — the new radius comes from combining the
## volumes of the two merged rocks) and updates the mesh/collision to match.
func apply_merged_radius(new_radius: float) -> void:
	if _base_radius <= 0.0:
		return
	scale = Vector3.ONE * (new_radius / _base_radius)
	collision_radius = new_radius


## Each laser-split fragment keeps half the parent's volume: r * 2^(-1/3).
const SPLIT_RADIUS_FACTOR: float = 0.7937
## Fragment speed across the beam. The pair separates at twice this, which
## must beat merge_speed_threshold or touching fragments would fuse back.
const SPLIT_SEPARATION_SPEED: float = 3.0


## Laser hit: split into two half-volume fragments flying apart across the
## beam, or vanish in a dust puff when already too small to split.
func hit_by_laser(beam_direction: Vector3) -> void:
	if is_queued_for_deletion():
		return
	AsteroidCollisions.spawn_impact_effect(global_position, get_parent())
	if collision_radius >= min_split_radius:
		_split(beam_direction)
	queue_free()


func _split(beam_direction: Vector3) -> void:
	var fragment_radius := collision_radius * SPLIT_RADIUS_FACTOR
	var axis := beam_direction.cross(Vector3.UP)
	if axis.length_squared() < 0.0001:
		axis = Vector3.RIGHT
	axis = axis.normalized()
	for side: float in [-1.0, 1.0]:
		# duplicate() re-runs _ready (random spin/scale, collision registry);
		# size, mass and motion are then overridden to the fragment's share.
		var fragment := duplicate() as Asteroid
		get_parent().add_child(fragment)
		fragment.global_position = global_position + axis * (side * (fragment_radius + 0.05))
		fragment.global_position.y = 0.0
		fragment.apply_merged_radius(fragment_radius)
		fragment.mass = mass * 0.5
		fragment.velocity = velocity + axis * (side * SPLIT_SEPARATION_SPEED)
		fragment.gravity_affected = gravity_affected
		fragment.despawn_distance = despawn_distance
		fragment.despawn_center = despawn_center


## How many distinct rock shapes exist. Each is built once and shared.
const ROCK_VARIANTS: int = 6
## The rock's bumps stay inside the collision sphere by this factor at their
## highest and sink to ROCK_MIN_RELIEF of it at their lowest, so what the
## player sees is never bigger than what kills the ship.
const ROCK_MAX_RELIEF: float = 1.0
const ROCK_MIN_RELIEF: float = 0.68

static var _rock_meshes: Dictionary = {}
static var _rock_material: StandardMaterial3D


## Irregular faceted rock number `variant`, fitted inside a sphere of
## `radius`. Static and public: EffectWarmup draws one at boot.
static func get_rock_mesh(variant: int, radius: float = 0.9) -> ArrayMesh:
	var key := "%d:%.3f" % [variant, radius]
	if not _rock_meshes.has(key):
		_rock_meshes[key] = _build_rock_mesh(variant, radius)
	return _rock_meshes[key]


## A twice-subdivided octahedron pushed out to a lumpy sphere: every vertex
## gets its own height, every face its own normal and its own shade, which is
## what makes the rock read as chipped stone rather than a smooth blob.
static func _build_rock_mesh(variant: int, radius: float) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 + variant * 104729

	var corners: Array[Vector3] = [
		Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD,
	]
	var faces: Array = [
		[0, 2, 4], [4, 2, 1], [1, 2, 5], [5, 2, 0],
		[4, 3, 0], [1, 3, 4], [5, 3, 1], [0, 3, 5],
	]
	var triangles: Array = []
	for face: Array in faces:
		triangles.append([corners[face[0]], corners[face[1]], corners[face[2]]])
	for _level in 2:
		var finer: Array = []
		for triangle: Array in triangles:
			var a: Vector3 = triangle[0]
			var b: Vector3 = triangle[1]
			var c: Vector3 = triangle[2]
			var ab := ((a + b) * 0.5).normalized()
			var bc := ((b + c) * 0.5).normalized()
			var ca := ((c + a) * 0.5).normalized()
			finer.append([a, ab, ca])
			finer.append([ab, b, bc])
			finer.append([ca, bc, c])
			finer.append([ab, bc, ca])
		triangles = finer

	# A few broad dents and bulges give the silhouette its character; the
	# per-vertex jitter on top roughens the surface between them.
	var lobes: Array = []
	for _lobe in 4:
		lobes.append([
			Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized(),
			rng.randf_range(-0.22, 0.12),
		])
	var squash := Vector3(rng.randf_range(0.82, 1.0), rng.randf_range(0.7, 0.9), rng.randf_range(0.82, 1.0))

	# Shared corners must move together or the facets would tear apart.
	var heights: Dictionary = {}
	var vertices := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	for triangle: Array in triangles:
		var points: Array[Vector3] = []
		for direction: Vector3 in triangle:
			var id := Vector3i((direction * 1000.0).round())
			if not heights.has(id):
				var height := rng.randf_range(0.86, 1.0)
				for lobe: Array in lobes:
					var facing: float = maxf(direction.dot(lobe[0]), 0.0)
					height += lobe[1] * facing * facing
				heights[id] = clampf(height, ROCK_MIN_RELIEF, ROCK_MAX_RELIEF)
			points.append(direction * squash * (heights[id] * radius))

		var normal := (points[1] - points[0]).cross(points[2] - points[0]).normalized()
		var centroid := (points[0] + points[1] + points[2]) / 3.0
		if normal.dot(centroid) < 0.0:
			normal = -normal
		else:
			# Front faces wind clockwise; this triangle was the other way round.
			var swap := points[1]
			points[1] = points[2]
			points[2] = swap
		var shade := rng.randf_range(0.72, 1.08)
		for point in points:
			vertices.append(point)
			normals.append(normal)
			colors.append(Color(shade, shade, shade))

	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vertices
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(0, _get_rock_material())
	return mesh


static func _get_rock_material() -> StandardMaterial3D:
	if not _rock_material:
		_rock_material = StandardMaterial3D.new()
		# Warm stone, so a hazard does not blend into the cold blue-grey
		# debris of the backdrop.
		_rock_material.albedo_color = Color(0.56, 0.44, 0.33)
		_rock_material.vertex_color_use_as_albedo = true
		_rock_material.roughness = 0.95
		_rock_material.metallic = 0.05
		# Drawn two-sided: a rock that vanished over a winding mistake would
		# still kill the ship.
		_rock_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _rock_material
