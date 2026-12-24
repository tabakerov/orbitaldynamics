class_name MissionBackdrop
extends SubViewportContainer

## Orthographic toy cockpit. One world unit is 100 logical UI pixels.
## The text and focus targets stay in the regular Control tree.
const CREAM := Color("ffdfb6")
const PEACH := Color("d98b69")
const BLUE := Color("6576a2")
const RUBBER := Color("403851")
const SCREEN := Color("1e234b")
const TEAL := Color("4aabb0")
const LIGHT := Color("fff7db")
const KEY_RED := Color("f36550")

var _view := SubViewport.new()
var _camera := Camera3D.new()
var _stage := Node3D.new()
var _stars := Node3D.new()
var _hole := Node3D.new()
var _needle := Node3D.new()
var _sweep := Node3D.new()
var _time := 0.0
var _heading := 0.0
var _eyes: Array[Node3D] = []


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	stretch = true
	_view.own_world_3d = true
	_view.msaa_3d = Viewport.MSAA_4X
	_view.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
	add_child(_view)
	_view.add_child(_stage)
	_view.add_child(_camera)
	_camera.projection = Camera3D.PROJECTION_ORTHOGONAL
	_camera.position = Vector3(0, 25, 0)
	_camera.rotation.x = -PI * 0.5
	_camera.far = 45
	resized.connect(_resize)
	_resize()
	_light()
	_window()
	_console()
	_cat()
	_plant()


func _resize() -> void:
	_camera.size = maxf(size.y / 100.0, 1.0)


func _light() -> void:
	var compatibility := RenderingServer.get_current_rendering_method() == "gl_compatibility"
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = PEACH
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("ffe6ed")
	env.ambient_light_energy = 0.30 if compatibility else 0.37
	env.ssao_enabled = true
	env.ssao_radius = 0.45
	env.ssao_intensity = 3.2
	env.ssao_power = 1.8
	env.ssao_light_affect = 0.55
	_camera.environment = env
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-48, -145, 0)
	key.light_color = Color("ffe9ce")
	key.light_energy = 0.59 if compatibility else 1.08
	key.shadow_enabled = true
	key.shadow_blur = 1.0 if compatibility else 2.5
	key.light_angular_distance = 0.0 if compatibility else 2.6
	key.directional_shadow_max_distance = 40
	key.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_stage.add_child(key)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-25, 134, 0)
	fill.light_color = Color("bad8ff")
	fill.light_energy = 0.21 if compatibility else 0.42
	_stage.add_child(fill)


