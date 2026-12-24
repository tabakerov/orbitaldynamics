extends Node

## The ship flies on three engines: the left trigger drives the left one, the
## right trigger the right one, and the matching bumper flips that side's
## thrust. The stern engine is the marching one — the right stick pushed
## forward is its throttle, and it has no reverse. Travel, squared, is the
## thrust the pilot asks for; the engine reaches it with a spool delay. The
## nose mount keeps the hold-the-button activation.

const ShipScene = preload("res://scenes/ship.tscn")
const HudScene = preload("res://scenes/hud.tscn")
const DefaultLoadout = preload("res://resources/loadouts/default.tres")
const RectangularHull = preload("res://resources/hulls/rectangular.tres")
const StandardEngine = preload("res://resources/engines/engine_standard.tres")
const RocketWeapon = preload("res://resources/weapons/weapon_rockets.tres")
const BasicTank = preload("res://resources/fuel_tanks/tank_basic.tres")


func _ready() -> void:
	_test_each_trigger_drives_only_its_own_engine()
	_test_engine_thrust_lags_behind_the_trigger()
	_test_small_throttle_changes_lag_as_much_as_big_ones()
	_test_trigger_travel_is_squared()
	_test_bumper_reverses_only_its_own_engine()
	_test_right_stick_drives_the_main_engine()
	_test_front_mount_module_runs_off_its_button()
	_test_an_engine_without_a_throttle_runs_off_its_mount_button()
	_test_gear_on_a_side_mount_runs_off_that_sides_throttle()
	_test_throttle_gauges_mirror_the_engines()
	print("All ship control tests passed!")
	get_tree().quit()


func _test_each_trigger_drives_only_its_own_engine() -> void:
	var ship := _spawn_ship(DefaultLoadout)

	_press("thrust_left")
	ship._update_module_inputs()

	var left := ship._modules[MountSlot.Binding.LEFT] as EngineModule
	var right := ship._modules[MountSlot.Binding.RIGHT] as EngineModule
	var rear := ship._modules[MountSlot.Binding.REAR] as EngineModule
	assert(left.active and is_equal_approx(left.throttle, 1.0), "Left trigger should run the left engine.")
	assert(not right.active, "Left trigger must not touch the right engine.")
	assert(not rear.active, "A side trigger must not touch the marching engine.")

	_release("thrust_left")
	_press("thrust_right")
	ship._update_module_inputs()

	assert(right.active and is_equal_approx(right.throttle, 1.0), "Right trigger should run the right engine.")
	assert(is_zero_approx(left.throttle), "Right trigger must not touch the left engine.")
	print("  PASS: each trigger drives only its own engine")

	_release("thrust_right")
	ship.queue_free()


func _test_engine_thrust_lags_behind_the_trigger() -> void:
	var ship := _spawn_ship(DefaultLoadout)
	var left := ship._modules[MountSlot.Binding.LEFT] as EngineModule
	var delta := 1.0 / 60.0

	_press("thrust_left")
	ship._update_module_inputs()
	assert(is_equal_approx(left.throttle, 1.0), "The trigger commands full thrust at once.")
	assert(is_zero_approx(left.intensity), "The engine must not jump to it in the same frame.")

	for i in 6:
		left.physics_tick(delta)
	var gained_in_a_tenth := left.intensity
	assert(
		gained_in_a_tenth > 0.0 and gained_in_a_tenth < 1.0,
		"A tenth of a second in, the engine should be spooling up, got %f" % gained_in_a_tenth,
	)

	for i in 300:
		left.physics_tick(delta)
	assert(is_equal_approx(left.intensity, 1.0), "Held long enough, the engine reaches the commanded thrust.")

	# Letting go leaves a fading tail of thrust rather than an instant cut.
	_release("thrust_left")
	ship._update_module_inputs()
	left.physics_tick(delta)
	assert(
		left.intensity > 0.0 and left.intensity < 1.0,
		"Releasing the trigger should start a spool-down, not a cut, got %f" % left.intensity,
	)
	assert(left.active, "The engine stays active while it spools down — that thrust is still real.")

	# Coming down is much the quicker half: an engine only has to stop burning
	# to lose thrust, and a burn that ended as slowly as it began would
	# overshoot every manoeuvre.
	for i in 5:
		left.physics_tick(delta)
	var shed_in_a_tenth := 1.0 - left.intensity
	assert(
		shed_in_a_tenth > gained_in_a_tenth * 2.0,
		"The same tenth of a second should shed far more thrust than it builds, got %f down vs %f up"
			% [shed_in_a_tenth, gained_in_a_tenth],
	)

	for i in 300:
		left.physics_tick(delta)
	ship._update_module_inputs()
	assert(is_zero_approx(left.intensity), "The engine should settle at idle.")
	assert(not left.active, "A spooled-down engine with the trigger up is off.")
	print("  PASS: engine thrust lags behind the trigger")

	ship.queue_free()


