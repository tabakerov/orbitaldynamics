extends Control

class TargetIndicator:
	extends Control

	const INDICATOR_SIZE := Vector2(34.0, 34.0)
	const FILL_COLOR := Color(1.0, 0.82, 0.16, 0.95)
	const OUTLINE_COLOR := Color(0.1, 0.07, 0.02, 0.9)
	const LABEL_FONT_SIZE := 17
	const LABEL_OUTLINE_SIZE := 4
	## How far inboard of the arrow the range reads. The arrow points off the
	## screen, so the label goes the other way — towards the middle, where
	## there is room for it.
	const LABEL_OFFSET := 30.0

	var angle: float = 0.0
	var distance: float = 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		size = INDICATOR_SIZE
		pivot_offset = INDICATOR_SIZE * 0.5

	func set_reading(new_angle: float, new_distance: float) -> void:
		# Rounded, because that is all the label shows: redrawing on every
		# centimetre of drift would repaint the HUD for nothing.
		if is_equal_approx(angle, new_angle) and roundi(distance) == roundi(new_distance):
			return
		angle = new_angle
		distance = new_distance
		queue_redraw()

	func _draw() -> void:
		var center := size * 0.5
		var points := PackedVector2Array([
			center + Vector2(13.0, 0.0).rotated(angle),
			center + Vector2(-8.0, -8.5).rotated(angle),
			center + Vector2(-4.0, 0.0).rotated(angle),
			center + Vector2(-8.0, 8.5).rotated(angle),
		])
		draw_colored_polygon(points, FILL_COLOR)

		var outline := PackedVector2Array(points)
		outline.append(points[0])
		draw_polyline(outline, OUTLINE_COLOR, 2.0, true)
		_draw_distance(center)

	## Drawn upright whatever way the arrow points, and outside the control's
	## own rect — nothing clips it, and the arrow stays pinned to the edge.
	func _draw_distance(center: Vector2) -> void:
		var font := get_theme_default_font()
		if not font:
			return
		var text := format_distance(distance)
		var text_size := font.get_string_size(
			text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_FONT_SIZE
		)
		var anchor := center - Vector2(LABEL_OFFSET, 0.0).rotated(angle)
		var position := anchor - Vector2(text_size.x * 0.5, -text_size.y * 0.3)
		draw_string_outline(
			font,
			position,
			text,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			LABEL_FONT_SIZE,
			LABEL_OUTLINE_SIZE,
			OUTLINE_COLOR,
		)
		draw_string(
			font, position, text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LABEL_FONT_SIZE, FILL_COLOR
		)

	static func format_distance(meters: float) -> String:
		if meters < 1000.0:
			return "%d м" % roundi(meters)
		return "%.1f км" % (meters / 1000.0)