func _window() -> void:
	# Several concentric lips form the porthole. The sill hides the lower edge.
	Clay.block(_stage, Vector3(0, -6.5, -8), Vector3(60, 1, 25), 1.2, CREAM)
	for frame: Array in [[18.5, -5.9, PEACH], [18.1, -5.7, CREAM], [17.2, -5.4, RUBBER],
			[16.75, -5.2, BLUE], [16.38, -5.0, SCREEN]]:
		var lip := Clay.block(_stage, Vector3(0, frame[1], -7.3), Vector3(frame[0], 0.42, 12.3), 3.1, frame[2])
		if frame[2] == SCREEN:
			var glass := ShaderMaterial.new()
			glass.shader = preload("res://resources/shaders/porthole.gdshader")
			lip.material_override = glass
	for side: int in [-1, 1]:
		for z in [-6.0, -4.7, -3.4]:
			_screw(Vector3(side * 8.84, -5.45, z))
	_stage.add_child(_stars)
	var rng := RandomNumberGenerator.new()
	rng.seed = 132
	for i in 115:
		var point := Vector3(rng.randf_range(-8, 8), rng.randf_range(-4.4, -3.8), rng.randf_range(-7.4, -1.7))
		var radius := rng.randf_range(0.018, 0.058)
		Clay.ball(_stars, point, Vector3.ONE * radius, [CREAM, BLUE, Clay.MINT][i % 3])
	# Hand placed to keep the aperture around the black hole clear.
	for star: Vector3 in [
		Vector3(-7.45, -4.73, 0.41), Vector3(-7.24, -3.0, 0.21), Vector3(-5.0, -5.86, 0.44),
		Vector3(-4.0, -3.44, 0.25), Vector3(-3.02, -4.95, 0.34), Vector3(-1.97, -2.62, 0.17),
		Vector3(2.4, -5.24, 0.20), Vector3(3.58, -3.27, 0.40), Vector3(4.57, -4.68, 0.27),
		Vector3(6.9, -5.93, 0.41), Vector3(7.45, -3.59, 0.23),
	]:
		var piece := Clay.part(_stars, Clay.star(5 if star.z > 0.3 else 4),
				Vector3(star.x, -3.6, star.y), Clay.HONEY if star.z > 0.3 else LIGHT)
		piece.scale = Vector3.ONE * star.z
		piece.rotation = Vector3(0.18, rng.randf_range(-0.5, 0.5), 0.13)
	_stage.add_child(_hole)
	_hole.position = Vector3(0, -2.0, -3.85)
	Clay.event_horizon(_hole, 1.15)
	var inner := Clay.ring(_hole, Vector3(0, 0.02, 0), 1.14, 0.082, Clay.HONEY)
	var hot := StandardMaterial3D.new()
	hot.albedo_color = Clay.HONEY
	hot.emission_enabled = true
	hot.emission = Color("ffac51")
	hot.emission_energy_multiplier = 0.84
	inner.material_override = hot
	Clay.ring(_hole, Vector3(0, 0.1, 0), 1.075, 0.024, LIGHT)
	Clay.ring(_hole, Vector3.ZERO, 1.24, 0.046, Clay.TOMATO)
	var disk := Node3D.new()
	_hole.add_child(disk)
	disk.rotation = Vector3(1.62, 0.21, 0)
	for band: Array in [[1.45, 0.12, LIGHT], [1.73, 0.16, Clay.HONEY], [2.02, 0.14, Clay.TOMATO],
			[2.26, 0.053, Color("ff9d67")], [2.62, 0.035, Clay.HONEY]]:
		var strand := Clay.ring(disk, Vector3.ZERO, band[0], band[1], band[2])
		if band[2] == Clay.HONEY:
			strand.material_override = hot
	for i in 12:
		var angle := i * 2.4
		var point := Vector3(cos(angle), 0, sin(angle)) * rng.randf_range(2.34, 2.92)
		Clay.ball(disk, point, Vector3.ONE * rng.randf_range(0.038, 0.091), Clay.HONEY)


func _console() -> void:
	Clay.block(_stage, Vector3(0, 1, 5.6), Vector3(60, 0.9, 15.0), 0.6, PEACH)
	Clay.block(_stage, Vector3(0, 1.55, 5.95), Vector3(60, 0.68, 15.0), 0.6, CREAM)
	for side: int in [-1, 1]:
		var x := 7.65 * side
		Clay.block(_stage, Vector3(x, 2.0, 2.52), Vector3(4.14, 0.47, 7.12), 0.58, PEACH)
		Clay.block(_stage, Vector3(x, 2.22, 2.54), Vector3(3.96, 0.42, 6.95), 0.54, BLUE)
		for edge: int in [-1, 1]:
			_screw(Vector3(x + edge * 1.57, 2.43, -0.51))
		_dial(x, side == 1)
		_switches(x, side == 1)
	Clay.block(_stage, Vector3(0, 2.1, 2.43), Vector3(10.63, 0.80, 8.72), 0.78, KEY_RED)
	Clay.block(_stage, Vector3(0, 2.57, 2.53), Vector3(10.32, 0.66, 8.48), 0.68, CREAM)
	Clay.block(_stage, Vector3(0, 2.91, 1.94), Vector3(9.63, 0.35, 4.91), 0.42, BLUE)
	Clay.block(_stage, Vector3(0, 3.04, 1.94), Vector3(9.36, 0.34, 4.64), 0.32, RUBBER)
	for side: int in [-1, 1]:
		_screw(Vector3(side * 4.61, 2.94, -1.11))
		_screw(Vector3(side * 4.61, 2.94, 4.88))
		for j in 3:
			Clay.block(_stage, Vector3(side * (3.77 + j * 0.18), 2.92, -1.11),
					Vector3(0.086, 0.08, 0.36), 0.043, PEACH)


