extends Node

## Menu and overlay input, driven by real input events pushed through the
## viewport — the path a key or a pad button takes in the game. Setting action
## state with Input.action_press() and calling the handlers by hand would skip
## exactly the part that used to break: one press reaching a handler twice.

const LevelSelectScript = preload("res://scripts/level_select.gd")
const MainScene = preload("res://scenes/main.tscn")


func _ready() -> void:
	await _test_gamepad_accept_selects_focused_level_once()
	await _test_cockpit_keys()
	await _test_pause_menu_action_opens_level_list()
	await _test_pause_survives_another_event_in_the_same_frame()
	await _test_loaded_level_freezes_while_intro_is_shown()
	await _test_one_accept_advances_the_intro_by_one_message()
	await _test_camera_toggle_survives_another_event_in_the_same_frame()
	await _test_resuming_after_a_crash_brings_the_crash_prompt_back()
	print("All level select input tests passed!")
	get_tree().quit()


func _test_gamepad_accept_selects_focused_level_once() -> void:
	var level_select := Control.new()
	level_select.set_script(LevelSelectScript)
	add_child(level_select)

	var level_list := VBoxContainer.new()
	level_list.name = "LevelList"
	level_select.add_child(level_list)
	level_list.owner = level_select
	level_list.unique_name_in_owner = true

	var selections: Array[int] = []
	level_select.level_selected.connect(func(index: int) -> void: selections.append(index))

	var level_names: Array[String] = ["Level 1"]
	level_select.setup(level_names)
	level_select.show_menu(false)
	await _frames(2)

	await _tap(_pad(JOY_BUTTON_A, true), _pad(JOY_BUTTON_A, false))

	assert(
		selections == [0],
		"One press of pad A should select the focused level exactly once, got %s." % [selections],
	)
	print("  PASS: gamepad accept selects focused level once")

	level_select.queue_free()
	await get_tree().process_frame


func _test_cockpit_keys() -> void:
	var main := await _spawn_main()
	var menu = main._level_select
	var keys: Array[Button] = menu._buttons
	assert(keys.size() == main.levels.size())
	assert(keys[0].has_focus() and menu._backdrop.is_visible_in_tree())
	for button in keys:
		var font := button.get_theme_font("font")
		var text_width := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1,
				button.get_theme_font_size("font_size")).x
		var padding := button.get_theme_stylebox("normal").get_minimum_size().x
		assert(text_width + padding <= button.size.x, "Mission name is clipped: " + button.text)
	await _tap(_key(KEY_RIGHT, true), _key(KEY_RIGHT, false))
	assert(keys[1].has_focus(), "Right enters the other column.")
	await _tap(_key(KEY_DOWN, true), _key(KEY_DOWN, false))
	assert(keys[3].has_focus(), "Down keeps the selected column.")
	await _tap(_key(KEY_ENTER, true), _key(KEY_ENTER, false))
	assert(main._level_index == 3 and not menu._backdrop.is_visible_in_tree())
	print("  PASS: cockpit keys fit and launch their mission from either column")
	await _free_main(main)


func _test_pause_menu_action_opens_level_list() -> void:
	var main := await _spawn_main()

	main._hide_menu()
	assert(not main._level_select.visible, "Level list should be hidden before pressing pause_menu.")

	await _tap(_pad(JOY_BUTTON_BACK, true), _pad(JOY_BUTTON_BACK, false))

	assert(main._level_select.visible, "Gamepad pause_menu should open the level list.")
	print("  PASS: gamepad pause opens level list")

	await _free_main(main)


## A trigger held at part travel reports a new value almost every frame. Such
## an event landing right behind the pause press must not be read as a second
## press that closes the menu again.
func _test_pause_survives_another_event_in_the_same_frame() -> void:
	var main := await _spawn_main()
	await _start_level(main, 0)

	_send(_key(KEY_ESCAPE, true))
	_send(_axis_noise())
	await _frames(2)

	assert(main._level_select.visible, "Pause should stay open when another event follows it in the same frame.")
	assert(get_tree().paused, "The level should be paused behind the menu.")
	print("  PASS: pause survives another event in the same frame")

	_send(_key(KEY_ESCAPE, false))
	await _free_main(main)


func _test_loaded_level_freezes_while_intro_is_shown() -> void:
	var main := await _spawn_main()

	main._on_level_selected(0)
	while main._loading:
		await get_tree().process_frame

	assert(main._current_level != null, "Level 0 should load.")
	assert(main._intro_overlay.visible, "Level 0 has an intro message, so the intro overlay should be shown.")
	assert(get_tree().paused, "The tree should be paused while the intro overlay is shown.")
	assert(
		not main._current_level.can_process(),
		"The loaded level must pause with the tree; it must not inherit Main's PROCESS_MODE_ALWAYS.",
	)
	print("  PASS: loaded level freezes while intro is shown")

	await _free_main(main)


