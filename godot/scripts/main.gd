extends Node3D

@export var levels: Array[PackedScene] = []
## Menu button labels, parallel to levels. Missing/empty entries fall back
## to "Level N".
@export var level_names: Array[String] = []

const CRASH_OVERLAY_DELAY_SECONDS: float = 2.0
const DEFAULT_INTRO_CONTINUE_TEXT: String = "Продолжить"

var _current_level: Level
var _level_index: int = 0
var _loading: bool = false
var _crash_sequence: int = 0
var _intro_sequence: int = 0
var _intro_messages: PackedStringArray = []
var _intro_message_index: int = 0
var _intro_overlay: Control
var _intro_message_label: Label
var _intro_continue_btn: Button
var _crash_overlay: Control
var _crash_score_label: Label
var _crash_restart_btn: Button
var _crash_menu_btn: Button
var _completion_overlay: Control
var _completion_next_btn: Button
var _completion_menu_btn: Button
var _current_station: Station

@onready var _camera_rig: CameraRig = $CameraRig
@onready var _hud: Control = $CanvasLayer/HUD
@onready var _level_select: Control = $MenuLayer/LevelSelect
@onready var _modifier_screen: ShipModifierScreen = $MenuLayer/ShipModifierScreen


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Compatibility lights the clay directly in sRGB and clips the cream highlights sooner.
	if RenderingServer.get_current_rendering_method() == "gl_compatibility":
		$DirectionalLight3D.light_energy = 0.60
		$FillLight.light_energy = 0.25
		$WorldEnvironment.environment.ambient_light_energy = 0.33
	var names: Array[String] = []
	for i in levels.size():
		if i < level_names.size() and not level_names[i].strip_edges().is_empty():
			names.append(level_names[i])
		else:
			names.append("Level %d" % (i + 1))
	_level_select.setup(names)
	_level_select.level_selected.connect(_on_level_selected)
	_level_select.restart_requested.connect(_on_restart_requested)
	_level_select.quit_requested.connect(_on_quit_requested)
	_setup_intro_overlay()
	_setup_crash_overlay()
	_setup_completion_overlay()
	_modifier_screen.closed.connect(_on_modifier_closed)
	_modifier_screen.apply_loadout_change.connect(_on_apply_loadout_change)
	_show_menu()
	# Pre-compile effect shaders behind the menu; frees itself when done.
	add_child(EffectWarmup.new())


func _show_menu() -> void:
	_cancel_intro_sequence()
	_cancel_crash_sequence()
	_hide_intro_overlay()
	_hide_crash_overlay()
	_hide_completion_overlay()
	_level_select.show_menu(_current_level != null)
	_hud.visible = false
	get_tree().paused = true


func _hide_menu() -> void:
	_cancel_intro_sequence()
	_cancel_crash_sequence()
	_level_select.visible = false
	_hide_intro_overlay()
	_hide_crash_overlay()
	_hide_completion_overlay()
	_hud.visible = true
	get_tree().paused = false


func _on_level_selected(index: int) -> void:
	_hide_menu()
	_load_level(index)


func _on_restart_requested() -> void:
	_hide_menu()
	_load_level(_level_index)


func _on_quit_requested() -> void:
	get_tree().quit()


func _load_level(index: int) -> void:
	if levels.is_empty():
		push_warning("No levels configured.")
		_show_menu()
		return
	if _loading:
		return
	_cancel_intro_sequence()
	_cancel_crash_sequence()
	_hide_intro_overlay()
	_hide_crash_overlay()
	_hide_completion_overlay()
	_close_modifier_screen()
	_clear_station_state()
	_loading = true

	if _current_level:
		_current_level.queue_free()
		await _current_level.tree_exited

	_level_index = clampi(index, 0, levels.size() - 1)
	var scene_instance := levels[_level_index].instantiate()
	_current_level = scene_instance as Level
	if not _current_level:
		push_error("Failed to load level %d" % index)
		scene_instance.free()
		_loading = false
		_show_menu()
		return
	# Main is PROCESS_MODE_ALWAYS so menus keep reading input while the tree
	# is paused; the level must not inherit that or pause won't freeze it.
	_current_level.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(_current_level)

	_current_level.level_completed.connect(_on_level_completed)
	_current_level.ship_crashed.connect(_on_ship_crashed)
	_current_level.stranded_changed.connect(_on_stranded_changed)

	var ship := _current_level.get_ship()
	if ship:
		_camera_rig.set_target(ship)
		_hud.setup(ship, _camera_rig.get_camera(), _current_level.get_target(), _current_level)

	for station in _current_level.get_stations():
		station.ship_entered_range.connect(_on_ship_entered_station.bind(station))
		station.ship_exited_range.connect(_on_ship_exited_station.bind(station))

	_loading = false
	_show_intro_overlay(_current_level)


