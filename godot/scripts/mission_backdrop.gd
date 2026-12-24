extends Control

## Retained drawing: star chart geometry only rebuilds on resize.
func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	resized.connect(queue_redraw)
	var planet := ColorRect.new()
	planet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shader_material := ShaderMaterial.new()
	shader_material.shader = preload("res://resources/shaders/menu_planet.gdshader")
	planet.material = shader_material
	add_child(planet)
	resized.connect(_position_planet.bind(planet))
	_position_planet(planet)

func _position_planet(planet: Control) -> void:
	var diameter := size.y * 0.54
	planet.size = Vector2.ONE * diameter
	planet.position = Vector2(size.x * 0.295, size.y * 0.56) - planet.size * 0.5

func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), FlightTheme.INK)
	var rng := RandomNumberGenerator.new()
	rng.seed = 4817
	for i in 220:
		var point := Vector2(rng.randf() * size.x, rng.randf() * size.y)
		var alpha := rng.randf_range(0.12, 0.5)
		draw_circle(point, rng.randf_range(0.6, 1.4), Color(0.67, 0.8, 0.86, alpha))
	var center := Vector2(size.x * 0.295, size.y * 0.56)
	for radius in [0.34, 0.43, 0.52]:
		var orbit := PackedVector2Array()
		for i in 161:
			var angle := TAU * float(i) / 160.0
			orbit.append(center + Vector2(cos(angle), sin(angle) * 0.54).rotated(-0.34) * size.y * radius)
		draw_polyline(orbit, Color(0.65, 0.73, 0.74, 0.18), 1.0, true)
	var marker := center + Vector2(cos(-0.6), sin(-0.6) * 0.54).rotated(-0.34) * size.y * 0.43
	draw_circle(marker, 5.0, FlightTheme.AMBER)
	draw_arc(marker, 11.0, 0.0, TAU, 32, Color(FlightTheme.AMBER, 0.45), 1.0, true)
	for x in [0.055, 0.945]:
		draw_line(Vector2(size.x * x, 42), Vector2(size.x * x, size.y - 42), Color(FlightTheme.LINE, 0.35))
	draw_line(Vector2(size.x * 0.075, size.y - 88), Vector2(size.x * 0.925, size.y - 88), FlightTheme.LINE)
