extends Control

signal level_selected(index: int)
signal restart_requested
signal quit_requested

var _buttons: Array[Button] = []
var _restart_btn: Button
var _quit_btn: Button
var _layout_built: bool = false


func setup(level_names: Array[String]) -> void:
	theme = FlightTheme.get_theme()
	var container := %LevelList
	if not _layout_built and has_node("Background"):
		_build_layout(container)
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()
	_buttons.clear()

	for i in level_names.size():
		var btn := Button.new()
		btn.text = "%02d   /   %s" % [i + 1, level_names[i]]
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		btn.custom_minimum_size = Vector2(300, 64)
		btn.focus_mode = Control.FOCUS_ALL
		btn.pressed.connect(_on_level_pressed.bind(i))
		container.add_child(btn)
		_buttons.append(btn)

	_restart_btn = Button.new()
	_restart_btn.text = "Перезапустить полёт"
	_restart_btn.custom_minimum_size = Vector2(300, 64)
	_restart_btn.focus_mode = Control.FOCUS_ALL
	_restart_btn.pressed.connect(func() -> void: restart_requested.emit())
	container.add_child(_restart_btn)

	_quit_btn = Button.new()
	_quit_btn.text = "Выйти из игры"
	_quit_btn.custom_minimum_size = Vector2(300, 64)
	_quit_btn.focus_mode = Control.FOCUS_ALL
	_quit_btn.pressed.connect(func() -> void: quit_requested.emit())
	container.add_child(_quit_btn)


func show_menu(has_active_level: bool) -> void:
	_restart_btn.visible = has_active_level
	visible = true
	if has_active_level:
		_restart_btn.call_deferred("grab_focus")
	elif _buttons.size() > 0:
		_buttons[0].call_deferred("grab_focus")


## Pad A is not part of the built-in ui_accept, so a focused Button ignores
## it; this presses the button on the pad's behalf. Enter and Space are left
## to the Button itself — handling them here too fired it twice per press.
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
	_layout_built = true
	var backdrop := Control.new()
	backdrop.set_script(preload("res://scripts/mission_backdrop.gd"))
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(backdrop)
	move_child(backdrop, 0)
	$Background.visible = false
	var old_box := get_node_or_null("VBox")
	var copy := VBoxContainer.new()
	copy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	copy.anchor_left = 0.085
	copy.anchor_right = 0.53
	copy.anchor_top = 0.09
	copy.anchor_bottom = 0.34
	copy.add_theme_constant_override("separation", 10)
	add_child(copy)
	copy.add_child(FlightTheme.label("OD   /   ПРОГРАММА ОРБИТАЛЬНЫХ ПОЛЁТОВ", 17, FlightTheme.CYAN))
	var title := FlightTheme.label("ORBITAL
DYNAMICS", 78)
	title.add_theme_constant_override("line_spacing", -12)
	copy.add_child(title)
	var caption := VBoxContainer.new()
	caption.anchor_left = 0.085
	caption.anchor_right = 0.53
	caption.anchor_top = 0.8
	caption.anchor_bottom = 0.88
	add_child(caption)
	caption.add_child(FlightTheme.label("Каждый импульс меняет орбиту.", 26))
	caption.add_child(FlightTheme.label("Управляйте тягой. Берегите топливо. Достигните цели.", 18, FlightTheme.MUTED))

	var missions := VBoxContainer.new()
	missions.anchor_left = 0.585
	missions.anchor_right = 0.915
	missions.anchor_top = 0.15
	missions.anchor_bottom = 0.87
	missions.add_theme_constant_override("separation", 12)
	add_child(missions)
	missions.add_child(FlightTheme.label("НАВИГАЦИЯ   /   ВЫБОР МИССИИ", 17, FlightTheme.CYAN))
	missions.add_child(FlightTheme.label("Куда отправимся?", 38))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.follow_focus = true
	missions.add_child(scroll)
	level_list.reparent(scroll)
	level_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	level_list.add_theme_constant_override("separation", 8)
	if old_box:
		old_box.queue_free()
	var footer := FlightTheme.label("↑ ↓  Выбрать     /     Enter · A  Начать     /     Esc · Back  Меню", 17, FlightTheme.MUTED)
	footer.anchor_left = 0.085
	footer.anchor_right = 0.915
	footer.anchor_top = 1.0
	footer.anchor_bottom = 1.0
	footer.offset_top = -65
	footer.offset_bottom = -30
	add_child(footer)
