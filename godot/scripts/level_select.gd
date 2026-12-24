extends Control

signal level_selected(index: int)
signal restart_requested
signal quit_requested

var _buttons: Array[Button] = []
var _restart_btn: Button
var _quit_btn: Button
var _missions: GridContainer
var _actions: HBoxContainer
var _backdrop: MissionBackdrop
var _key_light := ShaderMaterial.new()


func setup(level_names: Array[String]) -> void:
	theme = FlightTheme.get_theme()
	if not _missions:
		_build_layout(%LevelList)
	for container: Container in [_missions, _actions]:
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()
	_buttons.clear()
	for i in level_names.size():
		var button := _button(_missions, level_names[i])
		button.custom_minimum_size = Vector2(415, 89)
		button.alignment = HORIZONTAL_ALIGNMENT_LEFT
		button.add_theme_font_size_override("font_size", 23)
		button.pressed.connect(_on_level_pressed.bind(i))
		button.focus_entered.connect(_backdrop.show_selection.bind(i, level_names.size()))
		var badge := FlightTheme.label("%02d" % (i + 1), 22, FlightTheme.TEXT)
		badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		badge.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		badge.position = Vector2(15, 16)
		badge.size = Vector2(48, 48)
		var enamel := FlightTheme.gauge_style(FlightTheme.PANEL, FlightTheme.INK)
		enamel.border_width_top = 3
		enamel.set_corner_radius_all(24)
		badge.add_theme_stylebox_override("normal", enamel)
		button.add_child(badge)
		_buttons.append(button)
	_restart_btn = _button(_actions, "Перезапустить полёт")
	_restart_btn.pressed.connect(func() -> void: restart_requested.emit())
	_quit_btn = _button(_actions, "Выйти из игры")
	_quit_btn.pressed.connect(func() -> void: quit_requested.emit())


func _button(container: Container, caption: String) -> Button:
	var button := Button.new()
	button.text = caption
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.focus_mode = Control.FOCUS_ALL
	button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	button.clip_text = true
	var mission := container == _missions
	var color := FlightTheme.CREAM if mission else Color("adcad8")
	for state in ["normal", "hover", "pressed", "focus"]:
		var fill := color
		if state == "hover":
			fill = color.lightened(0.42)
		elif state == "pressed" or state == "focus":
			fill = FlightTheme.AMBER
		var key := FlightTheme.key(fill, state == "pressed")
		key.content_margin_left = 72 if mission else 22
		key.content_margin_right = 9 if mission else 22
		button.add_theme_stylebox_override(state, key)
	var highlight := ColorRect.new()
	highlight.mouse_filter = Control.MOUSE_FILTER_IGNORE
	highlight.material = _key_light
	button.add_child(highlight)
	highlight.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	highlight.offset_bottom = -7
	button.mouse_entered.connect(button.grab_focus)
	container.add_child(button)
	return button


func show_menu(has_active_level: bool) -> void:
	_restart_btn.visible = has_active_level
	visible = true
	if has_active_level:
		_restart_btn.call_deferred("grab_focus")
	elif _buttons.size() > 0:
		_buttons[0].call_deferred("grab_focus")
	else:
		_quit_btn.call_deferred("grab_focus")


## Enter and Space are already handled by Button.
func _process(_delta: float) -> void:
	if not visible:
		return
	if InputMap.has_action("menu_accept") and Input.is_action_just_pressed("menu_accept"):
		var focused := get_viewport().gui_get_focus_owner()
		if focused is Button and is_ancestor_of(focused):
			focused.emit_signal("pressed")


func _on_level_pressed(index: int) -> void:
	level_selected.emit(index)


func _build_layout(level_list: VBoxContainer) -> void:
	_key_light.shader = preload("res://resources/shaders/keycap.gdshader")
	_backdrop = MissionBackdrop.new()
	add_child(_backdrop)
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	move_child(_backdrop, 0)
	var title := FlightTheme.label("ORBITAL DYNAMICS", 66, Color("f36549"))
	title.add_theme_font_override("font", preload("res://assets/fonts/TitanOne-Regular.ttf"))
	title.add_theme_color_override("font_shadow_color", Color("9b4436"))
	title.add_theme_constant_override("shadow_offset_y", 5)
	title.add_theme_constant_override("shadow_offset_x", 0)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	add_child(title)
	title.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	title.offset_top = -160
	title.offset_bottom = -68
	level_list.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	level_list.offset_left = -446
	level_list.offset_right = 446
	level_list.offset_top = -27
	level_list.offset_bottom = 403
	level_list.add_theme_constant_override("separation", 13)
	var header := FlightTheme.label("ВЫБОР МИССИИ", 19, FlightTheme.CYAN)
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	level_list.add_child(header)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	level_list.add_child(scroll)
	_missions = GridContainer.new()
	_missions.columns = 2
	_missions.add_theme_constant_override("h_separation", 16)
	_missions.add_theme_constant_override("v_separation", 13)
	_missions.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_missions)
	_actions = HBoxContainer.new()
	_actions.custom_minimum_size.y = 70
	_actions.add_theme_constant_override("separation", 16)
	level_list.add_child(_actions)
	var hint := FlightTheme.label("Стрелки   ·   Выбор          Enter / A   ·   Старт          Esc / Back   ·   Меню", 21, FlightTheme.INK)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(hint)
	hint.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	hint.offset_top = 473
	hint.offset_bottom = 510