func _screw(pos: Vector3) -> void:
	Clay.ball(_stage, pos, Vector3(0.114, 0.056, 0.114), RUBBER)
	Clay.ball(_stage, pos + Vector3.UP * 0.03, Vector3(0.095, 0.06, 0.095), Clay.HONEY)
	Clay.block(_stage, pos + Vector3.UP * 0.083, Vector3(0.13, 0.02, 0.025), 0.012, PEACH).rotation.y = -0.6


func _dial(x: float, radar: bool) -> void:
	var center := Vector3(x, 2.45, 0.98)
	Clay.ring(_stage, center, 1.43, 0.20, RUBBER)
	Clay.ring(_stage, center + Vector3.UP * 0.14, 1.42, 0.14, CREAM)
	Clay.ball(_stage, center, Vector3(1.43, 0.14, 1.43), Color("254759") if radar else Clay.IVORY)
	center.y += 0.16
	if radar:
		for radius in [0.42, 0.82, 1.2]:
			Clay.ring(_stage, center, radius, 0.013, TEAL)
		for angle in [0.0, PI * 0.5]:
			Clay.block(_stage, center, Vector3(2.46, 0.02, 0.03), 0.012, TEAL).rotation.y = angle
		for point: Vector3 in [Vector3(-0.53, 0.04, -0.33), Vector3(0.76, 0.04, 0.45), Vector3(0.27, 0.04, -0.87)]:
			Clay.ball(_stage, center + point, Vector3.ONE * 0.087, Clay.HONEY)
		_stage.add_child(_sweep)
		_sweep.position = center + Vector3.UP * 0.04
		Clay.ball(_sweep, Vector3(0.6, 0, 0), Vector3(0.62, 0.035, 0.035), Clay.MINT)
	else:
		for i in 25:
			var angle := lerpf(-2.2, 2.2, i / 24.0)
			var tick := Vector3(sin(angle), 0, -cos(angle))
			var big := i % 4 == 0
			Clay.block(_stage, center + tick * 1.04, Vector3(0.079 if big else 0.043, 0.04,
					0.27 if big else 0.15), 0.035, KEY_RED if i > 18 else RUBBER).rotation.y = -angle
		_stage.add_child(_needle)
		_needle.position = center + Vector3.UP * 0.085
		Clay.ball(_needle, Vector3(0, 0, -0.4), Vector3(0.075, 0.06, 0.68), KEY_RED)
		Clay.ball(_needle, Vector3.ZERO, Vector3(0.21, 0.12, 0.21), RUBBER)
		Clay.ball(_needle, Vector3(0, 0.105, 0), Vector3(0.11, 0.05, 0.11), Clay.HONEY)
		for i in 5:
			Clay.block(_stage, center + Vector3((i - 2) * 0.235, 0, 0.66),
					Vector3(0.18, 0.09, 0.28), 0.045, TEAL if i < 4 else PEACH)


func _switches(x: float, right: bool) -> void:
	for i in 3:
		var pos := Vector3(x + (i - 1) * 0.98, 2.5, 3.57)
		var cap: Color = [KEY_RED, Clay.HONEY, Clay.MINT][i]
		Clay.block(_stage, pos, Vector3(0.89, 0.28, 1.36), 0.24, RUBBER)
		if right:
			Clay.block(_stage, pos + Vector3.UP * 0.15, Vector3(0.72, 0.36, 1.14), 0.17, cap).rotation.x = -0.22 if i == 1 else 0.22
			Clay.ball(_stage, pos + Vector3(0, 0.36, 0.08), Vector3(0.21, 0.05, 0.052), CREAM)
		else:
			var dz := -0.23 if i == 1 else 0.23
			Clay.ball(_stage, pos + Vector3(0, 0.16, 0), Vector3(0.18, 0.07, 0.49), SCREEN)
			Clay.ball(_stage, pos + Vector3(0, 0.27, dz * 0.5), Vector3(0.11, 0.24, 0.25), CREAM)
			Clay.ball(_stage, pos + Vector3(0, 0.51, dz), Vector3.ONE * 0.325, cap)
	for i in 7:
		Clay.block(_stage, Vector3(x + (i - 3) * 0.4, 2.44, 4.92), Vector3(0.19, 0.08, 0.61), 0.09, RUBBER)