func _on_level_completed() -> void:
	if (
		_loading
		or (_intro_overlay and _intro_overlay.visible)
		or (_completion_overlay and _completion_overlay.visible)
	):
		return
	_cancel_intro_sequence()
	_cancel_crash_sequence()
	_show_completion_overlay()


func _on_ship_crashed(crash_position: Vector3) -> void:
	if (
		_loading
		or (_intro_overlay and _intro_overlay.visible)
		or (_crash_overlay and _crash_overlay.visible)
		or (_completion_overlay and _completion_overlay.visible)
	):
		return
	var crashed_level := _current_level
	_crash_sequence += 1
	var crash_sequence := _crash_sequence
	if _current_level:
		_current_level.spawn_crash_explosion(crash_position)

	_hud.visible = false
	await get_tree().create_timer(CRASH_OVERLAY_DELAY_SECONDS, true).timeout
	if crash_sequence != _crash_sequence or _loading:
		return
	if _current_level != crashed_level:
		return
	_show_crash_overlay()


## The level decided the ship can no longer reach its target. Nothing is
## forced — the keys the prompt names work anyway; it just makes sure a
## stranded player knows they are there.
func _on_stranded_changed(stranded: bool) -> void:
	if not _hud:
		return
	if stranded:
		_hud.show_stranded_prompt()
	else:
		_hud.hide_stranded_prompt()


## Pad A is not part of the built-in ui_accept, so a focused Button ignores
## it; this presses the button on the pad's behalf. Enter and Space are left
## to the Button, which handles ui_accept itself — pressing it from here as
## well fired every button twice, once on the key press and once on the
## release, and a single Enter skipped a whole intro message.
func _process(_delta: float) -> void:
	if not _is_action_just_pressed("menu_accept"):
		return
	var focused := get_viewport().gui_get_focus_owner()
	if (
		_intro_overlay
		and _intro_overlay.visible
		and _intro_continue_btn.visible
		and focused == _intro_continue_btn
	):
		focused.emit_signal("pressed")
	elif _crash_overlay and _crash_overlay.visible and (focused == _crash_restart_btn or focused == _crash_menu_btn):
		focused.emit_signal("pressed")
	elif (
		_completion_overlay
		and _completion_overlay.visible
		and (focused == _completion_next_btn or focused == _completion_menu_btn)
	):
		focused.emit_signal("pressed")


func _is_action_just_pressed(action_name: StringName) -> bool:
	return InputMap.has_action(action_name) and Input.is_action_just_pressed(action_name)


## Every check asks the event itself what it is. Input.is_action_just_pressed()
## stays true for the whole frame, so a second event arriving in that frame —
## stick noise, a trigger still travelling — would run the same branch again:
## the pause menu opening and closing in one go, the camera toggling back.
func _unhandled_input(event: InputEvent) -> void:
	if _modifier_screen and _modifier_screen.is_open():
		return

	if _intro_overlay and _intro_overlay.visible:
		if _is_menu_cancel(event):
			_show_menu()
			get_viewport().set_input_as_handled()
		return

	if _crash_overlay and _crash_overlay.visible:
		if _is_pressed(event, "restart"):
			_on_crash_restart_requested()
			get_viewport().set_input_as_handled()
		elif _is_menu_cancel(event):
			_on_crash_menu_requested()
			get_viewport().set_input_as_handled()
		return

	if _completion_overlay and _completion_overlay.visible:
		if _is_menu_cancel(event):
			_on_completion_menu_requested()
			get_viewport().set_input_as_handled()
		return

	if _is_pressed(event, "station_dock") and _current_station and not _level_select.visible:
		_open_modifier_screen()
		get_viewport().set_input_as_handled()
		return

	if _is_pressed(event, "camera_toggle") and _current_level and not _level_select.visible:
		_camera_rig.toggle_camera()
		_hud.set_camera(_camera_rig.get_camera())
		get_viewport().set_input_as_handled()
		return

	if _is_pressed(event, "restart"):
		if _level_select.visible:
			return
		_load_level(_level_index)
		get_viewport().set_input_as_handled()
		return

	if _level_select.visible:
		if _is_menu_cancel(event) or _is_pause_menu(event):
			if _current_level:
				_resume_level()
				get_viewport().set_input_as_handled()
	elif _is_pause_menu(event):
		_show_menu()
		get_viewport().set_input_as_handled()


