extends Node

const MainScene = preload("res://scenes/main.tscn")
const HudScene = preload("res://scenes/hud.tscn")
const ShipScene = preload("res://scenes/ship.tscn")
const DefaultLoadout = preload("res://resources/loadouts/default.tres")

func _ready() -> void:
	_test_warmup_releases_unparented_effects()
	await _test_hud_rebinding_and_empty_fuel_capacity()
	await _test_empty_level_list_returns_to_menu()
	print("All presentation lifecycle tests passed!")
	get_tree().quit()

func _test_warmup_releases_unparented_effects() -> void:
	var warmup := EffectWarmup.new()
	add_child(warmup)
	var pending_refs: Array[WeakRef] = []
	for effect in warmup._pending:
		pending_refs.append(weakref(effect))
	assert(not pending_refs.is_empty(), "Warmup should have pending effects before its first frame.")
	warmup.free()
	for ref in pending_refs:
		assert(ref.get_ref() == null, "Closing a scene during warmup must release unparented effects.")
	print("  PASS: interrupted warmup releases pending effects")

func _test_hud_rebinding_and_empty_fuel_capacity() -> void:
	var first := ShipScene.instantiate() as Ship
	first.loadout = DefaultLoadout
	add_child(first)
	var second := ShipScene.instantiate() as Ship
	second.loadout = DefaultLoadout
	add_child(second)
	var hud := HudScene.instantiate()
	add_child(hud)
	hud.setup(first)
	hud.setup(first)
	hud.setup(second)
	second.fuel_changed.emit(40.0, 100.0)
	first.fuel_changed.emit(90.0, 100.0)
	assert(hud.get_node("FuelBar").value == 40.0, "An old ship must not overwrite the new ship's HUD.")
	second.fuel_changed.emit(0.0, 0.0)
	assert(hud.get_node("FuelBar").value == 0.0, "A zero-capacity hull must display an empty tank.")
	assert(hud.get_node("FuelLabel").text.ends_with("000%"), "Zero fuel capacity must not produce NaN/INF.")
	print("  PASS: HUD reconnects safely and handles zero fuel capacity")
	hud.queue_free()
	first.queue_free()
	second.queue_free()
	await get_tree().process_frame

func _test_empty_level_list_returns_to_menu() -> void:
	var main := MainScene.instantiate()
	main.levels.clear()
	add_child(main)
	main._load_level(0)
	assert(main._current_level == null, "An empty level list must not instantiate a level.")
	assert(main._level_select.visible and not main._loading, "Empty configuration must remain in a usable menu.")
	get_tree().paused = false
	main.queue_free()
	await get_tree().process_frame
	print("  PASS: empty level list returns to menu")
