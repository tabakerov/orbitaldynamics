extends Node

const MainScene = preload("res://scenes/main.tscn")
const BlackHoleScene = preload("res://scenes/black_hole.tscn")
const BackgroundScatterScene = preload("res://scenes/background_scatter.tscn")


func _ready() -> void:
	await _test_main_splits_render_layers()
	await _test_lensing_and_scatter_are_background_only()
	_test_stars_have_depth()
	print("All background layer tests passed!")
	get_tree().quit()


func _test_main_splits_render_layers() -> void:
	var main := MainScene.instantiate()
	add_child(main)
	await get_tree().process_frame

	var layer := main.get_node("BackgroundLayer") as BackgroundLayer
	assert(layer != null, "Main scene should have a BackgroundLayer.")

	var viewport := layer.get_node_or_null("BackgroundViewport") as SubViewport
	assert(viewport != null, "BackgroundLayer should create its SubViewport.")

	var background_camera: Camera3D = null
	for child in viewport.get_children():
		if child is Camera3D:
			background_camera = child
	assert(background_camera != null, "Background viewport should have a camera.")
	assert(
		background_camera.cull_mask == BackgroundLayer.RENDER_LAYER_MASK,
		"The background camera should render only the background layer.",
	)

	var rig := main.get_node("CameraRig") as CameraRig
	var game_camera := rig.get_camera()
	assert(
		game_camera.cull_mask & BackgroundLayer.RENDER_LAYER_MASK == 0,
		"The gameplay camera should not render the background layer.",
	)

	assert(
		layer.get_node_or_null("BackgroundComposite") != null,
		"BackgroundLayer should create the fullscreen composite quad.",
	)
	print("  PASS: main scene splits background and gameplay rendering")

	_check_framing(game_camera, 0.016)
	assert(background_camera.fov == game_camera.fov)
	var sun := main.get_node("DirectionalLight3D") as DirectionalLight3D
	assert(sun.directional_shadow_max_distance > game_camera.global_position.distance_to(rig.global_position))

	# The survival planet starts 220 units off centre. Even at the outer
	# spawn/despawn distances it should stay in view when facing it.
	assert(game_camera.far > 2600.0)
	rig.toggle_camera()
	await get_tree().process_frame
	var chase := rig.get_camera()
	_check_framing(chase, 0.045)
	assert(background_camera.fov == chase.fov)
	print("  PASS: both views limit edge stretching and preserve ship scale")
	for distance in [220.0, 2600.0, 5000.0]:
		assert(chase.is_position_in_frustum(Vector3.FORWARD * distance))
	assert(background_camera.global_transform.is_equal_approx(chase.global_transform))
	assert(background_camera.far == chase.far)
	print("  PASS: distant planets fit in the chase view and both passes switch together")

	if DisplayServer.get_name() != "headless":
		await _test_distant_star_coverage(rig, viewport)

	get_tree().paused = false
	main.queue_free()
	await main.tree_exited


func _check_framing(camera: Camera3D, expected_scale: float) -> void:
	var frame := camera.get_viewport().get_visible_rect().size
	# A small sphere at the side of a 16:9 frame stretches radially by
	# 1 / cos(angle from the optical axis). Check this even on other displays.
	var edge := frame * 0.5 + Vector2.RIGHT * frame.y * 8.0 / 9.0
	var ray := camera.project_ray_normal(edge)
	var stretch := 1.0 / ray.dot(-camera.global_basis.z)
	assert(stretch < 1.20, "%s stretches the edge by a factor of %f" % [camera.name, stretch])

	# The rig is at the origin. Measure one world unit beside the ship as
	# a fraction of screen height, independent of resolution.
	var ship := camera.unproject_position(Vector3.ZERO)
	var scale := ship.distance_to(camera.unproject_position(Vector3.RIGHT)) / frame.y
	assert(absf(scale / expected_scale - 1.0) < 0.08)
	assert(ship.y / frame.y > 0.60 and ship.y / frame.y < 0.70)


