class_name Ship
extends RigidBody3D

const FUEL_UNIT_MASS: float = 0.02
## Below this the tank is considered empty: summing per-module drains leaves
## float residue (~1e-16) that must not keep engines "supplied" forever.
const FUEL_EPSILON: float = 0.001
## The engine mounts and the actions that drive them, as [throttle, reverse].
## Each side runs off its own analog trigger, and the matching bumper flips
## that engine into reverse. The stern engine is the marching one: the right
## stick pushed forward is its throttle and it has no reverse — turning the
## ship's own spine around is what the two side engines are for. Mounts absent
## here (the nose) carry weapons and are activated by their mount button.
const ENGINE_CONTROLS: Dictionary = {
	MountSlot.Binding.LEFT: ["thrust_left", "reverse_left"],
	MountSlot.Binding.RIGHT: ["thrust_right", "reverse_right"],
	MountSlot.Binding.REAR: ["thrust_rear", ""],
}

@export var loadout: ShipLoadout
@export var starting_fuel_override: float = -1.0

signal fuel_changed(current: float, maximum: float)
signal crashed(crash_position: Vector3)
## A module was swapped at a station. Whatever shows what the ship carries —
## the ammo readout, say — has to look again: the module it was reading is gone.
signal loadout_changed

var fuel: float
var max_fuel: float

var _modules: Dictionary = {}
var _mount_nodes: Dictionary = {}
var _hull_dry_mass: float = 10.0
var _crashed: bool = false


func _ready() -> void:
	body_entered.connect(_on_body_entered)
	if loadout:
		loadout = loadout.duplicate()
		_build_from_loadout()
	_recalculate_mass_properties()
	fuel_changed.emit(fuel, max_fuel)


func apply_loadout_change(binding: int, new_profile: ModuleProfile) -> void:
	var existing: ShipModule = _modules.get(binding)
	if existing:
		existing.queue_free()
		_modules.erase(binding)

	var mount_node: Node3D = _mount_nodes.get(binding)
	if not mount_node:
		return

	if new_profile and new_profile.module_scene:
		var module := new_profile.module_scene.instantiate() as ShipModule
		if module:
			module.attach(self, new_profile)
			mount_node.add_child(module)
			_modules[binding] = module

	if loadout:
		match binding:
			MountSlot.Binding.FRONT: loadout.front_module = new_profile
			MountSlot.Binding.REAR: loadout.rear_module = new_profile
			MountSlot.Binding.LEFT: loadout.left_module = new_profile
			MountSlot.Binding.RIGHT: loadout.right_module = new_profile

	_recalculate_mass_properties()
	loadout_changed.emit()


func _build_from_loadout() -> void:
	var hull := loadout.hull
	if not hull:
		push_warning("ShipLoadout has no hull assigned.")
		return
	_hull_dry_mass = hull.dry_mass
	max_fuel = hull.max_internal_fuel
	var start := starting_fuel_override if starting_fuel_override >= 0.0 else loadout.starting_internal_fuel
	fuel = clampf(start, 0.0, max_fuel)

	_spawn_hull_visuals(hull)
	_spawn_mounts_and_modules(hull)


func _spawn_hull_visuals(hull: HullData) -> void:
	if hull.visual_scene:
		add_child(hull.visual_scene.instantiate())
	elif hull.mesh:
		var mesh_inst := MeshInstance3D.new()
		mesh_inst.name = "HullMesh"
		mesh_inst.mesh = hull.mesh
		for surface in hull.mesh.get_surface_count():
			var original := hull.mesh.surface_get_material(surface)
			if original and hull.surface_materials.has(original.resource_name):
				mesh_inst.set_surface_override_material(surface, hull.surface_materials[original.resource_name])
		add_child(mesh_inst)
	if hull.collision_shape:
		var col := CollisionShape3D.new()
		col.name = "HullCollision"
		col.shape = hull.collision_shape
		col.transform = hull.collision_transform
		add_child(col)


func _spawn_mounts_and_modules(hull: HullData) -> void:
	for slot: MountSlot in hull.mounts:
		var mount_node := Node3D.new()
		mount_node.name = "Mount_" + MountSlot.binding_name(slot.binding).capitalize()
		mount_node.transform = slot.transform
		add_child(mount_node)
		_mount_nodes[slot.binding] = mount_node

		var profile := loadout.get_module(slot.binding)
		if not profile or not profile.module_scene:
			continue
		var module := profile.module_scene.instantiate() as ShipModule
		if not module:
			push_warning("Module scene did not produce a ShipModule")
			continue
		module.attach(self, profile)
		mount_node.add_child(module)
		_modules[slot.binding] = module