## The lag is a time constant, not a fixed rate: asking for a little thrust
## has to take just as long as asking for a lot, or fine corrections would
## land instantly and the inertia would only exist at high power.
func _test_small_throttle_changes_lag_as_much_as_big_ones() -> void:
	var ship := _spawn_ship(DefaultLoadout)
	var left := ship._modules[MountSlot.Binding.LEFT] as EngineModule
	var delta := 1.0 / 60.0

	_press("thrust_left", 0.4)  # squared: a 0.16 command
	ship._update_module_inputs()
	for i in 12:
		left.physics_tick(delta)
	var small_progress := left.intensity / left.throttle

	_release("thrust_left")
	_spool_up(ship)
	_press("thrust_left", 1.0)
	ship._update_module_inputs()
	left.intensity = 0.0
	for i in 12:
		left.physics_tick(delta)
	var large_progress := left.intensity / left.throttle

	assert(
		small_progress < 0.6,
		"A fifth of a second should not get a small command most of the way there, got %f"
			% small_progress,
	)
	assert(
		is_equal_approx(small_progress, large_progress),
		"Both commands should be the same fraction of the way there, got %f vs %f"
			% [small_progress, large_progress],
	)
	print("  PASS: small throttle changes lag as much as big ones")

	_release("thrust_left")
	ship.queue_free()


func _test_trigger_travel_is_squared() -> void:
	var ship := _spawn_ship(DefaultLoadout)
	var left := ship._modules[MountSlot.Binding.LEFT] as EngineModule

	_press("thrust_left", 0.5)
	ship._update_module_inputs()
	_spool_up(ship)
	assert(
		is_equal_approx(left.get_thrust_vector().length(), 25.0),
		"Half-pulled trigger should give a quarter of the standard engine's 100 thrust, got %f"
			% left.get_thrust_vector().length(),
	)

	_press("thrust_left", 1.0)
	ship._update_module_inputs()
	_spool_up(ship)
	assert(
		is_equal_approx(left.get_thrust_vector().length(), 100.0),
		"A trigger pulled all the way should still give full thrust, got %f"
			% left.get_thrust_vector().length(),
	)
	print("  PASS: trigger travel is squared")

	_release("thrust_left")
	ship.queue_free()


func _test_bumper_reverses_only_its_own_engine() -> void:
	var ship := _spawn_ship(DefaultLoadout)

	_press("thrust_left")
	_press("thrust_right")
	_press("reverse_left")
	ship._update_module_inputs()
	_spool_up(ship)

	var left := ship._modules[MountSlot.Binding.LEFT] as EngineModule
	var right := ship._modules[MountSlot.Binding.RIGHT] as EngineModule
	assert(left.reversed, "Left bumper should put the left engine in reverse.")
	assert(not right.reversed, "Left bumper must not reverse the right engine.")
	# Nozzles point aft (+Z), so forward thrust is -Z and reverse thrust is +Z.
	assert(left.get_thrust_vector().z > 0.0, "Reversed engine should push the ship backwards.")
	assert(right.get_thrust_vector().z < 0.0, "The other engine should still push forwards.")

	left._process(0.0)
	right._process(0.0)
	assert(
		left._exhaust.position.z < 0.0,
		"The reversed engine's flame should move to the far side of the nozzle.",
	)
	assert(right._exhaust.position.z > 0.0, "The forward engine's flame should stay aft.")
	print("  PASS: bumper reverses only its own engine")

	_release("thrust_left")
	_release("thrust_right")
	_release("reverse_left")
	ship.queue_free()