class Minimap:
	extends Control

	const MAP_SIZE := Vector2(288.0, 288.0)
	const MAP_MARGIN := 28.0
	const MAP_PADDING := 30.0
	const WORLD_PADDING := 35.0
	const MIN_WORLD_EXTENT := 80.0
	const GRID_COLOR := Color(FlightTheme.CYAN, 0.22)
	const SHIP_COLOR := Color(0.72, 0.96, 1.0, 1.0)
	const TARGET_COLOR := Color(1.0, 0.82, 0.16, 1.0)
	const BODY_COLOR := Color(0.34, 0.62, 1.0, 0.9)
	const BLACK_HOLE_COLOR := Color(0.02, 0.015, 0.05, 0.96)
	const BLACK_HOLE_RING_COLOR := FlightTheme.CORAL
	const STATION_COLOR := Color(0.95, 0.45, 1.0, 0.95)
	const FUEL_COLOR := Color("9af8a2")
	const STAR_COLOR := Color(1.0, 0.85, 0.25, 0.95)
	const LASER_AMMO_COLOR := Color("8aeaff")
	const ROCKET_AMMO_COLOR := Color("ffb678")
	const ROCKET_COLOR := Color(1.0, 0.35, 0.3, 0.95)
	const DEBRIS_COLOR := Color(0.62, 0.58, 0.54, 0.9)

	var level: Level
	var ship: Ship
	var _refresh_elapsed: float = 0.0
	var _panel_style: StyleBoxFlat

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_panel_style = FlightTheme.panel(Color("294256"), FlightTheme.CREAM, 44)
		_panel_style.set_border_width_all(7)
		custom_minimum_size = MAP_SIZE
		size = MAP_SIZE
		set_anchors_preset(Control.PRESET_TOP_RIGHT)
		offset_left = -MAP_SIZE.x - MAP_MARGIN
		offset_top = MAP_MARGIN
		offset_right = -MAP_MARGIN
		offset_bottom = MAP_MARGIN + MAP_SIZE.y

	func setup(new_level: Level, new_ship: Ship) -> void:
		level = new_level
		ship = new_ship
		visible = level != null and ship != null
		queue_redraw()

	func _process(delta: float) -> void:
		if not is_visible_in_tree() or get_tree().paused:
			return
		_refresh_elapsed += delta
		if _refresh_elapsed >= 0.1:
			_refresh_elapsed = fmod(_refresh_elapsed, 0.1)
			queue_redraw()

	func _draw() -> void:
		draw_style_box(_panel_style, Rect2(Vector2.ZERO, size))
		_draw_grid()
		draw_string(get_theme_default_font(), Vector2(0, 29), "РАДАР", HORIZONTAL_ALIGNMENT_CENTER, size.x, 16, FlightTheme.TEXT)
		for x in [24.0, size.x - 24.0]:
			draw_circle(Vector2(x, 32), 5, FlightTheme.AMBER, true, -1, true)

		if not level or not is_instance_valid(level) or not ship or not is_instance_valid(ship):
			return

		var bounds := _calculate_world_bounds()
		var transform := _calculate_map_transform(bounds)
		_draw_celestial_bodies(transform)
		_draw_stations(transform)
		_draw_floating_objects(transform)
		_draw_target(transform)
		_draw_ship(transform)

	func _draw_grid() -> void:
		var center := size * 0.5
		for radius in [37, 75, 112]:
			draw_arc(center, radius, 0, TAU, 96, GRID_COLOR, 1.5, true)
		for axis in [Vector2.RIGHT, Vector2.DOWN]:
			draw_line(center - axis * 112, center + axis * 112, GRID_COLOR, 1.5)

	func _calculate_world_bounds() -> Rect2:
		var points: Array[Vector2] = []
		_add_node_point(points, ship)
		_add_node_point(points, level.get_target())
		for body in level.get_celestial_bodies():
			_add_node_point(points, body)
		for station in level.get_stations():
			_add_node_point(points, station)
		for object in level.get_floating_objects():
			# Spawned objects roam and would make the map scale jitter;
			# only hand-placed ones (direct children) define the bounds.
			if object.get_parent() == level:
				_add_node_point(points, object)
		for spawner in level.get_spawners():
			var extent: float = spawner.get_volume_extent()
			var center := _world_to_plane(spawner.global_position)
			points.append(center + Vector2(extent, extent))
			points.append(center - Vector2(extent, extent))

		if points.is_empty():
			points.append(Vector2.ZERO)

		var min_point := points[0]
		var max_point := points[0]
		for point in points:
			min_point.x = minf(min_point.x, point.x)
			min_point.y = minf(min_point.y, point.y)
			max_point.x = maxf(max_point.x, point.x)
			max_point.y = maxf(max_point.y, point.y)

		var center := (min_point + max_point) * 0.5
		var extents := max_point - min_point
		extents.x = maxf(extents.x + WORLD_PADDING * 2.0, MIN_WORLD_EXTENT)
		extents.y = maxf(extents.y + WORLD_PADDING * 2.0, MIN_WORLD_EXTENT)
		return Rect2(center - extents * 0.5, extents)

	func _add_node_point(points: Array[Vector2], node: Node3D) -> void:
		if node and is_instance_valid(node):
			points.append(_world_to_plane(node.global_position))

	func _calculate_map_transform(bounds: Rect2) -> Dictionary:
		var drawable_size := size - Vector2(MAP_PADDING * 2.0, MAP_PADDING * 2.0)
		var scale: float = minf(
			drawable_size.x / maxf(bounds.size.x, 1.0),
			drawable_size.y / maxf(bounds.size.y, 1.0)
		)
		var world_center := bounds.position + bounds.size * 0.5
		return {
			"scale": scale,
			"world_center": world_center,
			"screen_center": size * 0.5,
		}

	func _world_to_map(world_position: Vector3, map_transform: Dictionary) -> Vector2:
		var plane_position := _world_to_plane(world_position)
		var world_center: Vector2 = map_transform["world_center"]
		var screen_center: Vector2 = map_transform["screen_center"]
		var scale: float = map_transform["scale"]
		return screen_center + (plane_position - world_center) * scale

	func _world_to_plane(world_position: Vector3) -> Vector2:
		return Vector2(world_position.x, world_position.z)

	func _draw_celestial_bodies(map_transform: Dictionary) -> void:
		for body in level.get_celestial_bodies():
			if not is_instance_valid(body):
				continue
			var position := _world_to_map(body.global_position, map_transform)
			var radius := 5.0
			if body.body_data:
				var scale: float = map_transform["scale"]
				radius = clampf(body.body_data.radius * scale, 4.0, 18.0)
			if body is BlackHole:
				draw_circle(position, radius, BLACK_HOLE_COLOR)
				draw_arc(position, radius + 2.0, 0.0, TAU, 36, BLACK_HOLE_RING_COLOR, 2.0)
			else:
				draw_circle(position, radius, BODY_COLOR)
				draw_arc(position, radius + 1.0, 0.0, TAU, 30, Color(BODY_COLOR, 0.45), 1.5)

	func _draw_stations(map_transform: Dictionary) -> void:
		for station in level.get_stations():
			if not is_instance_valid(station):
				continue
			var position := _world_to_map(station.global_position, map_transform)
			var rect := Rect2(position - Vector2(4.5, 4.5), Vector2(9.0, 9.0))
			draw_rect(rect, STATION_COLOR, false, 2.0)
			draw_line(position + Vector2(-6.0, 0.0), position + Vector2(6.0, 0.0), STATION_COLOR, 1.5)
			draw_line(position + Vector2(0.0, -6.0), position + Vector2(0.0, 6.0), STATION_COLOR, 1.5)

	func _draw_floating_objects(map_transform: Dictionary) -> void:
		var visible_rect := Rect2(Vector2.ZERO, size)
		for object in level.get_floating_objects():
			if not is_instance_valid(object):
				continue
			var object_position := _world_to_map(object.global_position, map_transform)
			if not visible_rect.has_point(object_position):
				continue
			if object is FuelPickup:
				draw_circle(object_position, 3.5, FUEL_COLOR)
			elif object is BonusStar:
				draw_circle(object_position, 3.5, STAR_COLOR)
			elif object is AmmoPickup:
				var is_laser: bool = object.ammo_type == WeaponProfile.AmmoType.LASER
				draw_circle(object_position, 3.5, LASER_AMMO_COLOR if is_laser else ROCKET_AMMO_COLOR)
			elif object is Rocket:
				draw_circle(object_position, 2.5, ROCKET_COLOR)
			else:
				draw_circle(object_position, 2.5, DEBRIS_COLOR)

	func _draw_target(map_transform: Dictionary) -> void:
		var target := level.get_target()
		if not target or not is_instance_valid(target):
			return
		var position := _world_to_map(target.global_position, map_transform)
		var points := PackedVector2Array([
			position + Vector2(0.0, -7.0),
			position + Vector2(7.0, 0.0),
			position + Vector2(0.0, 7.0),
			position + Vector2(-7.0, 0.0),
		])
		draw_colored_polygon(points, TARGET_COLOR)
		points.append(points[0])
		draw_polyline(points, Color(0.1, 0.07, 0.02, 0.85), 1.5, true)

	func _draw_ship(map_transform: Dictionary) -> void:
		var position := _world_to_map(ship.global_position, map_transform)
		var forward_3d := -ship.global_transform.basis.z
		var forward := Vector2(forward_3d.x, forward_3d.z)
		if forward.length_squared() <= 0.0001:
			forward = Vector2(0.0, -1.0)
		forward = forward.normalized()
		var right := Vector2(-forward.y, forward.x)
		var points := PackedVector2Array([
			position + forward * 10.0,
			position - forward * 7.0 + right * 5.5,
			position - forward * 4.0,
			position - forward * 7.0 - right * 5.5,
		])
		draw_colored_polygon(points, SHIP_COLOR)
		points.append(points[0])
		draw_polyline(points, Color(0.02, 0.08, 0.1, 0.95), 1.5, true)