func _physics_process(delta: float) -> void:
	if _crashed:
		return
	_update_module_inputs()
	for module: ShipModule in _modules.values():
		module.physics_tick(delta)
	_prepare_fuel_flow(delta)
	_apply_engine_forces()
	_apply_fuel_flow(delta, false)
	_apply_gravity()
	_recalculate_mass_properties()


func _update_module_inputs() -> void:
	for binding: int in _modules:
		var module: ShipModule = _modules[binding]
		var controls: Array = ENGINE_CONTROLS.get(binding, [])
		if module is EngineModule:
			var engine := module as EngineModule
			if controls.is_empty():
				# An engine swapped onto the nose at a station has no throttle
				# of its own, so its mount button is the throttle — all or
				# nothing, but it spools like any other engine instead of
				# becoming dead weight.
				engine.throttle = 1.0 if _is_mount_pressed(binding) else 0.0
				engine.reversed = false
			else:
				engine.throttle = _travel_to_throttle(Input.get_action_strength(controls[0]))
				engine.reversed = controls[1] != "" and Input.is_action_pressed(controls[1])
			# Stays active while the trigger is down and while the engine is
			# still spooling down after it was let go — that residual thrust
			# is real and has to keep its flame and its fuel bill.
			engine.active = engine.throttle > 0.0 or engine.intensity > 0.0
		else:
			# A mount carrying gear rather than an engine runs straight off its
			# own button — there is no separate intensity trigger any more.
			module.active = _is_mount_pressed(binding)
			module.intensity = 1.0 if module.active else 0.0


## Squares the travel of a trigger or a stick before it becomes a thrust
## command: a light pull gives far less than half power, so most of the
## control's resolution lands at the bottom of the range, where docking and
## fine correction happen. Full travel is still full thrust, so the keyboard's
## all-or-nothing is unaffected.
func _travel_to_throttle(travel: float) -> float:
	return travel * travel


func _is_mount_pressed(binding: int) -> bool:
	var action := "mount_" + MountSlot.binding_name(binding)
	if InputMap.has_action(action):
		return Input.is_action_pressed(action)
	# The side mounts have no button of their own. A station will still put a
	# tank or a crate there, so that gear runs off its side's throttle — the
	# control the pilot already associates with that side — rather than
	# turning into something nothing can switch on.
	var controls: Array = ENGINE_CONTROLS.get(binding, [])
	return not controls.is_empty() and Input.is_action_pressed(controls[0])


func _apply_engine_forces() -> void:
	for sample: Dictionary in get_debug_thrust_force_samples():
		var module := sample["module"] as ShipModule
		var force := sample["force"] as Vector3
		if not module:
			continue
		var offset := module.global_position - global_position
		apply_force(force, offset)


func get_debug_thrust_force_samples() -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	for module: ShipModule in _modules.values():
		var force := module.get_thrust_vector()
		if force.length_squared() > 0.0:
			samples.append({
				"module": module,
				"origin": module.global_position,
				"force": force,
			})
	return samples


func get_debug_total_thrust_force() -> Vector3:
	var total := Vector3.ZERO
	for sample: Dictionary in get_debug_thrust_force_samples():
		total += sample["force"] as Vector3
	return total


func get_debug_gravity_acceleration() -> Vector3:
	return CelestialSim.get_gravity_at(global_position)


func _prepare_fuel_flow(delta: float) -> void:
	var requested_drain := 0.0
	for module: ShipModule in _modules.values():
		module.fuel_supply_ratio = 1.0
		requested_drain += module.get_requested_fuel_drain(delta)

	if Cheats.enabled:
		# Full supply always; skip rationing so a tank that reads 0 this frame
		# (before _apply_fuel_flow pegs it back to max) doesn't cut thrust.
		return

	var drain_ratio := 0.0
	if requested_drain > 0.0:
		drain_ratio = minf(fuel / requested_drain, 1.0)
	else:
		drain_ratio = 1.0

	for module: ShipModule in _modules.values():
		if module.get_requested_fuel_drain(delta) > 0.0:
			module.fuel_supply_ratio = drain_ratio


