class_name AmmoPickup
extends FloatingObject

## Weapon ammo crate. Collecting it switches the ship's gun to this ammo
## type and adds charges to it (see WeaponModule.add_ammo). A ship without
## a gun leaves the crate floating.

@export var ammo_type: WeaponProfile.AmmoType = WeaponProfile.AmmoType.LASER
@export var amount: int = 5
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
	if not ship.add_weapon_ammo(ammo_type, amount):
		return
	collected.emit(self)
	queue_free()
