extends Node

## What can be said about the models without looking at them: they load, they
## stay inside the shapes that decide gameplay, their faces point outwards, and
## the HUD legend can still pull an icon out of every pickup.

const FuelPickupScene = preload("res://scenes/fuel_pickup.tscn")
const LaserAmmoScene = preload("res://scenes/ammo_pickup_laser.tscn")
const RocketAmmoScene = preload("res://scenes/ammo_pickup_rocket.tscn")
const BonusStarScene = preload("res://scenes/bonus_star.tscn")
const CameraRigScene = preload("res://scenes/camera_rig.tscn")
const AsteroidScene = preload("res://scenes/asteroid.tscn")
const StationScene = preload("res://scenes/station.tscn")
const HudScript = preload("res://scripts/hud.gd")

const PICKUP_SCENES: Array[PackedScene] = [
	FuelPickupScene, LaserAmmoScene, RocketAmmoScene, BonusStarScene,
]


func _ready() -> void:
	_test_rocks_stay_inside_their_collision_sphere()
	_test_rock_and_star_faces_point_outwards()
	_test_asteroids_take_different_shapes()
	_test_pickup_models_fit_their_collision_and_keep_the_halo_apart()
	_test_pickups_turn()
	_test_bonus_star_faces_camera_while_spinning()
	_test_legend_still_builds_an_icon_for_every_pickup()
	_test_station_rotor_turns_and_beacons_breathe()
	print("All visual asset tests passed!")
	get_tree().quit()


## The rock a player sees must never be bigger than the sphere that kills.
func _test_rocks_stay_inside_their_collision_sphere() -> void:
	var radius := 0.9
	for variant in Asteroid.ROCK_VARIANTS:
		var mesh := Asteroid.get_rock_mesh(variant, radius)
		var vertices: PackedVector3Array = mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		assert(vertices.size() == 128 * 3, "A rock is 128 flat triangles, got %d vertices." % vertices.size())
		var farthest := 0.0
		var nearest := INF
		for vertex in vertices:
			farthest = maxf(farthest, vertex.length())
			nearest = minf(nearest, vertex.length())
		assert(farthest <= radius + 0.001, "Rock %d pokes out of its collision sphere: %f." % [variant, farthest])
		assert(nearest >= radius * 0.4, "Rock %d caves in too far to read as solid: %f." % [variant, nearest])
		assert(mesh.surface_get_material(0) != null, "A rock needs its material.")
	assert(
		Asteroid.get_rock_mesh(0, radius) == Asteroid.get_rock_mesh(0, radius),
		"The same variant should be built once and shared.",
	)
	print("  PASS: rocks stay inside their collision sphere")