func _test_one_accept_advances_the_intro_by_one_message() -> void:
	var main := await _spawn_main()

	var briefing_index := -1
	for i in main.levels.size():
		var probe := main.levels[i].instantiate() as Level
		if probe.get_intro_messages().size() >= 3:
			briefing_index = i
		probe.free()
		if briefing_index >= 0:
			break
	assert(briefing_index >= 0, "The test needs a level whose intro runs to three messages.")

	main._on_level_selected(briefing_index)
	while main._loading:
		await get_tree().process_frame
	await _frames(2)
	assert(main._intro_message_index == 0, "The intro should open on its first message.")

	await _tap(_key(KEY_ENTER, true), _key(KEY_ENTER, false))
	assert(
		main._intro_message_index == 1 and main._intro_overlay.visible,
		"One Enter should show the second message, not skip past it (index %d)." % main._intro_message_index,
	)

	await _tap(_pad(JOY_BUTTON_A, true), _pad(JOY_BUTTON_A, false))
	assert(
		main._intro_message_index == 2 and main._intro_overlay.visible,
		"One press of pad A should show the third message (index %d)." % main._intro_message_index,
	)
	print("  PASS: one accept advances the intro by one message")

	await _free_main(main)


func _test_camera_toggle_survives_another_event_in_the_same_frame() -> void:
	var main := await _spawn_main()
	await _start_level(main, 0)

	var before: Camera3D = main._camera_rig.get_camera()
	_send(_key(KEY_C, true))
	_send(_axis_noise())
	await _frames(2)

	assert(
		main._camera_rig.get_camera() != before,
		"One camera press should switch the view once, not there and back.",
	)
	print("  PASS: camera toggle survives another event in the same frame")

	_send(_key(KEY_C, false))
	await _free_main(main)


## Opening the pause menu cancels the delayed crash prompt. Closing it again
## over a wreck has to show the prompt, or nothing on screen says what to do.
func _test_resuming_after_a_crash_brings_the_crash_prompt_back() -> void:
	var main := await _spawn_main()
	await _start_level(main, 0)

	var ship: Ship = main._current_level.get_ship()
	ship.crash_at(ship.global_position)
	await _frames(2)
	assert(not main._crash_overlay.visible, "The crash prompt waits out its delay first.")

	await _tap(_key(KEY_ESCAPE, true), _key(KEY_ESCAPE, false))
	assert(main._level_select.visible, "Esc should open the pause menu during the crash delay.")

	await _tap(_key(KEY_ESCAPE, true), _key(KEY_ESCAPE, false))
	assert(not main._level_select.visible, "Esc should close the pause menu again.")
	assert(main._crash_overlay.visible, "Resuming over a wrecked ship should show the crash prompt.")
	assert(get_tree().paused, "The crash prompt keeps the level paused.")
	print("  PASS: resuming after a crash brings the crash prompt back")

	await _free_main(main)


func _spawn_main() -> Node:
	var main := MainScene.instantiate()
	add_child(main)
	await get_tree().process_frame
	return main


## Loads a level and clicks through its intro, leaving the ship in flight.
func _start_level(main: Node, index: int) -> void:
	main._on_level_selected(index)
	while main._loading:
		await get_tree().process_frame
	while main._intro_overlay.visible:
		main._advance_intro()
	await _frames(2)


func _free_main(main: Node) -> void:
	get_tree().paused = false
	main.queue_free()
	await get_tree().process_frame
	CelestialSim.clear()
	FloatingGravity.clear()
	AsteroidCollisions.clear()


func _frames(count: int) -> void:
	for i in count:
		await get_tree().process_frame


## Hands the event to the engine the way the OS would, and delivers it now
## rather than at the start of the next frame.
func _send(event: InputEvent) -> void:
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _tap(press: InputEvent, release: InputEvent) -> void:
	_send(press)
	await _frames(2)
	_send(release)
	await _frames(2)


func _key(code: Key, pressed: bool) -> InputEventKey:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = pressed
	return event


func _pad(button: JoyButton, pressed: bool) -> InputEventJoypadButton:
	var event := InputEventJoypadButton.new()
	event.button_index = button
	event.pressed = pressed
	return event


## Below every action's deadzone: it presses nothing, it is only an event.
func _axis_noise() -> InputEventJoypadMotion:
	var event := InputEventJoypadMotion.new()
	event.axis = JOY_AXIS_LEFT_X
	event.axis_value = 0.03
	return event