## Closes the pause menu and hands the level back to the player.
func _resume_level() -> void:
	_hide_menu()
	# Opening the menu cancels the delayed crash prompt. If the ship was
	# already wrecked, resuming must bring the prompt back — otherwise the
	# player is left looking at a dead ship with nothing telling them what to do.
	var ship := _current_level.get_ship() if _current_level else null
	if ship and ship.is_crashed():
		_show_crash_overlay()


func _is_menu_cancel(event: InputEvent) -> bool:
	return _is_pressed(event, "ui_cancel") or _is_pressed(event, "menu_cancel")


func _is_pause_menu(event: InputEvent) -> bool:
	return _is_pressed(event, "ui_cancel") or _is_pressed(event, "pause_menu")


func _is_pressed(event: InputEvent, action_name: StringName) -> bool:
	return InputMap.has_action(action_name) and event.is_action_pressed(action_name)


func _prompt(overlay: Control, dimensions: Vector2) -> VBoxContainer:
	var background := ColorRect.new()
	background.name = "Background"
	background.color = Color(FlightTheme.INK, 0.62)
	background.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(background)

	var frame := PanelContainer.new()
	frame.set_anchors_preset(Control.PRESET_CENTER)
	frame.grow_horizontal = Control.GROW_DIRECTION_BOTH
	frame.grow_vertical = Control.GROW_DIRECTION_BOTH
	frame.offset_left = -dimensions.x * 0.5
	frame.offset_right = dimensions.x * 0.5
	frame.offset_top = -dimensions.y * 0.5
	frame.offset_bottom = dimensions.y * 0.5
	var rim := FlightTheme.panel(FlightTheme.PANEL, FlightTheme.CREAM, 42)
	rim.set_border_width_all(9)
	rim.content_margin_top = 42
	rim.content_margin_bottom = 42
	rim.content_margin_left = 48
	rim.content_margin_right = 48
	frame.add_theme_stylebox_override("panel", rim)
	overlay.add_child(frame)
	var contents := VBoxContainer.new()
	contents.name = "Prompt"
	contents.add_theme_constant_override("separation", 20)
	frame.add_child(contents)
	return contents


func _setup_intro_overlay() -> void:
	_intro_overlay = Control.new()
	_intro_overlay.name = "LevelIntroOverlay"
	_intro_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_intro_overlay.visible = false
	_intro_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_intro_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_intro_overlay.theme = FlightTheme.get_theme()
	$MenuLayer.add_child(_intro_overlay)

	var panel := _prompt(_intro_overlay, Vector2(882, 346))

	_intro_message_label = Label.new()
	_intro_message_label.name = "Message"
	_intro_message_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_intro_message_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_intro_message_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_intro_message_label.add_theme_font_size_override("font_size", 28)
	_intro_message_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	panel.add_child(_intro_message_label)

	var button_row := HBoxContainer.new()
	button_row.alignment = BoxContainer.ALIGNMENT_CENTER
	panel.add_child(button_row)

	_intro_continue_btn = Button.new()
	_intro_continue_btn.text = DEFAULT_INTRO_CONTINUE_TEXT
	_intro_continue_btn.custom_minimum_size = Vector2(260.0, 50.0)
	_intro_continue_btn.focus_mode = Control.FOCUS_ALL
	_intro_continue_btn.pressed.connect(_on_intro_continue_requested)
	button_row.add_child(_intro_continue_btn)