## Normals have to point away from the centre, and triangles have to wind the
## way the engine's own meshes do — otherwise the lit side is the hidden one.
func _test_rock_and_star_faces_point_outwards() -> void:
	var reference := _winding_sign(SphereMesh.new().get_mesh_arrays())
	assert(reference != 0, "The built-in sphere should have a consistent winding.")

	for variant in Asteroid.ROCK_VARIANTS:
		var arrays := Asteroid.get_rock_mesh(variant).surface_get_arrays(0)
		assert(_winding_sign(arrays) == reference, "Rock %d winds against the engine's convention." % variant)
		_assert_normals_point_outwards(arrays, "rock %d" % variant)

	var star := BonusStar.build_star_mesh().surface_get_arrays(0)
	_assert_normals_are_unit(star, "star")
	# The star is concave, so "outwards" is judged per half: the upper facets
	# face up, the lower ones down.
	var vertices: PackedVector3Array = star[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = star[Mesh.ARRAY_NORMAL]
	var half := vertices.size() / 2
	for i in vertices.size():
		var up := i < half
		assert(
			(normals[i].y > 0.0) == up,
			"Star facet %d should face %s." % [i / 3, "up" if up else "down"],
		)
	var top := _slice(star, 0, half)
	assert(_winding_sign_about(top, Vector3(0.0, -10.0, 0.0)) == reference, "The star's upper half winds the wrong way.")
	var aabb := BonusStar.build_star_mesh().get_aabb()
	assert(aabb.size.y > 0.3, "The star should have real thickness now, got %f." % aabb.size.y)
	print("  PASS: rock and star faces point outwards")


func _test_asteroids_take_different_shapes() -> void:
	var seen := {}
	for i in 40:
		var asteroid := AsteroidScene.instantiate() as Asteroid
		add_child(asteroid)
		var mesh := (asteroid.get_node("MeshInstance3D") as MeshInstance3D).mesh
		assert(mesh is ArrayMesh, "An asteroid should swap the placeholder sphere for a rock.")
		seen[mesh] = true
		asteroid.free()
	assert(seen.size() >= 3, "Forty asteroids should not all share one shape, got %d." % seen.size())
	AsteroidCollisions.clear()
	FloatingGravity.clear()
	print("  PASS: asteroids take different shapes")


func _test_pickup_models_fit_their_collision_and_keep_the_halo_apart() -> void:
	for scene in PICKUP_SCENES:
		var pickup := scene.instantiate() as FloatingObject
		add_child(pickup)
		var label := scene.resource_path.get_file()

		var collision := pickup.get_node("CollisionShape3D") as CollisionShape3D
		var radius := (collision.shape as SphereShape3D).radius

		var visual: Node3D = pickup.get_node_or_null("Visual")
		if not visual:
			visual = pickup.get_node_or_null("MeshInstance3D") as Node3D
		assert(visual != null, "%s needs a Visual group or a MeshInstance3D for the legend." % label)

		var boxes: Array[AABB] = []
		HudScript.CollectibleLegend._collect_mesh_aabbs(visual, Transform3D.IDENTITY, boxes)
		assert(not boxes.is_empty(), "%s has no mesh to show." % label)
		# Half-extent along the game plane's axes, not the box's corners: a
		# star's bounding box reaches well past the star itself.
		var reach := 0.0
		for box in boxes:
			for corner in 8:
				var point := box.get_endpoint(corner)
				reach = maxf(reach, maxf(absf(point.x), absf(point.z)))
		assert(
			reach <= radius * 1.15,
			"%s is drawn wider (%.2f) than it can be picked up (%.2f)." % [label, reach, radius],
		)

		var glow := pickup.get_node_or_null("Glow") as MeshInstance3D
		assert(glow != null, "%s should carry a halo." % label)
		assert(not visual.is_ancestor_of(glow), "%s: the halo must stay out of the legend icon." % label)
		assert(glow.mesh != null and glow.mesh.surface_get_material(0) != null, "%s: the halo needs a material." % label)
		pickup.free()
	FloatingGravity.clear()
	print("  PASS: pickup models fit their collision and keep the halo apart")


func _test_pickups_turn() -> void:
	for scene: PackedScene in [FuelPickupScene, LaserAmmoScene, RocketAmmoScene]:
		var pickup := scene.instantiate() as FloatingObject
		add_child(pickup)
		var visual := pickup.get_node("Visual") as Node3D
		var before := visual.global_transform.basis
		pickup._process(0.5)
		assert(
			not visual.global_transform.basis.is_equal_approx(before),
			"%s should turn its model." % scene.resource_path.get_file(),
		)
		assert(pickup.position.is_zero_approx(), "Turning the model must not move the pickup.")
		pickup.free()
	FloatingGravity.clear()
	print("  PASS: pickups turn")


func _test_bonus_star_faces_camera_while_spinning() -> void:
	var rig := CameraRigScene.instantiate() as CameraRig
	add_child(rig)
	var star := BonusStarScene.instantiate() as BonusStar
	star.position = Vector3(7, 0, -12)
	add_child(star)
	var visual := star.get_node("MeshInstance3D") as MeshInstance3D
	var original := star.global_transform
	var overhead := rig.get_camera()
	assert(visual.global_basis.y.is_equal_approx(overhead.global_basis.z))
	var phase := overhead.global_basis.inverse() * visual.global_basis.x

	rig.toggle_camera()
	rig.rotation.y = 0.7
	star._process(0.0)
	var chase := rig.get_camera()
	assert(visual.global_basis.y.is_equal_approx(chase.global_basis.z))
	assert((chase.global_basis.inverse() * visual.global_basis.x).is_equal_approx(phase),
			"Switching cameras must preserve the star's on-screen angle.")

	var before := visual.global_basis.x
	star._process(0.5)
	var expected := before.rotated(chase.global_basis.z, deg_to_rad(star.spin_speed * 0.5))
	assert(visual.global_basis.x.is_equal_approx(expected))
	assert(visual.global_basis.y.is_equal_approx(chase.global_basis.z))
	assert(star.global_transform.is_equal_approx(original))
	star.free()
	rig.free()
	print("  PASS: bonus star spins face-on through a camera switch and turn")


func _test_legend_still_builds_an_icon_for_every_pickup() -> void:
	for entry: Dictionary in HudScript.CollectibleLegend.ENTRIES:
		var scene: PackedScene = entry["scene"]
		var visual := HudScript.CollectibleLegend._detach_visual(scene)
		assert(visual != null, "The legend found nothing to draw for %s." % scene.resource_path.get_file())
		var single := visual as MeshInstance3D
		if single and not single.mesh:
			single.mesh = BonusStar.build_star_mesh()
		HudScript.CollectibleLegend._fit_to_icon(visual)
		assert(not visual.scale.is_zero_approx(), "The icon should have a size.")
		if scene == BonusStarScene:
			assert(
				is_equal_approx(visual.rotation.x, HudScript.CollectibleLegend.FLAT_TILT),
				"The star still lies flat, so its icon needs the steep tilt.",
			)
		visual.free()
	print("  PASS: legend still builds an icon for every pickup")


func _test_station_rotor_turns_and_beacons_breathe() -> void:
	var station := StationScene.instantiate() as Station
	add_child(station)
	var rotor := station.get_node("Rotor") as Node3D
	var before := rotor.rotation.y
	var beacon := (station.get_node("BeaconNE") as MeshInstance3D).material_override as StandardMaterial3D
	var energies := {}
	for step in 12:
		station._process(0.2)
		energies[snappedf(beacon.emission_energy_multiplier, 0.01)] = true
		assert(
			beacon.emission_energy_multiplier >= Station.BEACON_ENERGY_MIN - 0.001
			and beacon.emission_energy_multiplier <= Station.BEACON_ENERGY_MAX + 0.001,
			"Beacon brightness should stay within its range.",
		)
	assert(not is_equal_approx(rotor.rotation.y, before), "The station's outer ring should turn.")
	assert(energies.size() > 3, "The beacons should change brightness over time.")

	var collision := station.get_node("CollisionShape3D") as CollisionShape3D
	var dock_radius := (collision.shape as SphereShape3D).radius
	var boxes: Array[AABB] = []
	HudScript.CollectibleLegend._collect_mesh_aabbs(station, Transform3D.IDENTITY, boxes)
	for box in boxes:
		for corner in 8:
			var point := box.get_endpoint(corner)
			assert(
				Vector2(point.x, point.z).length() <= dock_radius,
				"The station should be drawn inside its own dock radius.",
			)
	station.free()
	print("  PASS: station rotor turns and beacons breathe")


## +1 if triangles wind one way seen from outside, -1 the other, 0 if mixed.
func _winding_sign(arrays: Array) -> int:
	return _winding_sign_about(arrays, Vector3.ZERO)


func _winding_sign_about(arrays: Array, inside: Vector3) -> int:
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var indices = arrays[Mesh.ARRAY_INDEX]
	var count: int = indices.size() if indices else vertices.size()
	var positive := 0
	var negative := 0
	for i in range(0, count, 3):
		var a: Vector3 = vertices[indices[i]] if indices else vertices[i]
		var b: Vector3 = vertices[indices[i + 1]] if indices else vertices[i + 1]
		var c: Vector3 = vertices[indices[i + 2]] if indices else vertices[i + 2]
		var cross := (b - a).cross(c - a)
		if cross.length_squared() < 0.000000000001:
			continue
		var facing := cross.dot((a + b + c) / 3.0 - inside)
		if facing > 0.0:
			positive += 1
		else:
			negative += 1
	if positive > 0 and negative == 0:
		return 1
	if negative > 0 and positive == 0:
		return -1
	return 0


func _assert_normals_are_unit(arrays: Array, label: String) -> void:
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for normal in normals:
		assert(absf(normal.length() - 1.0) < 0.001, "%s has a normal that is not unit length." % label)


func _assert_normals_point_outwards(arrays: Array, label: String) -> void:
	_assert_normals_are_unit(arrays, label)
	var vertices: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	for i in range(0, vertices.size(), 3):
		var centroid := (vertices[i] + vertices[i + 1] + vertices[i + 2]) / 3.0
		assert(normals[i].dot(centroid) > 0.0, "%s has a face lit from the inside." % label)


func _slice(arrays: Array, from: int, to: int) -> Array:
	var result := []
	result.resize(Mesh.ARRAY_MAX)
	result[Mesh.ARRAY_VERTEX] = (arrays[Mesh.ARRAY_VERTEX] as PackedVector3Array).slice(from, to)
	return result