func _apply_fuel_flow(delta: float, prepare: bool = true) -> void:
	if prepare:
		_prepare_fuel_flow(delta)

	var drain := 0.0
	for module: ShipModule in _modules.values():
		drain += module.get_fuel_drain(delta)

	var total_potential := 0.0
	var per_module_potential: Array = []
	for module: ShipModule in _modules.values():
		var p := module.get_potential_fuel_intake(delta)
		if p > 0.0:
			per_module_potential.append([module, p])
			total_potential += p

	var fuel_after_drain := maxf(fuel - drain, 0.0)
	var room := max_fuel - fuel_after_drain
	var total_intake := minf(total_potential, room)

	var ratio := 0.0
	if total_potential > 0.0:
		ratio = total_intake / total_potential

	for entry in per_module_potential:
		var module: ShipModule = entry[0]
		var p: float = entry[1]
		module.commit_fuel_intake(p * ratio)

	var new_fuel := fuel_after_drain + total_intake
	if drain > 0.0 and new_fuel < FUEL_EPSILON:
		new_fuel = 0.0
	if Cheats.enabled:
		new_fuel = max_fuel
	# Always store the new value; is_equal_approx only gates the signal,
	# otherwise sub-epsilon residue freezes as an eternal non-zero fuel level.
	var notify := not is_equal_approx(new_fuel, fuel)
	fuel = new_fuel
	if notify:
		fuel_changed.emit(fuel, max_fuel)


func _apply_gravity() -> void:
	var gravity := get_debug_gravity_acceleration() + FloatingGravity.get_gravity_at(global_position)
	apply_central_force(gravity * mass)


func _recalculate_mass_properties() -> void:
	var total := _hull_dry_mass + fuel * FUEL_UNIT_MASS
	var weighted := Vector3.ZERO
	for binding: int in _modules:
		var module: ShipModule = _modules[binding]
		var mount: Node3D = _mount_nodes[binding]
		var m := module.get_mass()
		if m > 0.0:
			var local_pos: Vector3 = mount.position + mount.basis * module.position
			total += m
			weighted += m * local_pos
	if total > 0.0:
		mass = total
		center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
		center_of_mass = weighted / total


## The engine on the given mount, or null when that mount is empty or carries
## something else. Read every frame by the HUD throttle levers, so it has to
## stay honest after a station swap — hence the live lookup.
func get_engine_module(binding: int) -> EngineModule:
	return _modules.get(binding) as EngineModule


## Fuel the ship can still burn without finding more: the internal tank plus
## whatever is left in the external tanks it carries.
func get_reachable_fuel() -> float:
	var total := fuel
	for module: ShipModule in _modules.values():
		if module is ExternalFuelTankModule:
			total += (module as ExternalFuelTankModule).current_fuel
	return total


func is_crashed() -> bool:
	return _crashed


func get_weapon_modules() -> Array[WeaponModule]:
	var result: Array[WeaponModule] = []
	for module: ShipModule in _modules.values():
		if module is WeaponModule:
			result.append(module)
	return result


## Routes picked-up ammo to the mounted guns. Returns false when the ship
## has no gun to feed — the pickup then stays uncollected.
func add_weapon_ammo(type: WeaponProfile.AmmoType, amount: int) -> bool:
	var weapons := get_weapon_modules()
	for weapon in weapons:
		weapon.add_ammo(type, amount)
	return not weapons.is_empty()


func _on_body_entered(body: Node) -> void:
	if body is CelestialBody:
		crash_at(_get_crash_position(body))


## Destroys the ship (used by celestial-body contact and hazards like asteroids).
func crash_at(crash_position: Vector3) -> void:
	if _crashed or Cheats.enabled:
		return
	_crashed = true
	_stop_modules()
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	freeze = true
	sleeping = true
	set_physics_process(false)
	crashed.emit(crash_position)


func _stop_modules() -> void:
	for module: ShipModule in _modules.values():
		module.stop()


func _get_crash_position(body: CelestialBody) -> Vector3:
	var offset := global_position - body.global_position
	if offset.length_squared() <= 0.0001:
		return global_position

	var radius := _get_body_radius(body)
	if radius <= 0.0:
		return global_position

	return body.global_position + offset.normalized() * radius


func _get_body_radius(body: CelestialBody) -> float:
	var collision := body.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if not collision:
		return body.body_data.radius if body.body_data else 0.0

	var sphere_shape := collision.shape as SphereShape3D
	if not sphere_shape:
		return body.body_data.radius if body.body_data else 0.0

	var basis := body.global_transform.basis
	var scale := maxf(basis.x.length(), maxf(basis.y.length(), basis.z.length()))
	return sphere_shape.radius * scale