func _setup_crash_overlay() -> void:
	_crash_overlay = Control.new()
	_crash_overlay.name = "CrashOverlay"
	_crash_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_crash_overlay.visible = false
	_crash_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_crash_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_crash_overlay.theme = FlightTheme.get_theme()
	$MenuLayer.add_child(_crash_overlay)

	var panel := _prompt(_crash_overlay, Vector2(612, 390))

	var title := Label.new()
	title.text = "Вы разбились"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	panel.add_child(title)

	_crash_score_label = Label.new()
	_crash_score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_crash_score_label.add_theme_font_size_override("font_size", 30)
	_crash_score_label.add_theme_color_override("font_color", Color(1.0, 0.85, 0.3, 1.0))
	_crash_score_label.visible = false
	panel.add_child(_crash_score_label)

	var subtitle := Label.new()
	subtitle.text = "Перезапустить уровень или выйти в главное меню?"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle.add_theme_font_size_override("font_size", 20)
	panel.add_child(subtitle)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	panel.add_child(buttons)

	_crash_restart_btn = Button.new()
	_crash_restart_btn.text = "Перезапустить уровень"
	_crash_restart_btn.custom_minimum_size = Vector2(320.0, 50.0)
	_crash_restart_btn.focus_mode = Control.FOCUS_ALL
	_crash_restart_btn.pressed.connect(_on_crash_restart_requested)
	buttons.add_child(_crash_restart_btn)

	_crash_menu_btn = Button.new()
	_crash_menu_btn.text = "В главное меню"
	_crash_menu_btn.custom_minimum_size = Vector2(320.0, 50.0)
	_crash_menu_btn.focus_mode = Control.FOCUS_ALL
	_crash_menu_btn.pressed.connect(_on_crash_menu_requested)
	buttons.add_child(_crash_menu_btn)


func _setup_completion_overlay() -> void:
	_completion_overlay = Control.new()
	_completion_overlay.name = "LevelCompleteOverlay"
	_completion_overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	_completion_overlay.visible = false
	_completion_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_completion_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_completion_overlay.theme = FlightTheme.get_theme()
	$MenuLayer.add_child(_completion_overlay)

	var panel := _prompt(_completion_overlay, Vector2(610, 314))

	var title := Label.new()
	title.text = "Миссия выполнена"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	panel.add_child(title)

	var buttons := VBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	panel.add_child(buttons)

	_completion_next_btn = Button.new()
	_completion_next_btn.text = "Следующий уровень"
	_completion_next_btn.custom_minimum_size = Vector2(320.0, 50.0)
	_completion_next_btn.focus_mode = Control.FOCUS_ALL
	_completion_next_btn.pressed.connect(_on_completion_next_requested)
	buttons.add_child(_completion_next_btn)

	_completion_menu_btn = Button.new()
	_completion_menu_btn.text = "В меню"
	_completion_menu_btn.custom_minimum_size = Vector2(320.0, 50.0)
	_completion_menu_btn.focus_mode = Control.FOCUS_ALL
	_completion_menu_btn.pressed.connect(_on_completion_menu_requested)
	buttons.add_child(_completion_menu_btn)


func _show_crash_overlay() -> void:
	_level_select.visible = false
	_cancel_intro_sequence()
	_hide_intro_overlay()
	_hide_completion_overlay()
	_hud.visible = false
	var tracker: ScoreTracker = _current_level.get_score_tracker() if _current_level else null
	if tracker:
		_crash_score_label.text = "Набрано очков: %d" % tracker.get_score()
	_crash_score_label.visible = tracker != null
	_crash_overlay.visible = true
	_crash_restart_btn.call_deferred("grab_focus")
	get_tree().paused = true


func _hide_crash_overlay() -> void:
	if _crash_overlay:
		_crash_overlay.visible = false


func _show_intro_overlay(level: Level) -> void:
	var messages := level.get_intro_messages() if level else PackedStringArray()
	if messages.is_empty():
		_hide_intro_overlay()
		return

	_level_select.visible = false
	_hide_crash_overlay()
	_hide_completion_overlay()
	_intro_messages = messages
	_intro_message_index = 0
	_intro_overlay.visible = true
	get_tree().paused = true
	_show_intro_message(level)


func _show_intro_message(level: Level) -> void:
	_intro_sequence += 1
	var intro_sequence := _intro_sequence
	var timeout := maxf(level.intro_timeout_seconds, 0.0)
	var show_button := level.intro_show_continue_button or is_zero_approx(timeout)
	var button_text := level.intro_continue_button_text.strip_edges()
	if button_text.is_empty():
		button_text = DEFAULT_INTRO_CONTINUE_TEXT

	_intro_message_label.text = _intro_messages[_intro_message_index]
	_intro_continue_btn.text = button_text
	_intro_continue_btn.visible = show_button
	_intro_continue_btn.disabled = not show_button
	if show_button:
		_intro_continue_btn.call_deferred("grab_focus")

	if timeout > 0.0:
		await get_tree().create_timer(timeout, true).timeout
		if intro_sequence != _intro_sequence:
			return
		if _current_level != level or not _intro_overlay.visible:
			return
		_advance_intro()