## The stern engine is the one that just pushes: the right stick meters it the
## same way the triggers meter the sides, but no bumper can turn it around.
func _test_right_stick_drives_the_main_engine() -> void:
	var ship := _spawn_ship(DefaultLoadout)
	var rear := ship._modules[MountSlot.Binding.REAR] as EngineModule
	var left := ship._modules[MountSlot.Binding.LEFT] as EngineModule

	_press("thrust_rear", 0.5)
	ship._update_module_inputs()
	assert(
		is_equal_approx(rear.throttle, 0.25),
		"The stick's travel is squared like a trigger's, got %f" % rear.throttle,
	)
	assert(rear.active, "Pushing the stick forward should run the marching engine.")
	assert(is_zero_approx(left.throttle), "The stick must not touch the side engines.")

	_spool_up(ship)
	# The stern nozzle points aft, so the engine pushes the ship forward (-Z),
	# and through the hull's centreline it adds no turning moment.
	var thrust := rear.get_thrust_vector()
	assert(thrust.z < 0.0, "The marching engine should push the ship forward, got %s" % thrust)
	assert(
		is_equal_approx(thrust.length(), 25.0),
		"Half the stick should give a quarter of the rated 100 thrust, got %f" % thrust.length(),
	)

	# Neither bumper reaches it: reverse belongs to the two side engines.
	_press("reverse_left")
	_press("reverse_right")
	ship._update_module_inputs()
	_spool_up(ship)
	assert(not rear.reversed, "No bumper should put the marching engine into reverse.")
	assert(rear.get_thrust_vector().z < 0.0, "It should still push the ship forward.")

	_release("thrust_rear")
	ship._update_module_inputs()
	assert(is_zero_approx(rear.throttle), "Letting the stick go should drop the command to zero.")
	print("  PASS: the right stick drives the main engine")

	_release("reverse_left")
	_release("reverse_right")
	ship.queue_free()


func _test_front_mount_module_runs_off_its_button() -> void:
	var loadout := ShipLoadout.new()
	loadout.hull = RectangularHull
	loadout.starting_internal_fuel = 100.0
	loadout.front_module = RocketWeapon
	loadout.rear_module = StandardEngine
	loadout.left_module = StandardEngine
	loadout.right_module = StandardEngine
	var ship := _spawn_ship(loadout)

	var weapon := ship._modules[MountSlot.Binding.FRONT] as WeaponModule
	assert(weapon != null, "Front mount should carry the gun.")

	_press("mount_front")
	ship._update_module_inputs()
	assert(weapon.active, "Holding the front mount button should activate the gun.")
	assert(
		is_equal_approx(weapon.intensity, 1.0),
		"Non-engine modules run at full intensity — there is no separate thrust trigger.",
	)

	_release("mount_front")
	ship._update_module_inputs()
	assert(not weapon.active, "Releasing the button should switch the gun off.")
	print("  PASS: front mount module runs off its own button")

	ship.queue_free()


## Every mount but the nose has a throttle of its own. An engine swapped onto
## the nose at a station still behaves like an engine: its mount button is a
## full-throttle command, and it spools up to it instead of becoming ballast.
func _test_an_engine_without_a_throttle_runs_off_its_mount_button() -> void:
	var loadout := ShipLoadout.new()
	loadout.hull = RectangularHull
	loadout.starting_internal_fuel = 100.0
	loadout.front_module = StandardEngine
	loadout.left_module = StandardEngine
	loadout.right_module = StandardEngine
	var ship := _spawn_ship(loadout)

	var front := ship._modules[MountSlot.Binding.FRONT] as EngineModule
	_press("mount_front")
	ship._update_module_inputs()
	assert(is_equal_approx(front.throttle, 1.0), "The mount button should command full thrust.")
	assert(is_zero_approx(front.intensity), "Even here the engine spools up rather than jumping.")
	_spool_up(ship)
	assert(
		is_equal_approx(front.get_thrust_vector().length(), 100.0),
		"Spooled up, the nose engine should give its full rated thrust.",
	)
	print("  PASS: an engine without a throttle runs off its mount button")

	_release("mount_front")
	ship.queue_free()