## Exercise the actual vertex shader when running the scene with a renderer.
## Compare against the bare wall so its gradient cannot count as stars.
func _test_distant_star_coverage(rig: CameraRig, viewport: SubViewport) -> void:
	var scatter := BackgroundScatterScene.instantiate() as BackgroundScatter
	add_child(scatter)
	rig.position = Vector3(-24000, 0, 12226)
	rig.rotation.y = 2.92
	for camera in rig.get_cameras():
		if rig.get_camera() != camera:
			rig.toggle_camera()
		scatter.hide()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var wall := viewport.get_texture().get_image()
		scatter.show()
		await RenderingServer.frame_post_draw
		var stars := viewport.get_texture().get_image()
		# The top 15% looks above the horizon in the chase camera.
		for start in [0.0, 0.42, 0.85]:
			var lit := 0
			var peak_contrast := 0.0
			for y in range(int(start * stars.get_height()), int((start + 0.15) * stars.get_height()), 3):
				for x in range(0, stars.get_width(), 3):
					var contrast := stars.get_pixel(x, y).get_luminance() - wall.get_pixel(x, y).get_luminance()
					peak_contrast = maxf(peak_contrast, contrast)
					if contrast > 0.1:
						lit += 1
			assert(lit > 4, "No stars in %s at height %s" % [camera.name, start])
			assert(peak_contrast < 0.25, "Decorative stars should not flash as brightly as pickups.")
	scatter.queue_free()
	print("  PASS: muted stars cover both views beyond the level, including above the horizon")


func _test_lensing_and_scatter_are_background_only() -> void:
	var hole := BlackHoleScene.instantiate()
	hole.body_data = CelestialBodyData.new()
	add_child(hole)
	var lensing := hole.get_node("LensingMesh") as MeshInstance3D
	assert(
		lensing.layers == BackgroundLayer.RENDER_LAYER_MASK,
		"The lensing plane should live on the background layer only.",
	)

	var scatter := BackgroundScatterScene.instantiate() as BackgroundScatter
	add_child(scatter)
	await get_tree().process_frame

	var generated: Array[MultiMeshInstance3D] = []
	for child in scatter.get_children(true):
		if child is MultiMeshInstance3D:
			generated.append(child)
	assert(generated.size() == scatter.entries.size(), "One reusable batch per ornament.")
	assert(not scatter.is_processing(), "Moving the camera should not rebuild the patch.")
	for mmi in generated:
		assert(
			mmi.layers == BackgroundLayer.RENDER_LAYER_MASK,
			"Scatter instances should live on the background layer only.",
		)
		assert(mmi.custom_aabb.has_point(Vector3(-24000, 0, 12226)))
		var paint := mmi.material_override as ShaderMaterial
		var patch := Vector2(scatter.volume_size.x, scatter.volume_size.z)
		assert(paint.get_shader_parameter("patch_size") == patch)
		var shadow := paint.next_pass as ShaderMaterial
		assert(shadow.get_shader_parameter("patch_size") == patch)
		assert(shadow.get_shader_parameter("wall_shadow"))
	print("  PASS: lensing plane and scatter render on the background layer")

	hole.queue_free()
	scatter.queue_free()
	await get_tree().process_frame


func _test_stars_have_depth() -> void:
	var main := MainScene.instantiate()
	var rng := RandomNumberGenerator.new()
	rng.seed = 132
	for scene in main.levels:
		var level := scene.instantiate() as Level
		var scatter := level.get_node("BackgroundScatter") as BackgroundScatter
		var nearest := -INF
		var farthest := INF
		var stars := false
		for entry in scatter.entries:
			if entry.star_points == 5:
				stars = true
				assert(entry.spacing > 0 and not entry.palette.is_empty())
				assert(Clay.star(5, true).get_aabb().size.y > 0.3)
		assert(stars)
		# The headless renderer does not store individual MultiMesh transforms.
		var cells := Vector2i(10, 10)
		for index in cells.x * cells.y:
			var pos := scatter._sample_position(rng, index, cells)
			var center := scatter.transform * pos
			nearest = maxf(nearest, center.y)
			farthest = minf(farthest, center.y)
		assert(nearest < 0 and nearest > -16, "Stars should sit just behind the flight plane.")
		assert(nearest - farthest > 25, "The camera needs distinct depths for parallax.")
		level.free()
	main.free()
	print("  PASS: rounded stars span multiple depths behind the flight plane")