func _hide_intro_overlay() -> void:
	if _intro_overlay:
		_intro_overlay.visible = false


func _show_completion_overlay() -> void:
	_level_select.visible = false
	_cancel_intro_sequence()
	_hide_intro_overlay()
	_hide_crash_overlay()
	_hud.visible = false
	_completion_next_btn.disabled = _level_index + 1 >= levels.size()
	_completion_overlay.visible = true
	if _completion_next_btn.disabled:
		_completion_menu_btn.call_deferred("grab_focus")
	else:
		_completion_next_btn.call_deferred("grab_focus")
	get_tree().paused = true


func _hide_completion_overlay() -> void:
	if _completion_overlay:
		_completion_overlay.visible = false


func _cancel_intro_sequence() -> void:
	_intro_sequence += 1


func _cancel_crash_sequence() -> void:
	_crash_sequence += 1


func _on_intro_continue_requested() -> void:
	if _loading or not _intro_overlay or not _intro_overlay.visible:
		return
	_advance_intro()


func _advance_intro() -> void:
	_intro_message_index += 1
	if _intro_message_index < _intro_messages.size() and _current_level:
		_show_intro_message(_current_level)
		return
	_cancel_intro_sequence()
	_hide_intro_overlay()
	_hud.visible = true
	get_tree().paused = false


func _on_crash_restart_requested() -> void:
	if _loading:
		return
	_cancel_intro_sequence()
	_cancel_crash_sequence()
	_hide_intro_overlay()
	_hide_crash_overlay()
	_hud.visible = true
	get_tree().paused = false
	_load_level(_level_index)


func _on_completion_next_requested() -> void:
	if _loading:
		return
	if _level_index + 1 >= levels.size():
		return
	_cancel_intro_sequence()
	_hide_intro_overlay()
	_hide_completion_overlay()
	_hud.visible = true
	get_tree().paused = false
	_load_level(_level_index + 1)


func _on_completion_menu_requested() -> void:
	if _loading:
		return
	_return_to_main_menu()


func _on_crash_menu_requested() -> void:
	if _loading:
		return
	_cancel_intro_sequence()
	_cancel_crash_sequence()
	_return_to_main_menu()


func _return_to_main_menu() -> void:
	_loading = true
	_cancel_intro_sequence()
	_hide_intro_overlay()
	_hide_crash_overlay()
	_hide_completion_overlay()
	_close_modifier_screen()
	_clear_station_state()
	_hud.visible = false
	get_tree().paused = false

	var level_to_free := _current_level
	_current_level = null
	if level_to_free:
		level_to_free.queue_free()
		await level_to_free.tree_exited

	_camera_rig.set_target(null)
	CelestialSim.clear()
	FloatingGravity.clear()
	AsteroidCollisions.clear()
	_loading = false
	_show_menu()


func _on_ship_entered_station(_ship: Ship, station: Station) -> void:
	if _modifier_screen.is_open():
		return
	_current_station = station
	_hud.show_dock_prompt(station.get_display_name())


func _on_ship_exited_station(_ship: Ship, station: Station) -> void:
	if station != _current_station:
		return
	if _modifier_screen.is_open():
		return
	_current_station = null
	_hud.hide_dock_prompt()


func _open_modifier_screen() -> void:
	if not _current_level or not _current_station:
		return
	var ship := _current_level.get_ship()
	if not ship:
		return
	_hud.hide_dock_prompt()
	_modifier_screen.open(_current_station, ship)


func _close_modifier_screen() -> void:
	if _modifier_screen and _modifier_screen.is_open():
		_modifier_screen.close()


func _on_modifier_closed() -> void:
	if _current_station:
		_hud.show_dock_prompt(_current_station.get_display_name())


func _on_apply_loadout_change(binding: int, new_profile: ModuleProfile) -> void:
	if not _current_level:
		return
	var ship := _current_level.get_ship()
	if ship:
		ship.apply_loadout_change(binding, new_profile)


func _clear_station_state() -> void:
	_current_station = null
	if _hud:
		_hud.hide_dock_prompt()