func show_selection(index: int, count: int) -> void:
	_heading = lerpf(1.87, -1.87, index / float(maxi(count - 1, 1)))


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	_needle.rotation.y = lerpf(_needle.rotation.y, _heading, 1.0 - exp(-10.0 * delta))
	var blink := 0.08 + 0.92 * smoothstep(0.0, 0.12, absf(fmod(_time, 4.7) - 3.9))
	for eye in _eyes:
		eye.scale.z = blink
	_sweep.rotation.y = -_time * 0.7
	_hole.rotation.y = sin(_time * 0.57) * 0.06
	_stars.position.x = sin(_time * 0.29) * 0.09


func _cat() -> void:
	var cat := Node3D.new()
	_stage.add_child(cat)
	cat.position = Vector3(-6.07, 1.54, -2.52)
	cat.rotation.y = -0.10
	var ginger := Color("ea9658")
	var fur := Color("ffd192")
	var eyes := Color("382337")
	Clay.ball(cat, Vector3.ZERO, Vector3(0.9, 0.6, 0.84), Clay.IVORY)
	Clay.ball(cat, Vector3(0, 0.16, 0), Vector3(0.815, 0.55, 0.73), RUBBER)
	Clay.ball(cat, Vector3(0, 0.34, 0.04), Vector3(0.73, 0.56, 0.62), ginger)
	for side: int in [-1, 1]:
		var ear := Vector3(side * 0.47, 0.57, -0.45)
		Clay.ball(cat, ear, Vector3(0.23, 0.19, 0.33), ginger).rotation.y = -side * 0.43
		Clay.ball(cat, ear + Vector3.UP * 0.12, Vector3(0.12, 0.085, 0.20), Color("ff9682")).rotation.y = -side * 0.43
		Clay.ball(cat, Vector3(side * 0.86, 0.06, 0), Vector3(0.16, 0.31, 0.35), KEY_RED)
		Clay.ball(cat, Vector3(side * 0.38, 0.44, 0.70), Vector3(0.235, 0.24, 0.18), fur)
		var eye := Node3D.new()
		cat.add_child(eye)
		eye.position = Vector3(side * 0.30, 0.85, 0.005)
		_eyes.append(eye)
		Clay.ball(eye, Vector3.ZERO, Vector3(0.155, 0.10, 0.18), eyes)
		Clay.ball(eye, Vector3(-0.045, 0.095, -0.055), Vector3.ONE * 0.046, LIGHT)
		Clay.ball(cat, Vector3(side * 0.105, 0.884, 0.23), Vector3(0.15, 0.085, 0.13), fur)
		Clay.ball(cat, Vector3(side * 0.47, 0.751, 0.195), Vector3(0.106, 0.053, 0.07), KEY_RED)
	Clay.ball(cat, Vector3(0, 0.99, 0.16), Vector3(0.082, 0.057, 0.057), eyes)
	for i in 3:
		Clay.ball(cat, Vector3((i - 1) * 0.15, 0.765, -0.35), Vector3(0.045, 0.061, 0.14), PEACH).rotation.x = -0.6


func _plant() -> void:
	var pot := Node3D.new()
	_stage.add_child(pot)
	pot.position = Vector3(6.14, 1.48, -2.08)
	Clay.block(pot, Vector3.ZERO, Vector3(1.13, 0.94, 0.88), 0.28, KEY_RED)
	Clay.block(pot, Vector3(0, 0, -0.31), Vector3(1.27, 1.04, 0.33), 0.15, PEACH)
	Clay.block(pot, Vector3(0, 0.46, 0.05), Vector3(1.06, 0.045, 0.095), 0.045, CREAM)
	for i in 5:
		var tip := Vector3(0.31 * (i - 2), 0, -0.87 - 0.18 * (i % 3))
		Clay.ball(pot, tip, Vector3(0.235, 0.27, 0.63),
				[Color("70ac78"), Color("a4c373"), Clay.MINT][i % 3]).rotation.y = -(i - 2) * 0.31
	for i in 5:
		var pos := Vector3(-0.15 + cos(i * TAU / 5) * 0.18, 0.35, -1.52 + sin(i * TAU / 5) * 0.18)
		Clay.ball(pot, pos, Vector3.ONE * 0.15, Color("ff8582"))
	Clay.ball(pot, Vector3(-0.15, 0.45, -1.52), Vector3.ONE * 0.15, Clay.HONEY)