class ThrottleGauge:
	extends Control

	## Throttle quadrant pinned to a screen edge, one per side engine. The
	## lever rides that side's trigger; the needle and the bar in the slot
	## show the thrust the engine actually delivers. The gap between them is
	## the engine's spool lag, made visible — that is the whole point of the
	## instrument. A reverse lamp sits under the scale.

	const GAUGE_SIZE := Vector2(64.0, 262.0)
	const EDGE_MARGIN := 14.0

	const SLOT_CENTER_X := 26.0
	const SLOT_HALF_WIDTH := 7.0
	const SLOT_TOP := 24.0
	const SLOT_BOTTOM := 202.0
	const TICK_OUTER_X := 4.0
	const TICK_MINOR_X := 8.0
	const TICK_INNER_X := 13.0
	const HANDLE_LEFT := 14.0
	const HANDLE_RIGHT := 38.0
	const HANDLE_HALF_HEIGHT := 6.5
	const NEEDLE_TIP_X := 41.0
	const NEEDLE_BASE_X := 55.0
	const NEEDLE_HALF_HEIGHT := 7.0
	const REVERSE_LAMP_CENTER_Y := 226.0
	const REVERSE_LABEL_Y := 250.0
	const LAMP_RADIUS := 9.0
	const LAMP_LABEL_FONT_SIZE := 11

	const SLOT_COLOR := Color(0.03, 0.05, 0.1, 0.92)
	const TICK_COLOR := Color(0.62, 0.76, 0.95, 0.5)
	const TICK_MAJOR_COLOR := Color(0.75, 0.87, 1.0, 0.85)
	const FILL_FORWARD_COLOR := FlightTheme.CYAN
	const FILL_REVERSE_COLOR := Color(1.0, 0.55, 0.2, 0.75)
	const HANDLE_COLOR := FlightTheme.CORAL
	const HANDLE_GRIP_COLOR := FlightTheme.CREAM
	const HANDLE_OUTLINE_COLOR := FlightTheme.INK
	const NEEDLE_COLOR := Color(1.0, 0.85, 0.3, 1.0)
	const NEEDLE_OUTLINE_COLOR := Color(0.1, 0.07, 0.02, 0.9)
	const REVERSE_ON_COLOR := Color(1.0, 0.42, 0.18, 1.0)
	const LAMP_RING_COLOR := Color(0.75, 0.45, 0.32, 0.55)
	const LAMP_LABEL_OFF_COLOR := FlightTheme.MUTED

	## Mirrors the gauge horizontally for the right-hand side, so both levers
	## keep their scales at the screen edge and their needles inboard.
	var mirrored: bool = false

	var _case := FlightTheme.panel(FlightTheme.PANEL, FlightTheme.CREAM, 20)
	var _lever := FlightTheme.gauge_style(ThrottleGauge.HANDLE_COLOR, ThrottleGauge.HANDLE_OUTLINE_COLOR)
	var _throttle: float = 0.0
	var _thrust: float = 0.0
	var _reversed: bool = false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = GAUGE_SIZE
		size = GAUGE_SIZE
		anchor_top = 0.5
		anchor_bottom = 0.5
		offset_top = -GAUGE_SIZE.y * 0.5
		offset_bottom = GAUGE_SIZE.y * 0.5
		if mirrored:
			anchor_left = 1.0
			anchor_right = 1.0
			offset_left = -EDGE_MARGIN - GAUGE_SIZE.x
			offset_right = -EDGE_MARGIN
		else:
			offset_left = EDGE_MARGIN
			offset_right = EDGE_MARGIN + GAUGE_SIZE.x

	## `throttle` is what the trigger asks for, `thrust` what the engine gives.
	func set_readings(throttle: float, thrust: float, reversed: bool) -> void:
		if (
			is_equal_approx(_throttle, throttle)
			and is_equal_approx(_thrust, thrust)
			and _reversed == reversed
		):
			return
		_throttle = throttle
		_thrust = thrust
		_reversed = reversed
		queue_redraw()

	func _draw() -> void:
		draw_style_box(_case, Rect2(Vector2.ZERO, size).grow(5.0))
		_draw_scale()
		_draw_slot()
		_draw_needle()
		_draw_handle()
		_draw_lamp(REVERSE_LAMP_CENTER_Y, REVERSE_LABEL_Y, "РЕВ", _reversed, REVERSE_ON_COLOR)

	func _draw_scale() -> void:
		for step in range(0, 9):
			var value := float(step) / 8.0
			var major: bool = step % 2 == 0
			var y := _value_y(value)
			var from_x: float = TICK_OUTER_X if major else TICK_MINOR_X
			draw_line(
				Vector2(_x(from_x), y),
				Vector2(_x(TICK_INNER_X), y),
				TICK_MAJOR_COLOR if major else TICK_COLOR,
				2.0 if major else 1.0,
			)

	func _draw_slot() -> void:
		draw_rect(
			_span(
				SLOT_CENTER_X - SLOT_HALF_WIDTH,
				SLOT_CENTER_X + SLOT_HALF_WIDTH,
				SLOT_TOP,
				SLOT_BOTTOM,
			),
			SLOT_COLOR,
			true,
		)
		var thrust_y := _value_y(_thrust)
		if thrust_y < SLOT_BOTTOM:
			draw_rect(
				_span(
					SLOT_CENTER_X - SLOT_HALF_WIDTH + 2.0,
					SLOT_CENTER_X + SLOT_HALF_WIDTH - 2.0,
					thrust_y,
					SLOT_BOTTOM,
				),
				FILL_REVERSE_COLOR if _reversed else FILL_FORWARD_COLOR,
				true,
			)

	## Arrow on the inboard side pointing at the slot: actual thrust, the
	## value the pilot flies by.
	func _draw_needle() -> void:
		var y := _value_y(_thrust)
		var points := PackedVector2Array([
			Vector2(_x(NEEDLE_TIP_X), y),
			Vector2(_x(NEEDLE_BASE_X), y - NEEDLE_HALF_HEIGHT),
			Vector2(_x(NEEDLE_BASE_X), y + NEEDLE_HALF_HEIGHT),
		])
		draw_colored_polygon(points, NEEDLE_COLOR)
		var outline := PackedVector2Array(points)
		outline.append(points[0])
		draw_polyline(outline, NEEDLE_OUTLINE_COLOR, 1.5, true)

	## The lever itself: sits exactly where the trigger is pressed.
	func _draw_handle() -> void:
		var y := _value_y(_throttle)
		var rect := _span(HANDLE_LEFT, HANDLE_RIGHT, y - HANDLE_HALF_HEIGHT, y + HANDLE_HALF_HEIGHT)
		draw_style_box(_lever, rect.grow(2.0))
		draw_line(
			Vector2(rect.position.x + 3.0, y),
			Vector2(rect.end.x - 3.0, y),
			HANDLE_GRIP_COLOR,
			1.5,
		)

	## An indicator lamp with its caption under it. Unlit it is a dark version
	## of its own colour, the way a real lamp reads when it is not on.
	func _draw_lamp(
		center_y: float, label_y: float, label: String, lit: bool, lit_color: Color
	) -> void:
		var center := Vector2(size.x * 0.5, center_y)
		draw_circle(center, LAMP_RADIUS, lit_color if lit else lit_color.darkened(0.82))
		draw_arc(center, LAMP_RADIUS + 1.5, 0.0, TAU, 24, LAMP_RING_COLOR, 1.5)
		if lit:
			draw_arc(center, LAMP_RADIUS + 4.5, 0.0, TAU, 24, Color(lit_color, 0.45), 2.5)

		var font := get_theme_default_font()
		if not font:
			return
		var width := font.get_string_size(
			label, HORIZONTAL_ALIGNMENT_LEFT, -1.0, LAMP_LABEL_FONT_SIZE
		).x
		draw_string(
			font,
			Vector2(size.x * 0.5 - width * 0.5, label_y),
			label,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			LAMP_LABEL_FONT_SIZE,
			lit_color if lit else LAMP_LABEL_OFF_COLOR,
		)

	func _value_y(value: float) -> float:
		return SLOT_BOTTOM - clampf(value, 0.0, 1.0) * (SLOT_BOTTOM - SLOT_TOP)

	func _x(local_x: float) -> float:
		return size.x - local_x if mirrored else local_x

	func _span(x_from: float, x_to: float, y_from: float, y_to: float) -> Rect2:
		var a := _x(x_from)
		var b := _x(x_to)
		return Rect2(Vector2(minf(a, b), y_from), Vector2(absf(b - a), y_to - y_from))