## The HUD levers are the pilot's only view of the spool lag, so they have to
## show the commanded and the delivered thrust as two separate readings.
## A station will put a tank on a side mount, and the side mounts have no
## button of their own — so the tank pumps on that side's throttle. Without
## this it could never be switched on at all.
func _test_gear_on_a_side_mount_runs_off_that_sides_throttle() -> void:
	var ship := _spawn_ship(DefaultLoadout)
	ship.apply_loadout_change(MountSlot.Binding.LEFT, BasicTank)
	var tank := ship._modules[MountSlot.Binding.LEFT] as ExternalFuelTankModule
	assert(tank != null, "The left mount should carry the tank.")

	ship._update_module_inputs()
	assert(not tank.active, "The tank should stay idle with nothing pressed.")

	_press("thrust_right")
	ship._update_module_inputs()
	assert(not tank.active, "The other side's throttle must not run the left tank.")
	_release("thrust_right")

	_press("thrust_left")
	ship._update_module_inputs()
	assert(
		tank.active and tank.get_potential_fuel_intake(1.0) > 0.0,
		"The left throttle should set a tank on the left mount pumping.",
	)
	print("  PASS: gear on a side mount runs off that side's throttle")

	_release("thrust_left")
	ship.queue_free()


func _test_throttle_gauges_mirror_the_engines() -> void:
	var ship := _spawn_ship(DefaultLoadout)
	var hud = HudScene.instantiate()
	add_child(hud)
	hud.setup(ship)

	var left_gauge = hud.get_node("ThrottleLeft")
	var right_gauge = hud.get_node("ThrottleRight")
	var main_gauge = hud.get_node("MainThrust")
	assert(left_gauge.visible and right_gauge.visible, "Both side engines should get a lever.")
	assert(main_gauge.visible, "The marching engine should get its own gauge.")
	assert(right_gauge.mirrored, "The right lever is mirrored so its scale stays at the screen edge.")

	_press("thrust_left", 0.5)
	_press("reverse_left")
	ship._update_module_inputs()
	hud._update_throttle_gauges()
	assert(
		is_equal_approx(left_gauge._throttle, 0.25),
		"The lever shows commanded thrust, not trigger travel — half a pull is quarter power.",
	)
	assert(is_zero_approx(left_gauge._thrust), "The needle should read zero until the engine spools up.")
	assert(left_gauge._reversed, "The reverse lamp should light while the bumper is held.")

	_spool_up(ship)
	hud._update_throttle_gauges()
	assert(is_equal_approx(left_gauge._thrust, 0.25), "The needle should catch up with the lever.")
	assert(is_zero_approx(right_gauge._throttle), "The other side's lever should not move.")
	assert(is_zero_approx(main_gauge._throttle), "The stern gauge should not move either.")

	# The stern gauge reads the stick the same way, and has no reverse to show.
	_press("thrust_rear", 1.0)
	ship._update_module_inputs()
	_spool_up(ship)
	hud._update_throttle_gauges()
	assert(
		is_equal_approx(main_gauge._throttle, 1.0) and is_equal_approx(main_gauge._thrust, 1.0),
		"The stern gauge should follow the marching engine, got %f / %f"
			% [main_gauge._throttle, main_gauge._thrust],
	)
	_release("thrust_rear")

	ship.apply_loadout_change(MountSlot.Binding.RIGHT, null)
	hud._update_throttle_gauges()
	assert(not right_gauge.visible, "A side left without an engine should hide its lever.")

	# The stern mount is also the tank and cargo slot, so its gauge has to go
	# away when the engine does.
	ship.apply_loadout_change(MountSlot.Binding.REAR, null)
	hud._update_throttle_gauges()
	assert(not main_gauge.visible, "A stern without an engine should hide the main gauge.")
	print("  PASS: throttle gauges mirror the engines")

	_release("thrust_left")
	_release("reverse_left")
	hud.queue_free()
	ship.queue_free()


func _spawn_ship(loadout: ShipLoadout) -> Ship:
	var ship := ShipScene.instantiate() as Ship
	ship.loadout = loadout
	add_child(ship)
	return ship


## Runs every engine's spool to completion. The approach is exponential, so a
## deliberately huge tick is the cheap way to land exactly on the commanded
## thrust instead of a hair short of it.
func _spool_up(ship: Ship) -> void:
	for module: ShipModule in ship._modules.values():
		module.physics_tick(10.0)


func _press(action: StringName, strength: float = 1.0) -> void:
	Input.action_press(action, strength)
	Input.flush_buffered_events()


func _release(action: StringName) -> void:
	Input.action_release(action)
	Input.flush_buffered_events()
