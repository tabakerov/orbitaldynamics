class_name FuelPickup
extends FloatingObject

@export var fuel_amount: float = 50.0
## Visual spin of the model around Y, degrees per second.
@export var spin_speed: float = 45.0

@onready var _visual: Node3D = get_node_or_null("Visual")


func _ready() -> void:
	super()
	# Each one starts at its own angle, so a cluster does not turn in step.
	if _visual:
		_visual.rotate_y(randf() * TAU)


func _process(delta: float) -> void:
	if _visual:
		_visual.rotate_y(deg_to_rad(spin_speed) * delta)


func _on_ship_contact(ship: Ship) -> void:
	ship.fuel = minf(ship.fuel + fuel_amount, ship.max_fuel)
	ship.fuel_changed.emit(ship.fuel, ship.max_fuel)
	collected.emit(self)
	queue_free()