class MainThrustGauge:
	extends Control

	## The marching engine's gauge, along the bottom edge under the ship. Same
	## reading as the side levers — handle for the commanded thrust, needle and
	## fill for what the nozzle actually gives, and the gap between them is the
	## spool lag — but laid out horizontally and without a reverse lamp: the
	## stern engine only ever pushes forward. It borrows the levers' palette so
	## the three instruments read as one set.

	const GAUGE_SIZE := Vector2(330.0, 62.0)
	const BOTTOM_MARGIN := 18.0

	const LABEL := "ТЯГА"
	const LABEL_X := 13.0
	const LABEL_BASELINE_Y := 31.0
	const LABEL_FONT_SIZE := 13

	const SLOT_LEFT := 58.0
	const SLOT_RIGHT := 314.0
	const SLOT_CENTER_Y := 26.0
	const SLOT_HALF_HEIGHT := 7.0
	const TICK_OUTER_Y := 4.0
	const TICK_MINOR_Y := 8.0
	const TICK_INNER_Y := 13.0
	const HANDLE_TOP := 14.0
	const HANDLE_BOTTOM := 38.0
	const HANDLE_HALF_WIDTH := 6.5
	const NEEDLE_TIP_Y := 41.0
	const NEEDLE_BASE_Y := 55.0
	const NEEDLE_HALF_WIDTH := 7.0

	const LABEL_COLOR := FlightTheme.TEXT

	var _case := FlightTheme.panel(FlightTheme.PANEL, FlightTheme.CREAM, 20)
	var _lever := FlightTheme.gauge_style(ThrottleGauge.HANDLE_COLOR, ThrottleGauge.HANDLE_OUTLINE_COLOR)
	var _throttle: float = 0.0
	var _thrust: float = 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		custom_minimum_size = GAUGE_SIZE
		size = GAUGE_SIZE
		anchor_left = 0.5
		anchor_right = 0.5
		anchor_top = 1.0
		anchor_bottom = 1.0
		offset_left = -GAUGE_SIZE.x * 0.5
		offset_right = GAUGE_SIZE.x * 0.5
		offset_top = -BOTTOM_MARGIN - GAUGE_SIZE.y
		offset_bottom = -BOTTOM_MARGIN

	## `throttle` is how far the stick is pushed, `thrust` what the engine gives.
	func set_readings(throttle: float, thrust: float) -> void:
		if is_equal_approx(_throttle, throttle) and is_equal_approx(_thrust, thrust):
			return
		_throttle = throttle
		_thrust = thrust
		queue_redraw()

	func _draw() -> void:
		draw_style_box(_case, Rect2(Vector2.ZERO, size).grow(5.0))
		_draw_label()
		_draw_scale()
		_draw_slot()
		_draw_needle()
		_draw_handle()

	## The one caption on the instrument: with no reverse lamp to place it, the
	## gauge would otherwise be a nameless bar at the bottom of the screen.
	func _draw_label() -> void:
		var font := get_theme_default_font()
		if not font:
			return
		draw_string(
			font,
			Vector2(LABEL_X, LABEL_BASELINE_Y),
			LABEL,
			HORIZONTAL_ALIGNMENT_LEFT,
			-1.0,
			LABEL_FONT_SIZE,
			LABEL_COLOR,
		)

	func _draw_scale() -> void:
		for step in range(0, 9):
			var major: bool = step % 2 == 0
			var x := _value_x(float(step) / 8.0)
			draw_line(
				Vector2(x, TICK_OUTER_Y if major else TICK_MINOR_Y),
				Vector2(x, TICK_INNER_Y),
				ThrottleGauge.TICK_MAJOR_COLOR if major else ThrottleGauge.TICK_COLOR,
				2.0 if major else 1.0,
			)

	func _draw_slot() -> void:
		draw_rect(
			Rect2(
				Vector2(SLOT_LEFT, SLOT_CENTER_Y - SLOT_HALF_HEIGHT),
				Vector2(SLOT_RIGHT - SLOT_LEFT, SLOT_HALF_HEIGHT * 2.0),
			),
			ThrottleGauge.SLOT_COLOR,
			true,
		)
		var thrust_x := _value_x(_thrust)
		if thrust_x > SLOT_LEFT:
			draw_rect(
				Rect2(
					Vector2(SLOT_LEFT, SLOT_CENTER_Y - SLOT_HALF_HEIGHT + 2.0),
					Vector2(thrust_x - SLOT_LEFT, (SLOT_HALF_HEIGHT - 2.0) * 2.0),
				),
				ThrottleGauge.FILL_FORWARD_COLOR,
				true,
			)

	## Arrow under the slot pointing up at it: actual thrust, the value the
	## pilot flies by.
	func _draw_needle() -> void:
		var x := _value_x(_thrust)
		var points := PackedVector2Array([
			Vector2(x, NEEDLE_TIP_Y),
			Vector2(x - NEEDLE_HALF_WIDTH, NEEDLE_BASE_Y),
			Vector2(x + NEEDLE_HALF_WIDTH, NEEDLE_BASE_Y),
		])
		draw_colored_polygon(points, ThrottleGauge.NEEDLE_COLOR)
		var outline := PackedVector2Array(points)
		outline.append(points[0])
		draw_polyline(outline, ThrottleGauge.NEEDLE_OUTLINE_COLOR, 1.5, true)

	## The lever itself: sits exactly where the stick is pushed.
	func _draw_handle() -> void:
		var x := _value_x(_throttle)
		var rect := Rect2(
			Vector2(x - HANDLE_HALF_WIDTH, HANDLE_TOP),
			Vector2(HANDLE_HALF_WIDTH * 2.0, HANDLE_BOTTOM - HANDLE_TOP),
		)
		draw_style_box(_lever, rect.grow(2.0))
		draw_line(
			Vector2(x, rect.position.y + 3.0),
			Vector2(x, rect.end.y - 3.0),
			ThrottleGauge.HANDLE_GRIP_COLOR,
			1.5,
		)

	func _value_x(value: float) -> float:
		return SLOT_LEFT + clampf(value, 0.0, 1.0) * (SLOT_RIGHT - SLOT_LEFT)

class CollectibleLegend:
	extends VBoxContainer

	## Legend at the left edge of the screen: a live 3D miniature of every
	## collectible type available in the current level, next to a short
	## explanation of what it gives.

	const ICON_SIZE := 52
	## Clears the left throttle lever, which owns the screen edge.
	const EDGE_MARGIN := ThrottleGauge.EDGE_MARGIN + ThrottleGauge.GAUGE_SIZE.x + 34.0
	const LABEL_OUTLINE_COLOR := Color(0.02, 0.04, 0.08, 0.9)
	const SPIN_SPEED := 1.1
	const TILT := 0.45
	const FLAT_TILT := 1.2
	const FLAT_THICKNESS_RATIO := 0.4

	## One descriptor per collectible type; label colors match the minimap
	## dot colors so the legend doubles as a map key.
	const ENTRIES: Array[Dictionary] = [
		{
			"scene": preload("res://scenes/fuel_pickup.tscn"),
			"text": "Топливо — пополняет бак",
			"color": Minimap.FUEL_COLOR,
		},
		{
			"scene": preload("res://scenes/ammo_pickup_laser.tscn"),
			"text": "Заряды лазера — боезапас",
			"color": Minimap.LASER_AMMO_COLOR,
		},
		{
			"scene": preload("res://scenes/ammo_pickup_rocket.tscn"),
			"text": "Ракеты — боезапас",
			"color": Minimap.ROCKET_AMMO_COLOR,
		},
		{
			"scene": preload("res://scenes/bonus_star.tscn"),
			"text": "Бонус-звезда — очки",
			"color": Minimap.STAR_COLOR,
		},
	]

	var _icon_visuals: Array[Node3D] = []
	var _tray := FlightTheme.panel(Color(FlightTheme.INK, 0.91), FlightTheme.LINE, 24)

	func _draw() -> void:
		draw_style_box(_tray, Rect2(Vector2.ZERO, size).grow_individual(8, 12, 20, 12))


	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		anchor_left = 0.0
		anchor_right = 0.0
		anchor_top = 0.5
		anchor_bottom = 0.5
		add_theme_constant_override("separation", 6)

	func setup(level: Level) -> void:
		# Immediate free, not queue_free: stale rows would keep inflating the
		# minimum size used to center the rebuilt legend below.
		for child in get_children():
			remove_child(child)
			child.free()
		_icon_visuals.clear()
		visible = false
		if not level or not is_instance_valid(level):
			return
		var available := _available_scene_paths(level)
		for entry in ENTRIES:
			var scene: PackedScene = entry["scene"]
			if available.has(scene.resource_path):
				_add_row(entry)
		visible = get_child_count() > 0

		# Pin the whole block to the left edge, vertically centered.
		var min_size := get_combined_minimum_size()
		offset_left = EDGE_MARGIN
		offset_right = EDGE_MARGIN + min_size.x
		offset_top = -min_size.y * 0.5
		offset_bottom = offset_top + min_size.y

	func _process(delta: float) -> void:
		if not is_visible_in_tree() or get_tree().paused:
			return
		for visual in _icon_visuals:
			visual.rotate_y(delta * SPIN_SPEED)

	## Collectibles either sit in the level from the start or come out of a
	## spawner later; both count as "available on this level".
	func _available_scene_paths(level: Level) -> Dictionary:
		var paths := {}
		for object in level.get_floating_objects():
			if not is_instance_valid(object):
				continue
			var scene_path := object.scene_file_path
			if not scene_path.is_empty():
				paths[scene_path] = true
		for spawner in level.get_spawners():
			for entry in spawner.entries:
				if entry and entry.scene:
					paths[entry.scene.resource_path] = true
		return paths

	func _add_row(entry: Dictionary) -> void:
		var row := HBoxContainer.new()
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_theme_constant_override("separation", 10)
		add_child(row)

		row.add_child(_build_icon(entry["scene"]))

		var label := Label.new()
		label.text = entry["text"]
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 18)
		label.add_theme_color_override("font_color", entry["color"])
		label.add_theme_color_override("font_outline_color", LABEL_OUTLINE_COLOR)
		label.add_theme_constant_override("outline_size", 3)
		row.add_child(label)

	## The miniature is the pickup's real mesh rendered by a tiny transparent
	## SubViewport with its own world, so the legend always shows the actual
	## in-game model.
	func _build_icon(scene: PackedScene) -> Control:
		var container := SubViewportContainer.new()
		container.custom_minimum_size = Vector2(ICON_SIZE, ICON_SIZE)
		container.stretch = true
		container.mouse_filter = Control.MOUSE_FILTER_IGNORE

		var viewport := SubViewport.new()
		viewport.transparent_bg = true
		viewport.own_world_3d = true
		viewport.render_target_update_mode = SubViewport.UPDATE_WHEN_VISIBLE
		container.add_child(viewport)

		var camera := Camera3D.new()
		camera.position = Vector3(0.0, 0.0, 2.2)
		viewport.add_child(camera)

		var light := DirectionalLight3D.new()
		light.rotation_degrees = Vector3(-35.0, -30.0, 0.0)
		viewport.add_child(light)

		var visual := _detach_visual(scene)
		if visual:
			var single_mesh := visual as MeshInstance3D
			if single_mesh and not single_mesh.mesh:
				# The bonus star builds its mesh in _ready, which detached
				# nodes never run.
				single_mesh.mesh = BonusStar.build_star_mesh()
			_fit_to_icon(visual)
			_icon_visuals.append(visual)
			viewport.add_child(visual)
		return container

	## Instantiates the pickup without entering the tree (no _ready, so no
	## gravity/score registration) and keeps only its visual part — a "Visual"
	## group node for multi-mesh pickups, otherwise the single MeshInstance3D.
	static func _detach_visual(scene: PackedScene) -> Node3D:
		var root := scene.instantiate()
		var visual: Node3D = root.get_node_or_null("Visual")
		if not visual:
			visual = root.get_node_or_null("MeshInstance3D") as MeshInstance3D
		if visual:
			root.remove_child(visual)
		root.free()
		return visual

	static func _fit_to_icon(visual: Node3D) -> void:
		var aabb := _visual_aabb(visual)
		var effective := aabb.size * visual.scale
		var max_dim := maxf(effective.x, maxf(effective.y, effective.z))
		if max_dim > 0.001:
			visual.scale *= 1.6 / max_dim
		visual.position = -aabb.get_center() * visual.scale
		# Flat meshes (the star) sit in the XZ plane and need a much
		# steeper tilt to face the icon camera. The star is a low gem now,
		# not a sheet, so "flat" means thin next to its span, not zero-thick.
		var span := maxf(effective.x, effective.z)
		visual.rotation.x = FLAT_TILT if effective.y < span * FLAT_THICKNESS_RATIO else TILT

	## Merged AABB of every mesh under the visual, in the visual's own space
	## (child transforms applied, the visual's own transform excluded).
	static func _visual_aabb(visual: Node3D) -> AABB:
		var boxes: Array[AABB] = []
		_collect_mesh_aabbs(visual, Transform3D.IDENTITY, boxes)
		if boxes.is_empty():
			return AABB()
		var merged := boxes[0]
		for i in range(1, boxes.size()):
			merged = merged.merge(boxes[i])
		return merged

	static func _collect_mesh_aabbs(
		node: Node3D, xform: Transform3D, boxes: Array[AABB]
	) -> void:
		var mesh := node as MeshInstance3D
		if mesh and mesh.mesh:
			boxes.append(xform * mesh.get_aabb())
		for child in node.get_children():
			if child is Node3D:
				_collect_mesh_aabbs(child, xform * (child as Node3D).transform, boxes)


const TARGET_INDICATOR_EDGE_PADDING: float = 36.0
const TARGET_INDICATOR_DIRECTION_EPSILON: float = 0.001

const AMMO_LASER_FONT_COLOR := Color(0.45, 0.9, 1.0, 1.0)
const AMMO_ROCKET_FONT_COLOR := Color("ffc286")

var _camera: Camera3D
var _target: Target
var _level: Level
var _ship: Ship
var _target_indicator: TargetIndicator
var _minimap: Minimap
var _legend: CollectibleLegend
var _throttle_left: ThrottleGauge
var _throttle_right: ThrottleGauge
var _main_thrust: MainThrustGauge
var _dock_prompt: Label
var _stranded_prompt: VBoxContainer
var _score_label: Label
var _cheat_label: Label
var _camera_hint: Label
var _ammo_label: Label
var _telemetry_label: Label
var _telemetry_elapsed: float = 0.0
var _fuel_fill: StyleBoxFlat
var _score_tracker: ScoreTracker
var _ammo_weapons: Array[WeaponModule] = []

@onready var _fuel_bar: ProgressBar = %FuelBar
@onready var _fuel_label: Label = %FuelLabel


func _ready() -> void:
	theme = FlightTheme.get_theme()
	_setup_instrument_panel()
	_target_indicator = TargetIndicator.new()
	_target_indicator.name = "TargetIndicator"
	_target_indicator.visible = false
	_target_indicator.z_index = 10
	add_child(_target_indicator)

	_minimap = Minimap.new()
	_minimap.name = "Minimap"
	_minimap.z_index = 5
	add_child(_minimap)

	_legend = CollectibleLegend.new()
	_legend.name = "CollectibleLegend"
	_legend.z_index = 5
	add_child(_legend)

	_throttle_left = ThrottleGauge.new()
	_throttle_left.name = "ThrottleLeft"
	_throttle_left.z_index = 5
	_throttle_left.visible = false
	add_child(_throttle_left)

	_throttle_right = ThrottleGauge.new()
	_throttle_right.name = "ThrottleRight"
	_throttle_right.mirrored = true
	_throttle_right.z_index = 5
	_throttle_right.visible = false
	add_child(_throttle_right)

	_main_thrust = MainThrustGauge.new()
	_main_thrust.name = "MainThrust"
	_main_thrust.z_index = 5
	_main_thrust.visible = false
	add_child(_main_thrust)

	_dock_prompt = Label.new()
	_dock_prompt.name = "DockPrompt"
	_dock_prompt.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_dock_prompt.offset_left = -220.0
	_dock_prompt.offset_top = 32.0
	_dock_prompt.offset_right = 220.0
	_dock_prompt.offset_bottom = 88.0
	_dock_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_dock_prompt.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_dock_prompt.add_theme_font_size_override("font_size", 24)
	_dock_prompt.add_theme_color_override("font_color", Color(0.95, 0.6, 1, 1))
	_dock_prompt.add_theme_color_override("font_outline_color", Color(0.05, 0.02, 0.08, 1))
	_dock_prompt.add_theme_constant_override("outline_size", 4)
	_dock_prompt.visible = false
	_dock_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dock_prompt.z_index = 10
	add_child(_dock_prompt)

	_setup_stranded_prompt()

	_score_label = Label.new()
	_score_label.name = "ScoreLabel"
	_score_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	_score_label.offset_left = 28.0
	_score_label.offset_top = 92.0
	_score_label.offset_right = 340.0
	_score_label.offset_bottom = 56.0
	_score_label.add_theme_font_size_override("font_size", 30)
	_score_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3, 1.0))
	_score_label.add_theme_color_override("font_outline_color", Color(0.08, 0.05, 0.01, 1.0))
	_score_label.add_theme_constant_override("outline_size", 5)
	_score_label.visible = false
	_score_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_score_label.z_index = 10
	add_child(_score_label)

	_cheat_label = Label.new()
	_cheat_label.name = "CheatLabel"
	_cheat_label.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_cheat_label.offset_left = -220.0
	_cheat_label.offset_top = 12.0
	_cheat_label.offset_right = 220.0
	_cheat_label.offset_bottom = 46.0
	_cheat_label.text = "ЧИТ-РЕЖИМ: НЕУЯЗВИМОСТЬ + ТОПЛИВО"
	_cheat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_cheat_label.add_theme_font_size_override("font_size", 18)
	_cheat_label.add_theme_color_override("font_color", Color(1.0, 0.35, 0.35, 1.0))
	_cheat_label.add_theme_color_override("font_outline_color", Color(0.08, 0.01, 0.01, 1.0))
	_cheat_label.add_theme_constant_override("outline_size", 4)
	_cheat_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cheat_label.z_index = 10
	_cheat_label.visible = Cheats.enabled
	add_child(_cheat_label)
	Cheats.changed.connect(_on_cheats_changed)

	_camera_hint = Label.new()
	_camera_hint.name = "CameraHint"
	_camera_hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	_camera_hint.offset_left = -280.0
	_camera_hint.offset_top = -46.0
	_camera_hint.offset_right = -18.0
	_camera_hint.offset_bottom = -14.0
	_camera_hint.text = "C · R3 — смена камеры"
	_camera_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_camera_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_camera_hint.add_theme_font_size_override("font_size", 16)
	_camera_hint.add_theme_color_override("font_color", FlightTheme.MUTED)
	_camera_hint.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 0.9))
	_camera_hint.add_theme_constant_override("outline_size", 3)
	_camera_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_camera_hint.z_index = 5
	add_child(_camera_hint)

	_ammo_label = Label.new()
	_ammo_label.name = "AmmoLabel"
	# Sits just above the fuel readout (FuelLabel spans anchors 0.88–0.92).
	_ammo_label.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_ammo_label.offset_left = 50
	_ammo_label.offset_right = 410
	_ammo_label.offset_top = -172
	_ammo_label.offset_bottom = -140
	_ammo_label.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_ammo_label.add_theme_font_size_override("font_size", 22)
	_ammo_label.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 1.0))
	_ammo_label.add_theme_constant_override("outline_size", 4)
	_ammo_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ammo_label.z_index = 10
	_ammo_label.visible = false
	add_child(_ammo_label)


## Sits below the ship, out of the way of the dock prompt at the top. Shown
## only when the level has decided the flight is unrecoverable, so it can
## afford to be loud.
func _setup_stranded_prompt() -> void:
	_stranded_prompt = VBoxContainer.new()
	_stranded_prompt.name = "StrandedPrompt"
	_stranded_prompt.anchor_left = 0.5
	_stranded_prompt.anchor_right = 0.5
	_stranded_prompt.anchor_top = 0.62
	_stranded_prompt.anchor_bottom = 0.62
	_stranded_prompt.offset_left = -400.0
	_stranded_prompt.offset_right = 400.0
	_stranded_prompt.offset_bottom = 100.0
	_stranded_prompt.add_theme_constant_override("separation", 10)
	_stranded_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_stranded_prompt.visible = false
	_stranded_prompt.z_index = 10
	add_child(_stranded_prompt)

	var title := Label.new()
	title.text = "Топливо кончилось — до цели уже не дотянуть"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title.add_theme_font_size_override("font_size", 30)
	title.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35, 1.0))
	title.add_theme_color_override("font_outline_color", Color(0.08, 0.02, 0.02, 1.0))
	title.add_theme_constant_override("outline_size", 5)
	_stranded_prompt.add_child(title)

	var hint := Label.new()
	hint.text = "R · Start — перезапустить уровень      Esc · Back — выйти в меню"
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hint.add_theme_font_size_override("font_size", 22)
	hint.add_theme_color_override("font_color", Color(0.9, 0.94, 1.0, 0.92))
	hint.add_theme_color_override("font_outline_color", Color(0.02, 0.04, 0.08, 1.0))
	hint.add_theme_constant_override("outline_size", 4)
	_stranded_prompt.add_child(hint)


func show_stranded_prompt() -> void:
	if _stranded_prompt:
		_stranded_prompt.visible = true


func hide_stranded_prompt() -> void:
	if _stranded_prompt:
		_stranded_prompt.visible = false


func show_dock_prompt(station_name: String = "станции") -> void:
	if not _dock_prompt:
		return
	_dock_prompt.text = "F · L3 — стыковка с %s" % station_name
	_dock_prompt.visible = true


func hide_dock_prompt() -> void:
	if _dock_prompt:
		_dock_prompt.visible = false


func setup(ship: Ship, camera: Camera3D = null, target: Target = null, level: Level = null) -> void:
	_camera = camera
	_target = target
	_level = level
	if is_instance_valid(_ship):
		if _ship.fuel_changed.is_connected(_on_fuel_changed):
			_ship.fuel_changed.disconnect(_on_fuel_changed)
		if _ship.loadout_changed.is_connected(_on_loadout_changed):
			_ship.loadout_changed.disconnect(_on_loadout_changed)
	_ship = ship
	hide_stranded_prompt()
	ship.fuel_changed.connect(_on_fuel_changed)
	ship.loadout_changed.connect(_on_loadout_changed)
	_on_fuel_changed(ship.fuel, ship.max_fuel)
	if _minimap:
		_minimap.setup(_level, ship)
	if _legend:
		_legend.setup(_level)
	_setup_score(_level.get_score_tracker() if _level else null)
	_setup_ammo(ship)
	_update_target_indicator()
	_update_throttle_gauges()


func set_camera(camera: Camera3D) -> void:
	_camera = camera


func _setup_score(tracker: ScoreTracker) -> void:
	if not _score_label:
		return
	if is_instance_valid(_score_tracker) and _score_tracker.score_changed.is_connected(_on_score_changed):
		_score_tracker.score_changed.disconnect(_on_score_changed)
	_score_tracker = tracker
	_score_label.visible = tracker != null
	if tracker:
		_on_score_changed(tracker.get_score())
		tracker.score_changed.connect(_on_score_changed)


func _on_score_changed(score: int) -> void:
	_score_label.text = "Очки: %d" % score


func _setup_ammo(ship: Ship) -> void:
	if not _ammo_label:
		return
	for weapon in _ammo_weapons:
		if is_instance_valid(weapon) and weapon.ammo_changed.is_connected(_on_ammo_changed):
			weapon.ammo_changed.disconnect(_on_ammo_changed)
	var weapons := ship.get_weapon_modules()
	_ammo_weapons = weapons
	_ammo_label.visible = not weapons.is_empty()
	for weapon in weapons:
		weapon.ammo_changed.connect(_on_ammo_changed)
		_on_ammo_changed(weapon.current_type, weapon.laser_charges, weapon.rocket_charges)


## A station swap can add a gun or take one away. Without this the readout
## kept the counts of a gun that no longer exists, or never appeared for a
## new one.
func _on_loadout_changed() -> void:
	if is_instance_valid(_ship):
		_setup_ammo(_ship)


func _on_ammo_changed(current_type: int, laser_charges: int, rocket_charges: int) -> void:
	if current_type == WeaponProfile.AmmoType.LASER:
		_ammo_label.text = "Лазер: %d  ·  ракеты: %d" % [laser_charges, rocket_charges]
		_ammo_label.add_theme_color_override("font_color", AMMO_LASER_FONT_COLOR)
	else:
		_ammo_label.text = "Ракеты: %d  ·  лазер: %d" % [rocket_charges, laser_charges]
		_ammo_label.add_theme_color_override("font_color", AMMO_ROCKET_FONT_COLOR)


func _on_cheats_changed(cheats_enabled: bool) -> void:
	_cheat_label.visible = cheats_enabled


func _process(delta: float) -> void:
	if not is_visible_in_tree() or get_tree().paused:
		return
	_telemetry_elapsed += delta
	if _telemetry_elapsed >= 0.1 and is_instance_valid(_ship):
		_telemetry_elapsed = 0.0
		_telemetry_label.text = "Скорость    %.1f м/с" % _ship.linear_velocity.length()
	_update_target_indicator()
	_update_throttle_gauges()


func _update_throttle_gauges() -> void:
	_update_throttle_gauge(_throttle_left, MountSlot.Binding.LEFT)
	_update_throttle_gauge(_throttle_right, MountSlot.Binding.RIGHT)
	_update_main_thrust_gauge()


## A lever only exists for a side that actually carries an engine, so the
## module is looked up live — a station swap changes it under the HUD.
func _update_throttle_gauge(gauge: ThrottleGauge, binding: int) -> void:
	if not gauge:
		return
	if not _ship or not is_instance_valid(_ship):
		gauge.visible = false
		return
	var engine := _ship.get_engine_module(binding)
	gauge.visible = engine != null
	if engine:
		gauge.set_readings(engine.throttle, engine.get_thrust_ratio(), engine.reversed)


## The stern gauge appears only while the stern carries an engine: that mount
## is also the ship's slot for a tank or a crate, and it can be swapped at a
## station mid-level.
func _update_main_thrust_gauge() -> void:
	if not _main_thrust:
		return
	if not _ship or not is_instance_valid(_ship):
		_main_thrust.visible = false
		return
	var engine := _ship.get_engine_module(MountSlot.Binding.REAR)
	_main_thrust.visible = engine != null
	if engine:
		_main_thrust.set_readings(engine.throttle, engine.get_thrust_ratio())


func _on_fuel_changed(current: float, maximum: float) -> void:
	var ratio := clampf(current / maximum, 0.0, 1.0) if maximum > 0.0 else 0.0
	_fuel_bar.max_value = maxf(maximum, 0.001)
	_fuel_bar.value = clampf(current, 0.0, _fuel_bar.max_value)
	_fuel_label.text = "Топливо     %03d%%" % roundi(ratio * 100.0)
	var color := FlightTheme.AMBER if ratio <= 0.2 else FlightTheme.CYAN
	_fuel_fill.bg_color = color
	_fuel_fill.border_color = color


func _update_target_indicator() -> void:
	if not _target_indicator:
		return
	if not _camera or not is_instance_valid(_camera) or not _target or not is_instance_valid(_target):
		_target_indicator.visible = false
		return

	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		_target_indicator.visible = false
		return

	var target_position := _target.global_position
	var screen_position := _camera.unproject_position(target_position)
	var target_is_behind := _camera.is_position_behind(target_position)
	var viewport_rect := Rect2(Vector2.ZERO, viewport_size)
	if not target_is_behind and viewport_rect.has_point(screen_position):
		_target_indicator.visible = false
		return

	var screen_center := viewport_size * 0.5
	var direction := screen_position - screen_center
	if target_is_behind:
		direction = -direction
	if direction.length_squared() <= TARGET_INDICATOR_DIRECTION_EPSILON:
		direction = Vector2.UP

	var edge_extent := screen_center - Vector2(
		TARGET_INDICATOR_EDGE_PADDING,
		TARGET_INDICATOR_EDGE_PADDING
	)
	var scale_x: float = 1000000.0
	var scale_y: float = 1000000.0
	if absf(direction.x) > TARGET_INDICATOR_DIRECTION_EPSILON:
		scale_x = edge_extent.x / absf(direction.x)
	if absf(direction.y) > TARGET_INDICATOR_DIRECTION_EPSILON:
		scale_y = edge_extent.y / absf(direction.y)

	var edge_position := screen_center + direction * minf(scale_x, scale_y)
	var indicator_size := _target_indicator.size
	_target_indicator.position = edge_position - indicator_size * 0.5
	# Range from the ship, not from the camera: the pilot is flying the ship.
	var range_from_ship := 0.0
	if _ship and is_instance_valid(_ship):
		range_from_ship = _ship.global_position.distance_to(target_position)
	_target_indicator.set_reading(direction.angle(), range_from_ship)
	_target_indicator.visible = true


func _setup_instrument_panel() -> void:
	var panel := Panel.new()
	panel.name = "FuelPanel"
	panel.add_theme_stylebox_override("panel", FlightTheme.panel(FlightTheme.PANEL, FlightTheme.CREAM))
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	panel.offset_left = 28
	panel.offset_right = 440
	panel.offset_top = -138
	panel.offset_bottom = -28
	add_child(panel)
	move_child(panel, 0)
	_fuel_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_fuel_bar.offset_left = 50
	_fuel_bar.offset_right = 418
	_fuel_bar.offset_top = -65
	_fuel_bar.offset_bottom = -48
	_fuel_fill = FlightTheme.gauge_style(FlightTheme.CYAN, FlightTheme.CYAN)
	_fuel_bar.add_theme_stylebox_override("fill", _fuel_fill)
	_fuel_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fuel_label.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	_fuel_label.offset_left = 50
	_fuel_label.offset_right = 418
	_fuel_label.offset_top = -113
	_fuel_label.offset_bottom = -75
	_fuel_label.add_theme_font_size_override("font_size", 21)
	_telemetry_label = FlightTheme.label("Скорость    0.0 м/с", 20, FlightTheme.CYAN)
	_telemetry_label.position = Vector2(28, 28)
	_telemetry_label.add_theme_stylebox_override("normal", FlightTheme.panel())
	add_child(_telemetry_label)
